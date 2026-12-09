#!/usr/bin/env bash
# Records the networking lab as two machines, a Client and a Server, and prints what each one ran
# and what it really answered. lab-two-machines.html replays this recording.
# Usage: sudo ./networking/record-two-machines.sh > recording.txt     (needs nginx from setup-nginx.sh running)
#
# The Client is a separate network namespace (10.200.0.2). The Server is this machine (10.200.0.1).
# The firewall rule only applies to the lab link "vsrv", and everything is removed again at the end.
[ "$EUID" -eq 0 ] || { echo "Run with sudo" >&2; exit 1; }

SERVER=10.200.0.1
NAME=app.company.local
RULE="INPUT -i vsrv -p tcp -m multiport --dports 80,443 -j DROP"

cleanup() {
  iptables -D $RULE 2>/dev/null
  ip netns del client 2>/dev/null
  ip link del vsrv 2>/dev/null
  rm -rf /etc/netns/client /tmp/capture.txt
}
trap cleanup EXIT
cleanup

# the lab: a virtual cable between the server and the client
ip netns add client
ip link add vsrv type veth peer name vcli
ip link set vcli netns client
ip addr add $SERVER/24 dev vsrv
ip link set vsrv up
ip netns exec client ip addr add 10.200.0.2/24 dev vcli
ip netns exec client ip link set vcli up
mkdir -p /etc/netns/client
echo "$SERVER $NAME" > /etc/netns/client/hosts

# rec <server|client> <command shown> [command really run]
# Prints a header line, the real output, and the exit code, so a page can replay it.
rec() {
  machine=$1
  shown=$2
  run=${3:-$2}
  echo "@@@ $machine @@@ $shown"
  if [ "$machine" = client ]; then
    ip netns exec client bash -c "$run" 2>&1
  else
    bash -c "$run" 2>&1
  fi
  echo "@@@ exit $? @@@"
}

CODE="curl -sk --max-time 3 -o /dev/null -w 'HTTP %{http_code}\n'"

echo "### phase 1"
rec server "ip -br addr show vsrv"
rec server "ss -ltn | grep -E ':(80|443|3000|5000) '"
rec client "$CODE https://$SERVER/"
rec client "$CODE https://$NAME/"

echo "### phase 2"
rec server "iptables -I $RULE"
rec client "$CODE https://$SERVER/; echo curl exit code: \$?"

echo "### phase 3"
timeout 6 tcpdump -ni vsrv -c 6 'tcp port 443' > /tmp/capture.txt 2>&1 &
sleep 1
rec client "$CODE https://$SERVER/; echo curl exit code: \$?"
wait
rec server "tcpdump -ni vsrv 'tcp port 443'" "cat /tmp/capture.txt"

echo "### phase 4"
rec server "iptables -L INPUT -n -v | grep -E 'Chain|DROP'"

echo "### phase 5"
rec server "iptables -D $RULE"
rec client "$CODE https://$SERVER/"
rec client "$CODE https://$NAME/"
rec client "curl -sk --max-time 3 https://$NAME/api/hello"
