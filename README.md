# DevOps Phase 1 Assignment

Linux administration, Bash automation, networking troubleshooting, NGINX reverse proxy and security.

## Environment
Target: Ubuntu 22.04/24.04 on a local VM or AWS EC2, with systemd and sudo.
Record your own details here before submitting: OS version, VM type, IP address.

## Architecture
```
user --443--> NGINX --/-------> frontend 127.0.0.1:3000
                     \-/api/--> API      127.0.0.1:5000
(port 80 redirects to 443)
```

## Contents
| Assignment | Start here |
|---|---|
| 1 Linux | `linux/` (user-management, permissions, disk-and-process, backup-and-recovery) |
| 2 Bash | `bash/` |
| 3 Networking | `networking/troubleshooting-report.md` |
| 4 Reverse proxy | `nginx/configurations/`, `nginx/troubleshooting.md` |
| 5 Security | `nginx/ssl-setup.md` |
| Demo app | `app/` |
| Test output / screenshots | `evidence/`, `screenshots/` |

## Reproduce and test (in this order)
```bash
chmod +x linux/*.sh bash/*.sh nginx/*.sh
sudo apt update && sudo apt install -y nginx openssl acl curl cron tcpdump dnsutils
sudo ./linux/setup-users.sh
sudo ./linux/test-permissions.sh
sudo ./linux/reproduce-permission-issue.sh
sudo ./nginx/setup-nginx.sh
curl -I http://app.company.local/
curl -k https://app.company.local/api/hello
sudo ./bash/server-health.sh /tmp/health.log
```
Then follow `bash/README.md` (cron and failure simulation) and `linux/backup-and-recovery.md`.

## Approach and decisions
- Least privilege with groups, setgid and ACLs, never `chmod 777`.
- Backends listen on localhost only; NGINX is the single entry point.
- Scripts use clear exit codes and can run unattended.
- Config changes are tested before reload and can be rolled back.

## Issues met while building, and fixes
| Issue | Cause | Fix |
|---|---|---|
| DevOps user could not edit a config file in the permission test | `chmod 640` lowered the ACL mask to read only | use 660 on shared config files |
| HTTPS test returned 403 from a proxy | the test machine had proxy environment variables | unset them (or `curl --noproxy '*'`) |

## Run everything on your server
On a fresh Ubuntu VM or EC2 used only for this lab:
```bash
sudo ./run-on-server.sh
```
It runs the setup and tests (including the top five disk directories and the process check) and writes the
results to `evidence/server-results/`. It stops NGINX and the API for a few seconds to test failures.
It does not enable the firewall, reboot the server or take screenshots.
Tested on Ubuntu 24.04 in a systemd container.

## Testing status
Run on Ubuntu 24.04 in containers (see `evidence/`), including systemd services, crash restart,
container restart, `ufw`, outside access to the ports and both cron jobs (`evidence/09-...`).
**Still to verify on the real server:** a true reboot, access from another machine, cloud security group,
and the screenshots.

## Security
No keys, passwords or backup archives are committed (`.gitignore`). The certificate is generated on the server.
