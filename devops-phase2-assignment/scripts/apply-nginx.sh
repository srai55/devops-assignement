#!/usr/bin/env bash
# Safely apply a new NGINX site config: back up, test, reload, check, roll back on failure.
#   bash scripts/apply-nginx.sh path/to/new-app.conf
# Exit code: 0 applied, 1 rejected and rolled back, 2 nothing was changed.
NEW=${1:?usage: apply-nginx.sh <new config file>}
# read the file BEFORE changing folder, so a relative path works
CONTENT=$(cat -- "$NEW") || { echo "Cannot read $NEW"; exit 2; }
[ -n "$CONTENT" ] || { echo "$NEW is empty"; exit 2; }
cd "$(dirname "$0")/.." || exit 2
LIVE=nginx/configurations/app.conf
BACKUP=$LIVE.$(date +%Y%m%d-%H%M%S)-$$.bak     # every backup is kept
H=app.company.test
dc() { docker compose -f docker/docker-compose.yml "$@"; }
status() { curl -ks --noproxy '*' -m 10 -o /dev/null -w '%{http_code}' --resolve $H:443:127.0.0.1 --resolve $H:80:127.0.0.1 "$1"; }
# the site is fine only if the redirect, the page and the API all answer
site_ok() {
  for _ in 1 2 3 4 5; do
    sleep 2
    [ "$(status http://$H/)" = 301 ] && [ "$(status https://$H/)" = 200 ] &&
      [ "$(status https://$H/api/ready)" = 200 ] && return 0
  done
  return 1
}

dc exec -T nginx nginx -v >/dev/null 2>&1 || { echo "NGINX is not running; nothing changed"; exit 2; }

restore() {
  [ "$applied" = 1 ] && return 0
  [ -f "$BACKUP" ] || return 0
  echo "FAILED: putting the old config back"
  cp "$BACKUP" "$LIVE"
  dc exec -T nginx nginx -t && dc exec -T nginx nginx -s reload
}
applied=0
cp "$LIVE" "$BACKUP" || exit 2
trap restore EXIT                 # also restores if the script is interrupted
trap 'exit 1' INT TERM
printf '%s\n' "$CONTENT" > "$LIVE"   # the running NGINX does not change until it is reloaded

if dc exec -T nginx nginx -t && dc exec -T nginx nginx -s reload && site_ok; then
  applied=1
  echo "APPLIED (old config saved as $BACKUP)"
else
  exit 1
fi
