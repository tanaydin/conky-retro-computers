#!/usr/bin/env bash
# Usage: weather.sh CITY ICON_FONT [icon|text|extra|all]
# Prints conky markup for ${execpi}: the icon, "<condition> <temp>", both, or
# "extra": today's high / low and the next rain or snow chance (>= 50 %).
# Data comes from wttr.in, cached for 30 min and refreshed in the background
# so conky never blocks on the network.

city=$1
font=${2:-JetBrainsMono Nerd Font Propo:size=12}
mode=${3:-all}
cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/conky-weather"
cache="$cache_dir/$city"
max_age=1800

mkdir -p "$cache_dir"

age=$(( $(date +%s) - $(stat -c %Y "$cache" 2>/dev/null || echo 0) ))
if (( age > max_age )) && ! [[ -e "$cache.lock" ]]; then
    (
        touch "$cache.lock"
        # %x symbol | %C condition | %t temp | %S sunrise | %s sunset | %T local time
        out=$(curl -s -m 10 "https://wttr.in/$city?format=%x|%C|%t|%S|%s|%T")
        [[ $(grep -o '|' <<<"$out" | wc -l) -eq 5 ]] && printf '%s\n' "$out" > "$cache"
        # today's high / low and 3-hourly rain / snow chances -> "$cache.day"
        # line: max|min|time,rain,snow;time,rain,snow;...
        day=$(curl -s -m 15 "https://wttr.in/$city?format=j1" | jq -r '.weather[0] |
            "\(.maxtempC)|\(.mintempC)|" +
            ([.hourly[] | "\(.time),\(.chanceofrain),\(.chanceofsnow)"] | join(";"))' 2>/dev/null)
        [[ $day == *'|'*'|'* ]] && printf '%s\n' "$day" > "$cache.day"
        rm -f "$cache.lock"
    ) >/dev/null 2>&1 &
    disown
fi

[[ -s "$cache" ]] || { [[ $mode == icon ]] || echo '${lua_parse c dim}…'; exit 0; }

IFS='|' read -r sym cond temp sunrise sunset now < "$cache"
cond=$(echo "$cond" | sed 's/ *$//' | cut -c1-22)

# Night if the city's local time is outside sunrise..sunset (HH:MM compare)
night=0
n=${now:0:5}; [[ $n < ${sunrise:0:5} || $n > ${sunset:0:5} ]] && night=1

# wttr.in %x symbols -> Nerd Font weather glyphs
case $sym in
    o)        (( night )) && icon=$'' || icon=$'' ;;  # clear
    m)        (( night )) && icon=$'' || icon=$'' ;;  # partly cloudy
    mmm)      icon=$'' ;;                                   # cloudy / overcast
    =)        icon=$'' ;;                                   # fog
    .|/)      icon=$'' ;;                                   # light rain / showers
    //|///)   icon=$'' ;;                                   # heavy rain
    x|x/)     icon=$'' ;;                                   # sleet
    \*|\*/|\*\*|\*/\*) icon=$'' ;;                          # snow
    '!/'|'/!/') icon=$'' ;;                                 # thunderstorm
    '*!*')    icon=$'' ;;                                   # thundery snow
    *)        icon=$'' ;;                                   # unknown
esac

# extra: "H 7°  L 2°  ·  rain ~15:00 60%" (or "dry today")
if [[ $mode == extra ]]; then
    [[ -s "$cache.day" ]] || exit 0
    IFS='|' read -r hi lo hours < "$cache.day"
    hint='dry rest of today'
    cur=$(( 10#${now:0:2} ))
    IFS=';' read -ra slots <<<"$hours"
    for s in "${slots[@]}"; do
        IFS=',' read -r t rain snow <<<"$s"
        h=$(( t / 100 ))
        (( h + 2 < cur )) && continue      # slot already over (3 h slots)
        if (( snow >= 50 )); then hint=$(printf 'snow ~%02d:00 %d%%' "$h" "$snow"); break; fi
        if (( rain >= 50 )); then hint=$(printf 'rain ~%02d:00 %d%%' "$h" "$rain"); break; fi
    done
    printf '${lua_parse c label}H ${lua_parse c text}%s°${lua_parse c label}  L ${lua_parse c text}%s°${lua_parse c label}  ·  ${lua_parse c text}%s\n' "$hi" "$lo" "$hint"
    exit 0
fi

case $mode in
    icon) printf '${lua_parse c accent}${font %s}%s${font}\n' "$font" "$icon" ;;
    text) printf '${lua_parse c accent}%s %s\n' "$cond" "$temp" ;;
    *)    printf '${lua_parse c accent}${font %s}%s${font} %s %s\n' "$font" "$icon" "$cond" "$temp" ;;
esac
