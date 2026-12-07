#!/usr/bin/env bash
# Server health check.
# Usage: server-health.sh <log_file>
# Exit codes: 0 = healthy (warnings allowed), 1 = a critical check failed, 2 = bad usage
set -uo pipefail
export LC_ALL=C PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# Thresholds (override with environment variables)
CPU_WARN=${CPU_WARN:-80}
MEM_WARN=${MEM_WARN:-80}
DISK_WARN=${DISK_WARN:-80}
DISK_CRIT=${DISK_CRIT:-90}
DISK_PATHS=${DISK_PATHS:-/}
BACKEND_URL=${BACKEND_URL:-http://127.0.0.1:5000/health}

usage() { echo "Usage: $0 <log_file>" >&2; exit 2; }
bad()   { echo "ERROR: $*" >&2; exit 2; }

[[ ${1:-} == -h || ${1:-} == --help ]] && usage
[[ $# -eq 1 && -n $1 ]] || usage
LOG=$1
[[ -d $LOG ]] && bad "$LOG is a directory"
[[ -d $(dirname -- "$LOG") ]] || bad "folder $(dirname -- "$LOG") does not exist"
{ : >> "$LOG"; } 2>/dev/null || bad "cannot write to $LOG"
for v in CPU_WARN MEM_WARN DISK_WARN DISK_CRIT; do
  [[ ${!v} =~ ^([1-9][0-9]?|100)$ ]] || bad "$v must be a number from 1 to 100, got '${!v}'"
done

CRITICAL=0 WARNINGS=0
log() {  # log <LEVEL> <message>
  printf '%s [%-4s] %s\n' "$(date '+%F %T%z')" "$1" "$2" | tee -a "$LOG"
  case $1 in WARN) ((WARNINGS++)) ;; CRIT) ((CRITICAL++)) ;; esac
  return 0
}

check_cpu() {
  local a b c d e f g h t1 i1 t2 i2 used
  read -r _ a b c d e f g h _ < /proc/stat; t1=$((a+b+c+d+e+f+g+h)); i1=$((d+e))
  sleep 1
  read -r _ a b c d e f g h _ < /proc/stat; t2=$((a+b+c+d+e+f+g+h)); i2=$((d+e))
  used=$(( t2 > t1 ? 100 * ((t2-t1) - (i2-i1)) / (t2-t1) : 0 ))
  if (( used >= CPU_WARN )); then
    log WARN "CPU ${used}% (threshold ${CPU_WARN}%)"
    log INFO "top CPU: $(ps -eo pid,comm,%cpu --sort=-%cpu | sed -n '2,4p' | tr -s ' ' | tr '\n' ';')"
  else log OK "CPU ${used}%"; fi
}

check_mem() {
  local used
  used=$(awk '/^MemTotal/{t=$2} /^MemAvailable/{a=$2} END{printf "%d", (t-a)*100/t}' /proc/meminfo)
  if (( used >= MEM_WARN )); then
    log WARN "Memory ${used}% (threshold ${MEM_WARN}%)"
    log INFO "top memory: $(ps -eo pid,comm,%mem --sort=-%mem | sed -n '2,4p' | tr -s ' ' | tr '\n' ';')"
  else log OK "Memory ${used}%"; fi
}

check_disk() {
  local p used
  for p in $DISK_PATHS; do
    used=$(df -P -- "$p" 2>/dev/null | awk 'NR==2{gsub("%","",$5); print $5}')
    if [[ -z $used ]]; then log CRIT "Disk $p cannot be read"
    elif (( used >= DISK_CRIT )); then log CRIT "Disk $p ${used}% (critical ${DISK_CRIT}%)"
    elif (( used >= DISK_WARN )); then log WARN "Disk $p ${used}% (threshold ${DISK_WARN}%)"
    else log OK "Disk $p ${used}%"; fi
  done
}

check_nginx() {
  if pgrep -x nginx >/dev/null; then log OK "NGINX is running"; else log CRIT "NGINX is NOT running"; fi
}

check_port() {
  if [[ -n $(ss -H -ltn "sport = :$1") ]]; then log OK "Port $1 is listening"
  else log CRIT "Port $1 is NOT listening"; fi
}

check_backend() {
  local code
  code=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "$BACKEND_URL")
  if [[ $code == 200 ]]; then log OK "Backend $BACKEND_URL returned 200"
  else log CRIT "Backend $BACKEND_URL failed (HTTP $code)"; fi
}

log INFO "---- health check on $(hostname) ----"
check_cpu
check_mem
check_disk
check_nginx
check_port 80
check_port 443
check_backend
log INFO "summary: critical=$CRITICAL warnings=$WARNINGS"
(( CRITICAL == 0 )) || exit 1
exit 0
