# DevOps Phase 1 assignment

My work for the Phase 1 assignment: Linux administration, a Bash health-check script, network
troubleshooting, and an NGINX reverse proxy with HTTPS.

## Environment

- Ubuntu 24.04.5 LTS on WSL2 (kernel 6.18, 12 CPUs, 7.6 GiB RAM, systemd enabled)
- NGINX 1.24, Python 3 for the two small demo backends
- Everything is meant to run on a normal Ubuntu VM or EC2 box too. Use a fresh lab machine, because the
  scripts create users and replace the default NGINX site.

## What the setup looks like

```
client --443--> NGINX --/-------> frontend  127.0.0.1:3000
                      \-/api/---> API       127.0.0.1:5000
client --80---> NGINX --301--> https
```

The two apps only listen on 127.0.0.1, so the only way in from outside is through NGINX.

## How the assignments connect

All five assignments work on the **same server and the same app** (`/opt/company-app`, served at
`app.company.local`). Each one builds on the one before it:

| Step | Assignment | What it provides to the next step |
|---|---|---|
| 1 | [Linux administration](linux/) | the users, groups and `/opt/company-app` folders that the app, its logs and its backups live in |
| 2 | [NGINX reverse proxy + HTTPS](nginx/) | puts NGINX in front of the two backends, which run as the `companyapp` service user from step 1 |
| 3 | [Bash health check](bash/) | checks the NGINX process, ports 80/443 and the backend from step 2, plus CPU, memory and disk |
| 4 | [Network troubleshooting](networking/troubleshooting-report.md) | the same server (10.200.0.1) and the same name `app.company.local`; the firewall rule blocks exactly the ports 80/443 that NGINX listens on |
| 5 | [Backup and restore](linux/backup-and-recovery.md) | backs up everything under `/opt/company-app` from step 1 (app, config, logs) and restores it into a new folder |

[`run-on-server.sh`](run-on-server.sh) runs all of them in this order on one machine and saves the output in
[`evidence/server-results/`](evidence/server-results/).

## Requirement checklist: where each task is done

| Requirement | Where |
|---|---|
| **1. Linux** | |
| Teams, users and groups | [`linux/setup-users.sh`](linux/setup-users.sh), [`linux/user-management.md`](linux/user-management.md) |
| `/opt/company-app/` with app, logs, backups, config | [`linux/setup-users.sh`](linux/setup-users.sh) |
| Who may read or write what (and who is denied) | [`linux/permissions.md`](linux/permissions.md), proved by [`linux/test-permissions.sh`](linux/test-permissions.sh) |
| "In the group but cannot modify the file", no chmod 777 | [`linux/reproduce-permission-issue.sh`](linux/reproduce-permission-issue.sh) |
| Disk full: top 5 directories, what is safe to clean | [`linux/disk-and-process.md`](linux/disk-and-process.md) |
| High CPU or memory process: legitimate or not | [`linux/disk-and-process.md`](linux/disk-and-process.md) |
| Scheduled backup, newest 7 kept | [`linux/backup-script.sh`](linux/backup-script.sh), [`linux/backup.cron`](linux/backup.cron) |
| Never overwrite a backup, and how to recover | timestamped names in the script, [`linux/restore.sh`](linux/restore.sh), [`linux/backup-and-recovery.md`](linux/backup-and-recovery.md) |
| **2. Bash** | |
| Monitoring script: CPU, memory, disk, NGINX, ports 80/443, backend, timestamps, warnings, exit code | [`bash/server-health.sh`](bash/server-health.sh) |
| Log file argument, input checks, no prompts | top of [`bash/server-health.sh`](bash/server-health.sh) |
| Cron job | [`bash/server-health.cron`](bash/server-health.cron), [`bash/server-health.logrotate`](bash/server-health.logrotate) |
| Simulated failure (NGINX stopped, disk full) | [`bash/README.md`](bash/README.md), [`evidence/server-results/04-monitoring.txt`](evidence/server-results/04-monitoring.txt) |
| **3. Networking** | |
| All ten checks and the troubleshooting report | [`networking/troubleshooting-report.md`](networking/troubleshooting-report.md), run by [`networking/reproduce-firewall-fault.sh`](networking/reproduce-firewall-fault.sh) |
| **4. NGINX reverse proxy** | |
| `app.company.local`, `/api/` proxy, client IP headers, separate logs, 502/503 page | [`nginx/configurations/company-app.conf`](nginx/configurations/company-app.conf) |
| Backends not exposed, NGINX starts at boot | `127.0.0.1` in [`app/server.py`](app/server.py); `systemctl enable` in [`nginx/setup-nginx.sh`](nginx/setup-nginx.sh) |
| The five troubleshooting cases | [`nginx/troubleshooting.md`](nginx/troubleshooting.md) |
| **5. NGINX security** | |
| HTTPS, HTTP redirect, no server tokens, timeouts, IP allowlist | [`nginx/configurations/company-app.conf`](nginx/configurations/company-app.conf), [`nginx/ssl-setup.md`](nginx/ssl-setup.md) |
| Security headers | [`nginx/configurations/security-headers.conf`](nginx/configurations/security-headers.conf) |
| Validate before applying, safe rollback | `nginx -t` and [`nginx/apply-config.sh`](nginx/apply-config.sh) |

Every script and config file has a short comment on each step, so it is clear what each command does.

## How to run it (one command, start to finish)

On a fresh Ubuntu 22.04/24.04 lab VM or EC2 box:

```bash
git clone https://github.com/srai55/devops-assignement.git && cd devops-assignement
sudo apt update && sudo apt install -y nginx openssl acl curl cron tcpdump dnsutils iptables iproute2
sudo ./run-on-server.sh
```

That single script does the whole assignment in order and saves every command's output in
[`evidence/server-results/`](evidence/server-results/):

| Output file | Assignment | What it ran |
|---|---|---|
| `00-environment.txt` | (setup) | which machine, OS, memory, disk, IPs |
| `01-linux.txt` | **Assignment 1** | users, groups, folders, permissions, 10 allow/deny checks, the "in the group but can't write" fault |
| `02-disk-process.txt` | **Assignment 1** | disk and process checks |
| `03-nginx.txt` | **Assignments 4 and 5** | backends, certificate, NGINX, HTTP to HTTPS redirect, API proxy, an API failure (502) |
| `04-monitoring.txt` | **Assignment 2** | health script, cron, logrotate, and a failure test (NGINX stopped, exit code 1) |
| `05-backup-restore.txt` | **Assignment 1** | timestamped backup, then a restore into a new folder compared with the live app |
| `06-networking.txt` | **Assignment 3** | firewall fault on 80/443 against the same app, tcpdump proof, fix, retest |

Every step is labelled with its assignment on screen (`ASSIGNMENT 1 (Linux)`, `[step 7 of 25]`) and inside
each output file. The steps run in dependency order, not in assignment order: NGINX (4 and 5) is set up
before the health check (2) because the health check watches it, and the backup (1) runs after the health
check installs the scripts.

It prints `All steps passed` only if every step gave the expected result. It stops NGINX and the API for a
few seconds, does not enable the firewall or reboot, and the network lab rule only matches its own lab
interface and is removed at the end. Use a lab machine, because it creates users and replaces the default
NGINX site.

**Modes.** `sudo ./run-on-server.sh` runs everything automatically. `sudo ./run-on-server.sh --step` runs the
same steps one at a time. Before each command it explains in plain words what the step does and how it
works inside, shows the command, waits for Enter, then shows the real output. `--step --trace` also shows the
commands each script runs inside (lines starting with `+`). The same explanations are in
[`lab-walkthrough.html`](lab-walkthrough.html). It is generated from the evidence by `python3 scripts/build-walkthrough.py`.

Each part can still be run alone, for example `sudo ./linux/setup-users.sh` or
`sudo ./networking/reproduce-firewall-fault.sh`.

## Assignment 1: Linux administration ([`linux/`](linux/))

Files: [permissions](linux/permissions.md), [users](linux/user-management.md), [disk and processes](linux/disk-and-process.md), [backup and recovery](linux/backup-and-recovery.md). Proof: [`evidence/server-results/01-linux.txt`](evidence/server-results/01-linux.txt), [`02-disk-process.txt`](evidence/server-results/02-disk-process.txt), [`05-backup-restore.txt`](evidence/server-results/05-backup-restore.txt), screenshots in [`screenshots/linux/`](screenshots/linux/CHECKLIST.md).

**Users and folders.** Three groups (developers, devops, monitoring), users dev1, dev2, ops1, mon1, and a
`companyapp` service account that has no login. Under `/opt/company-app/` there are `app`, `logs`,
`backups` and `config`.

**Permissions.** Plain owner/group permissions plus setgid on the folders (so new files inherit the
group) and ACLs where a second group needs access. Details and a table are in `linux/permissions.md`.
Config is readable only by devops, so `nobody`, developers and monitoring are all denied. Monitoring can
read logs but not edit or delete them. `test-permissions.sh` proves each of these.

**"Developer is in the group but can't write."** I reproduced it: a file created elsewhere as root and
moved in with `mv` keeps `root:root 644`, because setgid only affects files *created* in the folder. I
found it with `id`, `ls -l`, `getfacl` and `namei -l`, then fixed it with `chgrp` and `chmod 660`. No 777.

**Disk and processes.** `linux/disk-and-process.md` has the `du` commands for the top five directories, a
table of what is safe to clean and what is not, and how I would check if a busy process is legitimate
(where its binary lives, who started it, its network connections, whether a package owns it).

**Backups.** `backup-script.sh` writes a new timestamped `.tar.gz` every run, so nothing gets overwritten.
It writes to a `.partial` file, checks the archive, then renames it, and keeps only the newest 7.
`backup.cron` runs it daily. `restore.sh` verifies the checksum and extracts into a *new* folder, and the
steps to bring the app back are in `linux/backup-and-recovery.md`.

## Assignment 2: Bash automation ([`bash/`](bash/))

Files: [server-health.sh](bash/server-health.sh), [cron](bash/server-health.cron), [logrotate](bash/server-health.logrotate), [bash/README.md](bash/README.md). Proof: [`evidence/server-results/04-monitoring.txt`](evidence/server-results/04-monitoring.txt), [`evidence/04-monitoring.txt`](evidence/04-monitoring.txt), [`evidence/08-cron.txt`](evidence/08-cron.txt).

`server-health.sh <log_file>` checks CPU, memory, disk, whether NGINX is running, ports 80 and 443, and
whether the backend answers. Every line in the log has a timestamp. Thresholds can be changed with
environment variables. Exit codes: 0 healthy, 1 a critical check failed, 2 bad or missing arguments.
It never asks for input, so it works from cron (`server-health.cron`, every 5 minutes, with logrotate).

I tested the failure case by stopping NGINX: the script logged `CRIT`, exited 1, and recovered once NGINX
was back. For disk I used a small 20 MB tmpfs filled to 95%, so the real disk was never touched.
See `bash/README.md`.

## Assignment 3: Networking ([`networking/troubleshooting-report.md`](networking/troubleshooting-report.md))

Script: [reproduce-firewall-fault.sh](networking/reproduce-firewall-fault.sh). Proof: [`evidence/server-results/06-networking.txt`](evidence/server-results/06-networking.txt), [`evidence/07-networking.txt`](evidence/07-networking.txt), screenshots in [`screenshots/networking/`](screenshots/networking/CHECKLIST.md). It uses the same server and name as assignments 4 and 5, so the firewall block it finds is the one that would take NGINX offline.

The scenario is "SSH works, the website doesn't". In a lab with two network namespaces I put a DROP rule
on ports 80/443 and worked through it step by step: IP and routes, DNS, backend, listening ports, local
request, request from the client, tcpdump, firewall rules. The capture showed SYN packets with no
SYN-ACK, so the packets were arriving and the host was dropping them. Root cause: the iptables rule.
Deleting it fixed it, and a second capture showed the full handshake. The report also explains how to
tell DNS, firewall, routing, app and NGINX problems apart.

## Assignments 4 and 5: NGINX ([`nginx/`](nginx/))

Files: [company-app.conf](nginx/configurations/company-app.conf), [security-headers.conf](nginx/configurations/security-headers.conf), [setup-nginx.sh](nginx/setup-nginx.sh), [apply-config.sh](nginx/apply-config.sh), [ssl-setup.md](nginx/ssl-setup.md), [troubleshooting.md](nginx/troubleshooting.md). Proof: [`evidence/server-results/03-nginx.txt`](evidence/server-results/03-nginx.txt), [`evidence/03-nginx-tests.txt`](evidence/03-nginx-tests.txt), [`evidence/06-nginx-troubleshooting.txt`](evidence/06-nginx-troubleshooting.txt), [`evidence/09-systemd-restart-firewall.txt`](evidence/09-systemd-restart-firewall.txt), screenshots in [`screenshots/nginx/`](screenshots/nginx/CHECKLIST.md).

- Frontend at `app.company.local`, `/api/` forwarded to the API. The original client IP is passed in
  `X-Real-IP` and `X-Forwarded-For`, plus `Host` and `X-Forwarded-Proto`.
- Separate logs: `/var/log/nginx/company-app.access.log` and `.error.log`.
- Custom page for 502 and 503 (`nginx/configurations/50x.html`).
- NGINX, frontend and API are enabled in systemd, so they start after a reboot.
- HTTPS with a self-signed certificate generated on the server (the key is never committed), HTTP
  redirects with a 301, `server_tokens off`, body size limit and timeouts, security headers,
  and `/api/admin` restricted to an IP allowlist (403 for anyone else).
- Config changes: `nginx -t` first, then `nginx/apply-config.sh`, which backs up the old file, tests,
  reloads, checks health, and restores the backup automatically if anything fails.

**Troubleshooting cases** (all reproduced, details in `nginx/troubleshooting.md`):

| Problem | Root cause | Fix |
|---|---|---|
| API returns 502 | API process was stopped (`connection refused` in error log) | start it, `Restart=on-failure` |
| 403 on a page that exists | file was mode 600 owned by root, so the nginx worker could not read it | `chmod 644`, `x` on parent folders |
| Works on localhost, not by domain | the name pointed at the wrong IP | fix hosts/DNS entry |
| NGINX fails to restart | missing `;` in the config (`nginx -t` shows the line) | fix, or roll back |
| One backend down | each location has its own upstream, so only that path fails | restore that backend |

## Problems I ran into

| Problem | Cause | Fix |
|---|---|---|
| DevOps user could not edit a config file in my permission test | `chmod 640` lowered the ACL mask to read-only | use 660 on shared files |
| HTTPS test returned 403 from a proxy, not from NGINX | proxy variables set on my machine | `curl --noproxy '*'` |

## Key results

The main outputs from the last full run on Ubuntu 24.04 (WSL2). The full output of every command is in
[`evidence/server-results/`](evidence/server-results/).

| Assignment | What was proved | Key output |
|---|---|---|
| 1 Linux | Permission rules work | 10 of 10 checks `PASS`, for example `mon1 deny modify log`, `nobody deny read config` |
| 1 Linux | "In the group but can't write" fixed without 777 | `dev1 write: Permission denied`, then `chgrp developers` + `chmod 660`, then `dev1 write: OK` |
| 1 Linux | Backup restores correctly | `company-app_<time>.tar.gz: OK`, then `restore matches the live app` |
| 2 Bash | Healthy server | `summary: critical=0 warnings=0`, exit code 0 |
| 2 Bash | NGINX stopped on purpose | `[CRIT] NGINX is NOT running`, ports 80 and 443 not listening, `critical=3`, exit code 1 |
| 3 Networking | Firewall fault found and fixed | client gets `000` (no answer), tcpdump shows `Flags [S]` with no SYN-ACK, DROP rule counter rises, after deleting the rule the client gets `200` |
| 4 NGINX | Reverse proxy | `/` gives the frontend, `/api/hello` reaches the API with `x_real_ip` and `x_forwarded_proto: https`, API stopped gives `502` with the custom page |
| 5 NGINX | Security | HTTP gives `301` to HTTPS, headers `Strict-Transport-Security`, `X-Frame-Options`, `Content-Security-Policy`, `/api/admin` gives `403` from a non-allowed IP and `200` from 127.0.0.1 |

## Screenshots

Images of the real command output on the lab server, in the folders the assignment suggests. Each one shows
the command and the output exactly as it ran. They are rendered from the saved output of each command, not
captured from a terminal window.

**Linux** ([`screenshots/linux/`](screenshots/linux/))
- [permission tests](screenshots/linux/01-test-permissions.png)
- [permission problem and fix](screenshots/linux/02-permission-issue-and-fix.png)
- [`getfacl` on the four folders](screenshots/linux/03-getfacl.png)
- [top 5 directories and top CPU/memory processes](screenshots/linux/04-top5-disk-and-processes.png)
- [backups and restore](screenshots/linux/05-backups-and-restore.png)
- [health check: healthy, then NGINX stopped](screenshots/linux/06-health-healthy-and-nginx-down.png)

**Networking** ([`screenshots/networking/`](screenshots/networking/))
- [IP, routes, DNS](screenshots/networking/01-ip-route-and-dns.png)
- [listening ports and processes](screenshots/networking/02-listening-ports.png)
- [firewall fault, tcpdump and fix](screenshots/networking/03-firewall-fault-tcpdump-and-fix.png)

**NGINX** ([`screenshots/nginx/`](screenshots/nginx/))
- [config test and HTTP redirect](screenshots/nginx/01-config-test-and-redirect.png)
- [HTTPS security headers](screenshots/nginx/02-https-headers.png)
- [API response](screenshots/nginx/03-api-response.png)
- [502 error page](screenshots/nginx/04-502-error-page.png)
- [403 on `/api/admin` from a non-allowed IP](screenshots/nginx/05-403-on-admin-from-other-ip.png)
- [enabled at boot and running](screenshots/nginx/06-start-at-boot.png)

There is also [`lab-walkthrough.html`](lab-walkthrough.html): open it in a browser for an overview and a
step-by-step view of all 25 commands.

[`lab-two-machines.html`](lab-two-machines.html) replays the networking fault as two machines, a Client and a
Server, side by side. It is a replay of a real recording made by
[`networking/record-two-machines.sh`](networking/record-two-machines.sh) (run it with sudo to record again), not a live
shell. The second machine is a network namespace on the same server, so no second VM is needed.

## Evidence

- [`evidence/server-results/`](evidence/server-results/): output of `run-on-server.sh` on Ubuntu 24.04 (WSL2).
- [`evidence/01..09`](evidence/README.md): earlier runs in test containers (crash restart, `ufw`, cron, networking lab).

**Not tested:** a real reboot (so "NGINX starts after reboot" is shown with `systemctl is-enabled`, not an
actual restart), `ufw` on this lab machine, access from a second machine, and a cloud security group.

## Security

No keys, passwords or backup archives are in the repo (see `.gitignore`). Scripts are committed as
executable.

## Phase 2

The Docker, Docker Compose and NGINX assignment is in [devops-phase2-assignment/](devops-phase2-assignment/README.md).
