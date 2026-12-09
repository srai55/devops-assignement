#!/usr/bin/env bash
# Runs the whole assignment on a fresh Ubuntu LAB server and saves the output of every step.
#
#   sudo ./run-on-server.sh           automatic: runs everything, then says "All steps passed"
#   sudo ./run-on-server.sh --step    step by step: shows what each command does and waits for Enter
#
# It creates users, installs NGINX, replaces the default site, adds cron jobs, stops NGINX and
# the API for a few seconds to test failures, and runs the firewall lab (a rule on a lab link
# only, removed at the end). Do not use it on a real server.
[ "$EUID" -eq 0 ] || { echo "Run with sudo"; exit 1; }
[ -d /run/systemd/system ] || { echo "This needs a VM or EC2 server with systemd"; exit 1; }
cd "$(dirname "$0")"

STEP_MODE=0
[ "$1" = "--step" ] && STEP_MODE=1

OUT=evidence/server-results
mkdir -p $OUT
rm -f $OUT/*.txt
problems=0

# if something stops half way, make sure the services are running again
trap 'systemctl start nginx company-api >/dev/null 2>&1' EXIT

TOTAL=$(grep -c '^step ' "$0")      # how many steps there are
N=0                                 # which step we are on
PART=""

# part <title>: a heading that says which assignment the next steps belong to
part() {
  PART=$1
  printf '\n\033[1m######## %s\033[0m\n' "$1"
}

# step <output file> <exit code we expect> <command> [what it does]
step() {
  N=$((N + 1))
  if [ $STEP_MODE -eq 1 ]; then
    printf '\n\033[36m-- [step %s of %s] %s\033[0m\n\033[33m$ %s\033[0m\n' "$N" "$TOTAL" "${4:-}" "$3"
    read -r -p "   press Enter to run it... " _
  else
    echo "== [step $N of $TOTAL] $3"
  fi

  # the evidence file says which assignment each block belongs to
  if ! grep -qF "### $PART" $OUT/$1 2>/dev/null; then echo "### $PART" >> $OUT/$1; echo >> $OUT/$1; fi
  echo "\$ $3" >> $OUT/$1
  if [ $STEP_MODE -eq 1 ]; then
    # Show the commands as they run (lines starting with "+"), then the output.
    # xtrace prints each command; BASH_XTRACEFD=3 sends that to the screen only, so the
    # saved evidence file contains just the normal output. SHELLOPTS makes scripts started
    # from this command (setup-users.sh and so on) show their commands too.
    # The grep hides bookkeeping lines (variable assignments, [ ] tests, printf, exit),
    # so only the commands that do the real work are shown.
    HIDE="^[+]+ ('\[' |\[\[ |[A-Za-z_][A-Za-z0-9_]*=|printf |read |local |return|exit |set |:$)"
    env SHELLOPTS=xtrace BASH_XTRACEFD=3 \
      bash -c "$3" 3> >(grep --line-buffered -vE "$HIDE" >&2) 2>&1 | tee -a $OUT/$1
    code=${PIPESTATUS[0]}
  else
    bash -c "$3" >> $OUT/$1 2>&1
    code=$?
  fi
  echo "exit=$code" >> $OUT/$1
  echo >> $OUT/$1

  [ $STEP_MODE -eq 1 ] && echo "   exit code: $code (expected $2)"
  if [ $code -ne $2 ]; then echo "   UNEXPECTED exit $code (wanted $2), see $OUT/$1"; problems=$((problems + 1)); fi
}

step 00-environment.txt 0 "date; grep PRETTY_NAME /etc/os-release; uname -r; systemd-detect-virt; nproc; free -h; df -h /; ip -br addr" \
  "Note which machine this runs on: OS, kernel, CPUs, memory, disk, IP addresses"

part "ASSIGNMENT 1 (Linux): users, groups, folders and permissions"
step 01-linux.txt 0 "./linux/setup-users.sh" \
  "Create the groups, users, /opt/company-app folders, ownership, setgid and ACLs"
step 01-linux.txt 0 "./linux/test-permissions.sh" \
  "Prove the rules: developers can edit, monitoring can only read logs, outsiders see nothing"
step 01-linux.txt 0 "./linux/reproduce-permission-issue.sh" \
  "Reproduce 'in the group but cannot write', investigate it, fix it without chmod 777"

part "ASSIGNMENT 1 (Linux): disk space and processes"
step 02-disk-process.txt 0 "df -h; df -i" \
  "Disk space and inodes (a disk can be 'full' with free space if inodes run out)"
step 02-disk-process.txt 0 "du -xh --max-depth=1 / 2>/dev/null | sort -rh | head -6" \
  "Top directories by size on / (the biggest is the first suspect)"
step 02-disk-process.txt 0 "du -xh --max-depth=1 /var 2>/dev/null | sort -rh | head -6" \
  "Same inside /var, where logs and caches usually grow"
step 02-disk-process.txt 0 "ps -eo pid,ppid,user,comm,%cpu,%mem --sort=-%cpu | head -8" \
  "Processes using the most CPU, with their owner and parent"
step 02-disk-process.txt 0 "ps -eo pid,ppid,user,comm,%cpu,%mem --sort=-%mem | head -8" \
  "Processes using the most memory"

part "ASSIGNMENTS 4 + 5 (NGINX): reverse proxy and HTTPS security. Done before the health check because the health check watches NGINX"
step 03-nginx.txt 0 "./nginx/setup-nginx.sh" \
  "[A4+A5] Install the backends, make a self-signed certificate, install the NGINX config, start everything"
sleep 3
step 03-nginx.txt 0 "nginx -t" \
  "[A5] Validate the NGINX config before applying it"
step 03-nginx.txt 0 "systemctl is-active nginx company-frontend company-api" \
  "[A4] Are NGINX and both backends running right now?"
step 03-nginx.txt 0 "systemctl is-enabled nginx company-frontend company-api" \
  "[A4] Will they start again after a reboot?"
step 03-nginx.txt 0 "curl -sI --noproxy '*' http://app.company.local/" \
  "[A5] HTTP must answer 301 and redirect to HTTPS"
step 03-nginx.txt 0 "curl -skf --noproxy '*' -D - https://app.company.local/" \
  "[A5] HTTPS frontend: shows the security headers and no NGINX version"
step 03-nginx.txt 0 "curl -skf --noproxy '*' https://app.company.local/api/hello; echo" \
  "[A4] /api/ must reach the API, which echoes back the client IP headers"
step 03-nginx.txt 0 "ss -ltnp" \
  "[A4] Listening ports: 80/443 on all addresses, 3000/5000 only on 127.0.0.1 (backends not exposed)"
step 03-nginx.txt 0 "systemctl stop company-api; curl -sk --noproxy '*' -o /dev/null -w 'API stopped: HTTP %{http_code}\n' https://app.company.local/api/hello; systemctl start company-api; sleep 2; tail -n 3 /var/log/nginx/company-app.error.log" \
  "[A4] Troubleshooting case: stop only the API, /api/ gives 502 and the error log shows why"

part "ASSIGNMENT 2 (Bash): health check script, cron and a failure test"
step 04-monitoring.txt 0 "install -m 755 bash/server-health.sh linux/backup-script.sh /usr/local/bin/" \
  "Install the scripts where cron can find them"
step 04-monitoring.txt 0 "install -m 644 bash/server-health.cron /etc/cron.d/server-health && install -m 644 linux/backup.cron /etc/cron.d/company-app-backup && install -m 644 bash/server-health.logrotate /etc/logrotate.d/server-health" \
  "Install the cron jobs (health every 5 minutes, backup daily) and the log rotation"
step 04-monitoring.txt 0 "server-health.sh /var/log/server-health.log" \
  "Run the health check on a healthy server: all OK, exit 0"
step 04-monitoring.txt 1 "systemctl stop nginx; server-health.sh /var/log/server-health.log; code=\$?; systemctl start nginx; exit \$code" \
  "Stop NGINX on purpose: the script must report CRIT and exit 1 (then NGINX is started again)"

part "ASSIGNMENT 1 (Linux): scheduled backup and restore"
step 05-backup-restore.txt 0 "backup-script.sh" \
  "Make a new timestamped backup of /opt/company-app"
step 05-backup-restore.txt 0 "dir=\$(mktemp -d); archive=\$(ls -1 /opt/company-app/backups/company-app_*.tar.gz | tail -1); ./linux/restore.sh \$archive \$dir && diff -r /opt/company-app/app \$dir/app && echo 'restore matches the live app'; code=\$?; rm -rf \$dir; exit \$code" \
  "Restore the newest backup into a new folder and compare it with the live app"

part "ASSIGNMENT 3 (Networking): the firewall fault on this same app"
step 06-networking.txt 0 "./networking/reproduce-firewall-fault.sh" \
  "Break port 80/443 with a firewall rule, find it with tcpdump and iptables, fix it, retest"

# give the output files back to the person who ran sudo
[ -n "$SUDO_USER" ] && chown -R $SUDO_USER: $OUT

echo
if [ $problems -gt 0 ]; then echo "$problems step(s) need a look"; exit 1; fi
echo "All steps passed. Results are in $OUT"
