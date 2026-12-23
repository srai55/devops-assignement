# Troubleshooting

`run-on-server.sh` creates each failure, investigates it and fixes it, and each step is marked PASS or FAIL. Real output is saved in
`evidence/server-results/10-...17-*.txt`.

In the commands below, `dc` means `docker compose -f docker/docker-compose.yml`.

Always in this order: **state** (`dc ps -a`) → **logs** (`dc logs`) → **network and config** → fix → **verify**.

## 1. Frontend container is stopped

- **What happened:** `dc stop frontend`.
- **Symptoms:** the page returns 502; the API still works.
- **Investigation:** `dc ps -a` shows `Exited`; `dc logs frontend`; `dc logs nginx`.
- **Root cause:** nothing is running behind the name `frontend`.
- **Resolution:** `dc start frontend`. A manual stop is not undone by `restart: unless-stopped`.
- **Verification:** `/` returns 200.

## 2. Backend returns 502

- **What happened:** NGINX was pointed at port 5001.
- **Symptoms:** 502 on `/api/`, although the backend container is healthy.
- **Investigation:** NGINX error log shows `connect() failed (111: Connection refused)` and the upstream port.
- **Root cause:** proxy port does not match the port the app listens on.
- **Resolution:** set port 5000 again, `nginx -t`, reload.
- **Verification:** `/api/health` returns 200.

## 3. Database data disappears

- **What happened:** PostgreSQL was recreated with a different volume.
- **Symptoms:** the app works but the list of records is empty. No error.
- **Investigation:** `docker inspect` on the container's mounts; `docker volume ls` shows the old volume still exists.
- **Root cause:** the data is in `company-app_pgdata`, but the container mounted another volume.
- **Resolution:** recreate with the correct Compose file.
- **Verification:** the old record is back.

## 4. NGINX cannot resolve the backend

- **What happened:** the backend was disconnected from `frontnet`.
- **Symptoms:** 502; error log shows `backend could not be resolved (3: Host not found)`.
- **Investigation:** `docker network inspect company-app_frontnet` does not list the backend.
- **Root cause:** containers only resolve names on a shared network.
- **Resolution:** `dc up -d --no-deps --force-recreate backend`.
- **Verification:** `/api/health` returns 200.

## 5. Application cannot connect to the database

- **What happened:** the backend got a wrong password.
- **Symptoms:** `/api/ready` returns 503; the backend becomes unhealthy.
- **Investigation:** PostgreSQL is healthy and the name `postgres` resolves, so it is not the network or
  readiness. Backend log: `password authentication failed for user "appuser"`.
- **Root cause:** credentials. Check the other two in the same way: DNS (network), `pg_isready` (readiness).
- **Resolution:** recreate the backend with the right `.env` values.
- **Verification:** `/api/ready` returns 200.

## 6. Container keeps restarting

- **What happened:** `DB_PASSWORD` was empty.
- **Symptoms:** status `Restarting (1)`, restart count goes up.
- **Investigation:** `docker inspect` for exit code, restart count and `OOMKilled`; `dc logs backend`.
- **Root cause:** the app stops with `FATAL: missing environment variable(s)`, and the restart policy starts it again.
- **Resolution:** give the variable and recreate.
- **Verification:** `/api/ready` returns 200.
- **Also know:** exit 137 with `OOMKilled=true` means the memory limit was too small.

## 7. Application is not reachable from outside

- **What happened:** ports were published on `127.0.0.1` only.
- **Symptoms:** works on the server, `Connection refused` on the server's network IP.
- **Investigation:** `docker port <nginx>` and `ss -ltn` show `127.0.0.1:443`.
- **Root cause:** the port is bound to the loopback address.
- **Resolution:** publish `443:443` (all addresses) and recreate NGINX.
- **Verification:** the server IP answers.
- **Also check:** EC2 security group and the host firewall. Docker's published ports can bypass `ufw` rules.

## 8. HTTPS stops working

- **What happened:** the key file was replaced, then NGINX restarted.
- **Symptoms:** NGINX status is `Restarting`; nothing answers on 80 or 443.
- **Investigation:** `dc logs nginx` shows `key values mismatch`.
- **Root cause:** the key does not belong to the certificate.
- **Resolution:** restore the matching key, start NGINX.
- **Verification:** `/api/ready` returns 200 over HTTPS.
- **Other causes:** wrong path (`cannot load certificate`), file permissions, expired certificate
  (`openssl x509 -noout -dates`).

## Other challenges in the assignment

| Problem | How to find it | Fix |
|---|---|---|
| Container exits after starting | `docker ps -a`, `docker logs`, exit code | give the missing setting |
| Database running, backend cannot connect | DNS, network, password, backend log | see 5 |
| Backend starts before the database | backend log, health status | `service_healthy` and the app returns 503 until ready |
| Frontend exits unexpectedly | `dc logs frontend`, exit code | read the error; check memory and command |
| Healthy container, app not responding | health check tests too little; call the real URL | make the check test what matters (`/api/ready`) |
| Update only the backend | | `dc up -d --no-deps --build backend` |
| API fails, frontend works | NGINX `location /api/`, backend log, database | see 2, 4, 5 |
| NGINX starts before the backend | | health-based `depends_on`; names are looked up per request |
| Backend recreated with a new IP | | `resolver 127.0.0.11 valid=10s` plus a variable in `proxy_pass` |
| Works inside the container, not outside | is the port published, is the app on `0.0.0.0` | publish through NGINX |
| NGINX restarts in a loop | `dc logs nginx` gives file and line | fix or restore the config |
| Backend down, NGINX running | 502 page, error log | start the backend |
| Config change broke the site | `nginx -t` | `scripts/apply-nginx.sh` rolls back |
| Browser shows a certificate warning | click the padlock: issuer equals subject, so it is self-signed | expected in the lab: nobody trusted signed it. Continue past it, or trust `nginx/certs/app.company.test.crt` on your machine. In production use a real CA (Let's Encrypt). Check with `curl --cacert nginx/certs/app.company.test.crt https://app.company.test/` |
