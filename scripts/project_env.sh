#!/usr/bin/env bash
# project_env.sh — выгрузка констант проекта из configs/project.env (BL-016).
#
# Использование:
#   bash scripts/project_env.sh --github-output   # KEY=VALUE -> $GITHUB_OUTPUT
#   bash scripts/project_env.sh --github-env      # KEY=VALUE -> $GITHUB_ENV
#   bash scripts/project_env.sh --get KEY         # печать значения
#   bash scripts/project_env.sh --bootloader DIR KEY
#
# --github-env выгружает все ключи configs/project.env: список не ведётся
# вторым местом и не отстаёт от файла. --github-output отдаёт только выходы
# шага 1.2 -> 010_build.yml: имя выхода:имя константы (новая константа
# добавляется в configs/project.env и в таблицу ниже, код режимов не меняется).
# Сообщения консоли — на английском: журнал шага читают в конвейере.
# Комментарии остаются на языке проекта.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
. "$HERE/scripts/lib/project.sh"
project_env_load

# Таблица выходов шага 1.2 -> 010_build.yml: имя выхода:имя константы.
GITHUB_OUTPUT_MAP="openwrt_repo:OPENWRT_REPO_URL openwrt_dir:OPENWRT_DIR openwrt_version_file:OPENWRT_VERSION_FILE artifact_prefix:ARTIFACT_PREFIX default_bootloader:BOOTLOADER_DEFAULT default_jobs:DEFAULT_JOBS qemu_machine:QEMU_MACHINE shellcheck_paths:SHELLCHECK_PATHS fit_file:FIT_FILE bitstream_file:BITSTREAM_FILE bitstream_dir:BITSTREAM_DIR bitstream_magic:BITSTREAM_MAGIC bootloader_dir:BOOTLOADER_DIR expected_artifacts_file:EXPECTED_ARTIFACTS_FILE component_ref_file:COMPONENT_REF_FILE workflows_json:WORKFLOWS_JSON openwrt_host_bin_dir:OPENWRT_HOST_BIN_DIR openwrt_config_file:OPENWRT_CONFIG_FILE openwrt_logs_dir:OPENWRT_LOGS_DIR changelog_file:CHANGELOG_FILE"

mode="${1:-}"
case "$mode" in
  --github-output)
    {
      for pair in $GITHUB_OUTPUT_MAP; do
        out="${pair%%:*}"
        key="${pair#*:}"
        printf '%s=%s\n' "$out" "${!key:?$key is not set}"
      done
      printf 'target=%s\n' "$(project_target)"
      printf 'subtarget=%s\n' "$(project_subtarget)"
    } >> "${GITHUB_OUTPUT:?GITHUB_OUTPUT is not set}"
    ;;
  --github-env)
    {
      for key in "${PROJECT_ENV_KEYS[@]}"; do
        printf '%s=%s\n' "$key" "${!key:?$key is not set}"
      done
      printf 'TARGET=%s\n' "$(project_target)"
      printf 'SUBTARGET=%s\n' "$(project_subtarget)"
    } >> "${GITHUB_ENV:?GITHUB_ENV is not set}"
    ;;
  --get)
    key="${2:?usage: project_env.sh --get KEY}"
    printf '%s\n' "${!key:?$key is not set}"
    ;;
  --bootloader)
    dir="${2:?usage: project_env.sh --bootloader DIR KEY}"
    key="${3:?usage: project_env.sh --bootloader DIR KEY}"
    bootloader_value "$dir" "$key"
    ;;
  *)
    echo "usage: project_env.sh --github-output | --github-env | --get KEY | --bootloader DIR KEY" >&2
    exit 2
    ;;
esac
