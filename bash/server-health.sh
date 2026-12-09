#!/usr/bin/env bash
# Server health check.  Usage: ./server-health.sh <log_file>
# Exit code: 0 = all good, 1 = something critical is wrong, 2 = wrong usage

# Limits. Change them from outside, e.g.  DISK_WARN=70 ./server-health.sh /tmp/h.log
CPU_WARN=${CPU_WARN:-80}
MEM_WARN=${MEM_WARN:-80}
DISK_WARN=${DISK_WARN:-80}
DISK_CRIT=${DISK_CRIT:-90}
DISK_PATHS=${DISK_PATHS:-/}
BACKEND_URL=${BACKEND_URL:-http://127.0.0.1:5000/health}

# ---- 1. Check the input ----
LOG=$1
[ $# -ne 1 ] || [ -z "$LOG" ] && { echo "Usage: $0 <log_file>"; exit 2; }
[ -d "$LOG" ] && { echo "ERROR: $LOG is a folder, I need a file name"; exit 2; }
touch "$LOG" 2>/dev/null || { echo "ERROR: cannot write to $LOG"; exit 2; }

for value in $CPU_WARN $MEM_WARN $DISK_WARN $DISK_CRIT; do
  case $value in ''|*[!0-9]*) echo "ERROR: limits must be numbers, got '$value'"; exit 2 ;; esac
done

# ---- 2. Write a line with the time to the screen and the log ----
CRITICAL=0
WARNINGS=0
log() {   # log LEVEL "message"
  echo "$(date '+%F %T%z') [$1] $2" | tee -a "$LOG"
  [ "$1" = WARN ] && WARNINGS=$((WARNINGS + 1))
  [ "$1" = CRIT ] && CRITICAL=$((CRITICAL + 1))
  return 0
}

# ---- 3. The checks ----
check_cpu() {
  idle=$(vmstat 1 2 | tail -1 | awk '{print $15}')   # measured over 1 second
  used=$((100 - idle))
  if [ "$used" -ge "$CPU_WARN" ]; then log WARN "CPU ${used}% (limit ${CPU_WARN}%)"
  else log OK "CPU ${used}%"; fi
}

check_memory() {   # column 7 of "free" = memory still available (cache can be freed)
  used=$(free | awk '/^Mem:/ {printf "%d", ($2 - $7) * 100 / $2}')
  if [ "$used" -ge "$MEM_WARN" ]; then log WARN "Memory ${used}% (limit ${MEM_WARN}%)"
  else log OK "Memory ${used}%"; fi
}

check_disk() {
  for path in $DISK_PATHS; do
    # df shows disk usage; take the Use% column (5th) and remove the % sign
  used=$(df -P "$path" 2>/dev/null | awk 'NR==2 {print $5}' | tr -d '%')
    if   [ -z "$used" ];             then log CRIT "Disk $path cannot be read"
    elif [ "$used" -ge "$DISK_CRIT" ]; then log CRIT "Disk $path ${used}% (critical limit ${DISK_CRIT}%)"
    elif [ "$used" -ge "$DISK_WARN" ]; then log WARN "Disk $path ${used}% (limit ${DISK_WARN}%)"
    else log OK "Disk $path ${used}%"; fi
  done
}

check_nginx() {
  # pgrep -x: is there a process named exactly "nginx"?
  if pgrep -x nginx >/dev/null; then log OK "NGINX is running"
  else log CRIT "NGINX is NOT running"; fi
}

check_port() {
  # ss -ltn lists listening TCP ports; grep looks for this one
  if ss -ltn | grep -q ":$1 "; then log OK "Port $1 is listening"
  else log CRIT "Port $1 is NOT listening"; fi
}

check_backend() {   # only look at the HTTP status code
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$BACKEND_URL")
  if [ "$code" = 200 ]; then log OK "Backend $BACKEND_URL returned 200"
  else log CRIT "Backend $BACKEND_URL failed (HTTP $code)"; fi
}

# ---- 4. Run everything ----
log INFO "---- health check on $(hostname) ----"
check_cpu
check_memory
check_disk
check_nginx
check_port 80
check_port 443
check_backend
log INFO "summary: critical=$CRITICAL warnings=$WARNINGS"

[ "$CRITICAL" -gt 0 ] && exit 1
exit 0
