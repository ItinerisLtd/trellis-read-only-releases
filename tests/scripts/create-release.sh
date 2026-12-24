#!/usr/bin/env bash
# Fills a new release directory the way Trellis does before the build hooks run.
# Usage: create-release.sh <release> <shared> <public-path> <has-index: true|false>
set -euo pipefail

RELEASE="${1}"
SHARED="${2}"
PUBLIC_PATH="${3}"
HAS_INDEX="${4}"

mkdir -p "${RELEASE}/${PUBLIC_PATH}/app/cache1-code" "${SHARED}/uploads"
cd "${RELEASE}"

mkdir -m 0700 private
touch DEPLOY_UNFINISHED .env private/key "${PUBLIC_PATH}/app/example.log"
chmod 0664 private/key
ln -s "${SHARED}/uploads" "${PUBLIC_PATH}/app/uploads"

if [[ "${HAS_INDEX}" == 'true' ]]; then
	touch "${PUBLIC_PATH}/index.php"
fi
