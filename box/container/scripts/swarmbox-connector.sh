#!/bin/sh
# The container of `swarmbox connect` starts here (docs/connect.md). Who sends requests to a tunnel's connector says where they go, so this one must be able to
# reach nothing but the door of the box. It shuts its own network first, gives up the right to open it again, and only then becomes the connector. Any failure
# ends the container: there is no connector without the firewall.
# Out of here: port 53 of the resolvers, and Cloudflare's ports on public addresses. Nothing of this machine or of its local network.
set -eu
NS=$(awk '$1=="nameserver" && $2 !~ /:/ {print $2}' /etc/resolv.conf | sort -u | paste -sd, -)
[ -n "$NS" ] || { echo "connector: no IPv4 resolver" >&2; exit 1; }
nft -f - <<END
table inet connector
delete table inet connector
table inet connector {
  chain out {
    type filter hook output priority 0; policy drop;
    oif lo accept
    ct state established,related accept
    ip daddr { $NS } meta l4proto { tcp, udp } th dport 53 accept
    ip daddr { 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16, 224.0.0.0/3 } drop
    ip6 daddr != 2000::/3 drop
    tcp dport { 443, 7844 } accept
    udp dport 7844 accept
  }
}
END
exec setpriv --bounding-set=-all --inh-caps=-all --ambient-caps=-all --no-new-privs "$@"
