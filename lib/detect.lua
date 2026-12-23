-- Loads settings.lua and fills in whatever was left as nil.
local dir = debug.getinfo(1, 'S').source:match('^@(.*/)lib/') or './'
dofile(dir .. 'settings.lua')
SETTINGS.dir = dir

local function run(line)
    local p = io.popen(line .. ' 2>/dev/null')
    local out = p and p:read('*l') or nil
    if p then p:close() end
    return out ~= '' and out or nil
end

SETTINGS.wifi = SETTINGS.wifi
    or run('for d in /sys/class/net/*/wireless; do [ -e "$d" ] && basename "${d%/wireless}"; done') or 'wlan0'
SETTINGS.wired = SETTINGS.wired
    or run('for d in /sys/class/net/*; do [ -e "$d/device" ] && [ ! -e "$d/wireless" ] && basename "$d"; done') or 'eth0'
SETTINGS.disk = SETTINGS.disk
    or run([[lsblk -snro NAME,TYPE "$(findmnt -nvo SOURCE /)" | awk '$2 == "disk" { print $1; exit }']]) or 'sda'
