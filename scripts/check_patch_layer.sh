#!/usr/bin/env bash
#
# check_patch_layer.sh — сверка слоя патчей на дереве OpenWrt (шаг «Audit patch layer»).
#
# Использование:
#   bash scripts/check_patch_layer.sh <каталог-openwrt> [--status-file <файл>]
#
# Проверяет, что патчи не легли частично: затронуты ожидаемые файлы и в них
# есть ожидаемые строки. Список — configs/patch_layer.txt; цель OpenWrt —
# из configs/project.env. Файл-конфиг ядра config-<версия> ищется по маске.
#
# Код возврата: 0 — все ожидания выполнены, 1 — есть расхождения.
# Сообщения консоли — на английском: журнал шага читают в конвейере.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
. "$HERE/scripts/lib/project.sh"
project_env_load

OWRT="${1:-$HERE/${OPENWRT_DIR:-openwrt}}"
shift || true
STATUS_FILE=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --status-file) STATUS_FILE="${2:?--status-file needs a path}"; shift 2 ;;
    *) echo "ERROR: unknown argument: $1" >&2; exit 2 ;;
  esac
done

MANIFEST="$HERE/${PATCH_LAYER_CONFIG:?PATCH_LAYER_CONFIG is not set}"
TARGET="$(project_target)"
if [ -z "$TARGET" ]; then
  echo "ERROR: cannot determine target from $(project_config_path)" >&2
  exit 1
fi
TL="$OWRT/$OPENWRT_TARGET_LINUX_DIR/$TARGET"
if [ ! -d "$TL" ]; then
  echo "ERROR: target directory is missing: $TL" >&2
  exit 1
fi

failed=0
check_patched() {
  local file="$1"
  if [ -f "$file" ] && ! git -C "$OWRT" ls-files --error-unmatch -- "$file" >/dev/null 2>&1; then
    echo "ok  $file (new file from a patch)"
  elif [ -f "$file" ] && ! git -C "$OWRT" diff --quiet -- "$file"; then
    echo "ok  $file (changed by a patch)"
  else
    echo "ERROR: the patch did not change $file" >&2
    failed=1
  fi
}

check_content() {
  local file="$1" pattern="$2"
  if grep -q -- "$pattern" "$file"; then
    echo "ok  $file contains '$pattern'"
  else
    echo "ERROR: $file does not contain '$pattern'" >&2
    failed=1
  fi
}

echo "== patch layer check =="
echo "   target: $TL"
echo

KCONF=""
while IFS='|' read -r kind arg1 arg2; do
  case "$kind" in
    '' | '#'*) continue ;;
    file)
      check_patched "$TL/$arg1"
      ;;
    content)
      check_content "$TL/$arg1" "$arg2"
      ;;
    kernel_config_glob)
      KCONF="$(find "$TL" -maxdepth 1 -name "$arg1" 2>/dev/null | sort -V | tail -1 || true)"
      if [ -z "$KCONF" ]; then
        echo "ERROR: no $arg1 in $TL" >&2
        failed=1
      else
        check_patched "$KCONF"
      fi
      ;;
    kernel_config_content)
      if [ -z "$KCONF" ]; then
        echo "ERROR: kernel config is missing; cannot check '$arg1'" >&2
        failed=1
      else
        check_content "$KCONF" "$arg1"
      fi
      ;;
    *)
      echo "ERROR: unknown manifest kind '$kind' in $MANIFEST" >&2
      failed=1
      ;;
  esac
done < "$MANIFEST"

if [ -n "$STATUS_FILE" ]; then
  git -C "$OWRT" status --short > "$STATUS_FILE"
fi
exit "$failed"
