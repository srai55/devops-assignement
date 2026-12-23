# DevOps Phase 2 assignment: Docker, Docker Compose and NGINX

A small frontend, a backend API and a PostgreSQL database, each in its own container, with NGINX
as the only way in from outside, over HTTPS.

## Environment

- Ubuntu 22.04 / 24.04 (VM, EC2 or WSL2)
- Docker Engine with the Compose plugin (version 2.24 or newer), `curl`, `openssl`
- Images: `python:3.12-alpine`, `node:22-alpine`, `nginx:1.28-alpine`, `postgres:16-alpine`

## Architecture

```
browser --80---> NGINX --301--> https
browser --443--> NGINX --/------> frontend :3000
                       \--/api/-> backend  :5000 ----> postgres :5432 ----> volume "pgdata"

network frontnet : nginx, frontend, backend
network backnet  : backend, postgres          (internal: no way out, no way in)
```

Only NGINX publishes ports (80 and 443). More in [documentation/architecture.md](documentation/architecture.md).

## How to run it

```bash
# 1. install Docker (once)
sudo apt update && sudo apt install -y docker.io docker-compose-v2 curl openssl

# 2. free ports 80 and 443 (only needed if the Phase 1 lab is on the same machine)
sudo systemctl stop nginx

# 3a. run every assignment, with saved evidence
sudo bash run-on-server.sh            # or: sudo bash run-on-server.sh --step  (one step at a time)

# 3b. or only start the application
sudo bash scripts/deployment.sh up
```

Add `127.0.0.1 app.company.test` to the hosts file and open `https://app.company.test/`.
On Windows the file is `C:\Windows\System32\drivers\etc\hosts`. For EC2 use the server's public IP
and allow ports 80 and 443 in the security group. The browser warns because the certificate is self-signed.

`run-on-server.sh` is for a lab machine: it breaks things on purpose and removes this project's
database volume when it starts (it asks first; `--yes` skips the question). No file in this folder is
deleted: older results and NGINX config backups are kept. If you stop it halfway,
it puts the config, certificate key and containers back.

**In the browser:** open [lab-walkthrough.html](lab-walkthrough.html) for every step with its real output. It is
generated from `evidence/server-results/` by `python3 scripts/build-walkthrough.py`, so re-run that after the lab.
Open [lab-replay.html](lab-replay.html) for an animated replay: the diagram turns red where each of the eight failures
happens and green when it is fixed. It is built from the same evidence by `python3 scripts/build-replay.py`.
Every step in `run-on-server.sh` is written as the plain commands a person would type, one per line, with a short
comment. Lines starting with `@ ` are the waits and checks that decide PASS or FAIL; they are run but not shown. The
evidence files and both pages show each command with its own real output.
Last full run on Ubuntu 24.04 (WSL2): 72 of 72 steps passed, 73 of 73 checks in the test suite.

## Tests

```bash
sudo bash scripts/deployment.sh test      # 73 checks against the running application
```

Each check is PASS or FAIL. What they cover: [documentation/testing.md](documentation/testing.md).

## Requirement checklist: where each task is done

| Requirement | Where |
|---|---|
| **1. Docker** | |
| Two Dockerfiles, multi-stage, non-root, health checks | [frontend/Dockerfile](frontend/Dockerfile), [backend/Dockerfile](backend/Dockerfile) |
| `.dockerignore`, no secrets in images | `frontend/.dockerignore`, `backend/.dockerignore` |
| Run, ports, restart policy, logs, stats, stop/start/remove | `run-on-server.sh`, Assignment 1 |
| Container that exits unexpectedly | backend without settings, [troubleshooting](documentation/troubleshooting.md) |
| Push to a registry | `run-on-server.sh` (local registry), `scripts/deployment.sh push` (Docker Hub) |
| **2. Networking and storage** | |
| Custom network, DNS names, volume, persistence, DB not public | `run-on-server.sh`, Assignment 2, [docker-networking.md](documentation/docker-networking.md) |
| Bridge vs host, disconnect, DNS, early backend | [docker-networking.md](documentation/docker-networking.md) |
| **3. Compose** | |
| Four services, networks, volume, health checks, restart | [docker/docker-compose.yml](docker/docker-compose.yml) |
| `.env` and `.env.example` | [docker/.env.example](docker/.env.example) |
| Update the backend only | `scripts/deployment.sh update backend` |
| **4. NGINX** | |
| `/` and `/api/`, headers, logs, 502/503 pages | [nginx/nginx.conf](nginx/nginx.conf), [nginx/configurations/app.conf](nginx/configurations/app.conf), [nginx/html](nginx/html) |
| **5. HTTPS and security** | |
| Certificate, redirect, headers, limits, allowlist | [ssl-setup.md](documentation/ssl-setup.md) |
| Validate and roll back | [scripts/apply-nginx.sh](scripts/apply-nginx.sh) |
| **6. Failure simulation** | |
| Eight scenarios | [documentation/troubleshooting.md](documentation/troubleshooting.md), [docker/failures](docker/failures) |

## Dockerfiles

- **Two stages.** The first stage builds (installs packages, builds the page). The second stage copies only
  the result, so build tools and sources do not ship.
- **Alpine base images** keep the size small.
- **Non-root:** the frontend runs as `node`, the backend as `app`.
- **Health checks:** the backend is healthy only if it can reach the database.
- **Secrets** are passed at run time as environment variables, never written into an image.

## Commands I use

| Task | Command |
|---|---|
| Start, stop, recreate | `docker compose -f docker/docker-compose.yml up -d` / `down` / `up -d --force-recreate` |
| State and health | `docker compose -f docker/docker-compose.yml ps -a` |
| Logs | `docker compose -f docker/docker-compose.yml logs --tail 50 backend` |
| Why did it exit | `docker inspect -f '{{.State.ExitCode}} {{.State.OOMKilled}} {{.RestartCount}}' <container>` |
| Resource use | `docker stats --no-stream` |
| Networks and DNS | `docker network inspect <net>`, `docker exec <container> getent hosts postgres` |
| Volumes | `docker volume ls`, `docker inspect -f '{{json .Mounts}}' <container>` |
| NGINX config test | `docker compose -f docker/docker-compose.yml exec nginx nginx -t` |

`docker compose down` keeps the database. `down -v` deletes it.

## Issues found while testing, and how they were fixed

| Problem | Cause | Fix |
|---|---|---|
| Some bad input gave a 500 error or was accepted | input not checked properly | validate in `read_text()`, return 400 |
| A fake `Host` header redirected to another site | redirect used `$host` | redirect to the fixed name |
| Backend did not exit when settings were missing | gunicorn kept restarting its worker | start gunicorn with `--preload` |
| Backend unhealthy after making a new `.env` | the volume still had the old password | keep the old password, change it inside PostgreSQL, or (lab only) `down -v` |

## Evidence and screenshots

`run-on-server.sh` writes the real output of every step to `evidence/server-results/`.
Screenshots go in [screenshots/](screenshots/); each folder has a checklist of what to capture.

## Security

`.env`, keys and certificates are in `.gitignore`. Only `.env.example` is committed.
