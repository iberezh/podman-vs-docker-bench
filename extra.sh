#!/usr/bin/env bash
# Second pass, one engine at a time (the other stopped):
#   idle CPU: CPU seconds the engine's processes use in 120 s with nothing running
#   npm ci of Uptime Kuma's lockfile inside a container (image louislam/uptime-kuma:base3, npm cache in a warmed volume):
#     bind  : node_modules written to a folder on the Mac, bind-mounted
#     volume: node_modules written to a named volume inside the VM
# Output: results-extra.jsonl
set -uo pipefail
cd "$(dirname "$0")"; H=$PWD; R=$H/results-extra.jsonl; N=${1:-3}
P=$H/kuma-lockfile; IMG=louislam/uptime-kuma:base3
now() { python3 -c 'import time;print(time.time())'; }
pids() { if [ "$1" = docker ]; then pgrep -f "Docker.app/Contents|com.apple.Virtualization.VirtualMachine"; else pgrep -f "krunkit|gvproxy"; fi; }
cpu() { ps -o time= -p "$(pids "$1" | paste -sd, -)" | python3 -c '
import sys
t=0
for l in sys.stdin:
    l=l.strip()
    if not l: continue
    p=l.split(":"); t+=sum(float(x)*60**i for i,x in enumerate(reversed(p)))
print(t)'; }
log() { printf '{"engine":"%s","what":"%s","run":%s,"v":%s}\n' "$1" "$2" "$3" "$4" | tee -a "$R"; }
stop_all() { podman machine stop >/dev/null 2>&1; timeout 120 docker desktop stop >/dev/null 2>&1; for i in $(seq 1 60); do pgrep -f "com.apple.Virtualization.VirtualMachine|krunkit" >/dev/null || break; sleep 1; done; sleep 5; }
start() { if [ "$1" = docker ]; then timeout 300 docker desktop start >/dev/null 2>&1; else timeout 300 podman machine start >/dev/null 2>&1; fi
  for i in $(seq 1 600); do timeout 5 $1 info >/dev/null 2>&1 && break; sleep 0.2; done; }
W=$(mktemp -d)
for E in docker podman; do
  stop_all; start "$E"; sleep 60
  a=$(cpu "$E"); sleep 120; b=$(cpu "$E"); log "$E" idle_cpu_s_per_120s 0 "$(python3 -c "print(round($b-$a,2))")"
  $E volume rm -f kb-cache kb-nm >/dev/null 2>&1; $E volume create kb-cache >/dev/null; $E volume create kb-nm >/dev/null
  rm -rf "$W"/*; cp "$P/package.json" "$P/package-lock.json" "$P/.npmrc" "$W/"
  NPM="npm ci --ignore-scripts --no-audit --no-fund --loglevel=error --cache /cache"
  $E run --rm -v kb-cache:/cache -v "$W":/app -w /app "$IMG" sh -c "$NPM" >/dev/null 2>&1   # warm the cache, not timed
  for i in $(seq 1 "$N"); do
    rm -rf "$W/node_modules"
    t=$(now); $E run --rm -v kb-cache:/cache -v "$W":/app -w /app "$IMG" sh -c "$NPM" >/dev/null 2>>"$H/extra.err" || echo "$E bind $i FAIL" >>"$H/extra.err"
    log "$E" npm_ci_bind_s "$i" "$(python3 -c "print(round($(now)-$t,2))")"
    $E run --rm -v kb-nm:/nm "$IMG" sh -c 'rm -rf /nm/* /nm/.[!.]*' >/dev/null 2>&1   # empty the volume, not timed
    t=$(now); $E run --rm -v kb-cache:/cache -v "$W":/app -v kb-nm:/app/node_modules -w /app "$IMG" sh -c "$NPM" >/dev/null 2>>"$H/extra.err" || echo "$E volume $i FAIL" >>"$H/extra.err"
    log "$E" npm_ci_volume_s "$i" "$(python3 -c "print(round($(now)-$t,2))")"
  done
  log "$E" bind_files 0 "$(find "$W/node_modules" -type f | wc -l | tr -d ' ')"
  $E volume rm -f kb-cache kb-nm >/dev/null 2>&1
done
rm -rf "$W"; stop_all; timeout 300 docker desktop start >/dev/null 2>&1
