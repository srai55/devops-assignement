# Backup and recovery

```bash
sudo install -m 755 linux/backup-script.sh /usr/local/bin/
sudo install -m 644 linux/backup.cron /etc/cron.d/company-app-backup   # daily 01:30
sudo /usr/local/bin/backup-script.sh                                   # run once now
sudo ls -lh /opt/company-app/backups
```
- Name contains date and time, so nothing is overwritten. The script also refuses an existing name.
- Written as `.partial`, checked with `tar -tzf`, then renamed, so a half backup is never treated as good.
- `flock` stops two backups running together. `umask 077` keeps archives private.
- Keeps the newest 7 archives. With one cron run per day that is 7 days. Extra manual runs count too.
- Backups on the same server do not protect against disk loss. In production copy them off the server.

## Recovery
```bash
sudo ls -1t /opt/company-app/backups/*.tar.gz          # pick one
sudo ./linux/restore.sh /opt/company-app/backups/<file>.tar.gz /tmp/restore
sudo diff -r /tmp/restore/app /opt/company-app/app     # review
sudo systemctl stop company-frontend company-api
sudo ./linux/backup-script.sh                          # safety copy of the current state (see note)
sudo rsync -aAX /tmp/restore/app/    /opt/company-app/app/
sudo rsync -aAX /tmp/restore/config/ /opt/company-app/config/
sudo systemctl start company-frontend company-api
curl -k https://app.company.local/api/health
```
Note: the safety copy can push the oldest archive out of the 7. Copy the archive you are restoring from first.
Test output: `../evidence/05-backup-restore.txt`.
