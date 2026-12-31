#!/usr/bin/env bash
#
# apply.sh — подготовка дерева OpenWrt к сборке образа Antminer S9.
#
# Использование:
#   bash scripts/apply.sh [путь-к-openwrt]
#   BOOTLOADER=mainline bash scripts/apply.sh [путь-к-openwrt]
#   по умолчанию — <OPENWRT_DIR> из configs/project.env и вариант BOOTLOADER_DEFAULT
#
# Что делает:
#   1. накладывает все патчи из target_patches/ по порядку (с проверкой, что ложатся);
#   2. копирует файлы выбранного загрузчика (bootloader/<вариант>/) и битстрим;
#   3. подключает фид автора как локальный src-link и ставит все фиды;
#   4. ставит наш .config и запускает make defconfig.
#
# Код возврата 0 — дерево готово к `make world`.
#
# Сообщения консоли — на английском: журнал шага читают в конвейере.
# Комментарии остаются на языке проекта.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
. "$HERE/scripts/lib/project.sh"
project_env_load

OWRT="${1:-$HERE/$OPENWRT_DIR}"
CFG="$(project_config_path)"
VERSION="$(tr -d '[:space:]' < "$HERE/$OPENWRT_VERSION_FILE" 2>/dev/null || echo '')"

# цель и подцель берутся из конфига, чтобы не дублировать их в скрипте
TARGET="$(project_target)"
SUBTARGET="$(project_subtarget)"
if [ -z "$TARGET" ] || [ -z "$SUBTARGET" ]; then
  echo "ERROR: cannot determine target and subtarget from $CFG" >&2
  echo "   Expected lines CONFIG_TARGET_<target>=y and CONFIG_TARGET_<target>_<subtarget>=y." >&2
  exit 1
fi

if [ ! -d "$OWRT" ]; then
  echo "ERROR: OpenWrt directory not found: $OWRT" >&2
  echo "Clone it: git clone --depth 1 -b ${VERSION:-<tag>} $OPENWRT_REPO_URL $OWRT" >&2
  exit 1
fi

# Дальше скрипт делает `cd "$OWRT"`; относительный путь вроде ./openwrt после
# этого удвоился бы (./openwrt/openwrt/...). В CI аргумент именно относительный,
# поэтому приводим его к абсолютному один раз здесь.
OWRT="$(cd "$OWRT" && pwd)"

echo "== 1. patches =="
shopt -s nullglob
patches=("$HERE/$TARGET_PATCHES_DIR"/*.patch)
if [ ${#patches[@]} -eq 0 ]; then
  echo "   WARNING: no patches in $TARGET_PATCHES_DIR/."
  echo "   The image will be built without board support and without PL nodes."
else
  for p in "${patches[@]}"; do
    name="$(basename "$p")"
    if ! (cd "$OWRT" && git apply --check -p1 "$p" 2>/dev/null); then
      echo "   ERROR: the patch does not apply to this tree: $name" >&2
      echo "   Most likely the OpenWrt version changed (tag in .openwrt-version)." >&2
      echo "   Check manually: cd $OWRT && git apply --check -p1 $p" >&2
      exit 1
    fi
    (cd "$OWRT" && git apply -p1 "$p")
    echo "   ok  $name"
  done
fi

echo "== 2. files for the FAT partition =="
# Вариант загрузчика: пара автора или своя сборка (docs/technical_notes/05_uboot_build.md).
# Манифест variant.env перечисляет файлы варианта, контрольные суммы в
# sha256sums исключают подмену. Общие данные платы (uboot_env*) остаются в
# bootloader/author/ и подключаются полем ENV_FILES.
BOOTLOADER="${BOOTLOADER:-$BOOTLOADER_DEFAULT}"
BL_DIR="$HERE/$BOOTLOADER_DIR/$BOOTLOADER"
if [ ! -f "$BL_DIR/variant.env" ]; then
  echo "ERROR: unknown bootloader variant '$BOOTLOADER' (no $BL_DIR/variant.env)" >&2
  # shellcheck disable=SC2012,SC2035  # короткий список каталогов для человека
  echo "   Available: $(cd "$HERE/$BOOTLOADER_DIR" && ls -d */ 2>/dev/null | tr -d '/')" >&2
  exit 1
fi
# shellcheck source=/dev/null
. "$BL_DIR/variant.env"
if [ "${NAME:-}" != "$BOOTLOADER" ]; then
  echo "ERROR: $BL_DIR/variant.env declares NAME='${NAME:-}', expected '$BOOTLOADER'" >&2
  exit 1
fi
if [ -z "${FILES:-}" ]; then
  echo "ERROR: $BL_DIR/variant.env has no FILES" >&2
  exit 1
fi
if ! (cd "$BL_DIR" && sha256sum -c --quiet sha256sums); then
  echo "ERROR: checksum mismatch in bootloader/$BOOTLOADER (sha256sums)" >&2
  exit 1
fi
mkdir -p "$OWRT/$FAT_STAGING_DIR"
# FILES и ENV_FILES — списки через пробел из манифеста; разбиение нужно.
# shellcheck disable=SC2086
for f in $FILES; do
  if [ ! -f "$BL_DIR/$f" ]; then
    # Файлы, которые вариант поставляет только для установки в NAND, можно не
    # класть в образ при NAND_INSTALL=no (список — NAND_ONLY_FILES в variant.env).
    case " ${NAND_ONLY_FILES:-} " in
      *" $f "*)
        if [ "${NAND_INSTALL:-yes}" = "no" ]; then
          echo "   bootloader ($BOOTLOADER): $f is not shipped (NAND_INSTALL=no)"
          continue
        fi
        ;;
    esac
    echo "ERROR: bootloader/$BOOTLOADER/$f is missing" >&2
    exit 1
  fi
  cp "$BL_DIR/$f" "$OWRT/$FAT_STAGING_DIR/$f"
  echo "   bootloader ($BOOTLOADER): $f ($(wc -c < "$OWRT/$FAT_STAGING_DIR/$f") bytes)"
done
# shellcheck disable=SC2086
for f in ${ENV_FILES:-}; do
  if [ ! -f "$HERE/$BOOTLOADER_DIR/$f" ]; then
    echo "ERROR: shared environment file $BOOTLOADER_DIR/$f is missing" >&2
    exit 1
  fi
  cp "$HERE/$BOOTLOADER_DIR/$f" "$OWRT/$FAT_STAGING_DIR/$(basename "$f")"
  echo "   bootloader ($BOOTLOADER): $(basename "$f") from $BOOTLOADER_DIR/$f"
done
if [ -f "$HERE/$BITSTREAM_DIR/$BITSTREAM_FILE" ]; then
  cp "$HERE/$BITSTREAM_DIR/$BITSTREAM_FILE" "$OWRT/$FAT_STAGING_DIR/$BITSTREAM_FILE"
  echo "   bitstream: $(wc -c < "$OWRT/$FAT_STAGING_DIR/$BITSTREAM_FILE") bytes"
else
  echo "   no bitstream — the image will be built without PL (fpga loadb will not work)"
fi
if [ ! -f "$HERE/$UENV_FILE" ]; then
  echo "ERROR: $UENV_FILE is missing — the image will not boot from the card" >&2
  exit 1
fi
cp "$HERE/$UENV_FILE" "$OWRT/$FAT_STAGING_DIR/$(basename "$UENV_FILE")"
echo "   $(basename "$UENV_FILE"): copied"

# Файлы корневой системы: первичная настройка и пользовательские скрипты.
# Набор каталогов — ROOTFS_SUBDIRS, исполняемые пути — EXECUTABLE_PATHS
# (configs/project.env); uEnv.txt остаётся в FAT.
# shellcheck disable=SC2086
for sub in $ROOTFS_SUBDIRS; do
  src="$HERE/$ROOTFS_FILES_DIR/$sub"
  [ -d "$src" ] || continue
  mkdir -p "$OWRT/$ROOTFS_FILES_DIR/$sub"
  cp -a "$src/." "$OWRT/$ROOTFS_FILES_DIR/$sub/"
  echo "   $ROOTFS_FILES_DIR/$sub: $(( $(find "$OWRT/$ROOTFS_FILES_DIR/$sub" -type f | wc -l) )) file(s) in the root filesystem"
done
# Хендлеры кнопок, hotplug-скрипты и служебные программы запускаются
# оболочкой: бит x нужен в образе, а не только в рабочей копии. Git на Windows
# бит не сохраняет. Файлы /myscripts получают права при первой загрузке
# (files/etc/uci-defaults/91_board_scripts), установка только добавляющая.
# shellcheck disable=SC2086
for dir in $EXECUTABLE_PATHS; do
  [ -e "$OWRT/$dir" ] || continue
  find "$OWRT/$dir" -type f -exec chmod 755 {} \; 2>/dev/null || true
done

echo "== 3. author feeds =="
cd "$OWRT"
FEEDS_CONF="$OWRT/$OPENWRT_FEEDS_CONF"
FEEDS_OVERRIDE="${FEEDS_CONF%.default}"
if [ ! -f "$FEEDS_CONF" ]; then
  echo "   ERROR: $OPENWRT_FEEDS_CONF is missing — the OpenWrt tree is incomplete." >&2
  echo "   Do not create it by hand: official feeds would be lost." >&2
  exit 1
fi
if [ -f "$FEEDS_OVERRIDE" ]; then
  echo "   WARNING: ${FEEDS_OVERRIDE##*/} exists; it takes precedence over $OPENWRT_FEEDS_CONF." >&2
  echo "   Add 'src-link $FEED_NAME $HERE/$FEEDS_PACKAGES_DIR' to ${FEEDS_OVERRIDE##*/} manually if the build needs it." >&2
fi
if ! grep -q "^src-link $FEED_NAME " "$FEEDS_CONF" 2>/dev/null; then
  echo "src-link $FEED_NAME $HERE/$FEEDS_PACKAGES_DIR" >> "$FEEDS_CONF"
  echo "   src-link $FEED_NAME -> $HERE/$FEEDS_PACKAGES_DIR added"
else
  echo "   src-link $FEED_NAME is already configured"
fi
"./$OPENWRT_FEEDS_SCRIPT" update -a
# Ставим ВСЕ фиды, а не только antminer: `feeds install -p antminer` подтягивает
# лишь зависимости пакетов автора, и тогда LuCI-тема, luci-ssl, i2c-tools и другие
# «необязательные» пакеты из официальных фидов остаются невидимыми для defconfig
# и молча выпадают из конфига.
"./$OPENWRT_FEEDS_SCRIPT" install -a

echo "== 3c. upstream fixes =="
# Конфликты с исходным репозиторием OpenWrt — данные, а не код:
# configs/upstream_fixes.txt (UPSTREAM_FIXES_CONFIG). Формат описан в файле.
FIXES="$HERE/${UPSTREAM_FIXES_CONFIG:?UPSTREAM_FIXES_CONFIG is not set}"
if [ ! -f "$FIXES" ]; then
  echo "   ERROR: $UPSTREAM_FIXES_CONFIG is missing" >&2
  exit 1
fi
# Записи читаются построчно: kind|path|marker|needle|replacement. Пустые
# строки и комментарии пропускаются. Правка идемпотентна по метке marker;
# если исходная строка исчезла в новой версии исходного репозитория, скрипт
# завершается ошибкой, а не собирает образ с неполной правкой.
while IFS='|' read -r fix_kind fix_rel fix_marker fix_needle fix_replacement; do
  case "$fix_kind" in
    '' | '#'*) continue ;;
  esac
  fix_file="$OWRT/$fix_rel"
  if [ ! -f "$fix_file" ]; then
    echo "   ERROR: $fix_rel is missing — the upstream tree has changed" >&2
    exit 1
  fi
  if grep -qF -- "$fix_marker" "$fix_file"; then
    echo "   ok  $fix_rel is already patched"
    continue
  fi
  case "$fix_kind" in
    replace_line)
      count="$(grep -cF -- "$fix_needle" "$fix_file" || true)"
      if [ "$count" -ne 1 ]; then
        echo "   ERROR: expected exactly one line with '$fix_needle' in $fix_rel, found $count" >&2
        echo "   The upstream file may have changed — update $UPSTREAM_FIXES_CONFIG." >&2
        exit 1
      fi
      tmp_fix="$fix_file.tmp.$$"
      awk -v needle="$fix_needle" -v repl="$fix_replacement" '
        index($0, needle) {
          match($0, /^[[:space:]]*/)
          print substr($0, 1, RLENGTH) repl
          next
        }
        { print }
      ' "$fix_file" > "$tmp_fix"
      mv "$tmp_fix" "$fix_file"
      if grep -qF -- "$fix_needle" "$fix_file"; then
        echo "   ERROR: failed to replace the line in $fix_rel" >&2
        exit 1
      fi
      echo "   ok  $fix_rel: applied ($fix_kind)"
      ;;
    *)
      echo "   ERROR: unknown upstream fix kind '$fix_kind' in $UPSTREAM_FIXES_CONFIG" >&2
      exit 1
      ;;
  esac
done < "$FIXES"

echo "== 4. configuration =="
cp "$CFG" "$OWRT/$OPENWRT_CONFIG_FILE"
make defconfig

echo
echo "Done. Next:"
echo "  cd $OWRT && make -j\$(nproc) download && make -j\$(nproc) world"
echo "Result: $OWRT/$OPENWRT_BIN_TARGETS_DIR/${TARGET:-<target>}/${SUBTARGET:-<subtarget>}/"
