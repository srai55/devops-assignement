#!/usr/bin/env bash
# Problem: "SSH works but the website does not". Reproduce it on the real app, find it, fix it.
# Usage: sudo ./reproduce-firewall-fault.sh     (needs nginx from nginx/setup-nginx.sh running)
#
# This machine is the server (10.200.0.1). A separate network namespace is the user (10.200.0.2).
# The firewall rule only applies to the lab link "vsrv", so nothing else on the machine is affected.
[ "$EUID" -eq 0 ] || { echo "Run with sudo"; exit 1; }

SERVER=10.200.0.1
NAME=app.company.local
RULE="INPUT -i vsrv -p tcp -m multiport --dports 80,443 -j DROP"
failed=0

# put everything back as it was when the script ends
cleanup() {
  iptables -D $RULE 2>/dev/null
  ip netns del client 2>/dev/null
  ip link del vsrv 2>/dev/null
  rm -rf /etc/netns/client
}
trap cleanup EXIT
cleanup

# status code the client gets for a URL (000 = no answer at all)
client_code() {
  ip netns exec client curl -sk --noproxy '*' --max-time 3 -o /dev/null -w '%{http_code}' $1
}

# expect <what we test> <wanted code> <real code>
expect() {
  if [ "$2" = "$3" ]; then echo "PASS  $1 (got $3)"; else echo "FAIL  $1 (wanted $2, got $3)"; failed=1; fi
}

# ---- Build the lab: a cable (veth pair) between the server and the client namespace ----
# a network namespace = a separate little network, used here as the "user's computer"
ip netns add client
# a veth pair = a virtual cable with two ends: vsrv (server side) and vcli (client side)
ip link add vsrv type veth peer name vcli
ip link set vcli netns client      # move one end into the client namespace
ip addr add $SERVER/24 dev vsrv   # give the server end its IP address
ip link set vsrv up
ip netns exec client ip addr add 10.200.0.2/24 dev vcli
ip netns exec client ip link set vcli up
mkdir -p /etc/netns/client
echo "$SERVER $NAME" > /etc/netns/client/hosts      # the client knows the name too

echo "### 1. Everything works"
ip -br addr show vsrv
ss -ltnp | grep -E ':(80|443|3000|5000) '
expect "server: local HTTPS" 200 "$(curl -sk --noproxy '*' --max-time 3 -o /dev/null -w '%{http_code}' https://localhost/)"
expect "client: by IP"       200 "$(client_code https://$SERVER/)"
expect "client: by name"     200 "$(client_code https://$NAME/)"

echo; echo "### 2. Break it: the firewall drops ports 80 and 443 (SSH on 22 is not touched)"
# iptables -I puts the rule at the top: DROP = silently discard packets for ports 80/443
iptables -I $RULE
expect "client: by IP"   000 "$(client_code https://$SERVER/)"
expect "client: by name" 000 "$(client_code https://$NAME/)"

echo; echo "### 3. Find it with tcpdump: a SYN arrives but no SYN-ACK goes back"
timeout 5 tcpdump -ni vsrv -c 6 'tcp port 443' > /tmp/capture.txt 2>&1 &
sleep 1
client_code https://$SERVER/ > /dev/null
wait
cat /tmp/capture.txt
if grep -q 'Flags \[S\]' /tmp/capture.txt && ! grep -q 'Flags \[S\.\]' /tmp/capture.txt; then
  echo "PASS  SYN seen, no SYN-ACK: the packets arrive, the server drops them"
else
  echo "FAIL  expected SYN without SYN-ACK"; failed=1
fi
rm -f /tmp/capture.txt

echo; echo "### 4. Find the rule: its packet counter goes up"
iptables -L INPUT -n -v | grep -E 'Chain|DROP'

echo; echo "### 5. Fix it: delete the rule"
# iptables -D deletes the same rule again
iptables -D $RULE
expect "client: by IP"    200 "$(client_code https://$SERVER/)"
expect "client: by name"  200 "$(client_code https://$NAME/)"
expect "client: /api/hello" 200 "$(client_code https://$NAME/api/hello)"

echo
if [ $failed -eq 1 ]; then echo "Networking lab: FAILED"; exit 1; fi
echo "Networking lab: all checks passed"
