#!/usr/bin/env bash
# Change the NGINX config safely: test it, and go back to the old one if anything fails.
# Usage: sudo ./apply-config.sh <new_site_config>
NEW=$1
LIVE=${LIVE:-/etc/nginx/sites-available/company-app.conf}
[ -f "$NEW" ] || { echo "Usage: $0 <new_site_config>"; exit 2; }

# keep a copy of the working config
BACKUP=$LIVE.bak.$(date +%F_%H%M%S)
cp -p "$LIVE" "$BACKUP"

rollback() {
  echo "$1 -> going back to $BACKUP"
  cp -p "$BACKUP" "$LIVE"
  nginx -t -q && nginx -s reload
  exit 1
}

cp "$NEW" "$LIVE"
nginx -t           || rollback "Config test failed"
nginx -s reload    || rollback "Reload failed"

# does the site still answer?
sleep 2
code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 5 \
  --resolve app.company.local:443:127.0.0.1 https://app.company.local/api/health)
[ "$code" = 200 ] || rollback "Health check returned $code"

echo "Applied. The previous config is kept at $BACKUP"
