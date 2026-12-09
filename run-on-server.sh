#!/usr/bin/env bash
# Runs the assignments on a fresh Ubuntu LAB server and saves the results.
# Usage: sudo ./run-on-server.sh
# It creates users, installs NGINX, replaces the default site, adds cron jobs,
# stops NGINX and the API for a few seconds to test failures, and runs the firewall lab
# (a DROP rule limited to a lab interface, removed again at the end). Do not use on a real server.
set -u
[[ $EUID -eq 0 ]] || { echo "Run with sudo" >&2; exit 1; }
[[ -d /run/systemd/system ]] || { echo "This needs a VM or EC2 server with systemd" >&2; exit 1; }
cd "$(dirname "$0")" || exit 1
OUT=evidence/server-results
mkdir -p "$OUT"
FAILED=()
trap 'systemctl start nginx company-api >/dev/null 2>&1' EXIT

# step <file> <expected exit code> <command>
step() {
  local rc
  echo "== $3"
  { echo "\$ $3"; bash -c "$3" 2>&1; rc=$?; echo "exit=$rc"; echo; } >> "$OUT/$1"
  rc=$(tail -n 2 "$OUT/$1" | sed -n 's/^exit=//p')
  [[ $rc == "$2" ]] || { echo "   UNEXPECTED exit $rc (wanted $2), see $OUT/$1"; FAILED+=("$3"); }
}
rm -f "$OUT"/*.txt

step 00-environment.txt 0 "date; grep PRETTY_NAME /etc/os-release; uname -r; systemd-detect-virt || true; nproc; free -h; df -h /; ip -br addr"

step 01-linux.txt 0 "./linux/setup-users.sh"
step 01-linux.txt 0 "./linux/test-permissions.sh"
step 01-linux.txt 0 "./linux/reproduce-permission-issue.sh"

step 02-disk-process.txt 0 "df -h; df -i"
step 02-disk-process.txt 0 "du -xh --max-depth=1 / 2>/dev/null | sort -rh | head -6"
step 02-disk-process.txt 0 "du -xh --max-depth=1 /var 2>/dev/null | sort -rh | head -6"
step 02-disk-process.txt 0 "ps -eo pid,ppid,user,comm,%cpu,%mem --sort=-%cpu | head -8"
step 02-disk-process.txt 0 "ps -eo pid,ppid,user,comm,%cpu,%mem --sort=-%mem | head -8"

step 03-nginx.txt 0 "./nginx/setup-nginx.sh"
sleep 3
step 03-nginx.txt 0 "nginx -t"
step 03-nginx.txt 0 "systemctl is-active nginx company-frontend company-api"
step 03-nginx.txt 0 "systemctl is-enabled nginx company-frontend company-api"
step 03-nginx.txt 0 "curl -sI --noproxy '*' http://app.company.local/"
step 03-nginx.txt 0 "curl -skf --noproxy '*' -D - https://app.company.local/"
step 03-nginx.txt 0 "curl -skf --noproxy '*' https://app.company.local/api/hello; echo"
step 03-nginx.txt 0 "ss -ltnp"
step 03-nginx.txt 0 "systemctl stop company-api; curl -sk --noproxy '*' -o /dev/null -w 'API stopped: HTTP %{http_code}\n' https://app.company.local/api/hello; systemctl start company-api; sleep 2; tail -n 3 /var/log/nginx/company-app.error.log"

step 04-monitoring.txt 0 "install -m 755 bash/server-health.sh linux/backup-script.sh /usr/local/bin/"
step 04-monitoring.txt 0 "install -m 644 bash/server-health.cron /etc/cron.d/server-health && install -m 644 linux/backup.cron /etc/cron.d/company-app-backup && install -m 644 bash/server-health.logrotate /etc/logrotate.d/server-health"
step 04-monitoring.txt 0 "server-health.sh /var/log/server-health.log"
step 04-monitoring.txt 1 "systemctl stop nginx; server-health.sh /var/log/server-health.log; rc=\$?; systemctl start nginx; exit \$rc"

step 05-backup-restore.txt 0 "backup-script.sh"
step 05-backup-restore.txt 0 "d=\$(mktemp -d); a=\$(ls -1 /opt/company-app/backups/company-app_*.tar.gz | tail -1); ./linux/restore.sh \"\$a\" \"\$d\" && diff -r /opt/company-app/app \"\$d/app\" && echo 'restore matches the live app'; rc=\$?; rm -rf \"\$d\"; exit \$rc"

step 06-networking.txt 0 "./networking/reproduce-firewall-fault.sh"

[[ -n ${SUDO_USER:-} ]] && chown -R "$SUDO_USER": "$OUT"
echo
if (( ${#FAILED[@]} )); then echo "${#FAILED[@]} step(s) need a look:"; printf '  - %s\n' "${FAILED[@]}"; exit 1; fi
echo "All steps passed. Results are in $OUT"
