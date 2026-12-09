#!/usr/bin/env bash
# Proves the permission rules. Usage: sudo ./test-permissions.sh
APP=/opt/company-app
failed=0

# check <allow|deny> <user> <what we try> <command>
check() {
  if runuser -u $2 -- bash -c "$4" &>/dev/null; then result=allow; else result=deny; fi
  if [ $result = $1 ]; then status=PASS; else status=FAIL; failed=1; fi
  printf '%-4s %-6s %-6s %s\n' $status $2 $result "$3"
}

# create the demo files
echo "demo log line" > $APP/logs/demo.log
echo "DB_PASSWORD=example-only" > $APP/config/demo.env
chmod 640 $APP/logs/demo.log
chmod 660 $APP/config/demo.env    # 660, not 640: with ACLs the group bits act as the ACL mask
rm -f $APP/app/demo.txt

check allow dev1   "create app file"          "echo v1 > $APP/app/demo.txt"
check allow dev2   "edit teammate's app file" "echo v2 >> $APP/app/demo.txt"
check allow ops1   "edit app file"            "echo ops >> $APP/app/demo.txt"
check allow ops1   "edit config"              "echo X=1 >> $APP/config/demo.env"
check allow mon1   "read log"                 "cat $APP/logs/demo.log"
check deny  mon1   "modify log"               "echo x >> $APP/logs/demo.log"
check deny  mon1   "delete log"               "rm -f $APP/logs/demo.log"
check deny  mon1   "read config"              "cat $APP/config/demo.env"
check deny  dev1   "read config"              "cat $APP/config/demo.env"
check deny  nobody "read config"              "cat $APP/config/demo.env"

rm -f $APP/app/demo.txt $APP/logs/demo.log $APP/config/demo.env
exit $failed
