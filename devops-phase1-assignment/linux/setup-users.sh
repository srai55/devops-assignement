#!/usr/bin/env bash
# Assignment 1: create the teams, users, folders and permissions. Safe to run again.
# Usage: sudo ./setup-users.sh
set -e
[ "$EUID" -eq 0 ] || { echo "Run with sudo"; exit 1; }

APP=/opt/company-app

# the acl package gives us setfacl
command -v setfacl >/dev/null || { apt-get update -qq; apt-get install -y -qq acl; }

# ---- 1. Groups (one per team) ----
for group in developers devops monitoring; do
  # create the group only if it does not exist yet
  getent group $group >/dev/null || groupadd $group
done

# ---- 2. Users, each in their team's group ----
add_user() {   # add_user <name> <group>
  # create the user (with a home folder) only if missing
  id $1 &>/dev/null || useradd -m -s /bin/bash $1
  # put the user in the group (-a = add, keep their other groups)
  usermod -aG $2 $1
}
add_user dev1 developers
add_user dev2 developers
add_user ops1 devops
add_user mon1 monitoring

# the account the application runs as: it cannot log in
id companyapp &>/dev/null || useradd -r -s /usr/sbin/nologin companyapp

# ---- 3. Folders ----
# one folder each for: application files, logs, backups, configuration
mkdir -p $APP/app $APP/logs $APP/backups $APP/config

# The leading 2 in 2770 is "setgid": new files get the folder's group,
# so everyone in the team can edit each other's files.
# chown = who owns it (user:group)   chmod = who may read(4) write(2) enter(1)
# 770 = owner and group can do everything, others nothing
chown root:developers   $APP/app;     chmod 2770 $APP/app       # developers edit the app
chown root:devops       $APP/config;  chmod 2770 $APP/config    # only devops touch the config
chown companyapp:devops $APP/logs;    chmod 2770 $APP/logs      # the app writes logs, devops manage
chown root:devops       $APP/backups; chmod 2750 $APP/backups   # 750 = group can only read

# ---- 4. ACLs: let a second group in (a folder only has one owner group) ----
# -d means "default": new files inside inherit it
# app: devops can manage it, the app account can only read
setfacl    -m g:devops:rwx,g:companyapp:rx $APP/app
setfacl -d -m g:developers:rwx,g:devops:rwx,g:companyapp:rx,o::--- $APP/app
# config: devops only (o::--- = everybody else gets nothing)
setfacl -d -m g:devops:rwx,o::--- $APP/config
# logs: monitoring can read and open the folder (rx) but not change anything
setfacl    -m g:monitoring:rx $APP/logs
setfacl -d -m g:devops:rwx,g:monitoring:rx,o::--- $APP/logs

echo "Done. Check with: getfacl $APP/app"
