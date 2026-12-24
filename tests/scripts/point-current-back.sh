#!/usr/bin/env bash
# Points current at a release by hand, and leaves a copy of that release beside it.
# Usage: point-current-back.sh <project> <release>
set -euo pipefail

PROJECT="${1}"
RELEASE="${2}"

ln -sfn "${PROJECT}/releases/${RELEASE}" "${PROJECT}/current"
cp -a "${PROJECT}/releases/${RELEASE}" "${PROJECT}/releases/backup"
