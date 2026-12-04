#!/usr/bin/env bash
# Safe change with automatic rollback. Usage: sudo ./apply-config.sh <new_site_config>
set -euo pipefail
NEW=${1:-}
LIVE=${LIVE:-/etc/nginx/sites-available/company-app.conf}
[[ -f $NEW ]] || { echo "Usage: $0 <new_site_config>" >&2; exit 2; }

BACKUP="$LIVE.bak.$(date +%F_%H%M%S)"
cp -p "$LIVE" "$BACKUP"
rollback() { echo "$1 -> rolling back to $BACKUP" >&2; cp -p "$BACKUP" "$LIVE"; nginx -t -q && nginx -s reload; exit 1; }

cp "$NEW" "$LIVE"
nginx -t || rollback "Config test failed"
nginx -s reload || rollback "Reload failed"
sleep 2
code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 5 --resolve app.company.local:443:127.0.0.1 https://app.company.local/api/health || true)
[[ $code == 200 ]] || rollback "Health check returned $code"
echo "Applied successfully. Previous config kept at $BACKUP"
