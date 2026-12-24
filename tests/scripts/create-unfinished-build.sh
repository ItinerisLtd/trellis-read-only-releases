#!/usr/bin/env bash
# Creates an unfinished build with a read-only vendor directory, and shared uploads with a read-only directory.
# Usage: create-unfinished-build.sh <project>
set -euo pipefail

PROJECT="${1}"

mkdir -p "${PROJECT}/releases/0/vendor/acme" "${PROJECT}/shared/uploads/archive"
touch "${PROJECT}/releases/0/DEPLOY_UNFINISHED" "${PROJECT}/shared/uploads/photo.jpg"
chmod -R a-w "${PROJECT}/releases/0/vendor" "${PROJECT}/shared/uploads/archive"
