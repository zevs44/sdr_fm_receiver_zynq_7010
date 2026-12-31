#!/usr/bin/env bash
#
# fit.sh — разбор FIT-образа в одном месте (Q70).
#
# Использование:
#   bash scripts/fit.sh index <образ.itb> <тип>
#     печатает номер образа нужного типа; типы заданы константами
#     FIT_TYPE_KERNEL и FIT_TYPE_DTB в configs/project.env.
#     Если тип не найден — пустая строка, код 0.
#
# Зачем: `dumpimage -l` разбирался в qemu_smoke и verify_image по-разному.
# Порядок образов в FIT может меняться; поиск по типу переживает смену порядка.
#
# Сообщения консоли — на английском: журнал шага читают в конвейере.

set -euo pipefail

CMD="${1:-}"
FIT="${2:-}"
TYPE="${3:-}"
if [ "$CMD" != "index" ] || [ -z "$FIT" ] || [ -z "$TYPE" ]; then
  echo "usage: fit.sh index <image.itb> <type>" >&2
  exit 2
fi
[ -f "$FIT" ] || { echo "ERROR: FIT image not found: $FIT" >&2; exit 2; }
command -v dumpimage >/dev/null 2>&1 || { echo "ERROR: dumpimage is missing" >&2; exit 2; }

dumpimage -l "$FIT" 2>/dev/null | awk -v want="$TYPE" '
  /^ *Image [0-9]+/ { idx=$2; sub(/[^0-9].*/, "", idx); next }
  /Type:/ { t=$0; sub(/.*Type: */, "", t); if (t == want) { print idx; exit } }
'
