#!/usr/bin/env bash
# Writes to a dependency directory the way Composer does, which fails if the directory is read-only.
# Usage: write-dependencies.sh <directory>
set -euo pipefail

DIRECTORY="${1}"

mkdir -p "${DIRECTORY}/acme"
echo '{}' >"${DIRECTORY}/acme/installed.json"
