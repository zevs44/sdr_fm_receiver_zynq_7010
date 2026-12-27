#!/usr/bin/env bash
#
# update_expected_artifacts.sh — пересчитывает scripts/expected_artifacts.sha256.
#
# Использование:
#   bash scripts/update_expected_artifacts.sh
#
# Зачем: хеши входных файлов (загрузчики из манифестов вариантов, битстрим,
# uEnv.txt) проверяются до сборки. После любой правки этих файлов хеш нужно
# обновить, иначе шаг «Verify input artifacts» останавливает сборку. Список
# файлов берётся из bootloader/*/variant.env и configs/project.env (BL-016),
# а не из литералов скрипта. Скрипт убирает ручной шаг.
#
# Сообщения консоли — на английском: журнал шага читают в конвейере.
# Комментарии остаются на языке проекта.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
. "$HERE/scripts/lib/project.sh"
project_env_load

OUT="$HERE/scripts/expected_artifacts.sha256"
cd "$HERE"

files=()
add_file() {
  local f="$1" existing
  for existing in "${files[@]:-}"; do
    [ "$existing" = "$f" ] && return 0
  done
  files+=("$f")
}

shopt -s nullglob
for variant_env in bootloader/*/variant.env; do
  dir="$(dirname "$variant_env")"
  # shellcheck disable=SC2046  # списки файлов через пробел из variant.env
  for f in $(bootloader_value "$dir" FILES) $(bootloader_value "$dir" ENV_FILES); do
    case "$f" in
      /*) path="$f" ;;
      *)
        if [ -f "$dir/$f" ]; then path="$dir/$f"; else path="bootloader/$f"; fi
        ;;
    esac
    if [ -f "$path" ]; then
      add_file "$path"
    else
      echo "WARNING: file is missing, skipped: $path" >&2
    fi
  done
done
for f in "bitstream/$BITSTREAM_FILE" "$UENV_FILE"; do
  if [ -f "$f" ]; then
    add_file "$f"
  else
    echo "WARNING: file is missing, skipped: $f" >&2
  fi
done

if [ "${#files[@]}" -eq 0 ]; then
  echo "ERROR: nothing to hash — no input files" >&2
  exit 1
fi

{
  echo "# Контрольные суммы входных двоичных файлов."
  echo "# Проверяются до сборки: sha256sum -c scripts/expected_artifacts.sha256"
  echo "# Ловит битый коммит, порчу переводов строк и подмену артефакта."
  echo "# Обновление: bash scripts/update_expected_artifacts.sh"
  # На Windows sha256sum пишет «*путь» (двоичный режим); приводим к обычным
  # двум пробелам, чтобы файл одинаково выглядел на всех системах.
  sha256sum "${files[@]}" | sed 's/ \*/  /'
} > "$OUT"

echo "updated: $OUT"
sha256sum -c "$OUT"
