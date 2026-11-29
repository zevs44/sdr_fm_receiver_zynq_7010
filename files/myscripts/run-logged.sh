#!/bin/sh
# run-logged.sh — run a command and write its start and finish to syslog.
#
# Usage:
#   run-logged.sh <name> <command> [arguments...]
#
# Used by LuCI command buttons: the web interface keeps its own history, but
# the system log is the single place to see what ran, when, and with what
# result. Exit code is the command's exit code.

name="${1:-}"
if [ -z "$name" ]; then
	echo "ERROR: usage: run-logged.sh <name> <command> [arguments...]" >&2
	exit 2
fi
shift
if [ "$#" -eq 0 ]; then
	echo "ERROR: no command to run for '$name'" >&2
	exit 2
fi

logger -t luci-command "start: $name"
start="$(date +%s)"
"$@"
rc=$?
finish="$(date +%s)"
logger -t luci-command "finish: $name rc=$rc elapsed=$((finish - start))s"
exit "$rc"
