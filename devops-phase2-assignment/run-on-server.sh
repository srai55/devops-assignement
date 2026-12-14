#!/usr/bin/env bash
# Runs all six assignments on a LAB machine and saves the output of every step.
#
#   sudo bash run-on-server.sh           runs everything, then says "All steps passed"
#   sudo bash run-on-server.sh --yes     do not ask before deleting the old database volume
#   sudo bash run-on-server.sh --step    explains each step, waits for Enter, then shows the output
#
# It needs Docker Engine + the Compose plugin, curl and openssl, and ports 80 and 443 free.
# It breaks things on purpose (and fixes them). Its own containers and volumes are removed at
# the start, so do not run it where that data matters. Output goes to evidence/server-results/.
cd "$(dirname "$0")" || exit 1
STEP_MODE=0; YES=0
for arg in "$@"; do
  case $arg in
    --step) STEP_MODE=1 ;;
    --yes)  YES=1 ;;
    *) echo "usage: run-on-server.sh [--step] [--yes]"; exit 2 ;;
  esac
done

# ---------- checks before touching anything ----------
# only one copy may run: two runs at once would break each other's containers
exec 9>/tmp/company-app-lab.lock
flock -n 9 || { echo "Another run-on-server.sh is already running"; exit 1; }
for c in docker curl openssl ss; do command -v $c >/dev/null || { echo "Please install: $c"; exit 1; }; done
docker info >/dev/null 2>&1 || { echo "Docker is not running, or run with sudo"; exit 1; }
v=$(docker compose version --short 2>/dev/null) || { echo "Install the Docker Compose plugin"; exit 1; }
[ "$(printf '%s\n' 2.24.4 "${v#v}" | sort -V | head -1)" = 2.24.4 ] || { echo "Docker Compose 2.24.4 or newer is needed (found $v)"; exit 1; }
if [ $YES -eq 0 ] && docker volume inspect company-app_pgdata >/dev/null 2>&1; then
  read -r -p "This DELETES the company-app database volume. Type yes to continue: " answer
  [ "$answer" = yes ] || { echo "Nothing changed."; exit 1; }
fi

export OUT=evidence/server-results
export HOSTNAME_APP=app.company.test
export KEY=nginx/certs/app.company.test.key
export CONF=nginx/configurations/app.conf
export MARK=run$(date +%s)          # unique, so old data or old log lines cannot pass a check
mkdir -p "$OUT"
# nothing is deleted: results of the last run are moved into their own dated folder
if ls "$OUT"/*.txt >/dev/null 2>&1; then
  old="$OUT/previous-$(date +%Y%m%d-%H%M%S)-$$"
  mkdir "$old" && mv "$OUT"/*.txt "$old"/
fi
TMPD=$(mktemp -d); export TMPD
steps=0; problems=0

# ---- helpers used inside the steps ----
dc()   { docker compose -f docker/docker-compose.yml "$@"; }
# http <path> [curl options]: call the site through NGINX
http() { local p=$1; shift; curl -ksS --noproxy '*' -m 15 --resolve $HOSTNAME_APP:443:127.0.0.1 "$@" "https://$HOSTNAME_APP$p"; }
# expect <code> <path>: wait up to 40 seconds for that HTTP status
expect() {
  local got
  for _ in $(seq 40); do
    got=$(http "$2" -o /dev/null -w '%{http_code}' 2>/dev/null) || true
    [ "$got" = "$1" ] && { echo "HTTP $got from $2 (expected)"; return 0; }
    sleep 1
  done
  echo "HTTP $got from $2, expected $1"; return 1
}
# wait_health <container> <status>
wait_health() {
  for _ in $(seq 60); do
    [ "$(docker inspect -f '{{.State.Health.Status}}' "$1" 2>/dev/null)" = "$2" ] && { echo "$1 is $2"; return 0; }
    sleep 1
  done
  echo "$1 did not become $2"; return 1
}
# wait_url <url>: wait up to 40 seconds for a successful answer
wait_url() {
  for _ in $(seq 40); do curl -sf --noproxy '*' -m 5 "$1" >/dev/null 2>&1 && return 0; sleep 1; done
  echo "$1 did not answer"; return 1
}
# wait_restarts <container>: wait until Docker has restarted it at least twice
wait_restarts() {
  for _ in $(seq 60); do
    [ "$(docker inspect -f '{{.RestartCount}}' "$1" 2>/dev/null || echo 0)" -ge 2 ] && return 0
    sleep 1
  done
  echo "$1 is not restarting"; return 1
}
# has <pattern>: print the input and fail if the pattern is missing
has() { local in; in=$(cat); printf '%s\n' "$in"; grep -qE -- "$1" <<<"$in" || { echo "missing: $1"; return 1; }; }
# refused <pattern> <command...>: the command must fail AND fail for this reason
refused() { local want=$1 out; shift; if out=$("$@" 2>&1); then echo "succeeded but must fail: $out"; return 1; fi; has "$want" <<<"$out"; }
# lacks <pattern>: fail if the pattern is there, or if there is nothing to check
lacks() { local in; in=$(cat); printf '%s\n' "$in"; [ -n "$in" ] && ! grep -qE -- "$1" <<<"$in"; }
export -f dc http expect wait_health wait_url wait_restarts has lacks refused

# title <file> <heading>
title() { FILE=$1; printf '\n\033[1m######## %s\033[0m\n' "$2"; echo "### $2" >> "$OUT/$FILE"; }

# step <what it proves> <commands>: every command must succeed, or the step is a FAIL
step() {
  steps=$((steps + 1))
  echo
  printf '\033[36m-- %s\033[0m\n' "$1"
  if [ $STEP_MODE -eq 1 ]; then
    printf '\033[33m$ %s\033[0m\n' "$2"
    read -r -p "   press Enter to run it... " _
  fi
  printf '\n# %s\n$ %s\n' "$1" "$2" >> "$OUT/$FILE"
  bash -e -o pipefail -c "$2" 2>&1 | tee -a "$OUT/$FILE"
  local code=${PIPESTATUS[0]} result=PASS
  if [ $code -ne 0 ]; then result=FAIL; problems=$((problems + 1)); echo "   FAILED (exit $code), see $OUT/$FILE"; fi
  echo "result=$result exit=$code" >> "$OUT/$FILE"
  echo "$result  $FILE  $1" >> "$OUT/summary.txt"
}

cleanup() {
  docker rm -f a1-frontend a1-backend a1-crash a2-frontend a2-backend a2-postgres a6-oom registry-lab >/dev/null 2>&1
  docker network rm a2-net >/dev/null 2>&1
  docker volume rm a2-pgdata >/dev/null 2>&1
  # switch maintenance mode off by renaming the flag file (nothing is deleted)
  [ ! -f nginx/configurations/maintenance.on ] || mv -f nginx/configurations/maintenance.on nginx/configurations/maintenance.off
}
# Put everything back, even if the script is stopped in the middle of a failure test
restore() {
  local broken=0
  [ -f "$TMPD/app.conf" ] && ! cmp -s "$TMPD/app.conf" $CONF && { cat "$TMPD/app.conf" > $CONF; broken=1; }
  [ -f "$TMPD/key" ] && ! cmp -s "$TMPD/key" $KEY && { cat "$TMPD/key" > $KEY; broken=1; }
  cleanup
  if [ $broken -eq 1 ] || [ "${finished:-0}" -ne 1 ]; then
    echo "Restoring the normal application..."
    dc up -d >/dev/null 2>&1 && dc restart nginx >/dev/null 2>&1
  fi
  rm -rf "${TMPD:?}"
}

# ---------- setup ----------
cleanup
# remove the old lab containers and volumes first (also works if docker/.env has been lost)
docker ps -aq --filter label=com.docker.compose.project=company-app | xargs -r docker rm -f >/dev/null
docker volume ls -q --filter label=com.docker.compose.project=company-app | xargs -r docker volume rm >/dev/null
bash scripts/deployment.sh prepare || exit 1
if ss -ltn | grep -qE ':(80|443)\s'; then
  echo "Port 80 or 443 is already in use. If it is the Phase 1 lab: sudo systemctl stop nginx"
  exit 1
fi
cp $CONF "$TMPD/app.conf"; cp $KEY "$TMPD/key"; chmod 600 "$TMPD/key"
trap restore EXIT
trap 'exit 130' INT TERM
set -a; . docker/.env; set +a
export FRONT=${DOCKERHUB_USER}/company-frontend:${APP_VERSION}
export BACK=${DOCKERHUB_USER}/company-backend:${APP_VERSION}

title 00-environment.txt "Environment"
step "Which machine and which versions" "date; grep PRETTY_NAME /etc/os-release; uname -r; docker version --format 'Docker {{.Server.Version}}'; docker compose version"

# ---------- Assignment 1 ----------
title 01-docker.txt "Assignment 1: Docker images and containers"
step "Both images build (multi-stage)" "docker build -q -t $FRONT frontend; docker build -q -t $BACK backend"
step "Image sizes" "docker images --format '{{.Repository}}:{{.Tag}}  {{.Size}}' | has company-"
step "Challenge: a backend without its settings exits" "docker run -d --name a1-crash $BACK >/dev/null; sleep 5; docker ps -a --filter name=a1-crash --format '{{.Names}}: {{.Status}}' | has 'Exited \(1\)'"
step "Investigate: the log and exit code give the reason" "docker logs a1-crash 2>&1 | has 'FATAL: missing environment variable'; docker inspect -f 'exit code={{.State.ExitCode}}' a1-crash | has 'exit code=1'"
step "Fix: with settings, a port and a restart policy it runs" "docker rm -f a1-crash >/dev/null; docker run -d --name a1-backend -p 127.0.0.1:15000:5000 --restart unless-stopped -e DB_HOST=db -e DB_NAME=x -e DB_USER=x -e DB_PASSWORD=x $BACK >/dev/null; wait_url http://127.0.0.1:15000/api/health; curl -sS --noproxy '*' http://127.0.0.1:15000/api/health | has '\"ok\"'"
step "The frontend runs on its own and is healthy" "docker run -d --name a1-frontend -p 127.0.0.1:13000:3000 --restart unless-stopped $FRONT >/dev/null; wait_health a1-frontend healthy; curl -sS --noproxy '*' http://127.0.0.1:13000/health | has ok"
step "Neither app runs as root" "for c in a1-frontend a1-backend; do docker exec \$c id; [ \$(docker exec \$c id -u) -ne 0 ]; done"
step "Status, logs, resource use" "docker ps --filter name=a1- --format '{{.Names}}  {{.Status}}  {{.Ports}}'; docker logs --tail 3 a1-frontend; docker stats --no-stream a1-frontend a1-backend"
step "Stop, start, restart, remove" "docker stop a1-frontend; [ \$(docker inspect -f '{{.State.Status}}' a1-frontend) = exited ]; docker start a1-frontend; wait_url http://127.0.0.1:13000/health; docker restart a1-frontend; wait_url http://127.0.0.1:13000/health; docker rm -f a1-frontend a1-backend; [ -z \"\$(docker ps -aq --filter name=a1-)\" ]"
step "Images push to a registry (local practice registry; Docker Hub: deployment.sh push)" "docker run -d --name registry-lab -p 127.0.0.1:5001:5000 registry:2 >/dev/null; wait_url http://127.0.0.1:5001/v2/; for i in $FRONT $BACK; do n=127.0.0.1:5001/\${i#*/}; docker tag \$i \$n; docker push -q \$n; done; curl -sS --noproxy '*' http://127.0.0.1:5001/v2/_catalog | has 'company-backend.*company-frontend'; docker rm -f registry-lab >/dev/null"

# ---------- Assignment 2 ----------
title 02-networking-volumes.txt "Assignment 2: networking and persistent storage (plain docker commands)"
export PG="docker run -d --name a2-postgres --network a2-net --env-file docker/.env -v a2-pgdata:/var/lib/postgresql/data postgres:16-alpine"
export API=http://127.0.0.1:15000
step "Create a network and a volume" "docker network create a2-net >/dev/null; docker volume create a2-pgdata >/dev/null; docker network ls --filter name=a2-net | has a2-net; docker volume ls --filter name=a2-pgdata | has a2-pgdata"
step "PostgreSQL runs without a published port" "$PG >/dev/null; for i in \$(seq 40); do docker exec a2-postgres pg_isready -h 127.0.0.1 && break; sleep 1; done; docker exec a2-postgres pg_isready -h 127.0.0.1; [ -z \"\$(docker port a2-postgres)\" ]; echo 'no published ports'"
step "Backend and frontend run on the same network" "docker run -d --name a2-backend --network a2-net -p 127.0.0.1:15000:5000 -e DB_HOST=a2-postgres -e DB_NAME=$POSTGRES_DB -e DB_USER=$POSTGRES_USER -e DB_PASSWORD=\"\$POSTGRES_PASSWORD\" $BACK >/dev/null; docker run -d --name a2-frontend --network a2-net -p 127.0.0.1:13000:3000 -e BACKEND_URL=http://a2-backend:5000 $FRONT >/dev/null; wait_health a2-backend healthy; wait_health a2-frontend healthy"
step "Frontend reaches backend by name; backend reaches the database" "curl -sS --noproxy '*' http://127.0.0.1:13000/backend-check | has '\"ok\"'; curl -sS --noproxy '*' \$API/api/ready | has 'connected'"
step "Docker DNS turns a container name into an IP" "docker exec a2-backend python -c \"import socket; print('a2-postgres ->', socket.gethostbyname('a2-postgres'))\" | has 'a2-postgres -> [0-9]+\.'"
step "Save a record" "curl -sSf --noproxy '*' -H 'Content-Type: application/json' -d '{\"text\":\"$MARK survives\"}' \$API/api/messages | has '$MARK survives'"
step "The database container is removed and recreated" "old=\$(docker inspect -f '{{.Id}}' a2-postgres); docker rm -f a2-postgres; $PG >/dev/null; [ \$(docker inspect -f '{{.Id}}' a2-postgres) != \$old ]; wait_url \$API/api/ready; echo recreated"
step "The record is still there, because it lives in the volume" "curl -sS --noproxy '*' \$API/api/messages | has '$MARK survives'"
step "Disconnected from the network, the database is unreachable (503)" "docker network disconnect a2-net a2-postgres; sleep 2; curl -sS --noproxy '*' -m 30 -w ' HTTP %{http_code}\n' \$API/api/ready | has 'HTTP 503'"
step "Connected again, it works" "docker network connect a2-net a2-postgres; wait_url \$API/api/ready; curl -sS --noproxy '*' \$API/api/ready | has connected"
step "Backend starts while the database is down: it stays up but is not ready" "docker stop a2-postgres >/dev/null; docker restart a2-backend >/dev/null; sleep 5; [ \$(docker inspect -f '{{.State.Running}}' a2-backend) = true ]; curl -sS --noproxy '*' -m 30 -w ' HTTP %{http_code}\n' \$API/api/ready | has 'HTTP 503'"
step "Database starts: the backend recovers by itself" "docker start a2-postgres >/dev/null; wait_url \$API/api/ready; curl -sS --noproxy '*' \$API/api/ready | has connected"
step "Bridge network (own IP) compared with host network (the machine's IPs)" "echo bridge:; docker run --rm --entrypoint ip $BACK -4 -o addr | has eth0; echo host:; docker run --rm --network host --entrypoint ip $BACK -4 -o addr | has docker0"
step "Clean up the manual containers" "docker rm -f a2-frontend a2-backend a2-postgres >/dev/null; docker network rm a2-net >/dev/null; docker volume rm a2-pgdata >/dev/null; echo removed"

# ---------- Assignments 3, 4, 5 ----------
title 03-compose.txt "Assignment 3: Docker Compose"
step "The Compose file is valid" "dc config -q; echo valid"
step "All four services start and become healthy" "dc up -d --build --wait >/dev/null 2>&1; dc ps --format '{{.Service}}  {{.Status}}  {{.Ports}}'; [ \$(dc ps --format '{{.Status}}' | grep -c '(healthy)') -eq 4 ]"
step "Data survives removing and recreating everything" "expect 200 /api/ready; http /api/messages -H 'Content-Type: application/json' -d '{\"text\":\"$MARK compose\"}' | has '$MARK compose'; dc down >/dev/null 2>&1; [ -z \"\$(dc ps -aq)\" ]; dc up -d --wait >/dev/null 2>&1; http /api/messages | has '$MARK compose'"
step "Updating the backend leaves the other containers alone" "others() { docker inspect -f '{{.Name}} {{.Id}} {{.State.StartedAt}}' \$(dc ps -q nginx frontend postgres); }; before=\$(others); old=\$(dc ps -q backend); dc up -d --no-deps --build --force-recreate backend >/dev/null 2>&1; [ \"\$before\" = \"\$(others)\" ]; [ \$(dc ps -q backend) != \$old ]; echo 'only the backend was recreated'; expect 200 /api/ready"

title 04-nginx.txt "Assignment 4: NGINX reverse proxy"
step "Only NGINX publishes ports" "out=\$(dc ps --format '{{.Service}}: {{.Ports}}'); echo \"\$out\"; [ \"\$(grep -- '->' <<<\"\$out\" | cut -d: -f1)\" = nginx ]"
step "Frontend through NGINX" "expect 200 /; http / | has '<h1>Company App</h1>'"
step "API through NGINX" "expect 200 /api/ready; http /api/ready | has connected"
step "Client IP and headers reach the backend" "http /api/whoami | has '\"X-Real-IP\": *\"172.28.0.1\"'; http /api/whoami | has '\"X-Forwarded-Proto\": *\"https\"'"
step "Separate access and error logs" "http '/api/health?mark=$MARK' >/dev/null; sleep 1; dc exec -T nginx cat /var/log/nginx/app/access.log | grep 'mark=$MARK' | has 'upstream_status=200'; dc exec -T nginx ls -l /var/log/nginx/app | has error.log"
step "Custom 503 page (maintenance mode)" "touch nginx/configurations/maintenance.on; expect 503 /; http / | has '<h1>503 Service Unavailable</h1>'; mv -f nginx/configurations/maintenance.on nginx/configurations/maintenance.off; expect 200 /"

title 05-security.txt "Assignment 5: HTTPS and security"
step "HTTP is redirected to HTTPS" "curl -sSI --noproxy '*' http://127.0.0.1/ | tr -d '\r' | has '^Location: https://app.company.test/\$'"
step "Security headers, and no version number" "h=\$(http / -D - -o /dev/null | tr -d '\r'); echo \"\$h\"; for x in Strict-Transport-Security X-Content-Type-Options X-Frame-Options Referrer-Policy Content-Security-Policy; do grep -q \"^\$x:\" <<<\"\$h\"; done; grep -qx 'Server: nginx' <<<\"\$h\""
step "The certificate is for the right name and not expired" "openssl x509 -in nginx/certs/app.company.test.crt -noout -subject -dates -ext subjectAltName | has 'DNS:app.company.test'; openssl x509 -in nginx/certs/app.company.test.crt -noout -checkend 0"
step "A 2 MB request is refused (limit 1 MB)" "head -c 2000000 /dev/zero | http /api/messages --data-binary @- -o /dev/null -w 'HTTP %{http_code}\n' | has 'HTTP 413'"
step "Admin endpoint works from an allowed IP" "expect 200 /api/admin/status"
step "Admin endpoint is 403 from another IP" "refused '403 Forbidden' dc exec -T frontend wget -qO- --no-check-certificate https://nginx/api/admin/status"
step "The config is valid" "dc exec -T nginx nginx -t"
step "A config with a syntax error is rejected and rolled back" "cp \$CONF \$TMPD/before; sed 's/proxy_send_timeout    30s;/proxy_send_timeout    30s/' \$CONF > \$TMPD/broken.conf; refused 'FAILED: putting the old config back' bash scripts/apply-nginx.sh \$TMPD/broken.conf; cmp \$TMPD/before \$CONF; expect 200 /api/ready"
step "A valid config that breaks the site is also rolled back" "cp \$CONF \$TMPD/before; sed 's/backend:5000/backend:5001/' \$CONF > \$TMPD/wrong.conf; refused 'FAILED: putting the old config back' bash scripts/apply-nginx.sh \$TMPD/wrong.conf; cmp \$TMPD/before \$CONF; expect 200 /api/ready"
step "A missing file changes nothing" "refused 'Cannot read' bash scripts/apply-nginx.sh \$TMPD/no-such-file; expect 200 /api/ready"

title 06-tests.txt "Test suite against the running application"
step "All tests pass" "bash tests/run-tests.sh"

# ---------- Assignment 6 ----------
title 10-fail-frontend-stopped.txt "Failure 1: frontend container is stopped"
step "Break: stopping the frontend gives 502" "expect 200 /; dc stop frontend >/dev/null 2>&1; expect 502 /; expect 200 /api/health"
step "Investigate: status and logs" "dc ps -a --format '{{.Service}}  {{.Status}}' | has 'frontend +Exited'; dc logs --tail 3 frontend; dc logs --tail 3 nginx"
step "Fix and verify" "dc start frontend >/dev/null 2>&1; expect 200 /"

title 11-fail-backend-502.txt "Failure 2: backend returns 502 although it is running"
step "Break: NGINX points to the wrong port" "expect 200 /api/health; sed -i 's/backend:5000/backend:5001/' \$CONF; dc exec -T nginx nginx -s reload; expect 502 /api/health"
step "Investigate: backend is healthy, NGINX says connection refused on 5001" "dc ps --format '{{.Service}}  {{.Status}}' backend | has '\(healthy\)'; http '/api/health?f2=$MARK' >/dev/null; sleep 1; dc exec -T nginx cat /var/log/nginx/app/error.log | grep 'f2=$MARK' | has 'Connection refused.*:5001'"
step "Fix and verify" "cat \$TMPD/app.conf > \$CONF; dc exec -T nginx nginx -t; dc exec -T nginx nginx -s reload; expect 200 /api/health"

title 12-fail-data-lost.txt "Failure 3: database data disappears"
step "Break: database recreated on the wrong volume, data is gone" "http /api/messages | has '$MARK compose'; dc -f docker/failures/wrong-volume.yml up -d --wait postgres >/dev/null 2>&1; expect 200 /api/ready; out=\$(http /api/messages); echo \"messages: \$out\"; [ \"\$out\" = '[]' ]"
step "Investigate: another volume is mounted, the old one still exists" "docker inspect -f '{{range .Mounts}}{{.Name}} -> {{.Destination}}{{end}}' \$(dc ps -q postgres) | has '^company-app_wrongdata '; docker volume ls --filter name=company-app | has 'company-app_pgdata'"
step "Fix and verify: the data is back" "dc up -d --wait postgres >/dev/null 2>&1; expect 200 /api/ready; http /api/messages | has '$MARK compose'; docker volume rm company-app_wrongdata"

title 13-fail-dns.txt "Failure 4: NGINX cannot resolve the backend"
step "Break: backend removed from the front network" "expect 200 /api/health; docker network disconnect company-app_frontnet \$(dc ps -q backend); sleep 12; expect 502 /api/health"
step "Investigate: DNS and network membership" "http '/api/health?f4=$MARK' >/dev/null; sleep 1; dc exec -T nginx cat /var/log/nginx/app/error.log | grep 'f4=$MARK' | has 'could not be resolved'; docker network inspect -f '{{range .Containers}}{{.Name}} {{end}}' company-app_frontnet | lacks company-app-backend-1"
step "Fix: recreate so it rejoins with its service name" "dc up -d --no-deps --force-recreate --wait backend >/dev/null 2>&1; expect 200 /api/health"

title 14-fail-db-connect.txt "Failure 5: application cannot connect to the database"
step "Break: a wrong password gives 503" "expect 200 /api/ready; dc -f docker/failures/wrong-password.yml up -d --no-deps backend >/dev/null 2>&1; expect 503 /api/ready"
step "Investigate: database ready, name resolves, password rejected" "dc ps --format '{{.Service}}  {{.Status}}' postgres | has '\(healthy\)'; dc exec -T backend python -c \"import socket; print('postgres ->', socket.gethostbyname('postgres'))\" | has 'postgres -> [0-9]'; dc logs --tail 20 backend | has 'password authentication failed'"
step "Fix and verify" "dc up -d --no-deps --wait backend >/dev/null 2>&1; expect 200 /api/ready"

title 15-fail-restart-loop.txt "Failure 6: container keeps restarting"
step "Break: an empty required setting makes it restart again and again" "dc -f docker/failures/crash-loop.yml up -d --no-deps backend >/dev/null 2>&1; wait_restarts \$(dc ps -aq backend); dc ps -a --format '{{.Service}}  {{.Status}}' backend"
step "Investigate: restart count, exit code, logs" "docker inspect -f 'restarts={{.RestartCount}} exit={{.State.ExitCode}} oom={{.State.OOMKilled}}' \$(dc ps -aq backend) | has 'oom=false'; dc logs --tail 40 backend | has 'FATAL: missing environment variable.*DB_PASSWORD'"
step "Fix and verify" "dc up -d --no-deps --wait backend >/dev/null 2>&1; expect 200 /api/ready"
step "Second cause to know: killed for using too much memory (exit 137)" "refused . docker run --name a6-oom --memory 30m --memory-swap 30m --entrypoint python $BACK -c 'x = bytearray(300*1024*1024)' || true; docker inspect -f 'exit={{.State.ExitCode}} oom={{.State.OOMKilled}}' a6-oom | has 'exit=137 oom=true'; docker rm a6-oom >/dev/null"

title 16-fail-external-access.txt "Failure 7: application is not reachable from outside"
export LAN_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
step "Break: ports bound to 127.0.0.1 only" "[ -n \"\$LAN_IP\" ]; curl -fksS --noproxy '*' -m 5 https://\$LAN_IP/api/health; echo; dc -f docker/failures/local-only.yml up -d --no-deps --wait nginx >/dev/null 2>&1; refused 'Failed to connect|timed out|refused' curl -ksS --noproxy '*' -m 5 https://\$LAN_IP/api/health; expect 200 /api/health"
step "Investigate: what is listening, and where" "docker port \$(dc ps -q nginx) | has '443/tcp -> 127.0.0.1:443'; ss -ltn | grep -E ':(80|443)\s'"
step "Fix and verify on the machine's real IP" "dc up -d --no-deps --wait nginx >/dev/null 2>&1; docker port \$(dc ps -q nginx) | has '443/tcp -> 0.0.0.0:443'; curl -fksS --noproxy '*' -m 5 https://\$LAN_IP/api/health"

title 17-fail-https.txt "Failure 8: HTTPS stops working after a certificate change"
step "Break: a key that does not match the certificate" "expect 200 /api/health; openssl genrsa -out \$KEY 2048 2>/dev/null; dc restart nginx >/dev/null 2>&1 || true; wait_restarts \$(dc ps -aq nginx); refused . curl -ksS --noproxy '*' -m 5 https://127.0.0.1/"
step "Investigate: restart loop, and the log gives the reason" "docker inspect -f 'restarts={{.RestartCount}}' \$(dc ps -aq nginx); dc logs --tail 20 nginx | has 'key values mismatch'"
step "Fix and verify" "cat \$TMPD/key > \$KEY; dc up -d --force-recreate --no-deps --wait nginx >/dev/null 2>&1; expect 200 /api/ready"

title 18-final-tests.txt "After all failures: is everything back to normal?"
step "All tests pass again" "bash tests/run-tests.sh"

finished=1
echo
echo "$((steps - problems)) of $steps steps passed (list in $OUT/summary.txt)"
if [ $problems -eq 0 ]; then echo "All steps passed. The application is still running."; else echo "$problems step(s) FAILED:"; grep '^FAIL' $OUT/summary.txt; exit 1; fi
