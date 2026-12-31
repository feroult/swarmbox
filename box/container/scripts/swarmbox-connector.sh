#!/bin/sh
# The container of `swarmbox connect` starts here (docs/connect.md). Who sends requests to a tunnel's connector says where they go, so this one must be able to
# reach nothing but the door of the box. It shuts its own network first, gives up the right to open it again, and only then becomes the connector. Any failure
# ends the container: there is no connector without the firewall.
# Out of here: port 53 of the resolvers, and the servers that Cloudflare's tunnels end at (region1 and region2.v2.argotunnel.com, as its documentation lists them on
# 2026-12-31). Nothing of this machine, of its local network or of the rest of the internet, where a tunnel aimed elsewhere could take what people send.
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
    ip daddr { 198.41.192.0/24, 198.41.200.0/24 } meta l4proto { tcp, udp } th dport 7844 accept
    ip6 daddr { 2606:4700:a0::/48, 2606:4700:a8::/48 } meta l4proto { tcp, udp } th dport 7844 accept
  }
}
END
exec setpriv --bounding-set=-all --inh-caps=-all --ambient-caps=-all --no-new-privs "$@"
