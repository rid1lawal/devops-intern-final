[![CI](https://github.com/rid1lawal/devops-intern-final/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/rid1lawal/devops-intern-final/actions/workflows/ci.yml)

# NGINX on Nomad: CI, registry and log pipeline

- **Author:** `RIDWAN LAWAL`
- **Submission date:** `2026-12-22`
- **Repository:** `https://github.com/rid1lawal/devops-intern-final`

A static NGINX site is packaged as a non-root container, checked and published by GitHub Actions, deployed with Nomad and Consul, and its logs are shipped to Loki and queried in Grafana.

## Contents

1. [Architecture](#architecture)
2. [Prerequisites](#prerequisites)
3. [Quick Start](#quick-start)
4. [Repository layout](#repository-layout)
5. [Shell scripts](#shell-scripts)
6. [Container image](#container-image)
7. [CI pipeline](#ci-pipeline)
8. [Nomad deployment](#nomad-deployment)
9. [Logging with Loki](#logging-with-loki)
10. [Troubleshooting](#troubleshooting)
11. [Known Limitations](#known-limitations)

## Architecture

```
 Source (GitHub, branch main)
        │  push / pull request
        ▼
 CI (GitHub Actions)
   lint ─▶ build ─▶ test ─▶ publish        (publish: push to main only)
        │
        ▼
 Registry (GHCR)   ghcr.io/<owner>/<repo>:<commit sha>  and  :latest
        │  docker pull
        ▼
 Nomad (docker driver) ──registers service──▶ Consul (HTTP check on /healthz)
        │  container stdout / stderr
        ▼
 Promtail (reads the Docker socket) ─▶ Loki ─▶ Grafana (Explore)
```

- **Source to CI:** every push and pull request to `main` runs the pipeline. Pull requests never publish.
- **CI:** `lint` (ShellCheck, Hadolint), `build`, `test` (start the container and run `scripts/healthcheck.sh`), then `publish`. The image built in `build` is the one tested and the one pushed. It is passed between jobs as an artifact, not rebuilt.
- **Registry:** the image is pushed with the full commit SHA and `latest`. Authentication uses the built-in `GITHUB_TOKEN`, with `packages: write` on the publish job only.
- **Nomad:** two allocations, dynamic host ports, a rolling update (one at a time, auto-revert), restart and reschedule policies. Consul runs the health check.
- **Logging:** Promtail discovers containers through the Docker socket, labels them, and pushes to Loki. Grafana queries Loki.

## Prerequisites

Host used for development: Omarchy (Arch Linux) on a laptop.

| Tool | Version used | How to check |
|------|--------------|--------------|
| Docker | `29.10.11` | `docker --version` |
| Docker Compose | `5.8.1` | `docker compose version` |
| Nomad | `2.1.1` | `nomad version` |
| Consul | `2.0.4` | `consul version` |
| ShellCheck | `0.11.0` | `shellcheck --version` |
| Git | `2.56.1` | `git --version` |
| curl | `8.23.0` | `curl --version` |

Container images are pinned in the repository:

| Image | Tag | Where |
|-------|-----|-------|
| `nginx` | `1.31.11-alpine` | `app/Dockerfile` |
| `hadolint/hadolint` | `v2.12.0` | `.github/workflows/ci.yml` |
| `grafana/loki` | `3.7.11` | `monitoring/docker-compose.yaml` |
| `grafana/promtail` | `3.6.11` | `monitoring/docker-compose.yaml` |
| `grafana/grafana` | `13.4.0` | `monitoring/docker-compose.yaml` |

GitHub Actions used: `actions/checkout@v7`, `docker/login-action@v4`.

## Quick Start

From a fresh clone to a running application, in eight commands. Use separate terminals where marked.

```sh
# 1. Get the code
git clone https://github.com/rid1lawal/devops-intern-final.git && cd REPO

# 2-3. Build and run the container locally
docker build --build-arg BUILD_SHA="$(git rev-parse --short HEAD)" -t myapp:local app/
docker run -d --name myapp -p 8080:8080 myapp:local

# 4. Verify (expect "OK: http://localhost:8080 returned HTTP 200")
./scripts/healthcheck.sh

# 5. Terminal 2: Consul dev agent
consul agent -dev

# 6. Terminal 3: Nomad dev agent (Docker must be running)
sudo nomad agent -dev

# 7. Deploy the published image to Nomad
nomad job run -var image_repository=ghcr.io/rid1lawal/devops-intern-final -var image_tag=latest nomad/nginx-app.nomad.hcl

# 8. Start Loki, Promtail and Grafana (Grafana: http://localhost:3000)
docker compose -f monitoring/docker-compose.yaml up -d
```

Step 7 needs the GHCR package to be public, or the `auth` block added to the job file. Clean up with `docker rm -f myapp`, `nomad job stop -purge nginx-app` and `docker compose -f monitoring/docker-compose.yaml down`.

## Repository layout

```
.
├── .github/workflows/ci.yml
├── app/
│   ├── Dockerfile
│   ├── nginx.conf
│   └── index.html
├── docs/screenshots/
├── monitoring/
│   ├── docker-compose.yaml
│   ├── loki-config.yaml
│   ├── loki-setup.md
│   └── promtail-config.yaml
├── nomad/nginx-app.nomad.hcl
├── scripts/
│   ├── healthcheck.sh
│   └── sysinfo.sh
└── README.md
```

## Linux scripting

`scripts/sysinfo.sh` reports the host, user and effective UID, hostname and kernel, ISO-8601 date, disk and memory usage, and Docker daemon status. `scripts/healthcheck.sh [URL]` requests the URL (default `http://localhost:8080`) and succeeds only on HTTP 200.

Both use `#!/bin/bash` and `set -euo pipefail` as specified in the instruction

Exit codes of `healthcheck.sh`: `0` HTTP 200, `1` any other status, `2` could not connect, `127` curl missing.

```bash
./scripts/sysinfo.sh
```
```
Current user: ridwan
User ID: 1000
Kernel release: 7.3.8-2-omarchy
Hostname: omarchy
System date: 2026-12-22
Disk usage: Filesystem        Size  Used Avail Use% Mounted on
dev               7.5G     0  7.5G   0% /dev
run               7.7G   14M  7.7G   1% /run
efivarfs          384K   83K  297K  22% /sys/firmware/efi/efivars
shm               7.7G   73M  7.6G   1% /dev/shm
/dev/mapper/root  475G  154G  320G  33% /
none              1.0M     0  1.0M   0% /run/credentials/systemd-journald.service
none              1.0M     0  1.0M   0% /run/credentials/systemd-resolved.service
/dev/mapper/root  475G  154G  320G  33% /var/cache/pacman/pkg
/dev/mapper/root  475G  154G  320G  33% /var/log
/dev/mapper/root  475G  154G  320G  33% /home
tmpfs             7.7G   91M  7.6G   2% /tmp
/dev/nvme0n1p1    2.0G  502M  1.6G  25% /boot
tmpfs             1.6G   12M  1.6G   1% /run/user/1000
Memory usage:                total        used        free      shared  buff/cache   available
Mem:            15Gi       7.0Gi       644Mi       800Mi       9.3Gi       8.3Gi
Swap:           22Gi          0B        22Gi
Docker daemon status: active
```

```bash
./scripts/healthcheck.sh; echo "exit: $?"
```
```
OK: http://localhost:8080 returned HTTP 200
exit: 0
```

```bash
./scripts/healthcheck.sh http://localhost:9999; echo "exit: $?"
```
```
FAIL: could not reach http://localhost:9999 (curl exit code 7)
exit: 2
```

## Containerisation

Design points (`app/Dockerfile`, `app/nginx.conf`):

- Base image pinned to `nginx:1.31.11-alpine`.
- Custom `nginx.conf` serves the site on port 8080 and answers `/healthz` with `200 ok`.
- Runs as the unprivileged `nginx` user. The PID file and temp directories are under `/tmp`, because that user cannot write to the default locations.
- `EXPOSE 8080` and a `HEALTHCHECK` that calls `/healthz` on `127.0.0.1`.
- `BUILD_SHA` build argument, written into the `X-Build-SHA` response header and the OCI revision label.

Build and run:

```bash
docker build --build-arg BUILD_SHA="$(git rev-parse --short HEAD)" -t myapp:1.0 app/
docker run -d --name myapp -p 8080:8080 myapp:1.0
```

Image size (requirement: under 60 MB):

```bash
docker images myapp
```
```
IMAGE           ID             DISK USAGE   CONTENT SIZE   EXTRA
myapp:1.0   2557860fc317        103MB               28.8MB    U
```

Traffic:

```bash
curl -i http://localhost:8080/
```

![result](docs/screenshots/200root.png)


```bash
curl -i http://localhost:8080/healthz
```
![result](docs/screenshots/healthz.png)


## Continuos Integration

`.github/workflows/ci.yml` runs on push and pull request to `main`.

| Job | What it does |
|-----|--------------|
| `lint` | `shellcheck scripts/*.sh`; Hadolint on `app/Dockerfile` |
| `build` | `docker build --build-arg BUILD_SHA=${{ github.sha }}`, then saves the image as an artifact |
| `test` | loads the image, starts it, waits for `/healthz`, runs `scripts/healthcheck.sh`; fails if the response is not 200 |
| `publish` | push to `main` only: tags the image with the commit SHA and `latest`, pushes to `ghcr.io` |

Security choices: the workflow defaults to `contents: read`; only `publish` gets `packages: write`; registry login uses `GITHUB_TOKEN`, so there are no stored credentials; actions are pinned to major versions.

## Nomad deployment

`nomad/nginx-app.nomad.hcl`:

- `type = "service"`, one group (`app`), one task (`nginx`), docker driver.
- Image `${image_repository}:${image_tag}`, both HCL variables.
- Resources: 100 MHz CPU and 64 MB memory, as specified.
- Dynamic port `http`, mapped to container port 8080.
- Consul service `nginx-app` with an HTTP check on `/healthz` (interval 10s, timeout 2s).
- `update`: `max_parallel = 1`, `min_healthy_time = "10s"`, `healthy_deadline = "2m"`, `auto_revert = true`.
- `restart` (3 attempts in 5 minutes, then fail) and `reschedule` (exponential delay, unlimited).
- A Docker label `nomad_job` carries the job name, which Promtail turns into the `job` label.

Resource justification: no deviation from 100 MHz and 64 MB.

`count = 2` is a deliberate choice, so a rolling update keeps one instance serving while the other is replaced.

```bash
nomad job validate -var image_tag=latest nomad/nginx-app.nomad.hcl
```
```
Job validation successful
```

```bash
nomad job plan -var image_tag=latest nomad/nginx-app.nomad.hcl
```
```
+ Job: "nginx-app"
+ Task Group: "app" (2 create)
  + Task: "nginx" (forces create)

Scheduler dry-run:
- All tasks successfully allocated.
```

```bash
nomad job run -var image_tag=latest nomad/nginx-app.nomad.hcl
```
![result](docs/screenshots/nomad-run.png)

```bash
nomad job status nginx-app
nomad alloc status <alloc-id>
```
![result](docs/screenshots/nomad-alloc.png)

## Logging with Loki

Files in `monitoring/`: `docker-compose.yaml` (Loki, Promtail, Grafana), `loki-config.yaml`, `promtail-config.yaml`. The full record of the setup is in [`monitoring/loki_setup.md`](monitoring/loki_setup.md).

Promtail discovers containers through the Docker socket, so it covers both Nomad-managed and Compose containers.

Labels applied:

| Label | Source |
|-------|--------|
| `job` | Docker label `nomad_job` (`nginx-app`); `docker` for other containers |
| `container` | container name |
| `nomad_task`, `nomad_alloc_id` | parsed from the Nomad container name `<task>-<alloc-id>` |
| `service` | Compose service name (monitoring stack) |
| `stream` | `stdout` or `stderr` |

Start the stack and confirm it is ready

```bash
docker compose -f monitoring/docker-compose.yaml up -d
curl -s http://localhost:3100/ready
curl -s http://localhost:3100/loki/api/v1/label/job/values
```

Result in Grafana Explore:

![Grafana Explore showing the 404 for /does-not-exist](docs/screenshots/grafana.png)


## Troubleshooting

Failures hit while building this, with causes and fixes.

**1. `open() "/tmp/nginx.pid" failed (13: Permission denied)`**
- Cause: `nginx -t` ran as root during the image build and left a root-owned `/tmp/nginx.pid`, which the non-root user could not overwrite.
- Fix: clean up in the same layer: `RUN sed ... && nginx -t && rm -rf /tmp/*`.

**2. CI: `failed to read dockerfile: open Dockerfile: no such file or directory`**
- Cause: the build step used the repository root as context (`.`), but the Dockerfile is in `app/`.
- Fix: build with context `app/`. Do not use `-f app/Dockerfile .`, because `COPY` would then look in the wrong directory.

**3. CI: `./scripts/healthcheck.sh: Permission denied` (exit code 126)**
- Cause: Git stored the script as mode `100644`. Running `chmod +x` locally does not change what Git records.
- Fix: `git update-index --chmod=+x scripts/*.sh`, then commit and push. Verify with `git ls-files --stage scripts/`.

**4. CI publish: `error from registry: denied`**
- Cause: `GITHUB_TOKEN` was refused write access to the package. Caused by missing 'write' permission.
- Fix: Give Actions Write role.

**5. `nomad job plan`: `dial tcp 127.0.0.1:4646: connect: connection refused`**
- Cause: no Nomad agent was running. `validate` only parses locally, so it succeeded; `plan` and `run` need a server.
- Fix: start `consul agent -dev` and `sudo nomad agent -dev` (with Docker running), then check `nomad node status`.

## Known Limitations

What is not production-ready, and what I would change with more time:

- **Promtail is end of life** (since 2 March 2026). The configuration works but receives no updates. I would migrate to Grafana Alloy, which can convert the existing config.
- **Excessive image publishing.** Every single push to main triggers the CI and publishes the built image to GHCR, even unrelated changes. I would scope the workflow to only run when there are changes in relevant files/directories.
- **Loki and Grafana are lab-grade.** Single-binary Loki on local filesystem storage, 7-day retention, `auth_enabled: false`, and a default Grafana admin password. I would use object storage, authentication, and secrets from a secret manager.
- **Private registry credentials.** The job file assumes a public GHCR package. For a private one, the pull token should come from Nomad variables or Vault, never from the file.
- **Resource sizing.** 64 MB with `worker_processes auto` can be tight on hosts with many cores. I would set the worker count explicitly and load-test the limits.
- **NGINX hardening.** Plain HTTP only, no TLS termination, rate limiting or security headers. Those belong in front of it (a load balancer or ingress) or in the config.
- **Observability scope.** Only logs are collected. There are no metrics, alerts or dashboards, and `nomad_alloc_id` as a label adds a new stream on every deployment, which would not scale.