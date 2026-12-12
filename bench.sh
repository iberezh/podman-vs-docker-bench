#!/usr/bin/env bash
# Docker Desktop vs Podman on one Mac, one engine at a time (the other one stopped).
# usage: bench.sh docker|podman <runs>
# Uptime Kuma's own docker/dockerfile (target release) and compose.yaml, unchanged. Base images pulled beforehand.
#   build-cold : --no-cache build of the release image
#   build-warm : one line appended to server/server.js, then a normal (cached) build
#   run        : `run --rm alpine true`, container start to exit
#   compose    : compose up -d until Uptime Kuma answers on :3001, then compose down
# Prints one JSON line per run.
set -euo pipefail
E=$1; N=$2
K=$(cd "${KUMA_DIR:-$(dirname "$0")/uptime-kuma}" && pwd)
O=$(cd "$(dirname "$0")" && pwd)/compose.subnet.yaml
now() { python3 -c 'import time;print(time.time())'; }
j() { printf '{"engine":"%s","case":"%s","run":%s,"s":%.3f}\n' "$E" "$1" "$2" "$3"; }
cd "$K"
cp server/server.js /tmp/server.js.orig
trap 'cp /tmp/server.js.orig "$K/server/server.js"; $E compose -f compose.yaml -f "$O" down >/dev/null 2>&1 || true' EXIT
$E pull -q alpine >/dev/null
for i in $(seq 1 "$N"); do
  t=$(now); $E build -q --no-cache -f docker/dockerfile --target release -t kuma-bench . >/dev/null; j build-cold "$i" "$(python3 -c "print($(now)-$t)")"
  echo "// bench $i $RANDOM" >> server/server.js
  t=$(now); $E build -q -f docker/dockerfile --target release -t kuma-bench . >/dev/null; j build-warm "$i" "$(python3 -c "print($(now)-$t)")"
  cp /tmp/server.js.orig server/server.js
  t=$(now); $E run --rm alpine true; j run "$i" "$(python3 -c "print($(now)-$t)")"
  rm -rf data
  t=$(now); $E compose -f compose.yaml -f "$O" up -d >/dev/null 2>&1
  for k in $(seq 1 1800); do curl -s -o /dev/null -m 1 http://localhost:3001 && break; sleep 0.1; done
  curl -s -o /dev/null -m 1 http://localhost:3001 || { echo "compose: no answer on :3001" >&2; exit 1; }
  j compose "$i" "$(python3 -c "print($(now)-$t)")"
  $E compose -f compose.yaml -f "$O" down >/dev/null 2>&1
done
rm -rf data
