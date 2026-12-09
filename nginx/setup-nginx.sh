#!/usr/bin/env bash
# Assignments 4 and 5: backends + NGINX with HTTPS. Run linux/setup-users.sh first.
# Usage: sudo ./setup-nginx.sh
set -e
[ "$EUID" -eq 0 ] || { echo "Run with sudo"; exit 1; }
id companyapp &>/dev/null || { echo "Run linux/setup-users.sh first"; exit 1; }

HERE=$(cd "$(dirname "$0")" && pwd)     # the nginx/ folder
ROOT=$(dirname "$HERE")                 # the repo
CONF=$HERE/configurations

command -v nginx >/dev/null || { apt-get update -qq; apt-get install -y -qq nginx openssl curl; }

# ---- 1. The two backends (they only listen on 127.0.0.1) ----
# install = copy a file and set its owner and mode in one go
install -m 640 -o root -g developers $ROOT/app/server.py /opt/company-app/app/server.py
setfacl -m g:companyapp:r,g:devops:rw /opt/company-app/app/server.py
# the service files make systemd run and restart the backends
install -m 644 $ROOT/app/company-*.service /etc/systemd/system/

# ---- 2. Self-signed certificate (made on the server, never committed to git) ----
install -d -m 700 /etc/nginx/ssl
if [ ! -f /etc/nginx/ssl/app.company.local.key ]; then
  # openssl: -x509 self-signed certificate, -nodes no password on the key, -days 365 valid one year,
  # -subj the name, -addext the subject alternative name browsers check
  openssl req -x509 -nodes -newkey rsa:2048 -days 365 \
    -keyout /etc/nginx/ssl/app.company.local.key \
    -out /etc/nginx/ssl/app.company.local.crt \
    -subj "/CN=app.company.local" -addext "subjectAltName=DNS:app.company.local"
  chmod 600 /etc/nginx/ssl/app.company.local.key     # only root may read the private key
fi

# ---- 3. NGINX config ----
install -D -m 644 $CONF/50x.html /var/www/company-app/errors/50x.html
install -D -m 644 $CONF/security-headers.conf /etc/nginx/snippets/company-security-headers.conf
install -m 644 $CONF/company-app.conf /etc/nginx/sites-available/company-app.conf
# sites-enabled holds links to the sites NGINX should actually use
ln -sfn /etc/nginx/sites-available/company-app.conf /etc/nginx/sites-enabled/company-app.conf
rm -f /etc/nginx/sites-enabled/default     # remove NGINX's welcome page site

# ---- 4. Make the name point at this server (replace any old, wrong entry) ----
# sed -i '/pattern/d' deletes every line that matches the pattern
sed -i '/[[:space:]]app\.company\.local\([[:space:]]\|$\)/d' /etc/hosts
echo "127.0.0.1 app.company.local" >> /etc/hosts

# ---- 5. Test the config, then start everything (and on every reboot) ----
nginx -t        # test the config; stops the script (set -e) if there is a mistake
if [ -d /run/systemd/system ]; then
  systemctl daemon-reload
  # enable = start at boot, --now = also start right now
  systemctl enable --now company-frontend company-api nginx
  systemctl reload nginx     # apply the config without dropping connections
else
  echo "No systemd here: start the backends and nginx by hand"
fi
echo "Try: curl -k https://app.company.local/api/hello"
