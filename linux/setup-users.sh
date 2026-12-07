#!/usr/bin/env bash
# Assignment 1: teams, users, directories and permissions. Safe to run again.
# Usage: sudo ./setup-users.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run with sudo" >&2; exit 1; }

BASE=/opt/company-app
command -v setfacl >/dev/null || { apt-get update -qq; apt-get install -y -qq acl; }

for g in developers devops monitoring; do
  getent group "$g" >/dev/null || groupadd "$g"
done

add_user() {  # add_user <name> <group>
  id "$1" &>/dev/null || useradd -m -s /bin/bash "$1"
  usermod -aG "$2" "$1"
}
add_user dev1 developers
add_user dev2 developers
add_user ops1 devops
add_user mon1 monitoring

# Service account that runs the application (no login)
id companyapp &>/dev/null || useradd -r -s /usr/sbin/nologin companyapp

mkdir -p "$BASE"/{app,logs,backups,config}
chown root:root "$BASE"; chmod 755 "$BASE"

# 2xxx = setgid: new files inherit the folder's group
chown root:developers "$BASE/app";     chmod 2770 "$BASE/app"
chown root:devops     "$BASE/config";  chmod 2770 "$BASE/config"
chown companyapp:devops "$BASE/logs";  chmod 2770 "$BASE/logs"
chown root:devops     "$BASE/backups"; chmod 2750 "$BASE/backups"

# ACLs give a second group access. -d = default ACL, inherited by new files.
setfacl -m g:devops:rwx,g:companyapp:rx "$BASE/app"
setfacl -d -m g:developers:rwx,g:devops:rwx,g:companyapp:rx,o::--- "$BASE/app"
setfacl -d -m g:devops:rwx,o::--- "$BASE/config"
setfacl -m g:monitoring:rx "$BASE/logs"
setfacl -d -m g:devops:rwx,g:monitoring:rx,o::--- "$BASE/logs"

echo "Done. Verify with: getfacl $BASE/{app,config,logs,backups}"
