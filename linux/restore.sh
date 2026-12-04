#!/usr/bin/env bash
# Verifies a backup and extracts it to a NEW staging folder. Never overwrites the live app.
# Usage: restore.sh <archive.tar.gz> <empty_target_dir>
set -euo pipefail
[[ $# -eq 2 ]] || { echo "Usage: $0 <archive.tar.gz> <empty_target_dir>" >&2; exit 2; }
ARCHIVE=$1 TARGET=$2
[[ -f $ARCHIVE ]] || { echo "No such archive: $ARCHIVE" >&2; exit 1; }
[[ ! -e $TARGET || -z $(ls -A "$TARGET") ]] || { echo "$TARGET is not empty" >&2; exit 1; }
(cd "$(dirname "$ARCHIVE")" && sha256sum -c "$(basename "$ARCHIVE").sha256")
mkdir -p "$TARGET"
tar --acls -xzpf "$ARCHIVE" -C "$TARGET"
echo "Restored to $TARGET. Check it, then copy what you need into the live folder."
