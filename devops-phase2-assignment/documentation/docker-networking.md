# Docker networking and volumes

## Bridge and host networking

| | Bridge (used here) | Host |
|---|---|---|
| IP address | container has its own | uses the machine's |
| Ports | reachable from outside only if published (`-p`) | every listening port is open on the machine |
| Names | containers find each other by name (on a custom network) | no Docker DNS names |
| Use | normal applications | rare: very high network load or host-level tools |

The default `bridge` network has no name lookup. A network you create does.

## Docker DNS

Each container on a custom network asks `127.0.0.11`. It answers for container names, service names and
aliases, only for containers that share a network with the asker.

```bash
docker exec <backend-container> python -c "import socket; print(socket.gethostbyname('postgres'))"
docker network inspect company-app_backnet
```

## Disconnecting a container

`docker network disconnect <net> <container>` removes its interface and its name from that network. The
container keeps running, but others can no longer resolve or reach it. In this project the backend then
answers 503 (no database) or NGINX answers 502 (no backend). Reconnect with
`docker network connect --alias <service> <net> <container>`, or recreate it with Compose.

## Backend starts before PostgreSQL

A started container is not the same as a ready database. Two protections:

1. Compose waits: `depends_on: condition: service_healthy`, using `pg_isready`.
2. The app copes: it connects per request and returns 503 until the database answers. It does not crash.

`depends_on` only controls start order. It does nothing if the database stops later, so both are needed.

## Volumes and persistence

A container's own filesystem is deleted with the container. A named volume is stored by Docker outside the
container (`/var/lib/docker/volumes/`). The new PostgreSQL container mounts the same volume at
`/var/lib/postgresql/data`, so the data is still there.

- `docker rm` or `compose down` keeps the volume. `compose down -v` or `docker volume rm` deletes it.
- The volume is not a backup.
- `POSTGRES_PASSWORD` is used only when the volume is empty. Changing it later does not change the database.

## Keeping the database private

PostgreSQL has no `ports:` entry and sits on `backnet`, which is `internal: true`.
