#!/usr/bin/env bash
# Reproduces "developer is in the right group but cannot modify a file", then fixes it.
set -u
[[ $EUID -eq 0 ]] || { echo "Run with sudo" >&2; exit 1; }
F=/opt/company-app/app/settings.py
try() { if runuser -u dev1 -- bash -c "echo change >> $F" 2>/dev/null; then echo "dev1 write: OK"; else echo "dev1 write: Permission denied"; fi; }

echo "== Break: root creates a file elsewhere and MOVES it in (mv keeps the old owner and mode)"
rm -f "$F" /tmp/settings.py
(umask 022; echo "DEBUG=False" > /tmp/settings.py)
mv /tmp/settings.py "$F"
try
echo "== Investigate"
id dev1
ls -l "$F"
getfacl -p "$F"
namei -l "$F"
lsattr "$F" 2>/dev/null || true
echo "== Fix: correct the group and group-write bit (no chmod 777)"
chgrp developers "$F"
chmod 660 "$F"
setfacl -m g:devops:rw,g:companyapp:r "$F"
try
ls -l "$F"
