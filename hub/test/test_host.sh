#!/bin/sh
# Endpoints named by DHCP host name ('option host') follow their lease.
#   sh test/test_host.sh [path/to/vbanhub.init]
# Runs the init script's own functions against a fake UCI store and lease file, on any POSIX sh
# (OpenWrt's ash included): no router, no procd. Checks that
#  - a route and a mix receiver use the address the host leases now, not the stale 'ip';
#  - with no lease, the stale 'ip' is used; the host name matches case-insensitively;
#  - the hotplug handler ('lease <host> <ip>') rewrites 'ip' only for endpoints with that host,
#    only when it changed, and re-reads the routes; other hosts change nothing.
set -u
INIT=${1:-$(dirname "$0")/../package/vbanhub/files/vbanhub.init}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
fail=0
ok()  { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

# ---- fake UCI: one "section.option=value" per line; "section=type" declares a section ----
cat > "$T/uci" <<'EOF'
pc=endpoint
pc.name=PC
pc.role=tx
pc.ip=192.168.2.204
pc.host=YZLM-126042
pc.stream=Desktop
pi=endpoint
pi.name=DietPi
pi.role=rx
pi.ip=192.168.2.119
pi.host=dietpi
pi.mix=1
pi.stream=Mix
nas=endpoint
nas.name=NAS
nas.role=tx
nas.ip=192.168.2.100
nas.stream=nas
r1=route
r1.from=pc
r1.to=pi
r2=route
r2.from=nas
r2.to=pi
EOF
# expiry mac ip hostname client-id; the PC moved .204 -> .221, the DietPi has no lease
cat > "$T/leases" <<'EOF'
1796932034 8c:8c:aa:ba:69:2e 192.168.2.221 yzlm-126042 01:8c:8c:aa:ba:69:2e
1796938091 d8:9d:67:16:39:70 192.168.2.100 dl360p *
EOF

cat > "$T/run.sh" <<EOF
T=$T
EOF
cat >> "$T/run.sh" <<'EOF'
get() { sed -n "s/^$1=//p" "$T/uci" | tail -n 1; }
uci() {
	[ "$1" = -q ] && shift
	[ "$1" = -X ] && shift
	case "$1" in
		get)  case "$2" in dhcp.*leasefile) echo "$T/leases" ;; vbanhub.*) get "${2#vbanhub.}" ;; esac ;;
		show) sed 's/^/vbanhub./' "$T/uci" ;;
		set)  k="${2#vbanhub.}"; k="${k%%=*}"; grep -v "^$k=" "$T/uci" > "$T/uci.new"
		      echo "$k=${2#*=}" >> "$T/uci.new"; mv "$T/uci.new" "$T/uci" ;;
		commit) echo commit >> "$T/calls" ;;
	esac
}
config_get() { local v; v="$(get "$2.$3")"; eval "$1=\"\${v:-\${4:-}}\""; }
config_get_bool() { config_get "$@"; }
config_foreach() { local s; for s in $(sed -n "s/^\([^.=]*\)=$2\$/\1/p" "$T/uci"); do "$1" "$s"; done; }
config_load() { :; }
logger() { echo "logger $*" >> "$T/calls"; }
pidof() { return 0; }
procd_send_signal() { echo "hup" >> "$T/calls"; }
mkdir() { :; }
EOF
# the init script minus its OpenWrt includes and the rc.common shebang
sed -e '/^\. \/lib\/functions/d' "$INIT" >> "$T/run.sh"
cat >> "$T/run.sh" <<'EOF'
CONF=$T/conf
reload_service() { gen_conf; procd_send_signal vbanhub; }
"$@"
EOF

SH=${SH:-sh}
command -v busybox >/dev/null 2>&1 && SH="busybox sh"

$SH "$T/run.sh" gen_conf
if grep -q "^route	192.168.2.221	Desktop	192.168.2.119	6980	Mix" "$T/conf"; then ok "route uses the leased address of its host"; else bad "route address"; cat "$T/conf"; fi
if grep -q "^mixdst	192.168.2.119	6980	Mix" "$T/conf"; then ok "no lease: the last known ip is used"; else bad "fallback ip"; fi
if grep -q "^route	192.168.2.100	nas	" "$T/conf"; then ok "an endpoint without host keeps its ip"; else bad "plain ip"; fi

: > "$T/calls"
$SH "$T/run.sh" lease DietPi 192.168.2.140
if grep -q '^pi.ip=192.168.2.140$' "$T/uci"; then ok "hotplug: endpoint ip follows the new lease"; else bad "ip not updated"; fi
if grep -q '^pc.ip=192.168.2.204$' "$T/uci"; then ok "hotplug: other endpoints untouched"; else bad "other endpoint changed"; fi
if grep -q commit "$T/calls" && grep -q hup "$T/calls"; then ok "hotplug: committed and routes re-read"; else bad "no commit/reload"; fi
if grep -q "^mixdst	192.168.2.140	6980	Mix" "$T/conf"; then ok "hotplug: generated config has the new address"; else bad "conf not regenerated"; cat "$T/conf"; fi

: > "$T/calls"
$SH "$T/run.sh" lease dietpi 192.168.2.140
if [ ! -s "$T/calls" ]; then ok "hotplug: same address does nothing"; else bad "unneeded reload"; cat "$T/calls"; fi
$SH "$T/run.sh" lease some-phone 192.168.2.50
if [ ! -s "$T/calls" ]; then ok "hotplug: unknown host does nothing"; else bad "unknown host reloaded"; fi
$SH "$T/run.sh" lease dietpi 'x;reboot'
if grep -q '^pi.ip=192.168.2.140$' "$T/uci" && [ ! -s "$T/calls" ]; then ok "hotplug: a malformed address is ignored"; else bad "malformed address accepted"; fi

[ "$fail" = 0 ] && echo "PASS" || { echo "FAILED"; exit 1; }
