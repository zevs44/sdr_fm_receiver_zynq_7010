#!/usr/bin/env bash
#
# fetch_uboot_component.sh — подготовка пары загрузчика варианта BOOTLOADER.
#
# Использование:
#   bash scripts/fetch_uboot_component.sh [вариант]
#
# Если variant.env объявляет COMPONENT, пара скачивается из Release Компонента
# (RT-019, RT-020): configs/uboot_component.env задаёт COMPONENT, VERSION, SIZE;
# в релизах репозитория ищется ассет-архив с digest sha256:VERSION, сверяются
# контрольная сумма, размер и component-ref.txt; файлы распаковываются в
# bootloader/<вариант>/, component-ref.txt кладётся в корень репозитория.
# Если COMPONENT не объявлен, пара поставляется файлами репозитория: скрипт
# сверяет их наличие и sha256sums.
#
# Переменные окружения:
#   BOOTLOADER — вариант загрузчика (по умолчанию BOOTLOADER_DEFAULT);
#   GITHUB_REPOSITORY — owner/repo, в CI задан платформой;
#   GH_TOKEN — токен gh, достаточно чтения.
#
# Сообщения консоли — на английском: журнал шага читают в конвейере.
# Комментарии остаются на языке проекта.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
. "$HERE/scripts/lib/project.sh"
project_env_load
# shellcheck source=/dev/null
. "$HERE/scripts/lib/retry.sh"

CONFIG="${COMPONENT_CONFIG:?COMPONENT_CONFIG is not set}"
case "$CONFIG" in
  /*) ;;
  *) CONFIG="$HERE/$CONFIG" ;;
esac
VARIANT="${1:-${BOOTLOADER:-$BOOTLOADER_DEFAULT}}"
REPO="${GITHUB_REPOSITORY:-}"

BL_DIR="$HERE/$BOOTLOADER_DIR/$VARIANT"
if [ ! -f "$BL_DIR/variant.env" ]; then
  echo "ERROR: unknown bootloader variant '$VARIANT' (no $BL_DIR/variant.env)" >&2
  exit 1
fi
COMPONENT="$(bootloader_value "$BL_DIR" COMPONENT)"
VARIANT_COMPONENT="$COMPONENT"

if [ -z "$COMPONENT" ]; then
  if ! (cd "$BL_DIR" && sha256sum -c --quiet sha256sums); then
    echo "ERROR: checksum mismatch in $BOOTLOADER_DIR/$VARIANT (sha256sums)" >&2
    exit 1
  fi
  # shellcheck disable=SC2046  # список файлов через пробел из variant.env
  for f in $(bootloader_value "$BL_DIR" FILES); do
    if [ ! -f "$BL_DIR/$f" ]; then
      echo "ERROR: $BOOTLOADER_DIR/$VARIANT/$f is missing" >&2
      exit 1
    fi
  done
  echo "OK: bootloader variant $VARIANT is shipped from the repository"
  exit 0
fi

if [ ! -f "$CONFIG" ]; then
  echo "ERROR: component config is missing: $CONFIG" >&2
  exit 1
fi
# shellcheck source=/dev/null
. "$CONFIG"

CONFIG_COMPONENT="${COMPONENT:-}"
VERSION="${VERSION:-}"
SIZE="${SIZE:-}"

if [ -z "$CONFIG_COMPONENT" ] || [ -z "$VERSION" ]; then
  echo "ERROR: COMPONENT and VERSION must be set in $CONFIG" >&2
  exit 1
fi
if [ "$CONFIG_COMPONENT" != "$VARIANT_COMPONENT" ]; then
  echo "ERROR: variant $VARIANT expects component '$VARIANT_COMPONENT', config names '$CONFIG_COMPONENT'" >&2
  exit 1
fi
if ! printf '%s' "$VERSION" | grep -Eq '^[0-9a-f]{64}$'; then
  echo "ERROR: component $COMPONENT version '$VERSION' is not a SHA-256" >&2
  exit 1
fi
if [ -z "$REPO" ]; then
  echo "ERROR: GITHUB_REPOSITORY is not set" >&2
  exit 1
fi
if ! command -v gh >/dev/null 2>&1; then
  echo "ERROR: gh is required to fetch the component release" >&2
  exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Поиск релиза по неизменяемой версии: digest ассета — sha256:VERSION.
# Тег релиза и номер прогона версией не считаются (RT-020).
found_tag=""
asset=""
tags="$(gh_retry gh release list --repo "$REPO" --limit 100 --json tagName -q '.[].tagName')"
while IFS= read -r tag; do
  [ -n "$tag" ] || continue
  asset_name="$(gh_retry gh api "repos/$REPO/releases/tags/$tag" \
    --jq '.assets[] | select(.digest == "sha256:'"$VERSION"'") | select(.name | test("^'"$COMPONENT-$VARIANT"'-.*\\.tar\\.gz$")) | .name' 2>/dev/null | head -1 || true)"
  asset_name="$(printf '%s\n' "$asset_name" | head -1)"
  if [ -n "$asset_name" ]; then
    found_tag="$tag"
    asset="$asset_name"
    break
  fi
done <<< "$tags"

if [ -z "$found_tag" ] || [ -z "$asset" ]; then
  echo "ERROR: component $COMPONENT version $VERSION is unavailable: no release asset matches sha256:$VERSION for variant $VARIANT" >&2
  exit 1
fi

gh_retry gh release download "$found_tag" --repo "$REPO" --pattern "$asset" --dir "$WORK"
gh_retry gh release download "$found_tag" --repo "$REPO" --pattern "$asset.sha256" --dir "$WORK"
gh_retry gh release download "$found_tag" --repo "$REPO" --pattern "$COMPONENT_REF_FILE" --dir "$WORK"

if [ ! -f "$WORK/$asset" ] || [ ! -f "$WORK/$asset.sha256" ] || [ ! -f "$WORK/$COMPONENT_REF_FILE" ]; then
  echo "ERROR: component $COMPONENT version $VERSION is incomplete: release $found_tag has no expected assets" >&2
  exit 1
fi

actual="$(sha256sum "$WORK/$asset" | cut -d' ' -f1)"
if [ "$actual" != "$VERSION" ]; then
  echo "ERROR: component $COMPONENT version $VERSION checksum mismatch: got $actual" >&2
  exit 1
fi
if [ -n "$SIZE" ]; then
  actual_size="$(wc -c < "$WORK/$asset" | tr -d ' ')"
  if [ "$actual_size" != "$SIZE" ]; then
    echo "ERROR: component $COMPONENT version $VERSION size mismatch: expected $SIZE, got $actual_size" >&2
    exit 1
  fi
fi
if ! (cd "$WORK" && sha256sum -c "$asset.sha256" >/dev/null); then
  echo "ERROR: component $COMPONENT version $VERSION: $asset.sha256 does not match $asset" >&2
  exit 1
fi

for key in ${COMPONENT_REF_FIELDS:?COMPONENT_REF_FIELDS is not set}; do
  if ! grep -q "^${key}: " "$WORK/$COMPONENT_REF_FILE"; then
    echo "ERROR: component $COMPONENT version $VERSION: $COMPONENT_REF_FILE has no '$key' field" >&2
    exit 1
  fi
done
ref_version="$(sed -n 's/^version: //p' "$WORK/$COMPONENT_REF_FILE")"
ref_version="${ref_version#sha256:}"
ref_component="$(sed -n 's/^component: //p' "$WORK/$COMPONENT_REF_FILE")"
ref_variant="$(sed -n 's/^variant: //p' "$WORK/$COMPONENT_REF_FILE")"
if [ "$ref_component" != "$COMPONENT" ] || [ "$ref_version" != "$VERSION" ] || [ "$ref_variant" != "$VARIANT" ]; then
  echo "ERROR: component $COMPONENT version $VERSION: $COMPONENT_REF_FILE names $ref_component/$ref_variant/$ref_version" >&2
  exit 1
fi

mkdir -p "$WORK/out"
tar -xzf "$WORK/$asset" -C "$WORK/out"
if ! (cd "$WORK/out" && sha256sum -c --quiet sha256sums); then
  echo "ERROR: component $COMPONENT version $VERSION: archive files do not match sha256sums" >&2
  exit 1
fi
# shellcheck disable=SC2086  # список файлов через пробел из configs/project.env
for f in $UBOOT_COMPONENT_REQUIRED_FILES; do
  if [ ! -f "$WORK/out/$f" ]; then
    echo "ERROR: component $COMPONENT version $VERSION: archive is missing $f" >&2
    exit 1
  fi
  cp "$WORK/out/$f" "$BL_DIR/$f"
done
cp "$WORK/$COMPONENT_REF_FILE" "$HERE/$COMPONENT_REF_FILE"

echo "OK: component $COMPONENT $VARIANT version $VERSION from release $found_tag (asset $asset) extracted to $BOOTLOADER_DIR/$VARIANT"
