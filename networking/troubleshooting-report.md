# Troubleshooting report: SSH works, website does not

**Lab simulation** (scripted in `reproduce-firewall-fault.sh`, output in `../evidence/server-results/06-networking.txt`): the server is 10.200.0.1, a separate network namespace acts as the user (10.200.0.2),
and a firewall rule was added on purpose. Full output: `../evidence/07-networking.txt`.

## Summary
- **Symptom:** curl from the client to port 443 timed out (curl exit 28), by IP and by domain.
- **Root cause:** an iptables INPUT rule dropped TCP 80 and 443.
- **Fix:** deleted that rule. Client got HTTP 200 by IP and by domain.

## Sequence of checks
| # | Check | Command | Evidence | Conclusion |
|---|---|---|---|---|
| 1 | IP, subnet | `ip -br addr` | 10.200.0.1/24, UP | interface fine |
| 2 | Routing, gateway | `ip route` | default route present, client subnet connected | routing fine |
| 3 | DNS | `cat /etc/resolv.conf`, `getent hosts app.company.local` | name resolves on the server (hosts entry) | client side checked in step 7 |
| 4 | Backend | `curl http://127.0.0.1:5000/health` | `{"status": "ok"}` | application fine |
| 5 | Listening ports | `ss -ltnp` | nginx on 0.0.0.0:80/443, apps on 127.0.0.1:3000/5000 | services fine |
| 6 | Local request | `curl -k https://localhost/` | 200 | NGINX fine |
| 7 | Client by IP and domain | `curl` | both time out | not a DNS problem |
| 8 | Packet capture | `tcpdump -ni <if> 'tcp port 443'` | SYN repeats, no SYN-ACK | packets arrive, server drops them |
| 9 | Firewall | `iptables -L INPUT -n -v` | DROP rule, packet counter rising | **root cause** |
| 10 | Fix and retest | `iptables -D INPUT ...` | 200; capture shows SYN, SYN-ACK, ACK | solved |

"It works on my machine" only proves the code runs on the developer's laptop. It says nothing about this server's network path.

## DNS: domain versus IP
```bash
resolvectl status                 # which DNS server is used
dig +short app.company.local      # asks DNS only (ignores /etc/hosts)
getent hosts app.company.local    # what applications really get
curl -vk https://SERVER_IP/
curl -vk https://app.company.local/
curl -vk --resolve app.company.local:443:SERVER_IP https://app.company.local/
```
`.local` is normally reserved for multicast DNS, so in this lab add the name to `/etc/hosts` on the **client** too.

## How to isolate the layer
| What you see | Likely layer |
|---|---|
| name does not resolve, or wrong IP; IP works | DNS |
| no packets in tcpdump | routing, cloud security group or upstream firewall |
| SYN arrives, no reply | host firewall (DROP) |
| immediate "connection refused" | nothing listening, or firewall REJECT |
| TCP connects, HTTP 502 / 503 / 504 | backend down / unavailable / too slow |
| TCP connects, 403 / 404 / wrong site | NGINX configuration |

On a cloud VM (EC2) also check the security group and network ACL. They block traffic before it reaches the server, so tcpdump shows nothing.
Firewall checks: `sudo ufw status numbered`, `sudo iptables -S`, `sudo nft list ruleset`.
