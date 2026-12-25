#!/usr/bin/env bash
set -Eeuo pipefail

cd /runner-state
: "${RUNNER_TOKEN:?A short-lived repository registration token is required}"
: "${RUNNER_URL:?RUNNER_URL is required}"
: "${RUNNER_NAME:?RUNNER_NAME is required}"

if [[ -f .runner ]]; then
  echo 'Runner state is already registered; refusing duplicate registration.' >&2
  exit 78
fi

./config.sh \
  --unattended \
  --url "$RUNNER_URL" \
  --token "$RUNNER_TOKEN" \
  --name "$RUNNER_NAME" \
  --labels "${RUNNER_LABELS:-}" \
  --work _work \
  --replace \
  --disableupdate
