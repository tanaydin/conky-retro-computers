#!/usr/bin/env bash
# Usage: ./switch.sh            list themes (* = running)
#        ./switch.sh NAME       switch to a theme
#        ./switch.sh random     switch to a random theme other than the running one
#        ./switch.sh stop       stop the running theme
# Only conky instances started from this folder are touched.
set -u
shopt -s nullglob
dir=$(dirname "$(realpath "$0")")

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/conky-retro-$UID.lock"
flock -n 9 || exit 0              # another switch is in progress

pids=() active=
for pid in $(pgrep -u "$UID" -x conky); do
    while IFS= read -r -d '' arg; do
        [[ $arg == "--config=$dir/"*.conf ]] || continue
        pids+=("$pid"); active=${arg##*/}; active=${active%.conf}
    done 2>/dev/null <"/proc/$pid/cmdline"
done
themes=(c64)      # always listed first
for f in "$dir"/*.conf; do t=$(basename "$f" .conf); [[ $t == c64 ]] || themes+=("$t"); done

stop() {
    (( ${#pids[@]} )) || return 0
    kill "${pids[@]}" 2>/dev/null
    for _ in {1..30}; do kill -0 "${pids[@]}" 2>/dev/null || return 0; sleep 0.1; done
    kill -KILL "${pids[@]}" 2>/dev/null
}

theme=${1:-}
case $theme in
    '') for t in "${themes[@]}"; do [[ $t == "$active" ]] && echo "* $t" || echo "  $t"; done; exit ;;
    stop) stop; exit ;;
    random) theme=$(printf '%s\n' "${themes[@]}" | grep -vxF -- "$active" | shuf -n 1) ;;
esac
[[ $theme != */* && -f $dir/$theme.conf ]] || { echo "No such theme: $theme (run $0 to list them)" >&2; exit 1; }

stop
# 9>&-: conky must not inherit the lock
setsid conky --quiet --config="$dir/$theme.conf" >/dev/null 2>&1 </dev/null 9>&- &
sleep 1
kill -0 $! 2>/dev/null || { echo "conky did not start; try: conky -c $dir/$theme.conf" >&2; exit 1; }
echo "Theme: $theme"
