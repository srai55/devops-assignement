#!/usr/bin/env bash
# Backs up the application directory and keeps the newest N archives.
# Usage: backup-script.sh [SOURCE_DIR] [BACKUP_DIR] [KEEP]
set -euo pipefail
umask 077   # backups contain config files: owner only

SRC=${1:-/opt/company-app}
DEST=${2:-$SRC/backups}
KEEP=${3:-7}

log() { printf '%s %s\n' "$(date '+%F %T')" "$*"; }
die() { log "ERROR: $*" >&2; exit 1; }

[[ -d $SRC ]] || die "source $SRC does not exist"
[[ $KEEP =~ ^[1-9][0-9]*$ ]] || die "KEEP must be a positive number"
mkdir -p "$DEST"

exec 9>"$DEST/.lock"
flock -n 9 || die "another backup is already running"

STAMP=$(date '+%Y-%m-%d_%H%M%S')
FILE="$DEST/company-app_$STAMP.tar.gz"
[[ -e $FILE ]] && die "$FILE already exists, refusing to overwrite"
TMP="$FILE.partial"
trap 'rm -f "$TMP"' EXIT

# Exclude the backup folder itself. tar exit code 1 = a file (e.g. a log) changed while being read.
rc=0
tar --acls --exclude="./$(basename "$DEST")" -czf "$TMP" -C "$SRC" . || rc=$?
(( rc <= 1 )) || die "tar failed with code $rc"
tar -tzf "$TMP" >/dev/null || die "archive is corrupt"

mv -n "$TMP" "$FILE"
(cd "$DEST" && sha256sum "$(basename "$FILE")" > "$(basename "$FILE").sha256")
log "backup created: $FILE ($(du -h "$FILE" | cut -f1))"

# Retention: names sort by date, so remove everything except the newest KEEP
mapfile -t all < <(find "$DEST" -maxdepth 1 -name 'company-app_*.tar.gz' | sort -r)
for old in "${all[@]:$KEEP}"; do
  rm -f -- "$old" "$old.sha256"
  log "removed old backup: $old"
done
