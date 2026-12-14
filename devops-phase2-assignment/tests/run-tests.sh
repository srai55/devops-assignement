#!/usr/bin/env bash
# Checks a RUNNING application. Each test says PASS or FAIL; exit code 0 only if all pass.
#   sudo bash tests/run-tests.sh
# It does not stop or change any container. It only adds a few rows starting with "test-".
cd "$(dirname "$0")/.." || exit 1
docker info >/dev/null 2>&1 || { echo "Docker is not running, or run with sudo"; exit 1; }
[ -f docker/.env ] || { echo "Start the application first: bash scripts/deployment.sh up"; exit 1; }
set -a; . docker/.env; set +a

H=app.company.test
CERT=nginx/certs/$H.crt
LAN_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
FRONT=${DOCKERHUB_USER}/company-frontend:${APP_VERSION}
BACK=${DOCKERHUB_USER}/company-backend:${APP_VERSION}
TMP=$(mktemp -d); trap 'rm -rf "${TMP:?}"' EXIT
pass=0; fail=0

dc()   { docker compose -f docker/docker-compose.yml "$@"; }
# web <path> [curl options]: request through NGINX over HTTPS
web()  { local p=$1; shift; curl -ksS --noproxy '*' -m 15 --resolve $H:443:127.0.0.1 "$@" "https://$H$p"; }
code() { web "$@" -o /dev/null -w '%{http_code}'; }
is()   { [ "$1" = "$2" ] || { echo "got '$1', wanted '$2'"; return 1; }; }
# has <pattern>: read all input, print it, fail if the pattern is missing
has()  { local in; in=$(cat); printf '%s\n' "$in"; grep -qiE -- "$1" <<<"$in" || { echo "missing: $1"; return 1; }; }
# lacks <pattern>: fail if the pattern is there, or if there is nothing to check
lacks(){ local in; in=$(cat); [ -n "$in" ] || { echo "no output to check"; return 1; }
         if grep -qiE -- "$1" <<<"$in"; then printf '%s\nmust not contain: %s\n' "$in" "$1"; return 1; fi; }
# Note: "! command" is ignored by "set -e", so absent checks use lacks or "if".
# refused <pattern> <command...>: the command must fail AND fail for this reason
refused() { local want=$1 out; shift; if out=$("$@" 2>&1); then echo "succeeded but must fail: $out"; return 1; fi; has "$want" <<<"$out"; }
post() { code /api/messages -H 'Content-Type: application/json' --data-binary "$1"; }
cid()  { dc ps -q "$1"; }

section() { printf '\n== %s\n' "$1"; }
# t <description> <commands>
t() {
  local out=$TMP/out rc
  ( set -eo pipefail; eval "$2" ) >"$out" 2>&1; rc=$?
  if [ $rc -eq 0 ]; then pass=$((pass + 1)); echo "PASS  $1"
  else fail=$((fail + 1)); echo "FAIL  $1"; sed 's/^/        /' "$out" | tail -8; fi
}

section "Containers"
for s in nginx frontend backend postgres; do
  t "$s is running and healthy" "is \"\$(docker inspect -f '{{.State.Status}}/{{.State.Health.Status}}' \$(cid $s))\" running/healthy"
  t "$s restarts unless stopped" "is \"\$(docker inspect -f '{{.HostConfig.RestartPolicy.Name}}' \$(cid $s))\" unless-stopped"
  t "$s cannot gain new privileges" "docker inspect -f '{{.HostConfig.SecurityOpt}}' \$(cid $s) | has no-new-privileges"
done
t "frontend process is not root" "uid=\$(dc exec -T frontend id -u); [ \"\$uid\" -ne 0 ]"
t "backend process is not root" "uid=\$(dc exec -T backend id -u); [ \"\$uid\" -ne 0 ]"
t "NGINX config and certificate mounts are read-only" "docker inspect -f '{{range .Mounts}}{{.Destination}}={{.RW}} {{end}}' \$(cid nginx) | lacks '(nginx.conf|conf.d|errors|certs)=true'"
t "database data is on the named volume" "docker inspect -f '{{range .Mounts}}{{.Name}}:{{.Destination}}{{end}}' \$(cid postgres) | has 'company-app_pgdata:/var/lib/postgresql/data'"

section "Exposure and networks"
t "only NGINX publishes ports" "out=\$(dc ps --format '{{.Service}} {{.Ports}}'); is \"\$(grep -- '->' <<<\"\$out\" | awk '{print \$1}')\" nginx"
t "only ports 80 and 443 are published" "is \"\$(docker port \$(cid nginx) | awk -F/ '{print \$1}' | sort -un | xargs)\" '80 443'"
if [ -n "$LAN_IP" ]; then
  for p in 3000 5000 5432; do
    t "port $p is closed on the machine's network IP" "refused '(refused|timed out|failed to connect|couldn.t connect)' curl -sS --noproxy '*' -m 3 http://$LAN_IP:$p/"
  done
else echo "SKIP  closed ports (no network IP found)"; fi
t "database network has no route outside" "is \"\$(docker network inspect -f '{{.Internal}}' company-app_backnet)\" true"
t "only backend and postgres are on the database network" "is \"\$(docker network inspect -f '{{range .Containers}}{{.Name}} {{end}}' company-app_backnet | tr ' ' '\n' | grep . | sort | xargs)\" 'company-app-backend-1 company-app-postgres-1'"
t "frontend reaches backend by name" "dc exec -T frontend wget -qO- http://127.0.0.1:3000/backend-check | has '\"status\": *\"ok\"'"
t "frontend cannot even resolve the database" "refused 'bad address|not known|resolve' dc exec -T frontend wget -qO- -T 3 http://postgres:5432/"
t "NGINX cannot resolve the database" "refused 'bad address|not known|resolve' dc exec -T nginx wget -qO- -T 3 http://postgres:5432/"

section "API: normal use"
M=test-$(date +%s%N)
t "health says ok" "web /api/health | has '\"status\": *\"ok\"'"
t "ready says the database is connected" "web /api/ready | has '\"database\": *\"connected\"'"
t "a saved message returns 201" "is \"\$(post '{\"text\":\"$M\"}')\" 201"
t "the same message can be read back" "web /api/messages | has '$M'"
t "200 characters are accepted" "is \"\$(post \"{\\\"text\\\":\\\"\$(printf 'a%.0s' {1..200})\\\"}\")\" 201"
t "SQL in a message is stored as text" "is \"\$(post \"{\\\"text\\\":\\\"test-'); DROP TABLE messages;--\\\"}\")\" 201; web /api/messages | has 'DROP TABLE'; is \"\$(code /api/ready)\" 200"

section "API: bad input is refused, never a server error"
t "empty text gives 400"        "is \"\$(post '{\"text\":\"\"}')\" 400"
t "only spaces gives 400"       "is \"\$(post '{\"text\":\"   \"}')\" 400"
t "missing text gives 400"      "is \"\$(post '{}')\" 400"
t "201 characters gives 400"    "is \"\$(post \"{\\\"text\\\":\\\"\$(printf 'a%.0s' {1..201})\\\"}\")\" 400"
t "a number as text gives 400"  "is \"\$(post '{\"text\":123}')\" 400"
t "a list as body gives 400"    "is \"\$(post '[1,2]')\" 400"
t "a string as body gives 400"  "is \"\$(post '\"hello\"')\" 400"
t "broken JSON gives 400"       "is \"\$(post '{oops')\" 400"
t "a NUL character gives 400"   "is \"\$(post '{\"text\":\"a\\u0000b\"}')\" 400"
t "an invalid unicode character gives 400" "is \"\$(post '{\"text\":\"\\ud800\"}')\" 400"
t "very deeply nested JSON gives 400" "head -c 100000 /dev/zero | tr '\0' '[' >$TMP/deep; is \"\$(post @$TMP/deep)\" 400"
t "DELETE gives 405"            "is \"\$(code /api/messages -X DELETE)\" 405"
t "an unknown API path gives 404" "is \"\$(code /api/nope)\" 404"
t "an unknown page gives 404"   "is \"\$(code /nope)\" 404"
t "a 2 MB body gives 413"       "head -c 2000000 /dev/zero >$TMP/big; is \"\$(post @$TMP/big)\" 413"
t "a body under the limit is not refused by size" "head -c 900000 /dev/zero >$TMP/mid; is \"\$(post @$TMP/mid)\" 400"

section "HTTPS"
t "the certificate is valid for the name (checked, not skipped)" "curl -sS --noproxy '*' --cacert $CERT --resolve $H:443:127.0.0.1 https://$H/api/health | has ok"
t "the certificate does not expire within 7 days" "openssl x509 -in $CERT -noout -checkend 604800"
t "TLS 1.2 works" "openssl s_client -connect 127.0.0.1:443 -servername $H -tls1_2 </dev/null 2>&1 | has 'Cipher is [A-Z]|Cipher *: *[A-Z]'"
t "TLS 1.1 is refused by the server" "refused 'alert protocol version' openssl s_client -connect 127.0.0.1:443 -servername $H -tls1_1 -cipher 'DEFAULT@SECLEVEL=0' </dev/null"
t "HTTP redirects with 301 to HTTPS" "curl -sSI --noproxy '*' http://127.0.0.1/api/health | tr -d '\r' >$TMP/h; has '^HTTP/1.1 301' <$TMP/h; has '^Location: https://$H/api/health\$' <$TMP/h"
t "a fake Host header cannot redirect elsewhere" "curl -sSI --noproxy '*' -H 'Host: evil.example' http://127.0.0.1/ >$TMP/h; has ' 301' <$TMP/h; lacks 'evil.example' <$TMP/h"
for path in / /api/health /api/nope /nope; do
  t "security headers are present on $path" "web $path -D - -o /dev/null >$TMP/h; for x in strict-transport-security x-content-type-options x-frame-options referrer-policy content-security-policy; do grep -qi \"^\$x:\" $TMP/h || { echo \"missing \$x\"; exit 1; }; done"
done
t "no version number in the Server header or error pages" "head -c 2000000 /dev/zero >$TMP/big; { web / -D - -o /dev/null; web /api/messages --data-binary @$TMP/big -D -; } >$TMP/h; has 'Server: nginx' <$TMP/h; lacks 'nginx/[0-9]' <$TMP/h"

section "IP allowlist"
OUTSIDE="dc exec -T frontend wget -qO- --no-check-certificate"
t "admin works from this machine" "is \"\$(code /api/admin/status)\" 200"
t "admin is 403 from another IP" "refused '403 Forbidden' $OUTSIDE https://nginx/api/admin/status"
t "a fake X-Forwarded-For does not get in" "refused '403 Forbidden' $OUTSIDE --header 'X-Forwarded-For: 127.0.0.1' --header 'X-Real-IP: 127.0.0.1' https://nginx/api/admin/status"
for path in //api//admin/status /api/%61dmin/status /api/x/../admin/status; do
  t "the allowlist also covers $path" "refused '403 Forbidden' $OUTSIDE 'https://nginx$path'"
done

section "Proxy headers and logs"
t "the backend receives the real client IP" "web /api/whoami | has '\"X-Real-IP\": *\"172.28.0.1\"'"
t "a client cannot fake X-Real-IP" "web /api/whoami -H 'X-Real-IP: 9.9.9.9' | has '\"X-Real-IP\": *\"172.28.0.1\"'"
t "the backend is told the request was HTTPS" "web /api/whoami | has '\"X-Forwarded-Proto\": *\"https\"'"
t "a request appears in the access log" "web '/api/health?mark=$M' >/dev/null; sleep 1; dc exec -T nginx cat /var/log/nginx/app/access.log | has 'mark=$M'"

section "Secrets"
for img in "$FRONT" "$BACK"; do
  t "no password in the settings or history of $img" "{ docker inspect -f '{{.Config.Env}}' $img; docker history --no-trunc $img; } >$TMP/meta; if grep -qF -- \"\$POSTGRES_PASSWORD\" $TMP/meta; then echo 'password found'; exit 1; fi"
  t "no .env or private key inside $img" "c=\$(docker create $img); docker export \$c >$TMP/fs.tar; docker rm \$c >/dev/null; tar -tf $TMP/fs.tar >$TMP/list; grep -q '^app/' $TMP/list; if grep -E '^app/.*(\.env|\.key|\.pem)\$' $TMP/list; then exit 1; fi; if grep -qaF -- \"\$POSTGRES_PASSWORD\" $TMP/fs.tar; then echo 'password found'; exit 1; fi"
done

echo
echo "RESULT: $pass passed, $fail failed"
[ $fail -eq 0 ]
