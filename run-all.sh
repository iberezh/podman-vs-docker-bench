#!/usr/bin/env bash
# One engine at a time, the other fully stopped. Per engine:
#   start time (VM start until the CLI answers), memory on macOS (sum of `footprint` of the engine's processes)
#   60 s after start (idle), 60 s after Uptime Kuma is up, then bench.sh, then memory again 60 s after it ends.
# Output: results.jsonl
set -uo pipefail
cd "$(dirname "$0")"; H=$PWD; R=${R:-$H/results.jsonl}; N=${1:-5}
K=${KUMA_DIR:-$H/uptime-kuma}; O=$H/compose.subnet.yaml
now() { python3 -c 'import time;print(time.time())'; }
pids() { if [ "$1" = docker ]; then pgrep -f "Docker.app/Contents|com.apple.Virtualization.VirtualMachine"; else pgrep -f "krunkit|gvproxy"; fi; }
mem() { local a=(); for p in $(pids "$1"); do a+=(-p "$p"); done
  footprint "${a[@]}" 2>/dev/null | python3 -c 'import sys,re;t=sys.stdin.read();m=re.search(r"Summary Footprint: ([\d.]+) (KB|MB|GB)",t) or re.search(r"Footprint: ([\d.]+) (KB|MB|GB)",t);print(round(float(m.group(1))*{"KB":1/1024,"MB":1,"GB":1024}[m.group(2)]))'; }
log() { printf '{"engine":"%s","what":"%s","v":%s}\n' "$1" "$2" "$3" | tee -a "$R"; }
stop_all() { podman machine stop >/dev/null 2>&1; timeout 120 docker desktop stop >/dev/null 2>&1; for i in $(seq 1 60); do pgrep -f "com.apple.Virtualization.VirtualMachine|krunkit" >/dev/null || break; sleep 1; done; sleep 5; }
start() { local t; t=$(now)
  if [ "$1" = docker ]; then timeout 300 docker desktop start >/dev/null 2>&1; else timeout 300 podman machine start >/dev/null 2>&1; fi
  for i in $(seq 1 600); do timeout 5 $1 info >/dev/null 2>&1 && break; sleep 0.2; done
  timeout 5 $1 info >/dev/null 2>&1 || { echo "$1 did not start" >&2; exit 1; }
  log "$1" start_s "$(python3 -c "print(round($(now)-$t,2))")"; }
for E in docker podman; do
  stop_all; start "$E"; sleep 60; log "$E" mem_idle_mb "$(mem $E)"
  (cd "$K" && rm -rf data && $E compose -f compose.yaml -f "$O" up -d >/dev/null 2>&1)
  for k in $(seq 1 1800); do curl -s -o /dev/null -m 1 http://localhost:3001 && break; sleep 0.1; done
  sleep 60; log "$E" mem_kuma_mb "$(mem $E)"
  (cd "$K" && $E compose -f compose.yaml -f "$O" down >/dev/null 2>&1; rm -rf data)
  # MEM_ONLY=1: one no-cache build instead of the timed rounds (memory pass)
  if [ -n "${MEM_ONLY:-}" ]; then (cd "$K" && $E build -q --no-cache -f docker/dockerfile --target release -t kuma-bench . >/dev/null); else bash "$H/bench.sh" "$E" "$N" | tee -a "$R"; fi
  sleep 60; log "$E" mem_after_builds_mb "$(mem $E)"
  log "$E" image_mb "$($E image inspect kuma-bench --format '{{.Size}}' | python3 -c 'import sys;print(round(int(sys.stdin.read())/1e6))')"
  log "$E" image_files_mb "$($E run --rm --entrypoint du kuma-bench -sxm / 2>/dev/null | tail -1 | cut -f1)"
  log "$E" image_saved_mb "$($E save kuma-bench | wc -c | python3 -c 'import sys;print(round(int(sys.stdin.read())/1e6))')"
done
stop_all; timeout 300 docker desktop start >/dev/null 2>&1
