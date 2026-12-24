#!/usr/bin/env bash
# Lists writable files in a locked release, or read-only files in an unlocked one.
# Usage: find-wrong-modes.sh <release> <is-locked: true|false> [<path to ignore>...]
set -euo pipefail

RELEASE="${1}"
IS_LOCKED="${2}"
shift 2

WRONG_MODE=(! -perm -200)
if [[ "${IS_LOCKED}" == 'true' ]]; then
	WRONG_MODE=(-perm /222)
fi

IGNORED=()
for IGNORED_PATH in "$@"; do
	# Stops find treating these characters as wildcards.
	IGNORED_PATH="${IGNORED_PATH//\[/[[]}"
	IGNORED_PATH="${IGNORED_PATH//\*/[*]}"
	IGNORED_PATH="${IGNORED_PATH//\?/[?]}"
	IGNORED+=(! -path "${RELEASE}/${IGNORED_PATH}" ! -path "${RELEASE}/${IGNORED_PATH}/*")
done

find "${RELEASE}" ! -type l "${WRONG_MODE[@]}" "${IGNORED[@]}"
