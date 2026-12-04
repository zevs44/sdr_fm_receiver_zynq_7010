#!/usr/bin/env bash
#
# apply.sh — подготовка дерева OpenWrt к сборке образа Antminer S9.
#
# Использование:
#   bash scripts/apply.sh [путь-к-openwrt]
#   BOOTLOADER=mainline bash scripts/apply.sh [путь-к-openwrt]
#   по умолчанию — ./openwrt рядом с репозиторием и вариант author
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
OWRT="${1:-$HERE/openwrt}"
CFG="$HERE/configs/zynq_antminer_s9.config"
VERSION="$(tr -d '[:space:]' < "$HERE/.openwrt-version" 2>/dev/null || echo '')"

# цель и подцель берутся из конфига, чтобы не дублировать их в скрипте
TARGET="$(sed -n 's/^CONFIG_TARGET_\([a-z0-9_]*\)=y$/\1/p' "$CFG" | head -1)"
SUBTARGET="$(sed -n 's/^CONFIG_TARGET_[a-z0-9_]*_\([a-z0-9_]*\)=y$/\1/p' "$CFG" | head -1)"
if [ -z "$TARGET" ] || [ -z "$SUBTARGET" ]; then
  echo "ERROR: cannot determine target and subtarget from $CFG" >&2
  echo "   Expected lines CONFIG_TARGET_<target>=y and CONFIG_TARGET_<target>_<subtarget>=y." >&2
  exit 1
fi

if [ ! -d "$OWRT" ]; then
  echo "ERROR: OpenWrt directory not found: $OWRT" >&2
  echo "Clone it: git clone --depth 1 -b ${VERSION:-<tag>} https://github.com/openwrt/openwrt.git $OWRT" >&2
  exit 1
fi

# Дальше скрипт делает `cd "$OWRT"`; относительный путь вроде ./openwrt после
# этого удвоился бы (./openwrt/openwrt/...). В CI аргумент именно относительный,
# поэтому приводим его к абсолютному один раз здесь.
OWRT="$(cd "$OWRT" && pwd)"

echo "== 1. patches =="
shopt -s nullglob
patches=("$HERE"/target_patches/*.patch)
if [ ${#patches[@]} -eq 0 ]; then
  echo "   WARNING: no patches in target_patches/."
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
# Вариант загрузчика: пара автора или своя сборка (01_docs/41 §7). Манифест
# variant.env перечисляет файлы варианта, контрольные суммы в sha256sums
# исключают подмену. Общие данные платы (uboot_env*) остаются в
# bootloader/author/ и подключаются полем ENV_FILES.
BOOTLOADER="${BOOTLOADER:-author}"
BL_DIR="$HERE/bootloader/$BOOTLOADER"
if [ ! -f "$BL_DIR/variant.env" ]; then
  echo "ERROR: unknown bootloader variant '$BOOTLOADER' (no $BL_DIR/variant.env)" >&2
  # shellcheck disable=SC2012,SC2035  # короткий список каталогов для человека
  echo "   Available: $(cd "$HERE/bootloader" && ls -d */ 2>/dev/null | tr -d '/')" >&2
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
mkdir -p "$OWRT/antminer"
# FILES и ENV_FILES — списки через пробел из манифеста; разбиение нужно.
# shellcheck disable=SC2086
for f in $FILES; do
  if [ ! -f "$BL_DIR/$f" ]; then
    if [ "$f" = "uboot.bin" ] && [ "${NAND_INSTALL:-yes}" = "no" ]; then
      echo "   bootloader ($BOOTLOADER): $f is not shipped (NAND_INSTALL=no)"
      continue
    fi
    echo "ERROR: bootloader/$BOOTLOADER/$f is missing" >&2
    exit 1
  fi
  cp "$BL_DIR/$f" "$OWRT/antminer/$f"
  echo "   bootloader ($BOOTLOADER): $f ($(wc -c < "$OWRT/antminer/$f") bytes)"
done
# shellcheck disable=SC2086
for f in ${ENV_FILES:-}; do
  if [ ! -f "$HERE/bootloader/$f" ]; then
    echo "ERROR: shared environment file bootloader/$f is missing" >&2
    exit 1
  fi
  cp "$HERE/bootloader/$f" "$OWRT/antminer/$(basename "$f")"
  echo "   bootloader ($BOOTLOADER): $(basename "$f") from bootloader/$f"
done
if [ -f "$HERE/bitstream/system.bit.gz" ]; then
  cp "$HERE/bitstream/system.bit.gz" "$OWRT/antminer/system.bit.gz"
  echo "   bitstream: $(wc -c < "$OWRT/antminer/system.bit.gz") bytes"
else
  echo "   no bitstream — the image will be built without PL (fpga loadb will not work)"
fi
if [ ! -f "$HERE/files/uEnv.txt" ]; then
  echo "ERROR: files/uEnv.txt is missing — the image will not boot from the card" >&2
  exit 1
fi
cp "$HERE/files/uEnv.txt" "$OWRT/antminer/uEnv.txt"
echo "   uEnv.txt: copied"

# Файлы корневой системы: первичная настройка и пользовательские скрипты.
# Кладём подкаталоги etc и myscripts: files/uEnv.txt нужен в FAT, а не в корне.
if [ -d "$HERE/files/etc" ]; then
  mkdir -p "$OWRT/files/etc"
  cp -a "$HERE/files/etc/." "$OWRT/files/etc/"
  find "$OWRT/files/etc/uci-defaults" -type f -exec chmod 755 {} \; 2>/dev/null || true
  # Хендлеры кнопок и hotplug-скрипты запускаются оболочкой: бит x нужен
  # в образе, а не только в рабочей копии. Git на Windows бит не сохраняет.
  find "$OWRT/files/etc/rc.button" "$OWRT/files/etc/hotplug.d" -type f -exec chmod 755 {} \; 2>/dev/null || true
  echo "   files/etc: $(( $(find "$OWRT/files/etc" -type f | wc -l) )) file(s) in the root filesystem"
fi

# Служебные файлы образа: обёртка LuCI-команд и подобное. Каталог /usr/libexec
# в OpenWrt есть; файлы исполняемые, поэтому бит x ставится явно.
if [ -d "$HERE/files/usr" ]; then
  mkdir -p "$OWRT/files/usr"
  cp -a "$HERE/files/usr/." "$OWRT/files/usr/"
  find "$OWRT/files/usr" -type f -exec chmod 755 {} \; 2>/dev/null || true
  echo "   files/usr: $(( $(find "$OWRT/files/usr" -type f | wc -l) )) file(s) in the root filesystem"
fi

# /myscripts: файлы кладутся в образ, а права ставит uci-defaults при первой
# загрузке (files/etc/uci-defaults/91_board_scripts). Права в образе не
# выставляются намеренно: разбор режимов на этапе сборки хрупок, а рантайм-права
# проверяет сама диагностика и шаг 03 qemu smoke. Установка только добавляющая:
# файлы пользователя в /myscripts не удаляются.
if [ -d "$HERE/files/myscripts" ]; then
  mkdir -p "$OWRT/files/myscripts"
  cp -a "$HERE/files/myscripts/." "$OWRT/files/myscripts/"
  echo "   files/myscripts: $(( $(find "$OWRT/files/myscripts" -type f | wc -l) )) script(s) in the image; modes are set by uci-defaults"
fi

echo "== 3. author feeds =="
cd "$OWRT"
if [ ! -f feeds.conf.default ]; then
  echo "   ERROR: feeds.conf.default is missing — the OpenWrt tree is incomplete." >&2
  echo "   Do not create it by hand: official feeds would be lost." >&2
  exit 1
fi
if [ -f feeds.conf ]; then
  echo "   WARNING: feeds.conf exists; it takes precedence over feeds.conf.default." >&2
  echo "   Add 'src-link antminer $HERE/packages' to feeds.conf manually if the build needs it." >&2
fi
if ! grep -q '^src-link antminer ' feeds.conf.default 2>/dev/null; then
  echo "src-link antminer $HERE/packages" >> feeds.conf.default
  echo "   src-link antminer -> $HERE/packages added"
else
  echo "   src-link antminer is already configured"
fi
./scripts/feeds update -a
# Ставим ВСЕ фиды, а не только antminer: `feeds install -p antminer` подтягивает
# лишь зависимости пакетов автора, и тогда LuCI-тема, luci-ssl, i2c-tools и другие
# «необязательные» пакеты из официальных фидов остаются невидимыми для defconfig
# и молча выпадают из конфига.
./scripts/feeds install -a

echo "== 3b. /etc/init.d/mpd conflict =="
# mpd-full и luci-app-mympd оба ставят /etc/init.d/mpd. opkg (OpenWrt 24.10,
# на которой собирает автор) ограничивается предупреждением и оставляет файл
# последнего установленного пакета; apk (25.12) считает это ошибкой установки
# и валит package/install: «trying to overwrite etc/init.d/mpd owned by
# mpd-full». Авторитетный скрипт — из luci-app-mympd: он создаёт пользователя,
# каталоги и mpd.conf при каждом старте, а не только в postinst. Поэтому
# убираем установку файла из mpd-full. Если строка исчезнет в новой версии
# фида — падаем громко, а не собираем образ с двумя владельцами одного пути.
mpd_mk="$OWRT/feeds/packages/sound/mpd/Makefile"
if [ ! -f "$mpd_mk" ]; then
  echo "   ERROR: $mpd_mk is missing — the packages feed is not installed" >&2
  exit 1
fi
if grep -q 'mpd — см. scripts/apply.sh' "$mpd_mk"; then
  echo "   ok  mpd-full is already patched"
elif [ "$(grep -c 'INSTALL_BIN) ./files/mpd.init' "$mpd_mk" || true)" -ne 1 ]; then
  echo "   ERROR: exactly one mpd.init install line was not found in $mpd_mk" >&2
  echo "   The mpd package may have been updated — check manually." >&2
  exit 1
else
  # shellcheck disable=SC2016  # sed script: \1 и \$(...) — литералы для sed, не для shell
  sed -i 's|^\([[:space:]]*\)\$(INSTALL_BIN) \./files/mpd\.init \$(1)/etc/init\.d/mpd|\1# /etc/init.d/mpd ставит luci-app-mympd — см. scripts/apply.sh|' "$mpd_mk"
  if grep -q 'INSTALL_BIN) ./files/mpd.init' "$mpd_mk"; then
    echo "   ERROR: failed to remove the mpd.init install line" >&2
    exit 1
  fi
  echo "   ok  mpd-full no longer installs /etc/init.d/mpd"
fi

echo "== 4. configuration =="
cp "$CFG" .config
make defconfig

echo
echo "Done. Next:"
echo "  cd $OWRT && make -j\$(nproc) download && make -j\$(nproc) world"
echo "Result: $OWRT/bin/targets/${TARGET:-<target>}/${SUBTARGET:-<subtarget>}/"
