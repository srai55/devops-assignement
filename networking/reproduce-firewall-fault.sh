#!/usr/bin/env bash
# Reproduces "SSH works, the website does not" against the real company app, then fixes it.
# Needs: nginx from nginx/setup-nginx.sh running, plus iproute2, iptables, curl, tcpdump.
# Usage: sudo ./networking/reproduce-firewall-fault.sh
#
# The "user" is a separate network namespace (10.200.0.2). The server is this machine (10.200.0.1 on
# the lab interface vsrv). The firewall rule only matches that interface (-i vsrv), so real traffic
# is never affected, and everything is removed again on exit.
set -u
[[ $EUID -eq 0 ]] || { echo "Run with sudo" >&2; exit 1; }
for c in ip iptables curl tcpdump; do command -v "$c" >/dev/null || { echo "missing: $c" >&2; exit 1; }; done

NS=client SRV=10.200.0.1 CLI=10.200.0.2 NAME=app.company.local
RULE=(INPUT -i vsrv -p tcp -m multiport --dports 80,443 -j DROP)
FAILED=0

cleanup() {
  iptables -D "${RULE[@]}" 2>/dev/null
  ip netns del "$NS" 2>/dev/null
  ip link del vsrv 2>/dev/null
  rm -rf "/etc/netns/$NS"
}
trap cleanup EXIT
cleanup

say()    { printf '\n$ %s\n' "$*"; }
client() { ip netns exec "$NS" "$@"; }
expect() { # expect <label> <wanted> <got>
  if [[ $2 == "$3" ]]; then echo "PASS  $1 (got $3)"; else echo "FAIL  $1 (wanted $2, got $3)"; FAILED=1; fi
}
code() { client curl -sk --noproxy '*' --max-time 3 -o /dev/null -w '%{http_code}' "$@"; }

# lab: veth pair, one end here (the server), one end in the client namespace
ip netns add "$NS"
ip link add vsrv type veth peer name vcli
ip link set vcli netns "$NS"
ip addr add "$SRV/24" dev vsrv && ip link set vsrv up
client ip addr add "$CLI/24" dev vcli
client ip link set vcli up; client ip link set lo up
mkdir -p "/etc/netns/$NS" && echo "$SRV $NAME" > "/etc/netns/$NS/hosts"

echo "### Before the fault"
say "ip -br addr show vsrv; ip route; ss -ltnp | grep -E ':(80|443|3000|5000) '"
ip -br addr show vsrv; ip route; ss -ltnp | grep -E ':(80|443|3000|5000) '
say "curl backend / local NGINX"
curl -s --noproxy '*' --max-time 3 http://127.0.0.1:5000/health; echo
expect "server: local HTTPS"          200 "$(curl -sk --noproxy '*' --max-time 3 -o /dev/null -w '%{http_code}' https://localhost/)"
expect "client: HTTPS by IP"          200 "$(code "https://$SRV/")"
expect "client: HTTPS by domain"      200 "$(code "https://$NAME/")"

echo; echo "### Fault: firewall drops 80/443 from the client side (SSH/22 is untouched)"
iptables -I "${RULE[@]}"
expect "client: HTTPS by IP"          000 "$(code "https://$SRV/")"
expect "client: HTTPS by domain"      000 "$(code "https://$NAME/")"

say "tcpdump: SYN arrives but there is no SYN-ACK"
CAP=$(mktemp)
timeout 5 tcpdump -ni vsrv -c 6 'tcp port 443' >"$CAP" 2>&1 &
sleep 1; code "https://$SRV/" >/dev/null; wait
cat "$CAP"
grep -q 'Flags \[S\]' "$CAP" && ! grep -q 'Flags \[S\.\]' "$CAP" && echo "PASS  SYN seen, no SYN-ACK" || { echo "FAIL  expected SYN without SYN-ACK"; FAILED=1; }
rm -f "$CAP"

say "iptables -L INPUT -n -v   (packet counter on the DROP rule is rising)"
iptables -L INPUT -n -v | grep -E 'Chain|DROP'
[[ $(iptables -L INPUT -n -v -x | awk '/DROP/ && /vsrv/ {print $1; exit}') -gt 0 ]] && echo "PASS  DROP rule has matched packets" || { echo "FAIL  no packets matched"; FAILED=1; }

echo; echo "### Fix: delete the rule"
iptables -D "${RULE[@]}"
expect "client: HTTPS by IP"          200 "$(code "https://$SRV/")"
expect "client: HTTPS by domain"      200 "$(code "https://$NAME/")"
expect "client: /api/hello"           200 "$(code "https://$NAME/api/hello")"

echo; (( FAILED )) && { echo "Networking lab: FAILED"; exit 1; }
echo "Networking lab: all checks passed"
