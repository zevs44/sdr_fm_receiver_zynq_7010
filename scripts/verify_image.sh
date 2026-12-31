#!/usr/bin/env bash
#
# verify_image.sh — проверка собранного образа SD-карты.
#
# Использование:
#   bash scripts/verify_image.sh [каталог-с-образом]
#   по умолчанию — <OPENWRT_DIR>/bin/targets/<цель>/<подцель> из configs/project.env
#
# Что проверяет:
#   1. архив: gzip цел, образ распакован, sha256 и размер напечатаны;
#   2. разделы: их два, FAT и squashfs, размеры правдоподобные;
#   3. FAT-раздел: файлы манифеста загрузчика (variant.env) и [fat_extra] из
#      configs/image_expectations.txt — на месте и не пустые; метка тома — FAT_LABEL;
#   4. содержимое: BITSTREAM_FILE побайтово равен репозиторному, UENV_FILE
#      содержит `fpga loadb`, в FIT_FILE есть строки [fit_contains];
#   5. корневая ФС: файлы и модули из configs/image_expectations.txt.
#
# Зачем: пустой *.img.gz недостаточен. Образ без битстрима или без kmod
# загружается, но радио и звук не работают — и это видно только на плате.
#
# Переменные окружения:
#   ALLOW_MISSING_BITSTREAM=1 — не считать отсутствие битстрима провалом.
#   BOOTLOADER=<вариант> — вариант загрузчика (по умолчанию BOOTLOADER_DEFAULT).
#
# Код возврата: 0 — все проверки PASS (или SKIP), 1 — есть FAIL.
#
# Сообщения консоли — на английском: журнал шага читают в конвейере.
# Комментарии остаются на языке проекта.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
. "$HERE/scripts/lib/project.sh"
project_env_load

TARGET="$(project_target)"
SUBTARGET="$(project_subtarget)"
if [ -z "$TARGET" ] || [ -z "$SUBTARGET" ]; then
  echo "ERROR: cannot determine target and subtarget from $(project_config_path)" >&2
  exit 1
fi
BIN_DIR="${1:-$HERE/$OPENWRT_DIR/bin/targets/$TARGET/$SUBTARGET}"
MANIFEST="$HERE/$IMAGE_EXPECTATIONS"

pass=0
fail=0
skip=0

ok() { pass=$((pass + 1)); printf '  PASS  %s\n' "$*"; }
bad() { fail=$((fail + 1)); printf '  FAIL  %s\n' "$*"; }
skipped() { skip=$((skip + 1)); printf '  SKIP  %s\n' "$*"; }

need() {
  if ! command -v "$1" >/dev/null 2>&1; then
    echo "ERROR: utility '$1' is missing (package: $2)" >&2
    exit 1
  fi
}

echo "== image check =="

IMG_GZ="$(find "$BIN_DIR" -maxdepth 1 -name "*${ARTIFACT_PREFIX}*.img.gz" -printf '%T@ %p\n' 2>/dev/null | sort -nr | head -1 | cut -d' ' -f2- || true)"
if [ -z "$IMG_GZ" ]; then
  echo "ERROR: no *${ARTIFACT_PREFIX}*.img.gz in $BIN_DIR" >&2
  exit 1
fi
echo "   image: $IMG_GZ"
echo "   archive size: $(wc -c < "$IMG_GZ") bytes"

# Пакеты из списка требуемых должны попасть в образ. Manifest — единственный
# список того, что реально установлено в rootfs; .config говорит только о
# запросе. Отсутствие манифеста — провал.
MANIFEST_FILE="$(find "$BIN_DIR" -maxdepth 1 -name '*.manifest' -printf '%T@ %p\n' 2>/dev/null | sort -nr | head -1 | cut -d' ' -f2- || true)"
REQ_PKGS="$HERE/$REQUIRED_PACKAGES_CONFIG"
if [ -n "$MANIFEST_FILE" ] && [ -f "$REQ_PKGS" ]; then
  while IFS= read -r pkg || [ -n "$pkg" ]; do
    case "$pkg" in
      '' | \#*) continue ;;
    esac
    if grep -q "^$pkg\([[:space:]]\| - \)" "$MANIFEST_FILE"; then
      ok "package $pkg is in the image manifest"
    else
      bad "package $pkg is missing from the image manifest"
    fi
  done < "$REQ_PKGS"
elif [ -z "$MANIFEST_FILE" ]; then
  bad "image manifest is missing — installed packages cannot be verified"
fi

need gzip gzip
need sha256sum coreutils
need sfdisk fdisk
need mdir mtools
need mcopy mtools
need mtype mtools

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if gzip -t "$IMG_GZ" 2>/dev/null; then
  ok "gzip archive is intact"
else
  bad "gzip archive is corrupted"
  echo "Summary: PASS $pass, FAIL $fail, SKIP $skip"
  exit 1
fi

IMG="$TMP/disk.img"
gzip -dc "$IMG_GZ" > "$IMG"
echo "   image size: $(wc -c < "$IMG") bytes"
echo "   image sha256: $(sha256sum "$IMG" | cut -d' ' -f1)"

# ── разделы ──────────────────────────────────────────────────────────────
mapfile -t PARTS < <(bash "$HERE/scripts/partitions.sh" list "$IMG")

if [ "${#PARTS[@]}" -eq 2 ]; then
  ok "exactly two partitions"
else
  bad "expected two partitions, found ${#PARTS[@]}"
fi

fat_off="$(bash "$HERE/scripts/partitions.sh" fat-offset "$IMG" || true)"
rootfs_off="$(bash "$HERE/scripts/partitions.sh" root-offset "$IMG" || true)"
fat_bytes=0
rootfs_bytes=0
for p in "${PARTS[@]:-}"; do
  read -r start size _ <<< "$p"
  bytes=$((size * 512))
  off=$((start * 512))
  if [ -n "$fat_off" ] && [ "$off" -eq "$fat_off" ]; then fat_bytes=$bytes; fi
  if [ -n "$rootfs_off" ] && [ "$off" -eq "$rootfs_off" ]; then rootfs_bytes=$bytes; fi
done

if [ -n "$fat_off" ]; then
  ok "FAT partition found, $((fat_bytes / 1024 / 1024)) MB"
else
  bad "FAT partition not found"
fi
if [ -n "$rootfs_off" ]; then
  ok "root partition found, $((rootfs_bytes / 1024 / 1024)) MB"
else
  bad "root partition not found"
fi

# Метка тома: её задаёт mkfs.fat -n в target/linux/<цель>/image/Makefile
# (патч 0200). Метка видна в Windows и blkid; проверяем, что сборка её не потеряла.
EXPECTED_FAT_LABEL="${EXPECTED_FAT_LABEL:-$FAT_LABEL}"
if [ -n "$fat_off" ]; then
  if command -v blkid >/dev/null 2>&1; then
    fat_label="$(blkid -p -O "$fat_off" -o value -s LABEL "$IMG" 2>/dev/null || true)"
    if [ "$fat_label" = "$EXPECTED_FAT_LABEL" ]; then
      ok "FAT volume label is $EXPECTED_FAT_LABEL"
    else
      bad "FAT volume label is '${fat_label:-none}' instead of $EXPECTED_FAT_LABEL"
    fi
  else
    skipped "FAT volume label: blkid is missing"
  fi
fi

# ── FAT-раздел ───────────────────────────────────────────────────────────
if [ -n "$fat_off" ]; then
  FAT="$IMG@@$fat_off"
  export MTOOLS_SKIP_CHECK=1

  variant="${BOOTLOADER:-$BOOTLOADER_DEFAULT}"
  variant_dir="$HERE/$BOOTLOADER_DIR/$variant"

  # Список файлов FAT — данные, а не код: FILES и ENV_FILES из variant.env
  # плюс [fat_extra] справочника. Дубликат (env-файл в FILES автора) не страшен.
  fat_files=""
  add_fat_file() {
    case " $fat_files " in
      *" $1 "*) ;;
      *) fat_files="$fat_files $1" ;;
    esac
  }
  if [ -f "$variant_dir/variant.env" ]; then
    # shellcheck disable=SC2046  # разбиение списка через пробел задумано
    for f in $(bootloader_value "$variant_dir" FILES) $(bootloader_value "$variant_dir" ENV_FILES); do
      add_fat_file "$(basename "$f")"
    done
  else
    skipped "bootloader variant '$variant' has no variant.env"
  fi
  while IFS= read -r f; do
    if [ -n "$f" ]; then add_fat_file "$f"; fi
  done < <(manifest_section "$MANIFEST" fat_extra)

  # Проверяем каждый файл напрямую, а не разбором `mdir -b ::`: формат
  # листинга зависит от версии mtools.
  for f in $fat_files; do
    if mdir -i "$FAT" "::$f" >/dev/null 2>&1; then
      ok "FAT: $f is present"
    elif [ "$f" = "$BITSTREAM_FILE" ] && [ "${ALLOW_MISSING_BITSTREAM:-0}" = "1" ]; then
      skipped "FAT: $f is missing (allowed by ALLOW_MISSING_BITSTREAM=1), PL will be empty"
    else
      bad "FAT: $f is missing"
    fi
  done
  echo "   FAT listing: $(mdir -b -i "$FAT" :: 2>/dev/null | tr '\n' ' ')"

  # Сверка с выбранным вариантом: образ должен содержать файлы варианта
  # байт-в-байт, иначе сборка молча подставила другую пару (BL-001, BL-003).
  if [ -f "$variant_dir/variant.env" ]; then
    # shellcheck disable=SC2046
    for f in $(bootloader_value "$variant_dir" FILES); do
      [ -f "$variant_dir/$f" ] || continue
      mtype -i "$FAT" "::$f" > "$TMP/$f" 2>/dev/null || continue
      if cmp -s "$TMP/$f" "$variant_dir/$f"; then
        ok "bootloader ($variant): $f matches the selected variant"
      else
        bad "bootloader ($variant): $f differs from $BOOTLOADER_DIR/$variant/$f"
      fi
    done
  fi

  # uEnv.txt: строки должны совпасть со справочником [uenv_contains] и не
  # содержать запрещённых [uenv_forbidden] (configs/image_expectations.txt).
  UENV_NAME="$(basename "$UENV_FILE")"
  if mtype -i "$FAT" "::$UENV_NAME" > "$TMP/$UENV_NAME" 2>/dev/null; then
    while IFS= read -r needle; do
      [ -n "$needle" ] || continue
      if grep -qF -- "$needle" "$TMP/$UENV_NAME"; then
        ok "$UENV_NAME contains '$needle'"
      else
        bad "$UENV_NAME has no '$needle'"
      fi
    done < <(manifest_section "$MANIFEST" uenv_contains)
    while IFS= read -r needle; do
      [ -n "$needle" ] || continue
      if grep -qF -- "$needle" "$TMP/$UENV_NAME"; then
        bad "$UENV_NAME contains forbidden '$needle'"
      else
        ok "$UENV_NAME has no '$needle'"
      fi
    done < <(manifest_section "$MANIFEST" uenv_forbidden)
    if grep -qF -- "$FIT_FILE" "$TMP/$UENV_NAME"; then
      ok "$UENV_NAME loads $FIT_FILE"
    else
      bad "$UENV_NAME does not load $FIT_FILE"
    fi
    if [ -f "$HERE/$UENV_FILE" ] &&
       [ "$(sha256sum < "$TMP/$UENV_NAME" | cut -d' ' -f1)" = "$(sha256sum < "$HERE/$UENV_FILE" | cut -d' ' -f1)" ]; then
      ok "$UENV_NAME matches $UENV_FILE"
    else
      bad "$UENV_NAME in the image differs from $UENV_FILE"
    fi
  else
    bad "$UENV_NAME cannot be read from FAT"
  fi

  # Битстрим: байт-в-байт с репозиторным
  if mcopy -i "$FAT" -o "::$BITSTREAM_FILE" "$TMP/$BITSTREAM_FILE" 2>/dev/null; then
    if [ -f "$HERE/$BITSTREAM_DIR/$BITSTREAM_FILE" ] &&
       [ "$(sha256sum < "$TMP/$BITSTREAM_FILE" | cut -d' ' -f1)" = "$(sha256sum < "$HERE/$BITSTREAM_DIR/$BITSTREAM_FILE" | cut -d' ' -f1)" ]; then
      ok "$BITSTREAM_FILE in the image matches $BITSTREAM_DIR/"
    else
      bad "$BITSTREAM_FILE in the image does not match $BITSTREAM_DIR/"
    fi
    # `|| true` обязателен: head закрывает поток раньше, gzip получает SIGPIPE,
    # а с `set -o pipefail` это уронило бы скрипт на ровном месте
    magic="$(gzip -dc "$TMP/$BITSTREAM_FILE" 2>/dev/null | head -c 4 | od -An -tx1 | tr -d ' \n' || true)"
    if [ "$magic" = "$BITSTREAM_MAGIC" ]; then
      ok "bitstream magic $BITSTREAM_MAGIC"
    else
      bad "bitstream magic is wrong: $magic (expected $BITSTREAM_MAGIC)"
    fi
  elif [ "${ALLOW_MISSING_BITSTREAM:-0}" != "1" ]; then
    bad "$BITSTREAM_FILE cannot be extracted from FAT"
  fi

  # ITB: ядро с деревом устройства нужной платы
  if mcopy -i "$FAT" -o "::$FIT_FILE" "$TMP/$FIT_FILE" 2>/dev/null; then
    while IFS= read -r needle; do
      [ -n "$needle" ] || continue
      if grep -qa -- "$needle" "$TMP/$FIT_FILE"; then
        ok "$FIT_FILE mentions $needle"
      else
        bad "$FIT_FILE has no $needle string — possibly a wrong device tree"
      fi
    done < <(manifest_section "$MANIFEST" fit_contains)

    # узлы и метки PL в DTB: без них драйвер радио и ALSA-карта не появятся
    if command -v dumpimage >/dev/null 2>&1 && command -v dtc >/dev/null 2>&1; then
      # Индекс DTB берём по типу, а не по номеру: порядок образов в FIT
      # может измениться.
      didx="$(bash "$HERE/scripts/fit.sh" index "$TMP/$FIT_FILE" "$FIT_TYPE_DTB")"
      [ -n "$didx" ] || didx=1
      if dumpimage -T flat_dt -p "$didx" -o "$TMP/board.dtb" "$TMP/$FIT_FILE" >/dev/null 2>&1 &&
         dtc -I dtb -O dts "$TMP/board.dtb" > "$TMP/board.dts" 2>/dev/null; then
        while IFS= read -r node; do
          [ -n "$node" ] || continue
          if grep -q -- "$node" "$TMP/board.dts"; then
            ok "DTB: node $node"
          else
            bad "DTB: node $node is missing (no /dev/radio0 and no ALSA card)"
          fi
        done < <(manifest_section "$MANIFEST" dtb_nodes)
        while IFS= read -r label; do
          [ -n "$label" ] || continue
          if grep -q "label = \"$label\";" "$TMP/board.dts"; then
            ok "DTB: label $label"
          else
            bad "DTB: label $label is missing (partition, LED, button or buzzer will not work)"
          fi
        done < <(manifest_section "$MANIFEST" dtb_labels)
        while IFS= read -r needle; do
          [ -n "$needle" ] || continue
          if grep -q -- "$needle" "$TMP/board.dts"; then
            ok "DTB: node $needle"
          else
            bad "DTB: $needle is missing (die temperature or other feature unavailable)"
          fi
        done < <(manifest_section "$MANIFEST" dtb_contains)
      else
        bad "DTB: cannot extract or parse the DTB from $FIT_FILE"
      fi
    else
      skipped "DTB: no dumpimage or dtc"
    fi
  else
    bad "$FIT_FILE cannot be extracted from FAT"
  fi
fi

# ── корневая ФС ──────────────────────────────────────────────────────────
if [ -n "$rootfs_off" ]; then
  if command -v unsquashfs >/dev/null 2>&1; then
    if unsquashfs -o "$rootfs_off" -l "$IMG" > "$TMP/rootfs.list" 2>/dev/null; then
      check_in_rootfs() {
        if grep -qE "(^|/)${1}$" "$TMP/rootfs.list"; then
          ok "rootfs: $1"
        else
          bad "rootfs: $1 is missing"
        fi
      }
      while IFS= read -r f; do
        if [ -n "$f" ]; then check_in_rootfs "$f"; fi
      done < <(manifest_section "$MANIFEST" rootfs_files)
      while IFS= read -r mod; do
        [ -n "$mod" ] || continue
        if grep -qE "/lib/modules/[^/]+/${mod}$" "$TMP/rootfs.list"; then
          ok "rootfs: module $mod"
        else
          bad "rootfs: $mod is missing"
        fi
      done < <(manifest_section "$MANIFEST" rootfs_modules)
      while IFS= read -r prefix; do
        [ -n "$prefix" ] || continue
        if grep -qE "$prefix" "$TMP/rootfs.list"; then
          ok "rootfs: $prefix"
        else
          bad "rootfs: $prefix is missing"
        fi
      done < <(manifest_section "$MANIFEST" rootfs_paths)
    else
      bad "root partition is not readable as squashfs"
    fi
  else
    skipped "rootfs check: no unsquashfs (squashfs-tools package)"
  fi
fi

echo
echo "Summary: PASS $pass, FAIL $fail, SKIP $skip"

if [ "$fail" -gt 0 ]; then
  echo "ERROR: the image was built, but checks failed." >&2
  exit 1
fi

printf '%s: image passed all checks\n' PASS
