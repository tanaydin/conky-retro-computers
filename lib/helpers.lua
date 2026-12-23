-- Data helpers shared by all themes (formatting, external drives, network
-- rates, optional kernel build status).

---------------------------------------------------------------------------
-- Value formatting
---------------------------------------------------------------------------
local function var(...)
    return conky_parse('${' .. table.concat({ ... }, ' ') .. '}')
end

-- "28.8GiB" -> "28.8 GiB"
local function space_unit(s)
    return (s:gsub('^%s*([%d%.]+)%s*(%a+)', '%1 %2'))
end

-- ${lua sp mem}  /  ${lua sp fs_used /}  -> value with a space before the unit
function conky_sp(...)
    return space_unit(var(...))
end

-- Rates are shown in bytes with binary steps (B/s, KiB/s, MiB/s, GiB/s), the
-- same units conky uses for disk i/o and transfer totals.
local function fmt_bytes(v)
    local units = { 'B/s', 'KiB/s', 'MiB/s', 'GiB/s' }
    local i = 1
    while v >= 1024 and i < #units do
        v = v / 1024
        i = i + 1
    end
    if i == 1 then
        return string.format('%d %s', math.floor(v + 0.5), units[i])
    elseif v < 10 then
        return string.format('%.2f %s', v, units[i])
    elseif v < 100 then
        return string.format('%.1f %s', v, units[i])
    end
    return string.format('%d %s', math.floor(v + 0.5), units[i])
end

-- "4.00KiB" / "512B" / "1.2MiB" (conky human-readable) -> bytes
local MULT = { B = 1, K = 1024, M = 1024 ^ 2, G = 1024 ^ 3, T = 1024 ^ 4 }
local function parse_bytes(s)
    local n, u = (s or ''):match('([%d%.]+)%s*(%a?)')
    return (tonumber(n) or 0) * (MULT[(u or 'B'):upper()] or 1)
end

-- ${lua iorate diskio_read sda} -> "4.00 KiB/s"
function conky_iorate(...)
    return fmt_bytes(parse_bytes(var(...)))
end

-- ${lua ut mem | memmax} -> "7.19/19.4G" (or "512M/19.4G" when units differ)
-- ${lua ut fs_used / | fs_size /}  ('|' separates the two conky variables)
local function short(s)
    local n, u = s:match('^%s*([%d%.]+)%s*(%a?)')
    return n or '0', (u or ''):upper()
end
function conky_ut(...)
    local used, total = table.concat({ ... }, ' '):match('^%s*(.-)%s*|%s*(.-)%s*$')
    if not used then return '?' end
    local un, uu = short(var(used))
    local tn, tu = short(var(total))
    if uu == tu then return un .. '/' .. tn .. tu end
    return un .. uu .. '/' .. tn .. tu
end

-- ${lua_bar h,w memcache} -> % of RAM in use including file cache/buffers
-- (MemTotal - MemFree), drawn as a lighter bar behind ${membar}
function conky_memcache()
    local f = io.open('/proc/meminfo')
    if not f then return 0 end
    local s = f:read('*a')
    f:close()
    local total = tonumber(s:match('MemTotal:%s*(%d+)')) or 0
    local free  = tonumber(s:match('MemFree:%s*(%d+)')) or 0
    if total == 0 then return 0 end
    return (total - free) / total * 100
end

---------------------------------------------------------------------------
-- Mounted external drives (rows come and go as drives are plugged in)
-- ${lua exthas 1}         1 if there is a 1st drive, else 0
-- ${lua extname 1}        volume label (or mount directory name), shortened
-- ${lua extut 1}          "51.0G/1.04T"
-- ${lua extperc 1}        used %, also as ${lua_bar h,w extperc 1}
-- ${lua extio read 1}     "4.00 KiB/s" (read or write), see also
-- ${lua_graph "extiov read 1" h,w ...}  same as a number (bytes/s)
-- A drive counts as external if it is hotpluggable (USB etc.) or mounted under
-- /media, /run/media or /mnt. Optical discs and EFI boot partitions are
-- skipped. Call these with ${lua}, not ${lua_parse}: labels come from the
-- drive and must not be evaluated as conky text.
---------------------------------------------------------------------------
local EXT_EVERY = 5      -- seconds between lsblk calls
local EXT_NAME  = 7      -- max label length (characters)
local EFI_TYPES = { ['c12a7328-f81f-11d2-ba4b-00a0c93ec93b'] = true, ['0xef'] = true }
local ext, ext_checked = {}, nil

local function ext_update()
    local now = os.time()
    if ext_checked and now - ext_checked < EXT_EVERY then return end
    ext_checked = now
    local p = io.popen('timeout 2 lsblk -Pbo KNAME,TYPE,HOTPLUG,PARTTYPE,FSSIZE,FSUSED,LABEL,MOUNTPOINT 2>/dev/null')
    if not p then return end
    local out = p:read('*a') or ''
    p:close()
    if out == '' then return end          -- timed out: keep the last list
    local list, seen = {}, {}
    for line in out:gmatch('[^\n]+') do
        local v = {}
        for key, val in line:gmatch('(%w+)="([^"]*)"') do
            v[key] = val:gsub('\\x(%x%x)', function(h) return string.char(tonumber(h, 16)) end)
        end
        local mnt, size = v.MOUNTPOINT or '', tonumber(v.FSSIZE) or 0
        local external = v.HOTPLUG == '1' or mnt:match('^/media/') or
            mnt:match('^/run/media/') or mnt:match('^/mnt')
        if mnt:sub(1, 1) == '/' and mnt ~= '/' and size > 0 and external and
            v.TYPE ~= 'rom' and not EFI_TYPES[v.PARTTYPE or ''] and not seen[mnt] then
            seen[mnt] = true
            local name = (v.LABEL or '') ~= '' and v.LABEL or mnt:match('([^/]+)/*$') or mnt
            name = name:gsub('%c', ' ')
            local len = utf8.len(name)
            if not len then
                name = name:gsub('[\128-\255]', '?')
                len = #name
            end
            if len > EXT_NAME then
                name = name:sub(1, utf8.offset(name, EXT_NAME) - 1) .. '…'
            end
            list[#list + 1] = { dev = v.KNAME, name = name, size = size, used = tonumber(v.FSUSED) or 0 }
        end
    end
    ext = list
end

local function ext_get(i)
    ext_update()
    return ext[tonumber(i)]
end

-- 54760833024 -> "51.0G"
local function fmt_size(v)
    local units, i = { 'B', 'K', 'M', 'G', 'T', 'P' }, 1
    while v >= 1000 and i < #units do v, i = v / 1024, i + 1 end
    if i == 1 then return string.format('%d%s', math.floor(v), units[i]) end
    return string.format(v < 9.995 and '%.2f%s' or v < 99.95 and '%.1f%s' or '%.0f%s', v, units[i])
end

function conky_exthas(i) return ext_get(i) and 1 or 0 end

function conky_extname(i)
    local d = ext_get(i)
    return d and d.name or ''
end

function conky_extut(i)
    local d = ext_get(i)
    return d and (fmt_size(d.used) .. '/' .. fmt_size(d.size)) or ''
end

function conky_extperc(i)
    local d = ext_get(i)
    return d and math.floor(d.used / d.size * 100 + 0.5) or 0
end

---------------------------------------------------------------------------
-- Kernel build status (~/kernel/build-status.sh --once)
-- A build is in progress while ~/kernel/build-<version>.log keeps changing
-- (modified within KB_FRESH seconds; quiet ThinLTO linking fits in that).
-- A build paused by idle-build.sh (SIGSTOP) writes nothing, so it also counts
-- while a stopped ./build.sh process exists. Archived logs such as
-- build-7.3.7-interrupted.log are ignored. build-status.sh takes ~0.3 s (it
-- counts .o files), so it runs in the background and writes a cache file;
-- conky reads the previous result and never blocks.
---------------------------------------------------------------------------
local KB_EVERY  = 5
local KB_FRESH  = 180
local KB_DIR    = os.getenv('HOME') .. '/kernel'
local KB_SCRIPT = KB_DIR .. '/build-status.sh'
local KB_CACHE  = (os.getenv('XDG_RUNTIME_DIR') or '/tmp') .. '/conky-kbuild.txt'
local kb, kb_checked = nil, nil

-- newest build-<version>.log: version, seconds since last change
local function kb_log()
    local p = io.popen("stat -c '%Y %n' '" .. KB_DIR .. "'/build*.log 2>/dev/null; date +%s")
    local out = p and p:read('*a') or ''
    if p then p:close() end
    local now = tonumber(out:match('(%d+)%s*$')) or os.time()
    local ver, newest
    for t, v in out:gmatch('(%d+) [^\n]*/build%-([%d%.]+)%.log\n') do
        t = tonumber(t)
        if not newest or t > newest then ver, newest = v, t end
    end
    if ver then return ver, now - newest end
end

local function kb_paused(ver)
    local p = io.popen("for p in $(pgrep -f '[.]/build[.]sh " .. ver .. "'); do ps -o stat= -p $p; done 2>/dev/null")
    local out = p and p:read('*a') or ''
    if p then p:close() end
    return out:match('^%s*T') ~= nil or out:match('\n%s*T') ~= nil
end

local function kb_update()
    local now = os.time()
    if kb_checked and now - kb_checked < KB_EVERY then return end
    kb_checked = now
    local ver, age = kb_log()
    if not ver or (age > KB_FRESH and not kb_paused(ver)) then kb = nil return end
    -- refresh the cache in the background for the next round
    os.execute("(timeout 10 '" .. KB_SCRIPT .. "' --once " .. ver .. " > '" .. KB_CACHE ..
        ".tmp' 2>/dev/null && mv -f '" .. KB_CACHE .. ".tmp' '" .. KB_CACHE .. "') >/dev/null 2>&1 &")
    local f = io.open(KB_CACHE)
    local out = f and f:read('*a') or ''
    if f then f:close() end
    if out:match('Kernel build (%S+)') ~= ver .. '-kbl' then
        kb = { ver = ver, state = 'STARTING', elapsed = '', n = 0, total = 0, pct = 0 }
        return
    end
    local n, total, pct = out:match('Objects:%s*(%d+)%s*/%s*~?(%d+).-(%d+)%%')
    local state = out:match('State%s*:%s*(%u[%u ]*%u)') or '?'
    if out:match('Phase%s*:%s*linking') then state = 'LINKING' end
    kb = {
        ver = ver,
        state = state,
        elapsed = out:match('Elapsed:%s*(%S+)') or '',
        n = tonumber(n) or 0,
        total = tonumber(total) or 0,
        pct = tonumber(pct) or 0,
    }
end

function conky_kbon() kb_update() return kb and 1 or 0 end
function conky_kbver() kb_update() return kb and kb.ver or '' end
function conky_kbelapsed() kb_update() return kb and kb.elapsed or '' end
function conky_kbpct() kb_update() return kb and kb.pct or 0 end
function conky_kbobj() kb_update() return kb and (kb.n .. '/' .. kb.total) or '' end

-- ${lua_parse kbstate} -> colored state (paused = warn, running = accent)
function conky_kbstate()
    kb_update()
    if not kb then return '' end
    local role = (kb.state == 'PAUSED' and 'warn') or (kb.state == 'RUNNING' and 'accent') or 'text'
    return '${lua_parse c ' .. role .. '}' .. kb.state:lower()
end

-- I/O rates from /proc/diskstats, per mounted partition. Several functions ask
-- per update, so counters are re-read at most every IO_MIN seconds.
local IO_MIN = 0.5
local io_prev, io_rate, io_time = {}, {}, nil

local function uptime()
    local f = io.open('/proc/uptime')
    if not f then return os.time() end
    local t = tonumber((f:read('*l') or ''):match('^[%d%.]+'))
    f:close()
    return t or os.time()
end

local function io_update()
    local now = uptime()
    local dt = io_time and now - io_time
    if dt and dt < IO_MIN then return end
    local f = io.open('/proc/diskstats')
    if not f then return end
    local cur, rate = {}, {}
    for line in f:lines() do
        -- name, reads, merged, sectors read, ms, writes, merged, sectors written
        local dev, rd, wr = line:match('^%s*%d+%s+%d+%s+(%S+)%s+%d+%s+%d+%s+(%d+)%s+%d+%s+%d+%s+%d+%s+(%d+)')
        if dev then
            cur[dev] = { read = tonumber(rd) * 512, write = tonumber(wr) * 512 }
            local old = io_prev[dev]
            if old and dt then
                rate[dev] = {
                    read  = math.max(0, cur[dev].read - old.read) / dt,
                    write = math.max(0, cur[dev].write - old.write) / dt,
                }
            end
        end
    end
    f:close()
    io_prev, io_rate, io_time = cur, rate, now
end

function conky_extiov(kind, i)
    local d = ext_get(i)
    if not d then return 0 end
    io_update()
    local r = io_rate[d.dev]
    return r and r[kind] or 0
end

function conky_extio(kind, i)
    return fmt_bytes(conky_extiov(kind, i))
end

---------------------------------------------------------------------------
-- Network rate meters (bytes/s)
-- ${lua netrate downspeedf wlo1}            rate, averaged over AVG_SECS
-- ${lua_bar h,w netbar downspeedf wlo1}     same rate, log scale 0..100
-- ${lua_bar h,w netpeakbar downspeedf wlo1} highest rate since boot
-- ${lua netpeak downspeedf wlo1}            peak as text
-- Log scale: NET_MIN B/s = 0 %, NET_MAX B/s = 100 % (1 KiB/s .. 100 MiB/s)
-- Traffic is bursty (e.g. 0 / 260 / 0 KiB/s within a second), so the number
-- and bar use a short rolling average to agree with the history graph.
-- Peaks are saved to PEAK_FILE together with the kernel boot id, so they
-- survive conky restarts and reset on reboot.
---------------------------------------------------------------------------
local NET_MIN, NET_MAX = 1024, 100 * 1024 ^ 2
local AVG_SECS  = 3
local PEAK_FILE = (os.getenv('XDG_RUNTIME_DIR') or '/tmp') .. '/conky-net-peaks-bytes'
local net_peak = {}   -- "kind iface" -> bytes/s
local net_hist = {}   -- "kind iface" -> { [second] = bytes/s }

local function boot_id()
    local f = io.open('/proc/sys/kernel/random/boot_id')
    if not f then return '' end
    local id = f:read('*l') or ''
    f:close()
    return id
end
local BOOT_ID = boot_id()

do  -- load peaks saved earlier in this boot
    local f = io.open(PEAK_FILE)
    if f then
        if f:read('*l') == BOOT_ID then
            for line in f:lines() do
                local k, v = line:match('^(.-)=(%d+%.?%d*)$')
                if k then net_peak[k] = tonumber(v) end
            end
        end
        f:close()
    end
end

local function save_peaks()
    local f = io.open(PEAK_FILE, 'w')
    if not f then return end
    f:write(BOOT_ID, '\n')
    for k, v in pairs(net_peak) do f:write(k, '=', string.format('%.0f', v), '\n') end
    f:close()
end

-- returns averaged rate and peak (bytes/s). Called by several functions per
-- update; samples are keyed by second so repeated calls don't skew the mean.
local function net_sample(kind, iface)
    local key = kind .. ' ' .. iface
    local v = (tonumber(var(kind, iface)) or 0) * 1024   -- KiB/s -> B/s
    local h = net_hist[key]
    if not h then h = {} net_hist[key] = h end
    local now = os.time()
    h[now] = v
    local sum, n = 0, 0
    for t, x in pairs(h) do
        if now - t >= AVG_SECS then h[t] = nil else sum, n = sum + x, n + 1 end
    end
    local avg = n > 0 and sum / n or 0
    if avg > (net_peak[key] or 0) then
        net_peak[key] = avg
        save_peaks()   -- only when a new peak is reached
    end
    return avg, net_peak[key] or 0
end

local LMIN, LSPAN = math.log(NET_MIN, 10), math.log(NET_MAX, 10) - math.log(NET_MIN, 10)
local function log_pct(v)
    if v <= NET_MIN then return 0 end
    return math.min(100, (math.log(v, 10) - LMIN) / LSPAN * 100)
end

function conky_netrate(kind, iface)
    return fmt_bytes((net_sample(kind, iface)))
end

function conky_netbar(kind, iface)
    return log_pct((net_sample(kind, iface)))
end

function conky_netpeakbar(kind, iface)
    local _, p = net_sample(kind, iface)
    return log_pct(p)
end

function conky_netpeak(kind, iface)
    local _, p = net_sample(kind, iface)
    return fmt_bytes(p)
end
