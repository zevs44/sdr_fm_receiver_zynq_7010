#!/usr/bin/env bash
#
# partitions.sh — разбор таблицы разделов образа в одном месте (Q70).
#
# Использование:
#   bash scripts/partitions.sh list <образ>         # строки: начало размер тип
#   bash scripts/partitions.sh fat-offset <образ>   # смещение FAT в байтах
#   bash scripts/partitions.sh fat-index <образ>    # номер раздела FAT
#   bash scripts/partitions.sh root-offset <образ>  # смещение rootfs в байтах
#   bash scripts/partitions.sh root-index <образ>   # номер раздела rootfs
#
# Зачем: `sfdisk -d` разбирался в трёх местах — qemu_smoke, verify_image и
# конвейере. Формат вывода `sfdisk` зависит от версии; один разбор даёт
# одинаковый результат во всех проверках.
#
# Ограничение: разбор рассчитан на MBR — rootfs с типом 83, FAT с типами
# 0b/0c/0e/ef. Переход OpenWrt на GPT потребует отдельного разбора.
#
# Сообщения консоли — на английском: журнал шага читают в конвейере.

set -euo pipefail

FAT_TYPES='^(b|c|e|0b|0c|0e|ef)$'
ROOT_TYPE='83'

usage() {
  echo "usage: partitions.sh list|fat-offset|fat-index|root-offset|root-index <image>" >&2
  exit 2
}

CMD="${1:-}"
IMG="${2:-}"
if [ -z "$CMD" ] || [ -z "$IMG" ]; then
  usage
fi
[ -f "$IMG" ] || { echo "ERROR: image not found: $IMG" >&2; exit 2; }

parts() {
  sfdisk -d "$IMG" 2>/dev/null \
    | sed -n 's/.*start= *\([0-9]*\), *size= *\([0-9]*\), *type= *\([0-9a-fA-F]*\).*/\1 \2 \3/p'
}

case "$CMD" in
  list)
    parts
    ;;
  fat-offset)
    parts | awk -v re="$FAT_TYPES" '$3 ~ re { print $1 * 512; exit }'
    ;;
  fat-index)
    parts | awk -v re="$FAT_TYPES" '$3 ~ re { print NR; exit }'
    ;;
  root-offset)
    parts | awk -v t="$ROOT_TYPE" '$3 == t { print $1 * 512; exit }'
    ;;
  root-index)
    parts | awk -v t="$ROOT_TYPE" '$3 == t { print NR; exit }'
    ;;
  *)
    usage
    ;;
esac
