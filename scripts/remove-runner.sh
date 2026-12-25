#!/usr/bin/env bash
set -Eeuo pipefail

# Run on the isolated Ubuntu Docker host after all jobs have completed.
# RUNNER_REMOVE_TOKEN is a short-lived repository removal token supplied only
# through the protected environment. This script does not echo the token.
: "${RUNNER_REMOVE_TOKEN:?Export a short-lived repository removal token first}"
docker_cmd=(sudo -n docker)
"${docker_cmd[@]}" compose stop runner
export RUNNER_REMOVE_TOKEN
sudo -n --preserve-env=RUNNER_REMOVE_TOKEN docker compose run --rm --no-deps \
  --entrypoint bash \
  -e RUNNER_REMOVE_TOKEN runner -ceu '
  cd /runner-state
  ./config.sh remove --token "$RUNNER_REMOVE_TOKEN"
'
unset RUNNER_REMOVE_TOKEN
"${docker_cmd[@]}" compose down
