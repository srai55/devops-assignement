Included in this folder (real output from the lab server):
- 01 IP address, routes and DNS, 02 listening ports with their processes
- 03 the firewall fault: client times out, tcpdump shows SYN with no SYN-ACK, DROP rule, fix, retest (by IP and by domain)

Not included: `ufw status` (ufw is not used in this lab; the fault is an iptables rule).
