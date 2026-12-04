#!/usr/bin/env bash
# Proves the access rules. Usage: sudo ./test-permissions.sh
set -u
BASE=/opt/company-app
fail=0
check() {  # check <allow|deny> <user> <description> <command>
  if runuser -u "$2" -- bash -c "$4" &>/dev/null; then got=allow; else got=deny; fi
  if [[ $got == "$1" ]]; then r=PASS; else r=FAIL; fail=1; fi
  printf '%-4s %-5s %-5s %s\n' "$r" "$2" "$got" "$3"
}
echo "demo log line" > "$BASE/logs/demo.log"
echo "DB_PASSWORD=example-only" > "$BASE/config/demo.env"
chmod 640 "$BASE/logs/demo.log"   # monitoring read comes from the folder default ACL
chmod 660 "$BASE/config/demo.env"   # on files with ACLs the group bits are the ACL mask
rm -f "$BASE/app/demo.txt"

check allow dev1   "create app file"          "echo v1 > $BASE/app/demo.txt"
check allow dev2   "edit teammate's app file" "echo v2 >> $BASE/app/demo.txt"
check allow ops1   "edit app file"            "echo ops >> $BASE/app/demo.txt"
check allow ops1   "edit config"              "echo X=1 >> $BASE/config/demo.env"
check allow mon1   "read log"                 "cat $BASE/logs/demo.log"
check deny  mon1   "modify log"               "echo x >> $BASE/logs/demo.log"
check deny  mon1   "delete log"               "rm -f $BASE/logs/demo.log"
check deny  mon1   "read config"              "cat $BASE/config/demo.env"
check deny  dev1   "read config"              "cat $BASE/config/demo.env"
check deny  nobody "read config"              "cat $BASE/config/demo.env"
rm -f "$BASE/app/demo.txt" "$BASE/logs/demo.log" "$BASE/config/demo.env"
exit $fail
