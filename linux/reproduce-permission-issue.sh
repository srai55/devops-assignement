#!/usr/bin/env bash
# Problem: "dev1 is in the right group but cannot change the file". Reproduce it, find it, fix it.
# Usage: sudo ./reproduce-permission-issue.sh
[ "$EUID" -eq 0 ] || { echo "Run with sudo"; exit 1; }

FILE=/opt/company-app/app/settings.py

try_write() {
  if runuser -u dev1 -- bash -c "echo change >> $FILE" 2>/dev/null; then
    echo "dev1 write: OK"
  else
    echo "dev1 write: Permission denied"
  fi
}

echo "== 1. Break it: root makes a file elsewhere and MOVES it in"
echo "   (mv keeps the old owner and mode; setgid only applies to files created in the folder)"
rm -f $FILE /tmp/settings.py
echo "DEBUG=False" > /tmp/settings.py
mv /tmp/settings.py $FILE
try_write

echo "== 2. Investigate"
id dev1                      # is dev1 really in the group?
ls -l $FILE                  # who owns the file, which mode?
getfacl -p $FILE             # any ACL?
namei -l $FILE               # can dev1 enter every folder on the path?

echo "== 3. Fix: right group + group write (never chmod 777)"
chgrp developers $FILE
chmod 660 $FILE
setfacl -m g:devops:rw,g:companyapp:r $FILE
try_write
ls -l $FILE
