# HTTPS and security

## Certificate (self-signed, lab only)

`scripts/deployment.sh` makes it if it is missing:

```bash
openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
  -keyout nginx/certs/app.company.test.key -out nginx/certs/app.company.test.crt \
  -subj "/CN=app.company.test" -addext "subjectAltName=DNS:app.company.test"
```

The folder is mounted read-only into NGINX. The key is mode 600, is in `.gitignore`, and is in no image.

**Browser warning:** expected. The connection is encrypted, but no trusted authority signed the certificate.
In production use a real certificate, for example from Let's Encrypt. Test with `curl -k`.

## Settings

| Setting | Value | Why |
|---|---|---|
| Redirect | port 80 returns 301 to `https://app.company.test` | nobody stays on plain HTTP; a fake `Host` header cannot redirect elsewhere |
| `ssl_protocols` | TLSv1.2 TLSv1.3 | no old versions |
| `server_tokens` | off | hides the NGINX version |
| `client_max_body_size` | 1m | large uploads get 413 |
| Timeouts | 5s to 30s | slow or stuck connections are closed |
| Headers | HSTS, nosniff, X-Frame-Options, Referrer-Policy, CSP | browser protections |
| `/api/admin` | allow 127.0.0.1 and 172.28.0.1, deny all | 403 for everyone else |

`172.28.0.1` is the Docker host as NGINX sees it. On Docker Desktop the source address can be different:
check the access log and edit `nginx/configurations/snippets/allowlist.inc`.

## Safe change and rollback

```bash
bash scripts/apply-nginx.sh new-app.conf
```

It backs up the live file, copies the new one, runs `nginx -t`, reloads and checks the redirect, the page
and the API. If any step fails, or the script is interrupted, it restores the backup. A running NGINX keeps the old settings until a successful reload, so test
before any restart: a restart with a bad config or key will not come back up.

## After changing the certificate

```bash
docker compose -f docker/docker-compose.yml exec nginx nginx -t && \
docker compose -f docker/docker-compose.yml exec nginx nginx -s reload
```
