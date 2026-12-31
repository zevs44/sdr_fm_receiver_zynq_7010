#!/usr/bin/env bash
#
# check_packages.sh — проверка, что запрошенные пакеты существуют в фидах
# до начала сборки.
#
# Использование:
#   bash scripts/check_packages.sh <каталог-openwrt> [список-пакетов]
#   по умолчанию список — configs/required_packages.txt
#
# Зачем: `make defconfig` молча выбрасывает неизвестное имя пакета, а
# check_config.sh видит только итоговый .config и сообщает «символ отсутствует».
# Этот шаг называет причину прямо: пакета нет в индексе фидов, опечатка или
# пакет переименован. Индекс — openwrt/tmp/.packageinfo, его создаёт prepare.
# Если индекса нет, проверка пропускается (CP-021): наличие пакетов в образе
# подтверждает манифест после сборки (verify_image.sh), и жёсткая зависимость
# от временного каталога не нужна.
#
# Код возврата: 0 — все пакеты найдены или проверка пропущена, 1 — есть
# отсутствующие.
# Сообщения консоли — на английском: журнал шага читают в конвейере.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
. "$HERE/scripts/lib/project.sh"
project_env_load

OWRT="${1:-$HERE/$OPENWRT_DIR}"
LIST="${2:-$HERE/$REQUIRED_PACKAGES_CONFIG}"
INFO="$OWRT/$OPENWRT_PACKAGE_INDEX"

if [ ! -f "$INFO" ]; then
  echo "SKIP: $INFO is missing; package presence is checked in the image manifest after the build (verify_image.sh)."
  exit 0
fi
if [ ! -f "$LIST" ]; then
  echo "ERROR: package list $LIST is missing" >&2
  exit 1
fi

echo "== package availability =="
echo "   list:  $LIST"
echo "   index: $INFO"
echo

checked=0
missing=0
while IFS= read -r pkg || [ -n "$pkg" ]; do
  case "$pkg" in
    '' | \#*) continue ;;
  esac
  checked=$((checked + 1))
  if grep -Fqx "Package: $pkg" "$INFO"; then
    printf '  PASS %s\n' "$pkg"
  else
    missing=$((missing + 1))
    printf '  FAIL %s is absent from the package index\n' "$pkg"
  fi
done < "$LIST"

echo
echo "Summary: checked $checked, missing $missing"
if [ "$missing" -gt 0 ]; then
  echo "ERROR: requested packages are absent from the feeds — fix the names before building." >&2
  exit 1
fi
printf '%s: every requested package is present in the index.\n' PASS
