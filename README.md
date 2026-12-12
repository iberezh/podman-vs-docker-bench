# Podman vs Docker on one Mac

Scripts and raw results behind [Podman vs Docker on a Mac](https://iberezh.site/blog/podman-vs-docker):
Docker Desktop 4.91 (engine 29.8) and Podman 6.2.1 on an Apple M5 Pro with 24 GB, one engine running at a time,
building and running [Uptime Kuma](https://github.com/louislam/uptime-kuma) with its own Dockerfile and compose file.

## Run it

```bash
git clone https://github.com/louislam/uptime-kuma && git -C uptime-kuma checkout 345293f
docker pull louislam/uptime-kuma:builder-go3 && docker pull louislam/uptime-kuma:base3
podman pull docker.io/louislam/uptime-kuma:builder-go3 && podman pull docker.io/louislam/uptime-kuma:base3
./run-all.sh 5      # start time, memory, 5 rounds of bench.sh per engine -> results.jsonl
./extra.sh 3        # idle CPU, npm ci on a bind mount vs a volume -> results-extra.jsonl
./checks.sh         # Docker after 7 min idle, HEALTHCHECK on Podman, docker CLI on Podman's socket
```

The scripts stop one engine before measuring the other (`docker desktop stop`, `podman machine stop`) and start Docker Desktop again at the end.
Set `KUMA_DIR` if Uptime Kuma is somewhere else.

- `bench.sh`: build with no cache, rebuild after a 1-line change in `server/server.js`, `run --rm alpine true`, `compose up` until port 3001 answers.
- `compose.subnet.yaml`: gives the compose project its own subnet. Used on both engines, because Docker Desktop on my Mac had no free address pool left.
- Memory is the macOS `footprint` summary of each engine's processes (Docker: Docker.app processes and the Virtualization VM; Podman: krunkit and gvproxy).

Raw results are in `results/`, the summary in `RESULTS.md`.
