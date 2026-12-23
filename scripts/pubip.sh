#!/usr/bin/env bash
# Prints the public IPv4 as conky markup for ${execpi}. Never blocks: lookups
# run in the background and the result is cached.
#   - rechecked every MAX_AGE s (catches a new address from the ISP)
#   - rechecked at once when the outgoing route changes (VPN, wifi <-> ethernet)
#   - failed lookups are retried every RETRY s
# Normal color = confirmed; dim = old value, being rechecked or unreachable.

MAX_AGE=60
RETRY=10
STALE=180      # dim the address if it hasn't been confirmed for this long
URLS=(https://api.ipify.org https://checkip.amazonaws.com)

dir="${XDG_RUNTIME_DIR:-/tmp}/conky-pubip-$UID"
cache="$dir/ip"        # line: epoch|route|ip
try="$dir/try"         # line: epoch|route of the last attempt
mkdir -p -m 700 "$dir"

# gateway, device and source address used to reach the internet
route() { ip -4 route get 1.1.1.1 2>/dev/null | grep -oE '(via|dev|src) [^ ]+' | tr '\n' ' '; }

now=$(date +%s)
rt=$(route)
[[ -n $rt ]] || { echo '${lua_parse c dim}offline'; exit 0; }

IFS='|' read -r t_ok rt_ok addr 2>/dev/null < "$cache"
IFS='|' read -r t_try rt_try 2>/dev/null < "$try"
age=$(( now - ${t_ok:-0} ))

due=0
if [[ $rt != "$rt_try" ]]; then due=1                       # network changed
elif (( age >= MAX_AGE && now - ${t_try:-0} >= RETRY )); then due=1
fi

if (( due )); then
    (
        exec 9> "$dir/lock"
        flock -n 9 || exit 0          # a lookup is already running
        echo "$now|$rt" > "$try"
        for url in "${URLS[@]}"; do
            new=$(curl -4 -fsS -m 6 "$url" | tr -d '[:space:]')
            [[ $new =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]] || continue
            # discard the answer if the network changed during the lookup
            [[ $(route) == "$rt" ]] || break
            echo "$(date +%s)|$rt|$new" > "$cache.tmp" && mv -f "$cache.tmp" "$cache"
            break
        done
    ) >/dev/null 2>&1 &
    disown
fi

if [[ -z $addr ]]; then
    echo '${lua_parse c dim}…'
elif [[ $rt != "$rt_ok" ]] || (( age > STALE )); then
    echo "\${lua_parse c dim}$addr"
else
    echo "\${lua_parse c accent}$addr"
fi
