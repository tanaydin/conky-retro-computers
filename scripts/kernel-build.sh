#!/usr/bin/env bash
# Usage: kernel-build.sh DIR LOG_PATTERN [OBJECTS]
# Follows a kernel build by its log. Prints one line while a build runs, and
# nothing otherwise:  version|state|elapsed seconds|objects built|objects expected
# A build counts as running while a `make` exists that was started before the
# last write to the newest log. OBJECTS defaults to the number of objects in the
# previous log; 0 means unknown.
dir=${1/#\~/$HOME} pattern=$2 total=${3:-0}
cd "$dir" 2>/dev/null || exit 0

mapfile -t logs < <(find . -maxdepth 1 -type f -name "$pattern" -printf '%T@ %f\n' | sort -rn | cut -d' ' -f2-)
log=${logs[0]:-}
[[ -n $log ]] || exit 0

now=$(date +%s) written=$(stat -c %Y -- "$log")
elapsed=0 state=
while read -r secs stat; do       # the oldest matching make is the main one
    (( now - secs <= written && secs >= elapsed )) || continue
    elapsed=$secs
    [[ $stat == T* ]] && state=paused || state=running
done < <(ps -C make,gmake -o etimes=,stat=)
[[ -n $state ]] || exit 0

count() { grep -cE '^ +(CC|AS|LD|AR|RUSTC)( \[M\])? .*\.[oa]$' -- "$1"; }
(( total )) || { [[ -n ${logs[1]:-} ]] && total=$(count "${logs[1]}"); }
[[ $state == running ]] && tail -n 1 -- "$log" | grep -qE '^ +(LD|LTO)( \[M\])? +(\.tmp_)?vmlinux' && state=linking

version=$(grep -oE '[0-9]+(\.[0-9]+)+(-rc[0-9]+)?' <<<"$log" | head -n 1)
echo "$version|$state|$elapsed|$(count "$log")|$total"
