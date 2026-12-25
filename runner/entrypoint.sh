#!/usr/bin/env bash
set -Eeuo pipefail

cd /runner-state

if [[ ! -f .runner ]]; then
  echo 'Runner is not registered. Run scripts/register-runner.sh first.' >&2
  exit 78
fi

exec ./run.sh
