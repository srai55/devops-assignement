#!/usr/bin/env bash
# Assignments 4 and 5 on Ubuntu. Run linux/setup-users.sh first. Usage: sudo ./setup-nginx.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run with sudo" >&2; exit 1; }
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(dirname "$HERE")
id companyapp &>/dev/null || { echo "Run linux/setup-users.sh first" >&2; exit 1; }
command -v nginx >/dev/null || { apt-get update -qq; apt-get install -y -qq nginx openssl curl; }

# Backends (localhost only)
install -m 640 -o root -g developers "$ROOT/app/server.py" /opt/company-app/app/server.py
setfacl -m g:companyapp:r,g:devops:rw /opt/company-app/app/server.py
install -m 644 "$ROOT"/app/company-*.service /etc/systemd/system/

# Self-signed certificate (created on the server, never committed)
install -d -m 700 /etc/nginx/ssl
if [[ ! -f /etc/nginx/ssl/app.company.local.key ]]; then
  (umask 077; openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
    -keyout /etc/nginx/ssl/app.company.local.key \
    -out /etc/nginx/ssl/app.company.local.crt \
    -subj "/CN=app.company.local" -addext "subjectAltName=DNS:app.company.local")
fi

install -D -m 644 "$HERE/configurations/50x.html" /var/www/company-app/errors/50x.html
install -D -m 644 "$HERE/configurations/security-headers.conf" /etc/nginx/snippets/company-security-headers.conf
install -m 644 "$HERE/configurations/company-app.conf" /etc/nginx/sites-available/company-app.conf
ln -sfn /etc/nginx/sites-available/company-app.conf /etc/nginx/sites-enabled/company-app.conf
rm -f /etc/nginx/sites-enabled/default

# replace any old entry (e.g. one pointing at a wrong IP), so the name always resolves to this server
sed -i '/[[:space:]]app\.company\.local\([[:space:]]\|$\)/d' /etc/hosts
echo "127.0.0.1 app.company.local" >> /etc/hosts

nginx -t
if [[ -d /run/systemd/system ]]; then
  systemctl daemon-reload
  systemctl enable --now company-frontend company-api nginx
  systemctl reload nginx
else
  echo "systemd not found: start the backends and nginx by hand"
fi
echo "Test: curl -k https://app.company.local/api/hello"
