#!/usr/bin/env bash
# Creates numbered, locked releases and makes the last one current.
# Usage: create-locked-releases.sh <project> <count>
set -euo pipefail

PROJECT="${1}"
COUNT="${2}"

for ((NUMBER = 1; NUMBER <= COUNT; NUMBER++)); do
	mkdir -p "${PROJECT}/releases/${NUMBER}/web"
	chmod -R a-w "${PROJECT}/releases/${NUMBER}"
done

ln -s "${PROJECT}/releases/${COUNT}" "${PROJECT}/current"
