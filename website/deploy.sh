#!/usr/bin/env bash
set -euo pipefail

SITE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOST="${ORIGO_SITE_HOST:-origo-aliyun}"
REMOTE_BASE="/srv/origo-sites/code"
STAMP="$(date +%Y%m%d-%H%M%S)"
RELEASE_DIR="${REMOTE_BASE}/releases/${STAMP}"

ssh "$HOST" "mkdir -p '${RELEASE_DIR}'"
rsync -az --delete \
  --exclude 'deploy.sh' \
  --exclude '.DS_Store' \
  "${SITE_DIR}/" "${HOST}:${RELEASE_DIR}/"

ssh "$HOST" "ln -sfn '${RELEASE_DIR}' '${REMOTE_BASE}/current' && \
  ls -1dt '${REMOTE_BASE}/releases/'* | tail -n +6 | xargs -r rm -rf"

echo "Deployed code.origo.xin -> ${RELEASE_DIR}"
