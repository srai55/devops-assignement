# Architecture

## Services

| Service | Image | Port (inside) | Published? | Networks | Job |
|---|---|---|---|---|---|
| nginx | nginx:1.28-alpine | 80, 443 | yes | frontnet | HTTPS, routing, security |
| frontend | built from `frontend/` | 3000 | no | frontnet | serves the page |
| backend | built from `backend/` | 5000 | no | frontnet, backnet | API, talks to the database |
| postgres | postgres:16-alpine | 5432 | no | backnet | stores data in volume `pgdata` |

## A request, step by step

1. The browser connects to port 443. NGINX does the HTTPS part.
2. `/` goes to `frontend:3000`. `/api/...` goes to `backend:5000`.
3. NGINX asks Docker DNS (127.0.0.11) for the IP behind the name.
4. The backend asks Docker DNS for `postgres` and connects with the password from its environment.

## Deployment flow

`deployment.sh up` creates `.env` and the certificate if missing, builds the images, starts PostgreSQL,
waits until it is healthy, starts the backend, then NGINX once frontend and backend are healthy.

## Why it is designed this way

- **One entry point:** fewer open ports, and HTTPS and security are set in one place.
- **Two networks:** even if NGINX or the frontend is broken into, it cannot reach the database directly.
- **Names, not IPs:** a recreated container can get a new IP.
- **Volume:** containers are disposable, data is not.

## Limits of this lab

One server and one database: no high availability and no database backups. The certificate is self-signed.
Passwords in environment variables are visible to anyone who can run `docker inspect`; production
would use a secrets manager.
