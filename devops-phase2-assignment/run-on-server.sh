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
TMPD=/tmp/company-p2-lab; rm -rf "$TMPD"; mkdir -p "$TMPD"; export TMPD   # fixed path, so the page can show it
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

# Text such as $FRONT is replaced by its value before a line is shown or run.
# Passwords are not in this list on purpose: they are never written to the evidence files.
expand() {
  local s=$1 n
  for n in FRONT_TAG BACK_TAG FRONT BACK MARK LAN_IP PG CONF KEY TMPD; do s=${s//\$$n/"${!n}"}; done
  printf '%s' "$s"
}
# show_cmd <n>: print the n-th shown command of the current step (used from inside a step)
show_cmd() { printf '$ %s\n' "$(sed -n "${1}p" "$TMPD/shown")"; }
export -f show_cmd

# step <title> < commands
# The commands are given on standard input, one per line, exactly as a person would type them.
#   plain line   shown on the page, then run. Its real output is saved right under it.
#   "@ line"     run but NOT shown: waits and the checks that decide PASS or FAIL.
# A step is a FAIL if any line fails. The hidden output goes to $TMPD/hidden.log for debugging.
step() {
  steps=$((steps + 1))
  echo
  printf '\033[36m-- %s\033[0m\n' "$1"
  local script="" line n=0
  : > "$TMPD/shown"; : > "$TMPD/hidden.log"
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    line=$(expand "$line")
    if [[ $line == "@ "* ]]; then
      script+="{ ${line#@ }; } >> \"\$TMPD/hidden.log\" 2>&1"$'\n'
    else
      n=$((n + 1)); printf '%s\n' "$line" >> "$TMPD/shown"
      script+="show_cmd $n"$'\n'"$line"$'\n'
    fi
  done
  if [ $STEP_MODE -eq 1 ]; then
    printf '\033[33m'; sed 's/^/$ /' "$TMPD/shown"; printf '\033[0m'
    read -r -p "   press Enter to run it... " _ </dev/tty
  fi
  printf '\n# %s\n' "$1" >> "$OUT/$FILE"
  bash -e -o pipefail -c "$script" 2>&1 | tee -a "$OUT/$FILE"
  local code=${PIPESTATUS[0]} result=PASS
  if [ $code -ne 0 ]; then
    result=FAIL; problems=$((problems + 1))
    echo "   FAILED (exit $code), see $OUT/$FILE"; tail -5 "$TMPD/hidden.log" | sed 's/^/   hidden check said: /'
  fi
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
FRONT_TAG=${FRONT#*/}; BACK_TAG=${BACK#*/}     # the image name without the account, for the practice registry

# From here on the steps use plain commands, as a person would type them:
#  - "docker compose ..." works from the repo folder because COMPOSE_FILE points at the file
#  - "curl https://app.company.test/..." works because curl is told which machine that name is
export COMPOSE_FILE=docker/docker-compose.yml
curl() { command curl --noproxy '*' --resolve $HOSTNAME_APP:443:127.0.0.1 --resolve $HOSTNAME_APP:80:127.0.0.1 "$@"; }
export -f curl

title 00-environment.txt "Environment"
step "Which machine and which versions" <<'EOF'
date
grep PRETTY_NAME /etc/os-release     # which Linux
uname -r                             # kernel version
docker version --format 'Docker {{.Server.Version}}'
docker compose version
EOF

# ---------- Assignment 1 ----------
title 01-docker.txt "Assignment 1: Docker images and containers"
step "Both images build (multi-stage)" <<'EOF'
docker build -q -t $FRONT frontend     # build the frontend image from frontend/Dockerfile
docker build -q -t $BACK backend       # build the backend image from backend/Dockerfile
EOF
step "Image sizes" <<'EOF'
docker images --format '{{.Repository}}:{{.Tag}}  {{.Size}}'
@ docker images | grep company-
EOF
step "Challenge: a backend without its settings exits" <<'EOF'
docker run -d --name a1-crash $BACK     # started with no database settings on purpose
@ sleep 5
docker ps -a --filter name=a1-crash --format '{{.Names}}: {{.Status}}'
@ docker ps -a --filter name=a1-crash --format '{{.Status}}' | grep 'Exited (1)'
EOF
step "Investigate: the log and exit code give the reason" <<'EOF'
docker logs a1-crash                                              # what did it say before it stopped?
docker inspect -f 'exit code={{.State.ExitCode}}' a1-crash        # 1 = the app stopped itself with an error
@ docker logs a1-crash 2>&1 | grep 'FATAL: missing environment variable'
@ [ "$(docker inspect -f '{{.State.ExitCode}}' a1-crash)" = 1 ]
EOF
step "Fix: with settings, a port and a restart policy it runs" <<'EOF'
docker rm -f a1-crash                                              # remove the broken container
docker run -d --name a1-backend -p 127.0.0.1:15000:5000 --restart unless-stopped -e DB_HOST=db -e DB_NAME=x -e DB_USER=x -e DB_PASSWORD=x $BACK
@ wait_url http://127.0.0.1:15000/api/health
curl -s http://127.0.0.1:15000/api/health
@ curl -s http://127.0.0.1:15000/api/health | grep '"ok"'
EOF
step "The frontend runs on its own and is healthy" <<'EOF'
docker run -d --name a1-frontend -p 127.0.0.1:13000:3000 --restart unless-stopped $FRONT
@ wait_health a1-frontend healthy
docker ps --filter name=a1-frontend --format '{{.Names}}: {{.Status}}'
curl -s http://127.0.0.1:13000/health
@ curl -s http://127.0.0.1:13000/health | grep ok
EOF
step "Neither app runs as root" <<'EOF'
docker exec a1-frontend id        # uid is not 0, so it is not root
docker exec a1-backend id
@ [ "$(docker exec a1-frontend id -u)" -ne 0 ]
@ [ "$(docker exec a1-backend id -u)" -ne 0 ]
EOF
step "Status, logs, resource use" <<'EOF'
docker ps --filter name=a1- --format '{{.Names}}  {{.Status}}  {{.Ports}}'
docker logs --tail 3 a1-frontend
docker stats --no-stream a1-frontend a1-backend
EOF
step "Stop, start, restart, remove" <<'EOF'
docker stop a1-frontend
docker ps -a --filter name=a1-frontend --format '{{.Names}}: {{.Status}}'
@ [ "$(docker inspect -f '{{.State.Status}}' a1-frontend)" = exited ]
docker start a1-frontend
@ wait_url http://127.0.0.1:13000/health
docker restart a1-frontend
@ wait_url http://127.0.0.1:13000/health
docker rm -f a1-frontend a1-backend
@ [ -z "$(docker ps -aq --filter name=a1-)" ]
EOF
step "Images push to a registry (local practice registry; Docker Hub: deployment.sh push)" <<'EOF'
docker run -d --name registry-lab -p 127.0.0.1:5001:5000 registry:2     # a small private registry for practice
@ wait_url http://127.0.0.1:5001/v2/
docker tag $FRONT 127.0.0.1:5001/$FRONT_TAG
docker push -q 127.0.0.1:5001/$FRONT_TAG
docker tag $BACK 127.0.0.1:5001/$BACK_TAG
docker push -q 127.0.0.1:5001/$BACK_TAG
curl -s http://127.0.0.1:5001/v2/_catalog                              # what the registry now holds
@ curl -s http://127.0.0.1:5001/v2/_catalog | grep 'company-backend.*company-frontend'
docker rm -f registry-lab
EOF

# ---------- Assignment 2 ----------
title 02-networking-volumes.txt "Assignment 2: networking and persistent storage (plain docker commands)"
export PG="docker run -d --name a2-postgres --network a2-net --env-file docker/.env -v a2-pgdata:/var/lib/postgresql/data postgres:16-alpine"
step "Create a network and a volume" <<'EOF'
docker network create a2-net
docker volume create a2-pgdata
docker network ls --filter name=a2-net
docker volume ls --filter name=a2-pgdata
@ docker network ls | grep a2-net
@ docker volume ls | grep a2-pgdata
EOF
step "PostgreSQL runs without a published port" <<'EOF'
$PG                                          # no -p, so no port is published
@ for i in $(seq 40); do docker exec a2-postgres pg_isready -h 127.0.0.1 && break; sleep 1; done
docker exec a2-postgres pg_isready -h 127.0.0.1
docker port a2-postgres                      # prints nothing: no port is published
@ [ -z "$(docker port a2-postgres)" ]
EOF
step "Backend and frontend run on the same network" <<'EOF'
docker run -d --name a2-backend --network a2-net -p 127.0.0.1:15000:5000 -e DB_HOST=a2-postgres -e DB_NAME=$POSTGRES_DB -e DB_USER=$POSTGRES_USER -e DB_PASSWORD="$POSTGRES_PASSWORD" $BACK
docker run -d --name a2-frontend --network a2-net -p 127.0.0.1:13000:3000 -e BACKEND_URL=http://a2-backend:5000 $FRONT
@ wait_health a2-backend healthy
@ wait_health a2-frontend healthy
docker ps --filter name=a2- --format '{{.Names}}  {{.Status}}'
EOF
step "Frontend reaches backend by name; backend reaches the database" <<'EOF'
curl -s http://127.0.0.1:13000/backend-check     # the frontend calls the backend by its name
curl -s http://127.0.0.1:15000/api/ready         # the backend calls the database by its name
@ curl -s http://127.0.0.1:13000/backend-check | grep '"ok"'
@ curl -s http://127.0.0.1:15000/api/ready | grep connected
EOF
step "Docker DNS turns a container name into an IP" <<'EOF'
docker exec a2-backend python -c "import socket; print('a2-postgres ->', socket.gethostbyname('a2-postgres'))"
@ docker exec a2-backend python -c "import socket; print(socket.gethostbyname('a2-postgres'))" | grep -E '^[0-9]+\.'
EOF
step "Save a record" <<'EOF'
curl -s -H 'Content-Type: application/json' -d '{"text":"$MARK survives"}' http://127.0.0.1:15000/api/messages
@ curl -s http://127.0.0.1:15000/api/messages | grep '$MARK survives'
EOF
step "The database container is removed and recreated" <<'EOF'
@ old=$(docker inspect -f '{{.Id}}' a2-postgres)
docker rm -f a2-postgres                    # the container is gone completely
$PG                                         # a brand new container, same volume
@ [ "$(docker inspect -f '{{.Id}}' a2-postgres)" != "$old" ]
@ wait_url http://127.0.0.1:15000/api/ready
curl -s http://127.0.0.1:15000/api/ready
EOF
step "The record is still there, because it lives in the volume" <<'EOF'
curl -s http://127.0.0.1:15000/api/messages
@ curl -s http://127.0.0.1:15000/api/messages | grep '$MARK survives'
EOF
step "Disconnected from the network, the database is unreachable (503)" <<'EOF'
docker network disconnect a2-net a2-postgres
@ sleep 2
curl -s -m 30 -w ' HTTP %{http_code}\n' http://127.0.0.1:15000/api/ready
@ curl -s -m 30 -w ' HTTP %{http_code}\n' http://127.0.0.1:15000/api/ready | grep 'HTTP 503'
EOF
step "Connected again, it works" <<'EOF'
docker network connect a2-net a2-postgres
@ wait_url http://127.0.0.1:15000/api/ready
curl -s http://127.0.0.1:15000/api/ready
@ curl -s http://127.0.0.1:15000/api/ready | grep connected
EOF
step "Backend starts while the database is down: it stays up but is not ready" <<'EOF'
docker stop a2-postgres
docker restart a2-backend
@ sleep 5
docker ps --filter name=a2-backend --format '{{.Names}}: {{.Status}}'      # still running
curl -s -m 30 -w ' HTTP %{http_code}\n' http://127.0.0.1:15000/api/ready   # but not ready
@ [ "$(docker inspect -f '{{.State.Running}}' a2-backend)" = true ]
@ curl -s -m 30 -w ' HTTP %{http_code}\n' http://127.0.0.1:15000/api/ready | grep 'HTTP 503'
EOF
step "Database starts: the backend recovers by itself" <<'EOF'
docker start a2-postgres
@ wait_url http://127.0.0.1:15000/api/ready
curl -s http://127.0.0.1:15000/api/ready
@ curl -s http://127.0.0.1:15000/api/ready | grep connected
EOF
step "Bridge network (own IP) compared with host network (the machine's IPs)" <<'EOF'
docker run --rm --entrypoint ip $BACK -4 -o addr                       # bridge: the container has its own IP (eth0)
docker run --rm --network host --entrypoint ip $BACK -4 -o addr        # host: it sees the machine's own interfaces
@ docker run --rm --entrypoint ip $BACK -4 -o addr | grep eth0
@ docker run --rm --network host --entrypoint ip $BACK -4 -o addr | grep docker0
EOF
step "Clean up the manual containers" <<'EOF'
docker rm -f a2-frontend a2-backend a2-postgres
docker network rm a2-net
docker volume rm a2-pgdata
EOF

# ---------- Assignment 3 ----------
title 03-compose.txt "Assignment 3: Docker Compose"
step "The Compose file is valid" <<'EOF'
docker compose config -q && echo valid     # prints nothing if the file is fine
EOF
step "All four services start and become healthy" <<'EOF'
docker compose up -d --build --wait         # create the networks and start everything, wait until healthy
docker compose ps --format '{{.Service}}  {{.Status}}  {{.Ports}}'
@ [ $(docker compose ps --format '{{.Status}}' | grep -c '(healthy)') -eq 4 ]
EOF
step "Data survives removing and recreating everything" <<'EOF'
@ expect 200 /api/ready
curl -sk -H 'Content-Type: application/json' -d '{"text":"$MARK compose"}' https://app.company.test/api/messages
docker compose down                         # remove every container and network
@ [ -z "$(docker compose ps -aq)" ]
docker compose up -d --wait                 # create them again
curl -sk https://app.company.test/api/messages
@ curl -sk https://app.company.test/api/messages | grep '$MARK compose'
EOF
step "Updating the backend leaves the other containers alone" <<'EOF'
@ others() { docker inspect -f '{{.Name}} {{.Id}} {{.State.StartedAt}}' $(docker compose ps -q nginx frontend postgres); }
@ before=$(others)
@ old=$(docker compose ps -q backend)
docker compose up -d --no-deps --build --force-recreate backend    # only the backend
docker compose ps --format '{{.Service}}  {{.Status}}'             # the others keep their uptime
@ [ "$before" = "$(others)" ]
@ [ "$(docker compose ps -q backend)" != "$old" ]
@ expect 200 /api/ready
EOF

# ---------- Assignment 4 ----------
title 04-nginx.txt "Assignment 4: NGINX reverse proxy"
step "Only NGINX publishes ports" <<'EOF'
docker compose ps --format '{{.Service}}: {{.Ports}}'
@ [ "$(docker compose ps --format '{{.Service}}: {{.Ports}}' | grep -- '->' | cut -d: -f1)" = nginx ]
EOF
step "Frontend through NGINX" <<'EOF'
@ expect 200 /
curl -sk https://app.company.test/
@ curl -sk https://app.company.test/ | grep '<h1>Company App</h1>'
EOF
step "API through NGINX" <<'EOF'
@ expect 200 /api/ready
curl -sk https://app.company.test/api/ready
@ curl -sk https://app.company.test/api/ready | grep connected
EOF
step "Client IP and headers reach the backend" <<'EOF'
curl -sk https://app.company.test/api/whoami      # the backend prints the headers it received
@ curl -sk https://app.company.test/api/whoami | grep -E '"X-Real-IP": *"172.28.0.1"'
@ curl -sk https://app.company.test/api/whoami | grep -E '"X-Forwarded-Proto": *"https"'
EOF
step "Separate access and error logs" <<'EOF'
curl -sk -o /dev/null "https://app.company.test/api/health?mark=$MARK"
@ sleep 1
docker compose exec -T nginx grep "mark=$MARK" /var/log/nginx/app/access.log     # the request is in the access log
docker compose exec -T nginx ls -l /var/log/nginx/app                           # error.log is a separate file
@ docker compose exec -T nginx grep "mark=$MARK" /var/log/nginx/app/access.log | grep 'upstream_status=200'
@ docker compose exec -T nginx ls /var/log/nginx/app | grep error.log
EOF
step "Custom 503 page (maintenance mode)" <<'EOF'
touch nginx/configurations/maintenance.on       # the flag file switches maintenance mode on
@ expect 503 /
curl -sk https://app.company.test/              # visitors get the friendly 503 page
mv -f nginx/configurations/maintenance.on nginx/configurations/maintenance.off     # switch it off again
@ expect 200 /
curl -sk -o /dev/null -w 'HTTP %{http_code}\n' https://app.company.test/
@ curl -sk https://app.company.test/ | grep 'Company App'
EOF

# ---------- Assignment 5 ----------
title 05-security.txt "Assignment 5: HTTPS and security"
step "HTTP is redirected to HTTPS" <<'EOF'
curl -sI http://app.company.test/ | tr -d '\r'
@ curl -sI http://app.company.test/ | tr -d '\r' | grep '^Location: https://app.company.test/$'
EOF
step "Security headers, and no version number" <<'EOF'
curl -sk -D - -o /dev/null https://app.company.test/ | tr -d '\r'
@ h=$(curl -sk -D - -o /dev/null https://app.company.test/ | tr -d '\r')
@ for x in Strict-Transport-Security X-Content-Type-Options X-Frame-Options Referrer-Policy Content-Security-Policy; do grep "^$x:" <<<"$h"; done
@ grep -x 'Server: nginx' <<<"$h"
EOF
step "The certificate is for the right name and not expired" <<'EOF'
openssl x509 -in nginx/certs/app.company.test.crt -noout -subject -dates -ext subjectAltName
openssl x509 -in nginx/certs/app.company.test.crt -noout -checkend 0       # exit 0 = not expired
@ openssl x509 -in nginx/certs/app.company.test.crt -noout -ext subjectAltName | grep 'DNS:app.company.test'
EOF
step "A 2 MB request is refused (limit 1 MB)" <<'EOF'
head -c 2000000 /dev/zero | curl -sk --data-binary @- -o /dev/null -w 'HTTP %{http_code}\n' https://app.company.test/api/messages
@ head -c 2000000 /dev/zero | curl -sk --data-binary @- -o /dev/null -w 'HTTP %{http_code}\n' https://app.company.test/api/messages | grep 'HTTP 413'
EOF
step "Admin endpoint works from an allowed IP" <<'EOF'
@ expect 200 /api/admin/status
curl -sk https://app.company.test/api/admin/status
EOF
step "Admin endpoint is 403 from another IP" <<'EOF'
docker compose exec -T frontend wget -qO- --no-check-certificate https://nginx/api/admin/status || true    # this address is not on the allowlist
@ refused '403 Forbidden' docker compose exec -T frontend wget -qO- --no-check-certificate https://nginx/api/admin/status
EOF
step "The config is valid" <<'EOF'
docker compose exec -T nginx nginx -t
EOF
step "A config with a syntax error is rejected and rolled back" <<'EOF'
@ cp $CONF $TMPD/before
sed 's/proxy_send_timeout    30s;/proxy_send_timeout    30s/' $CONF > $TMPD/broken.conf     # remove one semicolon
diff $CONF $TMPD/broken.conf || true                                                       # this is the only difference
bash scripts/apply-nginx.sh $TMPD/broken.conf || true                                      # it must refuse and roll back
cmp $TMPD/before $CONF && echo "config unchanged"
@ refused 'FAILED: putting the old config back' bash scripts/apply-nginx.sh $TMPD/broken.conf
@ expect 200 /api/ready
EOF
step "A valid config that breaks the site is also rolled back" <<'EOF'
sed 's/backend:5000/backend:5001/' $CONF > $TMPD/wrong.conf     # valid syntax, wrong backend port
bash scripts/apply-nginx.sh $TMPD/wrong.conf || true            # nginx -t passes, but the site check fails
cmp $TMPD/before $CONF && echo "config unchanged"
@ refused 'FAILED: putting the old config back' bash scripts/apply-nginx.sh $TMPD/wrong.conf
@ expect 200 /api/ready
EOF
step "A missing file changes nothing" <<'EOF'
bash scripts/apply-nginx.sh /tmp/no-such-file || true
@ refused 'Cannot read' bash scripts/apply-nginx.sh /tmp/no-such-file
@ expect 200 /api/ready
EOF

title 06-tests.txt "Test suite against the running application"
step "All tests pass" <<'EOF'
bash tests/run-tests.sh
EOF

# ---------- Assignment 6: failure simulation ----------
title 10-fail-frontend-stopped.txt "Failure 1: frontend container is stopped"
step "Break: stopping the frontend gives 502" <<'EOF'
@ expect 200 /
docker compose stop frontend
@ expect 502 /
curl -sk -o /dev/null -w 'page: HTTP %{http_code}\n' https://app.company.test/
curl -sk -o /dev/null -w 'api:  HTTP %{http_code}\n' https://app.company.test/api/health     # the API still works
@ expect 200 /api/health
EOF
step "Investigate: status and logs" <<'EOF'
docker compose ps -a --format '{{.Service}}  {{.Status}}'
docker compose logs --tail 3 frontend
docker compose logs --tail 3 nginx
@ docker compose ps -a --format '{{.Service}}  {{.Status}}' | grep -E 'frontend +Exited'
EOF
step "Fix and verify" <<'EOF'
docker compose start frontend
@ expect 200 /
curl -sk -o /dev/null -w 'HTTP %{http_code}\n' https://app.company.test/
EOF

title 11-fail-backend-502.txt "Failure 2: backend returns 502 although it is running"
step "Break: NGINX points to the wrong port" <<'EOF'
@ expect 200 /api/health
sed -i 's/backend:5000/backend:5001/' $CONF        # point NGINX at the wrong port
docker compose exec -T nginx nginx -s reload
@ expect 502 /api/health
curl -sk -o /dev/null -w 'HTTP %{http_code}\n' https://app.company.test/api/health
EOF
step "Investigate: backend is healthy, NGINX says connection refused on 5001" <<'EOF'
docker compose ps --format '{{.Service}}  {{.Status}}' backend      # the backend itself is fine
curl -sk -o /dev/null "https://app.company.test/api/health?f2=$MARK"
@ sleep 1
docker compose exec -T nginx grep "f2=$MARK" /var/log/nginx/app/error.log
@ docker compose ps --format '{{.Service}}  {{.Status}}' backend | grep '(healthy)'
@ docker compose exec -T nginx grep "f2=$MARK" /var/log/nginx/app/error.log | grep -E 'Connection refused.*:5001'
EOF
step "Fix and verify" <<'EOF'
cp $TMPD/app.conf $CONF                      # put the saved config back
docker compose exec -T nginx nginx -t
docker compose exec -T nginx nginx -s reload
@ expect 200 /api/health
curl -sk -o /dev/null -w 'HTTP %{http_code}\n' https://app.company.test/api/health
EOF

title 12-fail-data-lost.txt "Failure 3: database data disappears"
step "Break: database recreated on the wrong volume, data is gone" <<'EOF'
@ curl -sk https://app.company.test/api/messages | grep '$MARK compose'
docker compose -f docker/docker-compose.yml -f docker/failures/wrong-volume.yml up -d --wait postgres
@ expect 200 /api/ready
curl -sk https://app.company.test/api/messages      # [] means the table is empty
@ [ "$(curl -sk https://app.company.test/api/messages)" = '[]' ]
EOF
step "Investigate: another volume is mounted, the old one still exists" <<'EOF'
docker inspect -f '{{range .Mounts}}{{.Name}} -> {{.Destination}}{{end}}' company-app-postgres-1
docker volume ls --filter name=company-app
@ docker inspect -f '{{range .Mounts}}{{.Name}} -> {{.Destination}}{{end}}' company-app-postgres-1 | grep '^company-app_wrongdata '
@ docker volume ls --filter name=company-app | grep company-app_pgdata
EOF
step "Fix and verify: the data is back" <<'EOF'
docker compose up -d --wait postgres                # back to the normal volume
@ expect 200 /api/ready
curl -sk https://app.company.test/api/messages
docker volume rm company-app_wrongdata              # remove the empty volume we created by mistake
@ curl -sk https://app.company.test/api/messages | grep '$MARK compose'
EOF

title 13-fail-dns.txt "Failure 4: NGINX cannot resolve the backend"
step "Break: backend removed from the front network" <<'EOF'
@ expect 200 /api/health
docker network disconnect company-app_frontnet company-app-backend-1
@ sleep 12
@ expect 502 /api/health
curl -sk -o /dev/null -w 'HTTP %{http_code}\n' https://app.company.test/api/health
EOF
step "Investigate: DNS and network membership" <<'EOF'
curl -sk -o /dev/null "https://app.company.test/api/health?f4=$MARK"
@ sleep 1
docker compose exec -T nginx grep "f4=$MARK" /var/log/nginx/app/error.log      # "could not be resolved"
docker network inspect -f '{{range .Containers}}{{.Name}} {{end}}' company-app_frontnet     # the backend is not in this list
@ docker compose exec -T nginx grep "f4=$MARK" /var/log/nginx/app/error.log | grep 'could not be resolved'
@ ! docker network inspect -f '{{range .Containers}}{{.Name}} {{end}}' company-app_frontnet | grep company-app-backend-1
EOF
step "Fix: recreate so it rejoins with its service name" <<'EOF'
docker compose up -d --no-deps --force-recreate --wait backend
@ expect 200 /api/health
curl -sk -o /dev/null -w 'HTTP %{http_code}\n' https://app.company.test/api/health
EOF

title 14-fail-db-connect.txt "Failure 5: application cannot connect to the database"
step "Break: a wrong password gives 503" <<'EOF'
@ expect 200 /api/ready
docker compose -f docker/docker-compose.yml -f docker/failures/wrong-password.yml up -d --no-deps backend
@ expect 503 /api/ready
curl -sk -w ' HTTP %{http_code}\n' https://app.company.test/api/ready
EOF
step "Investigate: database ready, name resolves, password rejected" <<'EOF'
docker compose ps --format '{{.Service}}  {{.Status}}' postgres      # 1. is the database up?
docker compose exec -T backend python -c "import socket; print('postgres ->', socket.gethostbyname('postgres'))"     # 2. does the name resolve?
docker compose logs --tail 20 backend                                 # 3. what does the backend say?
@ docker compose ps --format '{{.Service}}  {{.Status}}' postgres | grep '(healthy)'
@ docker compose logs --tail 20 backend | grep 'password authentication failed'
EOF
step "Fix and verify" <<'EOF'
docker compose up -d --no-deps --wait backend
@ expect 200 /api/ready
curl -sk https://app.company.test/api/ready
EOF

title 15-fail-restart-loop.txt "Failure 6: container keeps restarting"
step "Break: an empty required setting makes it restart again and again" <<'EOF'
docker compose -f docker/docker-compose.yml -f docker/failures/crash-loop.yml up -d --no-deps backend
@ wait_restarts company-app-backend-1
docker compose ps -a --format '{{.Service}}  {{.Status}}' backend      # "Restarting"
EOF
step "Investigate: restart count, exit code, logs" <<'EOF'
docker inspect -f 'restarts={{.RestartCount}} exit={{.State.ExitCode}} oom={{.State.OOMKilled}}' company-app-backend-1
docker compose logs --tail 40 backend
@ docker inspect -f 'oom={{.State.OOMKilled}}' company-app-backend-1 | grep 'oom=false'
@ docker compose logs --tail 40 backend | grep 'FATAL: missing environment variable.*DB_PASSWORD'
EOF
step "Fix and verify" <<'EOF'
docker compose up -d --no-deps --wait backend
@ expect 200 /api/ready
curl -sk https://app.company.test/api/ready
EOF
step "Second cause to know: killed for using too much memory (exit 137)" <<'EOF'
docker run --name a6-oom --memory 30m --memory-swap 30m --entrypoint python $BACK -c 'x = bytearray(300*1024*1024)' || true     # asks for 300 MB, may use 30
@ sleep 2
docker inspect -f 'exit={{.State.ExitCode}} oom={{.State.OOMKilled}}' a6-oom       # 137 = killed, oom=true = out of memory
@ docker inspect -f 'exit={{.State.ExitCode}} oom={{.State.OOMKilled}}' a6-oom | grep 'exit=137 oom=true'
docker rm a6-oom
EOF

title 16-fail-external-access.txt "Failure 7: application is not reachable from outside"
export LAN_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
step "Break: ports bound to 127.0.0.1 only" <<'EOF'
@ [ -n "$LAN_IP" ]
curl -ksS -m 5 https://$LAN_IP/api/health        # works on the machine's own IP
docker compose -f docker/docker-compose.yml -f docker/failures/local-only.yml up -d --no-deps --wait nginx
curl -ksS -m 5 https://$LAN_IP/api/health || true     # now refused
@ refused 'Failed to connect|timed out|refused' curl -ksS -m 5 https://$LAN_IP/api/health
@ expect 200 /api/health
EOF
step "Investigate: what is listening, and where" <<'EOF'
docker port company-app-nginx-1                    # 127.0.0.1 = only this machine
ss -ltn | grep -E ':(80|443)\s'
@ docker port company-app-nginx-1 | grep '443/tcp -> 127.0.0.1:443'
EOF
step "Fix and verify on the machine's real IP" <<'EOF'
docker compose up -d --no-deps --wait nginx
docker port company-app-nginx-1                    # 0.0.0.0 = every address
curl -ksS -m 5 https://$LAN_IP/api/health
@ docker port company-app-nginx-1 | grep '443/tcp -> 0.0.0.0:443'
EOF

title 17-fail-https.txt "Failure 8: HTTPS stops working after a certificate change"
step "Break: a key that does not match the certificate" <<'EOF'
@ expect 200 /api/health
openssl genrsa -out $KEY 2048 2>/dev/null          # a new key that does not belong to the certificate
docker compose restart nginx || true
@ wait_restarts company-app-nginx-1
curl -ksS -m 5 https://127.0.0.1/ || true          # HTTPS is down
@ refused . curl -ksS -m 5 https://127.0.0.1/
EOF
step "Investigate: restart loop, and the log gives the reason" <<'EOF'
docker inspect -f 'restarts={{.RestartCount}}' company-app-nginx-1
docker compose logs --tail 20 nginx
@ docker compose logs --tail 20 nginx | grep 'key values mismatch'
EOF
step "Fix and verify" <<'EOF'
cp $TMPD/key $KEY                                  # put the right key back
docker compose up -d --force-recreate --no-deps --wait nginx
@ expect 200 /api/ready
curl -sk https://app.company.test/api/ready
EOF

title 18-final-tests.txt "After all failures: is everything back to normal?"
step "All tests pass again" <<'EOF'
bash tests/run-tests.sh
EOF

finished=1
echo
echo "$((steps - problems)) of $steps steps passed (list in $OUT/summary.txt)"
if [ $problems -eq 0 ]; then echo "All steps passed. The application is still running."; else echo "$problems step(s) FAILED:"; grep '^FAIL' $OUT/summary.txt; exit 1; fi
