#!/usr/bin/env bash
# Backs up the app folder into a new timestamped archive and keeps only the newest few.
# Usage: backup-script.sh [SOURCE_DIR] [BACKUP_DIR] [KEEP]
umask 077                       # backups contain config files: owner only

SOURCE=${1:-/opt/company-app}
BACKUPS=${2:-$SOURCE/backups}
KEEP=${3:-7}

die() { echo "$(date '+%F %T') ERROR: $1" >&2; exit 1; }

[ -d "$SOURCE" ] || die "source $SOURCE does not exist"
mkdir -p "$BACKUPS"

# the time is in the name, so a new backup never overwrites an old one
FILE=$BACKUPS/company-app_$(date '+%Y-%m-%d_%H%M%S').tar.gz
[ -e "$FILE" ] && die "$FILE already exists"

# 1. write to a .partial file first, so a half-written backup never looks finished
#    (the backups folder itself is skipped)
# tar flags: -c create, -z gzip, -f file name, -C go into the folder first, --acls keep ACLs
tar --acls --exclude="./$(basename "$BACKUPS")" -czf "$FILE.partial" -C "$SOURCE" .
code=$?
# tar exit 1 only means "a file changed while reading" (e.g. a log). Higher is a real error.
if [ $code -gt 1 ]; then rm -f "$FILE.partial"; die "tar failed (code $code)"; fi

# 2. check the archive can be read, then give it its final name
# tar -t only lists the contents: if that works, the archive is readable
tar -tzf "$FILE.partial" >/dev/null || { rm -f "$FILE.partial"; die "archive is corrupt"; }
mv "$FILE.partial" "$FILE"

# 3. a checksum, so restore can prove the file was not damaged
# (sha256sum makes a fingerprint of the file; restore compares against it)
(cd "$BACKUPS" && sha256sum "$(basename "$FILE")" > "$(basename "$FILE").sha256")
echo "$(date '+%F %T') backup created: $FILE ($(du -h "$FILE" | cut -f1))"

# 4. keep the newest $KEEP archives and delete the rest (names sort by date)
# ls lists backups, sort -r puts the newest first, tail skips the newest $KEEP and gives the rest
for old in $(ls -1 "$BACKUPS"/company-app_*.tar.gz | sort -r | tail -n +$((KEEP + 1))); do
  rm -f "$old" "$old.sha256"
  echo "$(date '+%F %T') removed old backup: $old"
done
