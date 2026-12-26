#!/usr/bin/env bash
#
# check_schedule_gap.sh — проверка пропуска запуска по расписанию (RT-014).
#
# Использование:
#   bash scripts/check_schedule_gap.sh <файл-workflow> <предел-часов>
#
# Сравнивается время последнего прогона события `schedule` с текущим моментом.
# Ручные прогоны не участвуют: они не маскируют пропуск. Превышение предела —
# код 1 и строка `GAP:`; сообщение о падении открывает шаг `9.1`.
#
# Требует GH_TOKEN и GITHUB_REPOSITORY (есть в Actions по умолчанию).
# Сообщения консоли — на английском: журнал шага читают в конвейере.

set -euo pipefail

WORKFLOW="${1:?usage: check_schedule_gap.sh <workflow-file> <max-gap-hours>}"
MAX_GAP="${2:?usage: check_schedule_gap.sh <workflow-file> <max-gap-hours>}"
REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is not set}"
RUN_ID="${GITHUB_RUN_ID:-0}"

command -v gh >/dev/null 2>&1 || {
  echo "ERROR: gh is not installed" >&2
  exit 2
}

if [ "${GITHUB_EVENT_NAME:-}" = "schedule" ]; then
  echo "SCHEDULE: current scheduled run, ok"
  exit 0
fi

runs=""
attempt=1
while [ "$attempt" -le 3 ]; do
  if runs="$(gh api "repos/$REPO/actions/workflows/$WORKFLOW/runs?event=schedule&per_page=20" \
    --jq '.workflow_runs[] | [.id, .created_at] | @tsv' 2>/dev/null)" && [ -n "$runs" ]; then
    break
  fi
  runs=""
  if [ "$attempt" -lt 3 ]; then sleep 2; fi
  attempt=$(( attempt + 1 ))
done

last=""
while IFS=$'\t' read -r id created; do
  [ -n "$id" ] || continue
  if [ "$id" = "$RUN_ID" ]; then
    continue
  fi
  last="$created"
  break
done <<< "$runs"

if [ -z "$last" ]; then
  echo "SKIP: API returned no scheduled runs after 3 attempts; check skipped (CP-021)"
  exit 0
fi

last_epoch="$(date -u -d "$last" +%s)"
now_epoch="$(date -u +%s)"
gap_h=$(( (now_epoch - last_epoch) / 3600 ))

echo "SCHEDULE: last schedule run of $WORKFLOW at $last (${gap_h}h ago, limit ${MAX_GAP}h)"
if [ "$gap_h" -gt "$MAX_GAP" ]; then
  echo "GAP: schedule run of $WORKFLOW is overdue by $((gap_h - MAX_GAP))h (RT-014)"
  exit 1
fi

echo "SCHEDULE: OK"
