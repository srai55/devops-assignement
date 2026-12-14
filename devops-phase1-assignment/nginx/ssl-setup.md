# HTTPS, hardening, safe changes

## Install
```bash
sudo ./linux/setup-users.sh
sudo ./nginx/setup-nginx.sh
```
The script creates the certificate on the server with `openssl req -x509 ...`. The private key stays in `/etc/nginx/ssl` and is never committed.
A self-signed certificate encrypts traffic but nobody vouches for it, so browsers warn and `curl` needs `-k`.

| Requirement | Setting |
|---|---|
| Redirect to HTTPS | `return 301 https://app.company.local$request_uri;` |
| Hide version | `server_tokens off;` |
| Body size and timeouts | `client_max_body_size`, `client_body_timeout`, `client_header_timeout`, `proxy_*_timeout` |
| IP allowlist | `location /api/admin { allow ...; deny all; }` |
| Security headers | `snippets/company-security-headers.conf` |
| Start after reboot | `sudo systemctl enable nginx company-frontend company-api` |

HSTS is included, but browsers ignore it while the certificate is not trusted. Behind a load balancer the allowlist would see the balancer's IP, so `real_ip` settings would be needed.

## Keep backend ports private
The apps bind to 127.0.0.1 only. Add a firewall as a second layer, allowing SSH **first**:
```bash
sudo ufw allow 22/tcp
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw default deny incoming
sudo ufw enable
sudo ufw status verbose
```

## Validate and roll back
```bash
sudo nginx -t                    # syntax and file check
sudo nginx -T | less             # full effective config
sudo ./nginx/apply-config.sh new.conf
```
`apply-config.sh` saves the old file, installs the new one, runs `nginx -t`, reloads, health-checks, and restores the old file if any step fails.
Use `reload`, not `restart`: a bad reload leaves the old workers serving traffic.
