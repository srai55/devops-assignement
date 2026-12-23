#!/usr/bin/env bash
# Runs the whole assignment on a fresh Ubuntu LAB server and saves the output of every step.
#
#   sudo ./run-on-server.sh                  automatic: runs everything, then says "All steps passed"
#   sudo ./run-on-server.sh --step           step by step: explains each step in plain words, shows the
#                                            command, waits for Enter, then shows the real output
#   sudo ./run-on-server.sh --step --trace   same, and also shows the commands each script runs inside
#
# It creates users, installs NGINX, replaces the default site, adds cron jobs, stops NGINX and
# the API for a few seconds to test failures, and runs the firewall lab (a rule on a lab link
# only, removed at the end). Do not use it on a real server.
[ "$EUID" -eq 0 ] || { echo "Run with sudo"; exit 1; }
[ -d /run/systemd/system ] || { echo "This needs a VM or EC2 server with systemd"; exit 1; }
cd "$(dirname "$0")"

STEP_MODE=0
TRACE=0
for arg in "$@"; do
  [ "$arg" = "--step" ] && STEP_MODE=1
  [ "$arg" = "--trace" ] && { STEP_MODE=1; TRACE=1; }
done

OUT=evidence/server-results
mkdir -p $OUT
rm -f $OUT/*.txt
problems=0

TMPD=$(mktemp -d); export TMPD
# if something stops half way, make sure the services are running again
trap 'systemctl start nginx company-api >/dev/null 2>&1; rm -rf "$TMPD"' EXIT

TOTAL=$(grep -c '^step ' "$0")      # how many steps there are
N=0                                 # which step we are on
PART=""

# part <title>: a heading that says which assignment the next steps belong to
part() {
  PART=$1
  printf '\n\033[1m######## %s\033[0m\n' "$1"
}

# show_cmd <n>: print the n-th shown command of the current step (used from inside a step)
show_cmd() { printf '$ %s\n' "$(sed -n "${1}p" "$TMPD/shown")"; }
export -f show_cmd
# the lab machine may have a proxy set; the page should show plain "curl", so it is handled here
curl() { command curl --noproxy '*' "$@"; }
export -f curl

# step <output file> <exit code we expect> <commands> [title] [how it works: lines separated by " // "]
#
# <commands> is one command per line, exactly as a person would type it.
#   plain line   shown on the page, then run. Its real output is saved right under it.
#   "@ line"     run but NOT shown (waits, cleanup)
# The exit code that is checked is the one of the LAST shown command.
step() {
  N=$((N + 1))
  local file=$1 want=$2 cmds=$3 title=${4:-$3} how=${5:-} script="" line n=0 shown_total
  : > "$TMPD/shown"
  shown_total=$(grep -vc '^@ ' <<<"$cmds")
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    if [[ $line == "@ "* ]]; then
      script+="{ ${line#@ }; } >/dev/null 2>&1 || true"$'\n'
    else
      n=$((n + 1)); printf '%s\n' "$line" >> "$TMPD/shown"
      if [ $n -lt $shown_total ]; then script+="show_cmd $n"$'\n'"$line || exit \$?"$'\n'
      else script+="show_cmd $n"$'\n'"$line"$'\n'"LAST=\$?"$'\n'; fi
    fi
  done <<<"$cmds"
  script+='exit ${LAST:-0}'

  if [ $STEP_MODE -eq 1 ]; then
    printf '\n\033[36m-- [step %s of %s] %s\033[0m\n' "$N" "$TOTAL" "$title"
    # the "how it works" hints, one short sentence per line
    if [ -n "$how" ]; then
      echo "$how" | sed 's# // #\n#g' | while read -r hint; do printf '\033[2m   - %s\033[0m\n' "$hint"; done
    fi
    printf '\033[33m'; sed 's/^/$ /' "$TMPD/shown"; printf '\033[0m'
    read -r -p "   press Enter to run it... " _
  else
    echo "== [step $N of $TOTAL] $title"
  fi

  # the evidence file says which assignment each block belongs to, then the title, the hints and every command
  if ! grep -qF "### $PART" $OUT/$file 2>/dev/null; then echo "### $PART" >> $OUT/$file; fi
  { printf '\n# %s\n' "$title"
    [ -n "$how" ] && echo "$how" | sed 's# // #\n#g' | while read -r hint; do printf '%% %s\n' "$hint"; done; } >> $OUT/$file

  if [ $TRACE -eq 1 ]; then
    # Also show the commands the script runs inside (lines starting with "+"), on screen only.
    # The grep hides plumbing lines (assignments, tests, loops, tee, date, awk...).
    HIDE="^[+]+ ('\[' |\[\[ |[A-Za-z_][A-Za-z0-9_]*=|printf |read |local |return|exit |set |:$|tee |date |hostname|tail |awk |tr |for |case |echo '[0-9]{4}-)"
    env SHELLOPTS=xtrace BASH_XTRACEFD=3 \
      bash -c "$script" 3> >(grep --line-buffered -vE "$HIDE" >&2) 2>&1 | tee -a $OUT/$file
    code=${PIPESTATUS[0]}
  elif [ $STEP_MODE -eq 1 ]; then
    bash -c "$script" 2>&1 | tee -a $OUT/$file      # show the result on screen and save it
    code=${PIPESTATUS[0]}
  else
    bash -c "$script" >> $OUT/$file 2>&1
    code=$?
  fi
  local result=PASS
  [ $code -eq $want ] || result=FAIL
  # a command may end its output without a newline; the result line must start on its own line
  [ -z "$(tail -c1 $OUT/$file)" ] || echo >> $OUT/$file
  echo "result=$result exit=$code" >> $OUT/$file

  [ $STEP_MODE -eq 1 ] && echo "   exit code: $code (expected $want)"
  if [ $code -ne $want ]; then echo "   UNEXPECTED exit $code (wanted $want), see $OUT/$file"; problems=$((problems + 1)); fi
}

step 00-environment.txt 0 "date
grep PRETTY_NAME /etc/os-release     # which Linux
uname -r                             # kernel version
systemd-detect-virt                  # VM or container?
nproc                                # CPUs
free -h                              # memory
df -h /                              # disk
ip -br addr                          # IP addresses" \
  "First, note down which machine this runs on" \
  "Which Linux version, how many CPUs, how much memory and disk, and the IP addresses // So anyone reading the results knows what they were produced on"

part "ASSIGNMENT 1 (Linux): users, groups, folders and permissions"
step 01-linux.txt 0 "./linux/setup-users.sh" \
  "Create the teams, the users and the folders, and decide who may touch what" \
  "Three groups: developers, devops, monitoring. Four users, each placed in their team's group // Four folders under /opt/company-app: app, logs, backups, config // chown picks the owner and group of a folder; chmod 2770 says the owner and the group can do everything and others nothing // The 2 in 2770 (setgid) means a new file automatically gets the folder's group, so teammates can edit each other's files // setfacl is for when a second group needs access too, for example devops also managing the app folder"
step 01-linux.txt 0 "./linux/test-permissions.sh" \
  "Prove the rules actually work, instead of just trusting them" \
  "It logs in as each user in turn and tries something: a developer edits the app, monitoring reads a log // PASS means the result was what we wanted. Monitoring must be able to read logs but not change or delete them // Everybody outside devops must be refused the config file, including a developer and the nobody user"
step 01-linux.txt 0 "./linux/reproduce-permission-issue.sh" \
  "Recreate the classic problem: a developer is in the right group but still cannot write" \
  "Cause: the file was created somewhere else and moved in with mv, so it kept its old owner and permissions // How to find it: id (is the user in the group?), ls -l (who owns the file?), getfacl (any ACL?), namei -l (can they enter every folder on the path?) // Fix: give the file the right group and group write (chgrp + chmod 660). Never chmod 777"

part "ASSIGNMENT 1 (Linux): disk space and processes"
step 02-disk-process.txt 0 "df -h                # space used and free
df -i                # inodes: how many more files the disk can hold" \
  "How full is the disk, and are we running out of file slots?" \
  "df -h shows space used and free. df -i shows inodes, the number of files a disk can hold // A disk can be full even with free space if the inodes run out"
step 02-disk-process.txt 0 "du -xh --max-depth=1 / 2>/dev/null | sort -rh | head -6" \
  "Find the biggest folders on the disk" \
  "du measures folder sizes, sort puts the biggest first, head keeps the top few // The biggest folder is the first suspect when the disk fills up"
step 02-disk-process.txt 0 "du -xh --max-depth=1 /var 2>/dev/null | sort -rh | head -6" \
  "Look inside /var, where logs and caches usually grow" \
  "Old rotated logs (.gz) and package caches are usually safe to clean. Databases, config files and anything unknown are not"
step 02-disk-process.txt 0 "ps -eo pid,ppid,user,comm,%cpu,%mem --sort=-%cpu | head -8" \
  "Which processes use the most CPU?" \
  "Check who owns the process, which process started it, and where its program file lives before deciding it is a problem // Warning signs: it runs from /tmp, it has a random name, or it makes odd outside connections"
step 02-disk-process.txt 0 "ps -eo pid,ppid,user,comm,%cpu,%mem --sort=-%mem | head -8" \
  "Which processes use the most memory?" \
  "Same idea sorted by memory. A process that keeps growing and never shrinks may be leaking memory"

part "ASSIGNMENTS 4 + 5 (NGINX): reverse proxy and HTTPS security. Done before the health check because the health check watches NGINX"
step 03-nginx.txt 0 "./nginx/setup-nginx.sh" \
  "[A4+A5] Put NGINX in front of the app and turn on HTTPS" \
  "The app has two parts: a frontend and an API. Both are set to listen only on this machine, so nobody can reach them directly // A self-signed certificate is created with openssl, enough for a lab (a real site would use a trusted one) // The NGINX site file is installed, switched on, and the default welcome site is removed // systemctl enable --now starts the services now and again after every reboot"
sleep 3
step 03-nginx.txt 0 "nginx -t" \
  "[A5] Check the NGINX settings for mistakes before using them" \
  "Always test first. If the settings contain a mistake, NGINX says exactly which line, and nothing is changed"
step 03-nginx.txt 0 "systemctl is-active nginx company-frontend company-api" \
  "[A4] Are NGINX and both parts of the app running right now?" \
  "active means running. Three actives mean the whole chain is up"
step 03-nginx.txt 0 "systemctl is-enabled nginx company-frontend company-api" \
  "[A4] Will they start again by themselves after a reboot?" \
  "enabled means yes. This is how the assignment's start after reboot requirement is met"
step 03-nginx.txt 0 "curl -sI app.company.local          # no https:// given, so curl uses plain HTTP" \
  "[A5] Visit the plain HTTP address and see where it sends us" \
  "301 means moved permanently. The Location line shows the https address // So anyone using HTTP is pushed to the secure version automatically"
step 03-nginx.txt 0 "curl -skf -D - https://app.company.local/" \
  "[A5] Visit the HTTPS address and look at the response headers" \
  "The security headers are there: Strict-Transport-Security, X-Frame-Options, Content-Security-Policy // The Server line shows just nginx, with no version number (server_tokens off), so attackers learn less"
step 03-nginx.txt 0 "curl -skf https://app.company.local/api/hello" \
  "[A4] Call the API through NGINX" \
  "Anything under /api/ goes to the API, everything else goes to the frontend // The API repeats back the headers it received. x_real_ip and x_forwarded_proto prove NGINX passes on the real visitor's details"
step 03-nginx.txt 0 "ss -ltnp" \
  "[A4] Which ports are open, and who is listening on them?" \
  "Ports 80 and 443 are open to everyone, held by NGINX // Ports 3000 and 5000 show 127.0.0.1, which means only this machine can reach them. That is how the backends stay hidden from the internet"
step 03-nginx.txt 0 "systemctl stop company-api       # stop the API on purpose
curl -sk -o /dev/null -w 'API stopped: HTTP %{http_code}\n' https://app.company.local/api/hello
systemctl start company-api      # start it again
@ sleep 2
tail -n 3 /var/log/nginx/company-app.error.log     # the real reason is in NGINX's error log" \
  "[A4] Break the API on purpose and see what visitors get" \
  "With the API stopped, NGINX has nothing to talk to and answers 502 (bad gateway) with our friendly error page // The error log gives the real reason: connection refused. That tells you the backend is down, not NGINX // The API is started again right after"

part "ASSIGNMENT 2 (Bash): health check script, cron and a failure test"
step 04-monitoring.txt 0 "install -m 755 bash/server-health.sh linux/backup-script.sh /usr/local/bin/" \
  "Put the scripts where cron can find them" \
  "install copies a file and sets who may do what with it in one command. 755 means everyone can run it, only the owner can change it"
step 04-monitoring.txt 0 "install -m 644 bash/server-health.cron /etc/cron.d/server-health
install -m 644 linux/backup.cron /etc/cron.d/company-app-backup
install -m 644 bash/server-health.logrotate /etc/logrotate.d/server-health" \
  "Schedule the health check and the backup, and stop the log growing forever" \
  "A cron line reads: minute hour day month weekday user command // The health check runs every 5 minutes. The backup runs daily at 01:30 // logrotate starts a new health log every week and keeps four old ones"
step 04-monitoring.txt 0 "server-health.sh /var/log/server-health.log" \
  "Run the health check on a healthy server" \
  "It does 7 checks: CPU, memory, disk, is NGINX running, is port 80 open, is port 443 open, does the backend answer // Each check writes one line with the time, either OK, WARN or CRIT, to the screen and to the log file // No CRIT anywhere means exit code 0"
step 04-monitoring.txt 1 "systemctl stop nginx                                   # stop NGINX on purpose
server-health.sh /var/log/server-health.log            # exits 1 because NGINX is down
@ systemctl start nginx" \
  "Break NGINX on purpose and see if the script notices" \
  "With NGINX stopped, three checks fail: NGINX is not running, port 80 and port 443 are not listening // The script ends with exit code 1. That is the signal that cron or a monitoring tool would alert on // NGINX is started again right after"

part "ASSIGNMENT 1 (Linux): scheduled backup and restore"
step 05-backup-restore.txt 0 "backup-script.sh" \
  "Make a backup of the app folder" \
  "The time is part of the file name, so a new backup never overwrites an older one // It is written to a .partial file first and renamed only after it is checked, so a half-made backup never looks finished // A checksum is saved next to it, and only the newest 7 backups are kept"
step 05-backup-restore.txt 0 "@ rm -rf /tmp/restore-test
./linux/restore.sh \"\$(ls -1t /opt/company-app/backups/company-app_*.tar.gz | head -1)\" /tmp/restore-test     # restore the newest backup into a new folder
diff -r /opt/company-app/app /tmp/restore-test/app && echo 'restore matches the live app'     # same as the live app?
@ rm -rf /tmp/restore-test" \
  "Prove the backup can really be restored" \
  "The checksum is compared first, to make sure the backup file is not damaged // It is unpacked into a brand new empty folder, never over the live app // diff compares the restored copy with the live app. No differences means the restore works"

part "ASSIGNMENT 3 (Networking): the firewall fault on this same app"
step 06-networking.txt 0 "./networking/reproduce-firewall-fault.sh" \
  "The story: SSH works but the website does not. Find out why" \
  "A pretend user is built on its own small network (a network namespace joined by a virtual cable) // A firewall rule is added that quietly drops traffic to ports 80 and 443. SSH on port 22 is untouched // Evidence: the user's request times out, and tcpdump shows the request (SYN) arriving but no reply (SYN-ACK) going back. So it is not DNS and not the app. The server is dropping it // iptables lists the rule with a counter going up. Deleting the rule fixes it, by IP and by domain"

# give the output files back to the person who ran sudo
[ -n "$SUDO_USER" ] && chown -R $SUDO_USER: $OUT

echo
if [ $problems -gt 0 ]; then echo "$problems step(s) need a look"; exit 1; fi
echo "All steps passed. Results are in $OUT"
