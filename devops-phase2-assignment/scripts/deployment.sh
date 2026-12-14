#!/usr/bin/env bash
# Deploy and manage the whole application with Docker Compose.
#
#   ./scripts/deployment.sh up              create .env and certificate if missing, build, start, test
#   ./scripts/deployment.sh test            run all checks against the running application
#   ./scripts/deployment.sh down            stop and remove containers (database volume is kept)
#   ./scripts/deployment.sh restart         restart the containers
#   ./scripts/deployment.sh status          containers, health and resource use
#   ./scripts/deployment.sh logs [service]  follow logs
#   ./scripts/deployment.sh update <svc>    rebuild one service only
#   ./scripts/deployment.sh push            push images to Docker Hub (run "docker login" first)
set -euo pipefail
cd "$(dirname "$0")/.."
ENV_FILE=docker/.env
CERT=nginx/certs/app.company.test.crt
KEY=nginx/certs/app.company.test.key

dc() { docker compose -f docker/docker-compose.yml "$@"; }

prepare() {
  docker info >/dev/null 2>&1 || { echo "Docker is not running, or you need sudo"; exit 1; }
  if [ ! -f $ENV_FILE ]; then
    if docker volume inspect company-app_pgdata >/dev/null 2>&1; then
      echo "WARNING: an old database volume exists and still has the OLD password."
      echo "         Restore your old $ENV_FILE, or (lab only) run: docker volume rm company-app_pgdata"
      exit 1
    fi
    # .env gets a random password and is never committed
    sed "s/^POSTGRES_PASSWORD=.*/POSTGRES_PASSWORD=$(openssl rand -hex 16)/" docker/.env.example > $ENV_FILE
    chmod 600 $ENV_FILE
    echo "created $ENV_FILE"
  fi
  # make a new certificate if one is missing, expired, or does not match its key
  if [ ! -f $CERT ] || [ ! -f $KEY ] || ! openssl x509 -in $CERT -noout -checkend 0 >/dev/null ||
     [ "$(openssl x509 -in $CERT -noout -pubkey)" != "$(openssl pkey -in $KEY -pubout 2>/dev/null)" ]; then
    # Self-signed certificate for the lab
    openssl req -x509 -nodes -newkey rsa:2048 -days 365 -keyout $KEY -out $CERT \
      -subj "/CN=app.company.test" -addext "subjectAltName=DNS:app.company.test" 2>/dev/null
    chmod 600 $KEY
    echo "created $CERT"
  fi
  # if run with sudo, keep .env and the certificate owned by the normal user
  [ -z "${SUDO_USER:-}" ] || chown "$SUDO_USER" $ENV_FILE $CERT $KEY
}

case "${1:-}" in
  prepare) prepare ;;
  up)
    prepare
    dc up -d --build --wait
    curl -ksS --noproxy '*' --resolve app.company.test:443:127.0.0.1 https://app.company.test/api/ready
    echo
    echo "Open https://app.company.test/ (add '127.0.0.1 app.company.test' to your hosts file)"
    ;;
  test)    bash tests/run-tests.sh ;;
  down)    dc down ;;
  restart) dc restart ;;
  status)  dc ps; docker stats --no-stream ;;
  logs)    dc logs -f --tail=50 ${2:-} ;;
  update)  dc up -d --no-deps --build "${2:?usage: deployment.sh update <service>}" ;;
  push)
    grep -q '^DOCKERHUB_USER=local$' $ENV_FILE && { echo "Set DOCKERHUB_USER in $ENV_FILE first"; exit 1; }
    dc build frontend backend
    dc push frontend backend
    ;;
  *) sed -n '2,13p' "$0"; exit 2 ;;
esac
