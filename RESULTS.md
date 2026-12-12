# Podman vs Docker on one Mac (12 Dec 2026)

Mac: Apple silicon, 24 GB RAM, macOS 27.2. One engine running at a time, the other fully stopped.
- Docker Desktop, engine 29.8.0, Apple Virtualization VM (linuxkit 7.0.12), containerd image store. VM limit 17.5 GiB, 18 CPUs.
- Podman 6.2.1, rootless, libkrun VM (krunkit, Fedora 45, kernel 7.2.11). VM limit ~17 GiB, 18 CPUs.
- Project: Uptime Kuma @ 345293f, its own docker/dockerfile (target release) and compose.yaml, unchanged.
  Compose got one override file (compose.subnet.yaml, own subnet) on both: Docker had no free address pool left on this Mac.
- Base images pulled before timing. 5 rounds per engine, medians. Raw: results.jsonl, results-mem.jsonl.

| | Docker Desktop | Podman |
|---|---|---|
| VM start until CLI answers | 2.9 s / 3.3 s | 8.9 s / 9.5 s |
| Build, no cache (median of 5) | 34.3 s (29.8-46.9) | 42.1 s (33.9-45.3) |
| Rebuild after 1-line change in server/server.js | 1.73 s (1.63-1.87) | 10.44 s (10.10-10.66) |
| run --rm alpine true | 0.206 s | 0.198 s |
| compose up until :3001 answers | 1.01 s | 0.71 s |
| Mac memory, idle 60 s after start | 4,630 MB | 373 MB |
| Mac memory, Uptime Kuma running | 5,139 MB | 560 MB |
| Mac memory, 60 s after a no-cache build | 6,609 MB | 1,949 MB |
| Image files (du inside container) | 1,780 MB | 1,758 MB |
| Image size the CLI reports | 2.52 GB | 1.78 GB |
| docker/podman save | 645 MB (compressed layers) | 1,775 MB (uncompressed) |

Memory = macOS `footprint` summary of the engine's processes (Docker: Docker.app processes + the Virtualization VM; Podman: krunkit + gvproxy).
Docker idle split: VM 3,610 MB, Docker Desktop app ~0.4 GB. Inside Docker's VM `free -m` said 831 MB used, 2,860 MB cache.

Why Podman's rebuild is slow (timed per step, one run, 11.2 s total):
every FROM took ~2 s to open the base image (3 stages: 1.94 + 1.96 + 2.37 s) although all later steps hit the cache;
COPY --from=build /app took 1.83 s to check the cache. The rest was ~0.1-0.8 s per changed step.

Compatibility:
- Dockerfile builds unchanged on both. Podman's default image format is OCI, which has no HEALTHCHECK: the image comes out
  with no health check (Config.Healthcheck = null). `podman build --format docker` keeps it.
- compose.yaml runs unchanged. `podman compose` runs Docker's own docker-compose binary (Homebrew, 5.5.1) against Podman's socket.
- Docker's "2.52 GB" counts the compressed layers it keeps next to the unpacked files; the files are the same size.

## Extra pass (extra.sh, checks.sh)
| | Docker | Podman |
|---|---|---|
| Idle CPU, s of CPU time in 120 s | 2.17 | 3.25 |
| npm ci, node_modules in a bind-mounted Mac folder (median of 3) | 15.46 s | 43.47 s |
| npm ci, node_modules in a named volume (median of 3) | 5.35 s | 9.47 s |
Both wrote 53,329 files. Image louislam/uptime-kuma:base3 (node 26.13.1, npm 11.20.0), npm cache warm in a volume.

- Resource Saver: 7 min after a fresh Docker Desktop start with no containers, the VM process was gone (docs: default 5 min).
  A second wait after a buildx build did not see the VM stop within 20 min; cause not checked.
- Podman build prints: level=warning msg="HEALTHCHECK is not supported for OCI image format and will be ignored. Must use `docker` format"
- BUILDAH_FORMAT=docker set on the Mac (remote client) keeps HEALTHCHECK, no warning.
- docker CLI with DOCKER_HOST=Podman's socket: docker version = Podman Engine 6.2.1, docker run works,
  docker build (buildx) left the result in build cache only; DOCKER_BUILDKIT=0 docker build made the image, HEALTHCHECK kept.
