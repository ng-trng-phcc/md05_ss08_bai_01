#!/usr/bin/env bash
set -Eeuo pipefail

# Run this on the isolated Ubuntu Docker host, from the repository directory.
# Supply RUNNER_TOKEN through a protected environment. It is passed only to a
# short-lived one-off container and is not part of the persistent runner's env.
: "${RUNNER_TOKEN:?Export a short-lived repository registration token first}"
docker_cmd=(sudo -n docker)
"${docker_cmd[@]}" compose config -q
"${docker_cmd[@]}" compose build runner
export RUNNER_TOKEN
sudo -n --preserve-env=RUNNER_TOKEN docker compose run --rm --no-deps \
  --entrypoint /usr/local/bin/register-runner \
  -e RUNNER_TOKEN runner
unset RUNNER_TOKEN
"${docker_cmd[@]}" compose up -d runner
