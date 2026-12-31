#!/usr/bin/env bash
#
# check_kernel_config.sh — сверка опций ядра с итоговым конфигом сборки.
#
# Использование:
#   bash scripts/check_kernel_config.sh <каталог-openwrt>
#
# Зачем: `check_config.sh` до сборки видит только фрагмент target/linux/*/config-6.*.
# Kconfig отбрасывает символ без сообщения, если не выполнена зависимость, —
# итоговый конфиг ядра может отличаться от фрагмента. Скрипт проверяет
# build_dir/target-*/linux-*/linux-*/.config после сборки (Q70).
#
# Код возврата: 0 — все символы включены, 1 — есть отсутствующие.
# Сообщения консоли — на английском: журнал шага читают в конвейере.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
. "$HERE/scripts/lib/project.sh"
project_env_load

OWRT="${1:-$HERE/$OPENWRT_DIR}"

CONF="$(find "$OWRT/$OPENWRT_BUILD_DIR" -type f -path "$OWRT/$OPENWRT_BUILD_DIR/$KERNEL_FINAL_CONFIG_GLOB" 2>/dev/null \
  | sort -V | tail -1 || true)"

if [ -z "$CONF" ]; then
  echo "ERROR: the final kernel .config is missing under $OWRT/build_dir — build first" >&2
  exit 1
fi

KERNEL_OPTIONS="$HERE/$REQUIRED_KERNEL_OPTIONS_CONFIG"
if [ ! -f "$KERNEL_OPTIONS" ]; then
  echo "ERROR: kernel option list $KERNEL_OPTIONS is missing" >&2
  exit 1
fi

echo "== kernel config check =="
echo "   config: $CONF"
echo

fail=0
checked=0
while IFS= read -r sym || [ -n "$sym" ]; do
  case "$sym" in
    '' | \#*) continue ;;
  esac
  checked=$((checked + 1))
  if grep -qx "$sym=y" "$CONF"; then
    printf '  PASS %s\n' "$sym"
  else
    fail=$((fail + 1))
    printf '  FAIL %s is missing from the final kernel config\n' "$sym"
  fi
done < "$KERNEL_OPTIONS"

echo
echo "Summary: checked $checked, failures $fail"
if [ "$fail" -gt 0 ]; then
  echo "ERROR: the kernel was built without required options — the image will lack sound, NAND or /dev/mem." >&2
  exit 1
fi
printf '%s: every required kernel option is enabled in the final config.\n' PASS
