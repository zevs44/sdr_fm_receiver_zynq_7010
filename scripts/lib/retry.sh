#!/usr/bin/env bash
# lib/retry.sh — общий повтор сетевых вызовов конвейера (WF-026).
# Подключается из скриптов и шагов workflow после checkout:
#   . "$RETRY_LIB"          (в шаге конвейера, RETRY_LIB из configs/project.env)
#   . scripts/lib/retry.sh  (в скрипте репозитория)
# Вызов: gh_retry gh issue list ...; gh_retry git fetch origin main
# Повторяются только временные сбои сети, 5xx и 429; постоянные 4xx и ошибки
# запроса возвращаются сразу. Параметры: RETRY_ATTEMPTS (3), RETRY_PAUSE (2 с).
# shellcheck shell=bash

RETRY_ATTEMPTS="${RETRY_ATTEMPTS:-3}"
RETRY_PAUSE="${RETRY_PAUSE:-2}"
RETRY_TRANSIENT_PATTERN='no route to host|Could not resolve host|Couldn.t connect|Connection (refused|reset)|timed out|Temporary failure in name resolution|HTTP 5[0-9][0-9]|HTTP 429|rate limit'

gh_retry() {
  local attempt=1 err
  err="$(mktemp)"
  while [ "$attempt" -le "$RETRY_ATTEMPTS" ]; do
    if "$@" 2>"$err"; then
      rm -f "$err"
      return 0
    fi
    if ! grep -Eq "$RETRY_TRANSIENT_PATTERN" "$err"; then
      cat "$err" >&2
      rm -f "$err"
      return 1
    fi
    cat "$err" >&2
    if [ "$attempt" -ge "$RETRY_ATTEMPTS" ]; then
      rm -f "$err"
      echo "ERROR: failed after $RETRY_ATTEMPTS attempts (WF-026): $*" >&2
      return 1
    fi
    echo "retry $attempt/$RETRY_ATTEMPTS: $1" >&2
    sleep "$RETRY_PAUSE"
    attempt=$((attempt + 1))
  done
  rm -f "$err"
  return 1
}
