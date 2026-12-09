#!/usr/bin/env bash
# Runs the whole assignment on a fresh Ubuntu LAB server and saves the output of every step.
# Usage: sudo ./run-on-server.sh
# It creates users, installs NGINX, replaces the default site, adds cron jobs, stops NGINX and
# the API for a few seconds to test failures, and runs the firewall lab (a rule on a lab link
# only, removed at the end). Do not use it on a real server.
[ "$EUID" -eq 0 ] || { echo "Run with sudo"; exit 1; }
[ -d /run/systemd/system ] || { echo "This needs a VM or EC2 server with systemd"; exit 1; }
cd "$(dirname "$0")"

OUT=evidence/server-results
mkdir -p $OUT
rm -f $OUT/*.txt
problems=0

# if something stops half way, make sure the services are running again
trap 'systemctl start nginx company-api >/dev/null 2>&1' EXIT

# step <output file> <exit code we expect> <command>
step() {
  echo "== $3"
  echo "\$ $3" >> $OUT/$1
  bash -c "$3" >> $OUT/$1 2>&1
  code=$?
  echo "exit=$code" >> $OUT/$1
  echo >> $OUT/$1
  if [ $code -ne $2 ]; then echo "   UNEXPECTED exit $code (wanted $2), see $OUT/$1"; problems=$((problems + 1)); fi
}

step 00-environment.txt 0 "date; grep PRETTY_NAME /etc/os-release; uname -r; systemd-detect-virt; nproc; free -h; df -h /; ip -br addr"

# 1. Linux: users, groups, permissions
step 01-linux.txt 0 "./linux/setup-users.sh"
step 01-linux.txt 0 "./linux/test-permissions.sh"
step 01-linux.txt 0 "./linux/reproduce-permission-issue.sh"
step 02-disk-process.txt 0 "df -h; df -i"
step 02-disk-process.txt 0 "du -xh --max-depth=1 / 2>/dev/null | sort -rh | head -6"
step 02-disk-process.txt 0 "du -xh --max-depth=1 /var 2>/dev/null | sort -rh | head -6"
step 02-disk-process.txt 0 "ps -eo pid,ppid,user,comm,%cpu,%mem --sort=-%cpu | head -8"
step 02-disk-process.txt 0 "ps -eo pid,ppid,user,comm,%cpu,%mem --sort=-%mem | head -8"

# 2. NGINX + HTTPS in front of the app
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

# 3. Health check + cron, and a failure test
step 04-monitoring.txt 0 "install -m 755 bash/server-health.sh linux/backup-script.sh /usr/local/bin/"
step 04-monitoring.txt 0 "install -m 644 bash/server-health.cron /etc/cron.d/server-health && install -m 644 linux/backup.cron /etc/cron.d/company-app-backup && install -m 644 bash/server-health.logrotate /etc/logrotate.d/server-health"
step 04-monitoring.txt 0 "server-health.sh /var/log/server-health.log"
step 04-monitoring.txt 1 "systemctl stop nginx; server-health.sh /var/log/server-health.log; code=\$?; systemctl start nginx; exit \$code"

# 4. Backup, then restore into a new folder and compare with the live app
step 05-backup-restore.txt 0 "backup-script.sh"
step 05-backup-restore.txt 0 "dir=\$(mktemp -d); archive=\$(ls -1 /opt/company-app/backups/company-app_*.tar.gz | tail -1); ./linux/restore.sh \$archive \$dir && diff -r /opt/company-app/app \$dir/app && echo 'restore matches the live app'; code=\$?; rm -rf \$dir; exit \$code"

# 5. Networking: the firewall fault on this same app
step 06-networking.txt 0 "./networking/reproduce-firewall-fault.sh"

# give the output files back to the person who ran sudo
[ -n "$SUDO_USER" ] && chown -R $SUDO_USER: $OUT

echo
if [ $problems -gt 0 ]; then echo "$problems step(s) need a look"; exit 1; fi
echo "All steps passed. Results are in $OUT"
