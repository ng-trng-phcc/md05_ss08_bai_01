#!/usr/bin/env bash
set -Eeuo pipefail

echo '== Runner identity =='
hostname
whoami
id

echo '== Docker client =='
docker --version
docker context show

echo '== Docker daemon =='
docker info
docker ps

echo '== Socket =='
test -S /var/run/docker.sock
stat -c 'type=%F owner=%U group=%G gid=%g mode=%a path=%n' /var/run/docker.sock
