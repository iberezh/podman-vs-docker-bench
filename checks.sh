#!/usr/bin/env bash
# 1) Docker Desktop memory after 7 min with no containers (Resource Saver stops the VM after 5 min by default)
# 2) Does podman build print anything about the dropped HEALTHCHECK?  3) Does the docker CLI work against Podman's socket?
K=$(cd "${KUMA_DIR:-$(dirname "$0")/uptime-kuma}" && pwd)
mem() { a=(); for p in $(pgrep -f "Docker.app/Contents|com.apple.Virtualization.VirtualMachine"); do a+=(-p $p); done; footprint "${a[@]}" 2>/dev/null | grep -E "Summary Footprint|^.*Footprint:" | head -1; }
echo "docker t+0: $(mem) | vm running: $(pgrep -f com.apple.Virtualization.VirtualMachine >/dev/null && echo yes || echo no)"
sleep 420
echo "docker t+7min: $(mem) | vm running: $(pgrep -f com.apple.Virtualization.VirtualMachine >/dev/null && echo yes || echo no)"
t=$(python3 -c 'import time;print(time.time())'); docker ps >/dev/null; echo "docker ps after idle: $(python3 -c "import time;print(round(time.time()-$t,2))") s"
timeout 120 docker desktop stop >/dev/null 2>&1; podman machine start >/dev/null 2>&1
cd "$K"; echo "== podman build output, health lines:"; podman build --no-cache -f docker/dockerfile --target release -t kb-hc . 2>&1 | grep -i -E "health|oci|format" | grep -v "^\[" ; echo "(end)"
echo "== docker CLI -> podman socket"; S=$(podman machine inspect --format '{{.ConnectionInfo.PodmanSocket.Path}}'); echo "socket: $S"
DOCKER_HOST=unix://$S docker version --format 'server: {{.Server.Version}} {{range .Server.Components}}{{.Name}} {{end}}' 2>&1 | head -2
DOCKER_HOST=unix://$S docker run --rm alpine echo "docker run via podman ok" 2>&1 | tail -1
DOCKER_HOST=unix://$S DOCKER_BUILDKIT=0 docker build -q -f docker/dockerfile --target release -t kb-dh . 2>&1 | tail -1
podman image inspect kb-dh --format 'healthcheck via docker CLI build: {{json .Config.Healthcheck}}' 2>&1
podman rmi -f kb-hc kb-dh >/dev/null 2>&1; podman machine stop >/dev/null 2>&1; timeout 300 docker desktop start >/dev/null 2>&1; echo done
