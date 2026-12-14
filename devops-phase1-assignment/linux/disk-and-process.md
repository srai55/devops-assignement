# Disk space and high CPU / memory

## Top five directories
```bash
df -h; df -i                                    # space and inodes
sudo du -xh --max-depth=1 / 2>/dev/null | sort -rh | head -6   # first line is / itself
sudo du -xh --max-depth=1 /var 2>/dev/null | sort -rh | head -6  # drill down
sudo find / -xdev -type f -size +100M -exec ls -lh {} +
sudo lsof +L1                                   # deleted files still held open
```

## Is it safe to clean?
Check who uses it (`lsof <file>`), what it is, how old it is, and whether it must be kept.

| Item | Safe action |
|---|---|
| APT cache | `sudo apt clean` |
| journal | `sudo journalctl --vacuum-time=7d` |
| rotated logs `*.gz` older than 30 days | list first: `find /var/log -name '*.gz' -mtime +30`, then delete |
| active log that is huge | `sudo truncate -s 0 file`, then set up logrotate |
| deleted but still open file | restart or reload the process holding it |
| database files, config, unknown files | do **not** delete; ask the owner |

## High CPU or memory
```bash
ps -eo pid,ppid,user,%cpu,%mem,etime,cmd --sort=-%cpu | head
ps -eo pid,ppid,user,%cpu,%mem,etime,cmd --sort=-%mem | head
top        # P = sort by CPU, M = sort by memory
free -h; vmstat 1 5
```
For a suspicious PID:
```bash
sudo ls -l /proc/PID/exe /proc/PID/cwd      # where does it really run from?
sudo tr '\0' ' ' < /proc/PID/cmdline; echo
pstree -sp PID                              # who started it?
sudo ss -tunp | grep "pid=PID,"             # network connections
sudo lsof -p PID | head -30
systemctl status PID
dpkg -S "$(sudo readlink /proc/PID/exe)"    # does it belong to a package?
```
**Looks legitimate:** known service, packaged binary, expected user, a reason (backup, build, traffic).
**Looks problematic:** runs from `/tmp` or `/dev/shm`, binary shows `(deleted)`, random name, unknown outbound connections, strange cron entry.

Act gently: `renice`, then `kill PID` (SIGTERM), and `kill -9` only as a last resort. If you suspect a break-in, collect evidence and escalate before killing.
