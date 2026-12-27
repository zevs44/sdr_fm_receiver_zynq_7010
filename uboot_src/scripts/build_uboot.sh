#!/usr/bin/env bash
#
# build_uboot.sh — сборка пары mainline U-Boot для Antminer S9.
#
# Использование:
#   bash uboot_src/scripts/build_uboot.sh
#
# Вход: config/uboot.env (закреплённый commit), config/nand_layout.env.
# Выход: out/bootloader/{boot.bin,u-boot.img,uboot.bin,uboot.commit,
#        uboot.version,sha256sums}; пару забирает workflow 081 component uboot.
#
# Один SPL обслуживает SD и NAND (Q73): драйверы MMC/FAT и NAND собраны вместе.
# Один U-Boot умеет обе цепочки: SD читает uEnv.txt, NAND — разделы fpga/kernel.
# Сообщения консоли — на английском (WC-006); комментарии — на языке проекта.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
# shellcheck source=/dev/null
. config/uboot.env
# shellcheck source=/dev/null
. config/nand_layout.env

# Ручной прогон 68 может переопределить пин, не меняя config/uboot.env.
UBOOT_VERSION="${UBOOT_VERSION_OVERRIDE:-$UBOOT_VERSION}"
UBOOT_COMMIT="${UBOOT_COMMIT_OVERRIDE:-$UBOOT_COMMIT}"

SRC=${UBOOT_SRC:-$ROOT/out/uboot-src}
BUILD=${UBOOT_BUILD:-$ROOT/out/uboot-build}
OUT=${UBOOT_OUT:-$ROOT/out/bootloader}
JOBS=${JOBS:-$(nproc 2>/dev/null || echo 2)}
CROSS_COMPILE=${CROSS_COMPILE:-arm-linux-gnueabihf-}

fail() { printf 'U-Boot build: %s\n' "$*" >&2; exit 1; }

[[ $UBOOT_COMMIT =~ ^[0-9a-f]{40}$ ]] || fail 'UBOOT_COMMIT must be a 40-character commit ID'
[[ $UBOOT_DEFCONFIG == bitmain_antminer_s9_defconfig ]] || fail 'unexpected board defconfig'
command -v "${CROSS_COMPILE}gcc" >/dev/null || fail "missing ${CROSS_COMPILE}gcc"
for t in make python3 strings; do
  command -v "$t" >/dev/null || fail "missing $t"
done

UBOOT_SRC="$SRC" "$ROOT/scripts/prepare_uboot_source.sh"
# SPL получает таймер-free NAND-ридер; U-Boot proper сохраняет обычный DM NAND.
"$ROOT/scripts/patch_uboot_nand.sh" "$SRC" --spl-loader

# Смещения NAND и размер слота U-Boot — из nand_layout.env (наша раскладка).
python3 - "$SRC/include/configs/bitmain_antminer_s9.h" \
  "$NAND_PAGE_BYTES" "$NAND_OOB_BYTES" "$NAND_ERASE_BYTES" "$NAND_TOTAL_MIB" \
  "$NAND_UBOOT_PRIMARY_OFFSET" "$NAND_UBOOT_REDUND_OFFSET" "$NAND_UBOOT_SLOT_BYTES" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1]); t = p.read_text()
page, oob, erase, total_mib, primary, redund, slot = map(lambda v: int(v, 0), sys.argv[2:])
total = total_mib * 1024 * 1024
if erase % page:
    raise SystemExit('NAND erase geometry is not page aligned')
needle = '#define CFG_SYS_SDRAM_SIZE\t0x40000000\n'
block = f'''#define CFG_SYS_SDRAM_SIZE\t0x40000000

/* Mainline NAND SPL contract for the Antminer S9 board. */
#define CONFIG_SYS_NAND_U_BOOT_OFFS\t0x{primary:08X}
#define CONFIG_SYS_NAND_U_BOOT_OFFS_REDUND\t0x{redund:08X}
#define CFG_SYS_NAND_U_BOOT_SIZE\t0x{slot:08X}
#define CFG_SYS_NAND_U_BOOT_DST\t0x04000000
#define CFG_SYS_NAND_U_BOOT_START\tCFG_SYS_NAND_U_BOOT_DST
#define ATLANTIAN_SPL_NAND_SMC_BASE\t0xE000E000UL
#define ATLANTIAN_SPL_NAND_DATA_BASE\t0xE1000000UL
#define ATLANTIAN_SPL_NAND_TOTAL_BYTES\t0x{total:08X}UL
#define ATLANTIAN_SPL_NAND_PAGE_BYTES\t{page}U
#define ATLANTIAN_SPL_NAND_OOB_BYTES\t{oob}U
#define ATLANTIAN_SPL_NAND_BLOCK_BYTES\t{erase}U
#define ATLANTIAN_SPL_NAND_ADDR_CYCLES\t0x23U
#define ATLANTIAN_SPL_NAND_BAD_BLOCK_POS\t0U
'''
if 'Mainline NAND SPL contract' not in t:
    if needle not in t:
        raise SystemExit('cannot locate S9 SDRAM header anchor')
    t = t.replace(needle, block, 1)
p.write_text(t)
PY

rm -rf "$BUILD"
mkdir -p "$BUILD"
make -C "$SRC" O="$BUILD" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" "$UBOOT_DEFCONFIG"

"$SRC/scripts/config" --file "$BUILD/.config" \
  --enable SPL \
  --enable SPL_MMC \
  --enable SPL_FS_FAT \
  --set-str SPL_FS_LOAD_PAYLOAD_NAME 'u-boot.img' \
  --enable SPL_NAND_SUPPORT \
  --enable SPL_NAND_DRIVERS \
  --enable SPL_NAND_BASE \
  --enable SPL_NAND_IDENT \
  --enable SPL_NAND_INIT \
  --enable SPL_NAND_ECC \
  --enable MTD_RAW_NAND \
  --enable NAND_ZYNQ \
  --set-val SYS_NAND_BLOCK_SIZE 0x20000 \
  --enable CMD_NAND \
  --enable CMD_MEMORY \
  --enable CMD_FS_GENERIC \
  --enable FAT_WRITE \
  --enable CMD_UNZIP \
  --enable CMD_FPGA \
  --enable FPGA \
  --enable FPGA_ZYNQPL \
  --enable FIT \
  --enable CMD_BOOTM \
  --enable USE_BOOTCOMMAND \
  --set-str BOOTCOMMAND "$UBOOT_BOOTCOMMAND" \
  --enable ENV_IS_NOWHERE \
  --disable ENV_IS_IN_FAT \
  --disable ENV_IS_IN_NAND \
  --disable WATCHDOG_AUTOSTART \
  --disable TOOLS_MKEFICAPSULE

kconfig_log="$BUILD/kconfig-olddefconfig.log"
if ! timeout 60s make -C "$SRC" O="$BUILD" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" \
      olddefconfig </dev/null >"$kconfig_log" 2>&1; then
  tail -n 120 "$kconfig_log" >&2 || true
  fail 'olddefconfig did not complete non-interactively within 60 seconds'
fi
if grep -Eq '^CONFIG_[A-Z0-9_]+=$' "$BUILD/.config"; then
  grep -E '^CONFIG_[A-Z0-9_]+=$' "$BUILD/.config" >&2 || true
  fail 'generated U-Boot .config contains an empty Kconfig value'
fi
for contract in \
  'CONFIG_ARCH_ZYNQ=y' \
  'CONFIG_SPL=y' \
  'CONFIG_SPL_MMC=y' \
  'CONFIG_SPL_FS_FAT=y' \
  'CONFIG_SPL_NAND_SUPPORT=y' \
  'CONFIG_CMD_NAND=y' \
  'CONFIG_USE_BOOTCOMMAND=y' \
  "CONFIG_BOOTCOMMAND=\"$UBOOT_BOOTCOMMAND\"" \
  'CONFIG_ENV_IS_NOWHERE=y' \
  'CONFIG_DEFAULT_DEVICE_TREE="bitmain-antminer-s9"'; do
  grep -Fqx "$contract" "$BUILD/.config" || fail "missing generated config contract: $contract"
done

make -C "$SRC" O="$BUILD" ARCH=arm CROSS_COMPILE="$CROSS_COMPILE" -j"$JOBS"

test -s "$BUILD/spl/boot.bin" || fail 'SPL boot.bin was not produced'
test -s "$BUILD/u-boot.img" || fail 'u-boot.img was not produced'
boot_size=$(wc -c < "$BUILD/spl/boot.bin")
img_size=$(wc -c < "$BUILD/u-boot.img")
(( boot_size <= 0x30000 )) || fail "SPL boot.bin ($boot_size B) exceeds 0x30000"
(( img_size <= NAND_UBOOT_SLOT_BYTES )) || fail "u-boot.img ($img_size B) exceeds the NAND slot"
grep -aq 'Micron on-die ECC' "$BUILD/spl/boot.bin" ||
  fail 'SPL has no NAND driver marker (Micron on-die ECC)'
strings -a "$BUILD/u-boot.img" >"$BUILD/u-boot.strings"
grep -Fqx "bootcmd=$UBOOT_BOOTCOMMAND" "$BUILD/u-boot.strings" ||
  fail 'u-boot.img does not contain the expected autoboot command'

rm -rf "$OUT"
mkdir -p "$OUT"
install -m 0644 "$BUILD/spl/boot.bin" "$OUT/boot.bin"
install -m 0644 "$BUILD/u-boot.img" "$OUT/u-boot.img"
install -m 0644 "$BUILD/u-boot.img" "$OUT/uboot.bin"
printf '%s\n' "$UBOOT_COMMIT" >"$OUT/uboot.commit"
printf '%s\n' "$UBOOT_VERSION" >"$OUT/uboot.version"
wc -c <"$OUT/u-boot.img" | tr -d ' ' >"$OUT/SIZE.txt"
(
  cd "$OUT"
  sha256sum boot.bin u-boot.img uboot.bin > sha256sums
)
printf 'Built U-Boot %s (%s): %s\n' "$UBOOT_VERSION" "$UBOOT_COMMIT" "$OUT"
