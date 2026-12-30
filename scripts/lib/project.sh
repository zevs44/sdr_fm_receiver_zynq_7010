#!/usr/bin/env bash
# lib/project.sh — общий загрузчик констант и справочников проекта (BL-016).
# Подключается из скриптов: . "$HERE/scripts/lib/project.sh"; project_env_load.
# shellcheck shell=bash

PROJECT_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
: "${PROJECT_ROOT:=$(cd "$PROJECT_LIB_DIR/../.." && pwd)}"
PROJECT_ENV_FILE="${PROJECT_ENV_FILE:-$PROJECT_ROOT/configs/project.env}"

# Загружает configs/project.env. Значение, уже заданное в окружении, не
# перезаписывается: так вызов и тест переопределяют константу без правки файла.
project_env_load() {
  if [ ! -f "$PROJECT_ENV_FILE" ]; then
    echo "ERROR: project constants file is missing: $PROJECT_ENV_FILE" >&2
    return 1
  fi
  local line key value
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      '' | '#'*) continue ;;
    esac
    case "$line" in
      *=*) ;;
      *) continue ;;
    esac
    key="${line%%=*}"
    value="${line#*=}"
    key="$(printf '%s' "$key" | tr -d '[:space:]')"
    case "$value" in
      \"*\") value="${value#\"}" ;;
    esac
    case "$value" in
      *\") value="${value%\"}" ;;
    esac
    if [ -z "${!key:-}" ]; then
      export "$key=$value"
    fi
  done < "$PROJECT_ENV_FILE"
}

project_config_path() {
  printf '%s/%s\n' "$PROJECT_ROOT" "${BUILD_CONFIG:-configs/zynq_antminer_s9.config}"
}

# Цель OpenWrt из запрошенного конфига: CONFIG_TARGET_<цель>=y.
project_target_from() {
  sed -n 's/^CONFIG_TARGET_\([a-z0-9_]*\)=y$/\1/p' "$1" 2>/dev/null | head -1
}

# Подцель OpenWrt из запрошенного конфига: CONFIG_TARGET_<цель>_<подцель>=y.
project_subtarget_from() {
  sed -n 's/^CONFIG_TARGET_[a-z0-9_]*_\([a-z0-9_]*\)=y$/\1/p' "$1" 2>/dev/null | head -1
}

# Цель OpenWrt из конфига проекта (BUILD_CONFIG).
project_target() {
  project_target_from "$(project_config_path)"
}

# Подцель OpenWrt из конфига проекта (BUILD_CONFIG).
project_subtarget() {
  project_subtarget_from "$(project_config_path)"
}

# Строки раздела справочника: manifest_section <файл> <раздел>.
manifest_section() {
  local file="$1" section="$2"
  if [ ! -f "$file" ]; then
    echo "ERROR: manifest is missing: $file" >&2
    return 1
  fi
  awk -v want="[$section]" '
    /^\[/ { inside = ($0 == want); next }
    inside && /^[[:space:]]*#/ { next }
    inside && NF { print }
  ' "$file"
}

# Значение ключа из манифеста варианта: bootloader_value <каталог> <ключ>.
bootloader_value() {
  local dir="$1" key="$2"
  (
    # shellcheck source=/dev/null
    . "$dir/variant.env"
    eval "printf '%s\n' \"\${$key:-}\""
  )
}
