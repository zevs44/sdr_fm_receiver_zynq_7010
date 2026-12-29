#!/usr/bin/env bash
# project_env.sh — выгрузка констант проекта из configs/project.env (BL-016).
#
# Использование:
#   bash scripts/project_env.sh --github-output   # KEY=VALUE -> $GITHUB_OUTPUT
#   bash scripts/project_env.sh --github-env      # KEY=VALUE -> $GITHUB_ENV
#   bash scripts/project_env.sh --get KEY         # печать значения
#   bash scripts/project_env.sh --bootloader DIR KEY
#
# Сообщения консоли — на английском: журнал шага читают в конвейере.
# Комментарии остаются на языке проекта.

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
. "$HERE/scripts/lib/project.sh"
project_env_load

mode="${1:-}"
case "$mode" in
  --github-output)
    {
      echo "openwrt_repo=$OPENWRT_REPO_URL"
      echo "openwrt_dir=$OPENWRT_DIR"
      echo "openwrt_version_file=$OPENWRT_VERSION_FILE"
      echo "target=$(project_target)"
      echo "subtarget=$(project_subtarget)"
      echo "artifact_prefix=$ARTIFACT_PREFIX"
      echo "default_bootloader=$BOOTLOADER_DEFAULT"
      echo "default_jobs=$DEFAULT_JOBS"
      echo "qemu_machine=$QEMU_MACHINE"
      echo "shellcheck_paths=$SHELLCHECK_PATHS"
      echo "fit_file=$FIT_FILE"
      echo "bitstream_file=$BITSTREAM_FILE"
    } >> "${GITHUB_OUTPUT:?GITHUB_OUTPUT is not set}"
    ;;
  --github-env)
    {
      echo "OPENWRT_VERSION_FILE=$OPENWRT_VERSION_FILE"
      echo "OPENWRT_REPO_URL=$OPENWRT_REPO_URL"
      echo "OPENWRT_UPSTREAM_SLUG=$OPENWRT_UPSTREAM_SLUG"
      echo "OPENWRT_DIR=$OPENWRT_DIR"
      echo "BUILD_CONFIG=$BUILD_CONFIG"
      echo "TARGET=$(project_target)"
      echo "SUBTARGET=$(project_subtarget)"
      echo "BOOTLOADER_DEFAULT=$BOOTLOADER_DEFAULT"
      echo "FAT_STAGING_DIR=$FAT_STAGING_DIR"
      echo "FAT_LABEL=$FAT_LABEL"
      echo "ARTIFACT_PREFIX=$ARTIFACT_PREFIX"
      echo "FIT_FILE=$FIT_FILE"
      echo "BITSTREAM_FILE=$BITSTREAM_FILE"
      echo "QEMU_MACHINE=$QEMU_MACHINE"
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
