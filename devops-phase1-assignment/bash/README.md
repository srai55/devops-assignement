# Server health script

```bash
sudo install -m 755 bash/server-health.sh /usr/local/bin/
sudo /usr/local/bin/server-health.sh /var/log/server-health.log; echo $?
sudo install -m 644 bash/server-health.cron /etc/cron.d/server-health
sudo install -m 644 bash/server-health.logrotate /etc/logrotate.d/server-health
```
| Exit code | Meaning |
|---|---|
| 0 | healthy (warnings possible) |
| 1 | a critical check failed |
| 2 | missing or invalid input |

Critical: NGINX down, port 80 or 443 not listening, backend not returning 200, disk >= 90%.
Warning: CPU, memory or disk >= 80%.
Settings: `CPU_WARN MEM_WARN DISK_WARN DISK_CRIT DISK_PATHS BACKEND_URL`.

## Simulate failures
```bash
sudo systemctl stop nginx; sudo server-health.sh /tmp/h.log; echo $?; sudo systemctl start nginx
# safe "disk full": a tiny in-memory disk, not your real one
sudo mkdir -p /mnt/testdisk && sudo mount -t tmpfs -o size=20M tmpfs /mnt/testdisk
sudo dd if=/dev/zero of=/mnt/testdisk/big bs=1M count=19
sudo DISK_PATHS=/mnt/testdisk server-health.sh /tmp/h.log; echo $?
sudo umount /mnt/testdisk
```
Test output: `../evidence/04-monitoring.txt`.
