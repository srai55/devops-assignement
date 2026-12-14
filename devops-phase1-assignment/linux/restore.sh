#!/usr/bin/env bash
# Restores a backup into a NEW folder. It never overwrites the live app.
# Usage: restore.sh <archive.tar.gz> <empty_target_dir>
if [ $# -ne 2 ]; then echo "Usage: $0 <archive.tar.gz> <empty_target_dir>"; exit 2; fi
ARCHIVE=$1
TARGET=$2

[ -f "$ARCHIVE" ] || { echo "No such archive: $ARCHIVE"; exit 1; }
if [ -d "$TARGET" ] && [ -n "$(ls -A "$TARGET")" ]; then echo "$TARGET is not empty"; exit 1; fi

# 1. is the archive still the same as when it was made?
# sha256sum -c compares the file with the fingerprint saved at backup time
(cd "$(dirname "$ARCHIVE")" && sha256sum -c "$(basename "$ARCHIVE").sha256") || exit 1

# 2. unpack into the new folder, keeping owners and permissions
mkdir -p "$TARGET"
# tar flags: -x extract, -z gzip, -p keep permissions, -f file name, -C target folder
tar --acls -xzpf "$ARCHIVE" -C "$TARGET" || exit 1

echo "Restored to $TARGET. Check it, then copy what you need into the live folder."
