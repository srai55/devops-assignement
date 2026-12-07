Screenshots to take on your VM for the Linux part:
- output of `sudo ./linux/test-permissions.sh`
- output of `sudo ./linux/reproduce-permission-issue.sh`
- `getfacl /opt/company-app/{app,config,logs,backups}`
- the top-5 directories command and the `ps` CPU / memory output
- `ls -lh /opt/company-app/backups` and the output of `restore.sh`
- health script: one healthy run, one with NGINX stopped, and `/var/log/server-health.log` showing cron runs
