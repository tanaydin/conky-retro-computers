-- "C64" görünümü: Commodore 64 BASIC ekranı. Yazı tipi ve resimler bu dosyada
-- piksel piksel tanımlıdır, dışarıdan font gerekmez.
-- conky.conf tarafından helpers.lua'dan SONRA yüklenir; ext*, kb*, net* gibi
-- veri fonksiyonları helpers.lua'dan gelir.
-- Ölçüler 1080p pikselidir; pencereye göre otomatik ölçeklenir.

require 'cairo'
pcall(require, 'cairo_xlib')

---------------------------------------------------------------------------
-- Ayarlar
---------------------------------------------------------------------------
local W      = 420          -- tasarım genişliği (conky.conf -> DESIGN_W ile aynı)
local BORDER = 26           -- renkli ekran kenarlığı
local COLS   = 46           -- ekrandaki sütun sayısı (8 piksellik karakterler)
local GAP    = 0
local DISK   = SETTINGS.disk        -- / bölümünün bulunduğu disk
local WIRED, WIFI = SETTINGS.wired, SETTINGS.wifi
local CITIES = SETTINGS.cities
local NPROCS = SETTINGS.processes
local HIST   = COLS         -- ağ grafiğindeki sütun sayısı (saniye)
local DIR    = SETTINGS.dir .. 'scripts'

local function hex(s)
    return { tonumber(s:sub(1, 2), 16) / 255, tonumber(s:sub(3, 4), 16) / 255, tonumber(s:sub(5, 6), 16) / 255 }
end
-- C64'ün 16 renkli paleti
local COL = {
    black = hex('000000'), white = hex('FFFFFF'), red = hex('813338'), cyan = hex('75CEC8'), purple = hex('8E3C97'),
    green = hex('56AC4D'), blue = hex('2E2C9B'), yellow = hex('EDF171'), orange = hex('8E5029'), brown = hex('553800'),
    lred = hex('C46C71'), dgrey = hex('4A4A4A'), grey = hex('7B7B7B'), lgreen = hex('A9FF9F'), lblue = hex('706DEB'),
    lgrey = hex('B2B2B2'),
}
COL.warn, COL.crit = COL.yellow, hex('FF9A9E')      -- crit: mavi üzerinde okunması için açık kırmızı

---------------------------------------------------------------------------
-- Veri yardımcıları
---------------------------------------------------------------------------
local function var(s) return conky_parse('${' .. s .. '}') or '' end
local function num(s) return tonumber((var(s):gsub('[%s%%]', ''))) or 0 end

local MULT = { B = 1, K = 1024, M = 1024 ^ 2, G = 1024 ^ 3, T = 1024 ^ 4 }
local function bytes(s)
    local n, u = s:match('([%d%.]+)%s*(%a?)')
    return (tonumber(n) or 0) * (MULT[(u or 'B'):upper()] or 1)
end

-- komut çıktısını `every` saniyede bir yeniler (betikler hemen döner)
local cache = {}
local function cmd(line, every)
    local c, now = cache[line], os.time()
    if not c or now - c.t >= every then
        local p = io.popen(line .. ' 2>/dev/null')
        local out = p and p:read('*a') or ''
        if p then p:close() end
        c = { t = now, raw = out, text = (out:gsub('%${[^}]*}', ''):gsub('%s+$', '')) }
        cache[line] = c
    end
    return c
end

-- hwmon numarası açılışta değişebildiği için sensör adıyla bulunur
local function temp_path()
    for i = 0, 15 do
        local f = io.open('/sys/class/hwmon/hwmon' .. i .. '/name')
        if f then
            local n = f:read('*l')
            f:close()
            if n == 'coretemp' or n == 'k10temp' then return '/sys/class/hwmon/hwmon' .. i .. '/temp1_input' end
        end
    end
end
local TEMP = temp_path()
local function temperature()
    local f = TEMP and io.open(TEMP)
    if not f then return nil end
    local t = tonumber(f:read('*l'))
    f:close()
    return t and t / 1000
end

local NCPU = 0
for line in io.lines('/proc/stat') do if line:match('^cpu%d') then NCPU = NCPU + 1 end end

-- geçmiş: saniyede bir örnek (0..100)
local hist = {}
local function push(key, v)
    local h = hist[key]
    if not h then h = { t = 0 } hist[key] = h end
    local now = os.time()
    if now ~= h.t then
        h.t = now
        h[#h + 1] = v
        if #h > HIST then table.remove(h, 1) end
    end
    return h
end

-- log ölçek: 1 KiB/s = 0, 1 GiB/s = 100
local function log_io(v)
    if v <= 1024 then return 0 end
    return math.min(100, math.log(v / 1024) / math.log(1024 ^ 2) * 100)
end

local function level(v, warn, crit, normal)
    return v >= crit and COL.crit or v >= warn and COL.warn or normal
end

---------------------------------------------------------------------------
-- Karakter setleri, her satır iki onaltılık rakam. BIG: özgün 8x8 biçimler
-- (büyük saat); TEXT: aynı biçimlerin 8x14 pikselde yumuşatılmış hali (metin)
---------------------------------------------------------------------------
local function load_font(src)
    local font = { [32] = {} }
    for ch, rows in src:gmatch('(%S+)%s+(%x+)') do
        local g = {}
        for i = 1, #rows // 2 do
            local bits, runs, start = tonumber(rows:sub(i * 2 - 1, i * 2), 16), {}, nil
            for col = 0, 8 do      -- yan yana pikselleri tek parçada birleştir: { başlangıç, uzunluk }
                local on = col < 8 and bits // 2 ^ (7 - col) % 2 == 1
                if on and not start then start = col end
                if not on and start then runs[#runs + 1] = { start, col - start } start = nil end
            end
            g[i] = runs
        end
        font[utf8.codepoint(ch)] = g
    end
    return font
end

local BIG = load_font([[
A 183C667E666666  B 7C66667C66667C  C 3C66606060663C  D 786C6666666C78  E 7E60607860607E
F 7E606078606060  G 3C66606E66663C  H 6666667E666666  I 3C18181818183C  J 1E0C0C0C0C6C38
K 666C7870786C66  L 6060606060607E  M 63777F6B636363  N 66767E7E6E6666  O 3C66666666663C
P 7C66667C606060  Q 3C666666663C0E  R 7C66667C786C66  S 3C66603C06663C  T 7E181818181818
U 6666666666663C  V 66666666663C18  W 6363636B7F7763  X 66663C183C6666  Y 6666663C181818
Z 7E060C1830607E  0 3C666E7666663C  1 1818381818187E  2 3C66060C30607E  3 3C66061C06663C
4 060E1E667F0606  5 7E607C0606663C  6 3C66607C66663C  7 7E660C18181818  8 3C66663C66663C
9 3C66663E06663C  . 00000000001818  , 00000000181830  : 00001800001800  / 0003060C183060
- 0000007E000000  + 0018187E181800  % 62660C18306646  ° 1C361C00000000  _ 000000000000FF
( 0C18303030180C  ) 30180C0C0C1830  ! 18181818000018  ? 3C66060C180018  > 70180C060C1870
< 0E18306030180E  ~ 0000327E4C0000  # 6666FF66FF6666  * 00663CFF3C6600  @ 3C666E6E60623C
= 00007E007E0000  ' 060C1800000000  " 66666600000000  [ 3C30303030303C  ] 3C0C0C0C0C0C3C
… 0000000000DBDB  ↓ 181818187E3C18  ↑ 183C7E18181818  · 00000018180000  & 3C663C3867663F
]])

local TEXT = load_font([[
A 183C3C666666667E7E6666666666  B 7C7E666666667C7C666666667E7C  C 3C7E666660606060606066667E3C
D 787C6E66666666666666666E7C78  E 7E7E606060607878606060607E7E  F 7E7E606060607878606060606060
G 3C7E66666060606E6E6666667E3C  H 6666666666667E7E666666666666  I 3C3C181818181818181818183C3C
J 1E1E0C0C0C0C0C0C0C0C6C6C7C38  K 6666666C6C787070786C6C666666  L 6060606060606060606060607E7E
M 636377777F7F6B6B636363636363  N 66667676767E6E6E6E6666666666  O 3C7E666666666666666666667E3C
P 7C7E666666667E7C606060606060  Q 3C7E6666666666666666667E3C0E  R 7C7E666666667E7C786C6C666666
S 3C7E666660707C3E0E0666667E3C  T 7E7E181818181818181818181818  U 6666666666666666666666667E3C
V 6666666666666666663C3C3C1818  W 6363636363636B6B7F7F77776363  X 6666663C3C181818183C3C666666
Y 66666666663C3C18181818181818  Z 7E7E06060C0C1818303060607E7E  0 3C7E66666E6E7E7E767666667E3C
1 1818383878181818181818187E7E  2 3C7E666606060C18303060607E7E  3 3C7E666606061C1C060666667E3C
4 060E0E1E1E363666667F7F060606  5 7E7E6060607C7E06060666667E3C  6 3C7E666060607C7E666666667E3C
7 7E7E6606060C0C18181818181818  8 3C7E6666667E3C7E666666667E3C  9 3C7E666666667E3E060606667E3C
. 0000000000000000000000181818  , 0000000000000000000018181830  : 0000001818180000001818180000
/ 03030606060C0C18183030306060  - 0000000000007E7E000000000000  + 0000001818187E7E181818000000
% 6266660C0C0C1818303030666646  ° 1C3636361C000000000000000000  _ 000000000000000000000000FFFF
( 0C1C183030303030303030181C0C  ) 3038180C0C0C0C0C0C0C0C183830  ! 1818181818181818180000181818
? 3C7E666606060C18181800181818  > 607030181C0C06060C1C18307060  < 060E0C18383060603038180C0E06
~ 0000000000327E7E4C0000000000  # 3636367F7F363636367F7F363636  * 00000066663CFFFF3C6666000000
@ 3C7E66666E6E6E6E6E6060627E3C  = 000000007E7E00007E7E00000000  ' 0C0C181830000000000000000000
" 6666666666000000000000000000  [ 3C3C303030303030303030303C3C  ] 3C3C0C0C0C0C0C0C0C0C0C0C3C3C
… 0000000000000000000000DBDBDB  ↓ 18181818181818187E7E3C3C1818  ↑ 18183C3C7E7E1818181818181818
· 0000000000183C3C180000000000  & 3C7E66663C38387C6F6666667F3B
]])

---------------------------------------------------------------------------
-- Çizim yardımcıları
---------------------------------------------------------------------------
local cr
local CH, ROW = 8, 18       -- karakter genişliği ve satır aralığı

local function color(c, a) cairo_set_source_rgba(cr, c[1], c[2], c[3], a or 1) end

local function rect(x, y, w, h, c, a)
    color(c, a)
    cairo_rectangle(cr, x, y, w, h)
    cairo_fill(cr)
end

-- y: yazının üst kenarı; px, py verilirse büyük piksellerle BIG, yoksa TEXT kullanılır
local function draw_text(s, x, y, c, px, py)
    s = tostring(s):upper()
    if not utf8.len(s) then s = s:gsub('[\128-\255]', '?') end
    local font = px and BIG or TEXT
    px, py = px or 1, py or 1
    cairo_new_path(cr)
    for _, cp in utf8.codes(s) do
        for row, runs in ipairs(font[cp] or font[63]) do
            for _, r in ipairs(runs) do
                cairo_rectangle(cr, x + r[1] * px, y + (row - 1) * py, r[2] * px, py)
            end
        end
        x = x + 8 * px
    end
    color(c)
    cairo_fill(cr)
end

-- sütun numarasıyla yazar (0 = sol). align 'r': yazı bu sütunda biter
local function put(s, col, y, c, align)
    s = tostring(s)
    if align == 'r' then col = col - (utf8.len(s) or #s) end
    draw_text(s, BORDER + col * CH, y, c)
end

local function center(s, y, c)
    put(s, math.floor((COLS - utf8.len(s)) / 2), y, c)
end

local function fit(s, n)
    if not utf8.len(s) then s = s:gsub('[\128-\255]', '?') end
    if utf8.len(s) <= n then return s end
    return s:sub(1, utf8.offset(s, n) - 1) .. '…'
end

-- ters (RVS ON) başlık satırı
local function title(y, name, note, c)
    rect(BORDER, y, COLS * CH, 17, c or COL.lblue)
    put(name, 1, y + 2, COL.blue)
    if note then put(note, COLS - 1, y + 2, COL.blue, 'r') end
end

-- blok karakterli çubuk; ghost = damalı bloklar (dosya önbelleği)
local function bar(col, y, cells, pct, c, ghost)
    local x = BORDER + col * CH
    local on = math.floor(math.max(0, math.min(100, pct)) / 100 * cells + 0.5)
    if pct >= 1 and on == 0 then on = 1 end
    local back = math.floor((ghost or 0) / 100 * cells + 0.5)
    for i = 1, cells do
        local cx = x + (i - 1) * CH
        if i <= on then rect(cx, y, CH - 1, 14, c)
        elseif i <= back then
            for k = 0, 6 do rect(cx + k % 2 * 4, y + k * 2, 3, 2, c, 0.8) end
        else rect(cx + 2, y + 6, 3, 2, COL.lblue) end
    end
end

local INK = { w = COL.white, c = COL.lgrey, a = COL.grey, b = COL.cyan, y = COL.yellow }
local function sprite(art, x, y, p)
    for row, line in ipairs(art) do
        for col = 1, #line do
            local ch = line:sub(col, col)
            if ch ~= '.' then rect(x + (col - 1) * p, y + (row - 1) * p, p, p, INK[ch]) end
        end
    end
end

local SKY = {
    sun   = { '.....y.....', '.y.....y...', '...yyy.....', '..yyyyy....', 'y.yyyyy.y..', '..yyyyy....', '...yyy.....', '.y.....y...', '.....y.....' },
    cloud = { '...........', '....ccc....', '..ccccccc..', '.ccccccccc.', 'ccccccccccc', '.aaaaaaaaa.', '...........', '...........' },
    rain  = { '....ccc....', '..ccccccc..', '.ccccccccc.', 'ccccccccccc', '.aaaaaaaaa.', '..b..b..b..', '.b..b..b...', '...b..b....' },
    snow  = { '....ccc....', '..ccccccc..', '.ccccccccc.', 'ccccccccccc', '.aaaaaaaaa.', '..w..w..w..', '...........', '....w..w...' },
    storm = { '....aaa....', '..aaaaaaa..', '.aaaaaaaaa.', 'aaaaaaaaaaa', '.aaaayyaaa.', '....yy.....', '...yyyy....', '.....y.....' },
}
local function sky_for(cond)
    cond = cond:lower()
    if cond:find('thunder') or cond:find('storm') then return SKY.storm end
    if cond:find('snow') or cond:find('sleet') or cond:find('blizzard') or cond:find('ice') then return SKY.snow end
    if cond:find('rain') or cond:find('drizzle') or cond:find('shower') then return SKY.rain end
    if cond:find('clear') or cond:find('sunny') then return SKY.sun end
    return SKY.cloud
end

---------------------------------------------------------------------------
-- Bölümler: yükseklik, çizim(y)
---------------------------------------------------------------------------
local EXT_SLOTS = 4

-- raster çubuğu renkleri, dıştan içe
local BARS = {
    { COL.red, COL.lred, COL.yellow, COL.white }, { COL.dgrey, COL.green, COL.lgreen, COL.white },
    { COL.purple, COL.lblue, COL.cyan, COL.white },
}
local function clock_card()
    return BORDER + 152, function(y)
        y = y + BORDER
        center('**** COMMODORE 64 BASIC V2 ****', y + 10, COL.lgrey)
        center(var('memmax') .. ' RAM SYSTEM  ' .. var('memeasyfree') .. ' BYTES FREE', y + 28, COL.lgrey)
        -- saatin arkasında salınan raster çubukları
        local top, h = y + 52, 72
        rect(BORDER, top, COLS * CH, h, COL.black)
        local t = os.time()
        for i, b in ipairs(BARS) do
            local cy = top + h / 2 + math.floor(math.sin(t * 0.7 + i * 2.1) * 13) * 2
            for k = 1, 4 do
                local half = (5 - k) * 2
                rect(BORDER, cy - half, COLS * CH, half * 2, b[k])
            end
        end
        local x = 58
        local clock, sec = var('time %H:%M'), var('time %S')
        for ox = -2, 4, 2 do      -- boşluksuz siyah kontur ve gölge
            for oy = -2, 4, 2 do
                draw_text(clock, x + ox, top + 15 + oy, COL.black, 6, 6)
                draw_text(sec, x + 246 + ox, top + 36 + oy, COL.black, 3, 3)
            end
        end
        draw_text(clock, x, top + 15, COL.white, 6, 6)
        draw_text(sec, x + 246, top + 36, COL.yellow, 3, 3)
        put(var('time %a %d %b %Y'), 1, y + 132, COL.white)
        put('UP ' .. var('uptime_short'), COLS - 1, y + 132, COL.cyan, 'r')
    end
end

local function system_card()
    local n = 0
    for i = 1, EXT_SLOTS do if conky_exthas(i) == 1 then n = n + 1 end end
    return 26 + (5 + math.ceil(NCPU / 2) + n) * ROW, function(y)
        title(y, 'SYSTEM', var('processes') .. ' PROCS, ' .. var('running_processes') .. ' RUN')
        local ly = y + 21
        local function row(name, pct, warn, crit, c, right, ghost, unit)
            put(name, 1, ly, COL.lgrey)
            local lc = level(pct, warn, crit, c)
            bar(6, ly, 20, pct, lc, ghost)
            put(math.floor(pct + 0.5) .. (unit or '%'), 31, ly, level(pct, warn, crit, COL.white), 'r')
            put(right, COLS - 1, ly, COL.lgrey, 'r')
            ly = ly + ROW
        end
        row('CPU', num('cpu cpu0'), 60, 85, COL.lgreen, var('freq_g') .. ' GHZ')
        for i = 1, NCPU do
            local col = (i - 1) % 2 * 23
            local cy = ly + math.floor((i - 1) / 2) * ROW
            local v = num('cpu cpu' .. i)
            put('#' .. i, col + 1, cy, COL.lgrey)
            bar(col + 6, cy, 10, v, level(v, 60, 85, COL.green))
            put(v .. '%', col + 21, cy, COL.white, 'r')
        end
        ly = ly + math.ceil(NCPU / 2) * ROW
        row('RAM', num('memperc'), 70, 90, COL.cyan, conky_ut('mem', '|', 'memmax'), conky_memcache())
        row('DISK', num('fs_used_perc /'), 80, 90, COL.lblue, conky_ut('fs_used /', '|', 'fs_size /'))
        for i = 1, n do      -- takılı harici diskler
            row(fit(conky_extname(i), 4), conky_extperc(i), 80, 90, COL.lblue, conky_extut(i))
        end
        row('SWAP', num('swapperc'), 25, 60, COL.lred, conky_ut('swap', '|', 'swapmax'))
        row('TEMP', temperature() or 0, 75, 90, COL.lred, 'CORE', nil, '°')
    end
end

local function net_card()
    local wired = conky_parse('${if_up ' .. WIRED .. '}1${endif}') == '1'
    local ifc = wired and WIRED or WIFI
    return wired and 120 or 138, function(y)
        title(y, 'NETWORK ' .. ifc, var('tcp_portmon 1 65535 count') .. ' CONN')
        local pub = cmd(DIR .. '/pubip.sh', 5)
        put('LAN', 1, y + 21, COL.lgrey)
        put(var('addr ' .. ifc), 5, y + 21, COL.white)
        put(pub.text, COLS - 1, y + 21, pub.raw:find('c dim', 1, true) and COL.lgrey or COL.white, 'r')
        put('WAN', COLS - 2 - (utf8.len(pub.text) or 0), y + 21, COL.lgrey, 'r')
        if not wired then
            put('WIFI', 1, y + 39, COL.lgrey)
            put(fit(var('wireless_essid ' .. WIFI), 32), 6, y + 39, COL.white)
            put(var('wireless_link_qual_perc ' .. WIFI) .. '%', COLS - 1, y + 39, COL.white, 'r')
            y = y + 18
        end
        for i, d in ipairs({ { '↓', 'downspeedf', 'totaldown', COL.cyan }, { '↑', 'upspeedf', 'totalup', COL.yellow } }) do
            local ly = y + 21 + i * ROW
            put(d[1], 1, ly, d[4])
            put(conky_netrate(d[2], ifc), 3, ly, COL.white)
            put('TOP ' .. conky_netpeak(d[2], ifc), 16, ly, COL.lgrey)
            put(conky_sp(d[3], ifc), COLS - 1, ly, COL.lgrey, 'r')
        end
        -- log ölçek (1 KiB/s .. 100 MiB/s): indirme yukarı, yükleme aşağı
        local base = y + 98
        local dn = push('dn' .. ifc, conky_netbar('downspeedf', ifc))
        local up = push('up' .. ifc, conky_netbar('upspeedf', ifc))
        for i = 1, HIST do
            local x = BORDER + (i - 1) * CH
            local a, b = dn[#dn - HIST + i], up[#up - HIST + i]
            rect(x, base, CH - 1, 2, COL.lblue)
            if a and a > 0 then local bh = math.ceil(a / 100 * 10) * 2 rect(x, base - bh, CH - 1, bh, COL.cyan) end
            if b and b > 0 then local bh = math.ceil(b / 100 * 7) * 2 rect(x, base + 2, CH - 1, bh, COL.yellow) end
        end
    end
end

local function disk_card()
    return 60, function(y)
        title(y, 'DRIVE ' .. DISK)
        for i, d in ipairs({ { 'diskio_read', 'RD', COL.lgreen }, { 'diskio_write', 'WR', COL.lred } }) do
            local col = (i - 1) * 23
            put(d[2], col + 1, y + 21, d[3])
            put(conky_iorate(d[1], DISK), col + 21, y + 21, COL.white, 'r')
            local on = math.floor(log_io(bytes(var(d[1] .. ' ' .. DISK))) / 100 * 20 + 0.5)
            for k = 1, 20 do
                local x = BORDER + (col + k) * CH
                if k <= on then rect(x, y + 39, CH - 1, 12, d[3]) else rect(x + 2, y + 44, 3, 2, COL.lblue) end
            end
        end
    end
end

-- yalnızca çekirdek derlenirken görünür (settings.lua -> kernel_dir); kenarlıkta da çizgiler akar
local function kernel_card()
    if conky_kbon() ~= 1 then return nil end
    return 62, function(y)
        local pct = conky_kbpct()
        local paused = conky_kbstate():find('paused') ~= nil
        put('LOAD"LINUX ' .. conky_kbver() .. '",1,1', 0, y, COL.lgrey)
        put(paused and 'PAUSED' or 'LOADING', 0, y + ROW, COL.white)
        put(conky_kbobj() .. '  ' .. conky_kbpcttext() .. '  ' .. conky_kbelapsed(), COLS, y + ROW, COL.white, 'r')
        bar(0, y + 2 * ROW, COLS, pct, COL.lgreen)
    end
end

-- süreçler: LOAD"$",8 dizin listesi
local function proc_card()
    return 28 + (NPROCS + 1) * ROW, function(y)
        rect(BORDER + 2 * CH, y, (COLS - 2) * CH, 17, COL.lblue)
        put('0', 0, y + 2, COL.white)
        put('"PROCESSES"', 3, y + 2, COL.blue)
        put('CPU%', 39, y + 2, COL.blue, 'r')
        put('MEM%', COLS - 1, y + 2, COL.blue, 'r')
        for i = 1, NPROCS do
            local ly = y + 3 + i * ROW
            local c, m = num('top cpu ' .. i), num('top mem ' .. i)
            local fg = i == 1 and COL.yellow or COL.white
            put((var('top pid ' .. i):gsub('%s', '')), 0, ly, COL.lgrey)
            put('"' .. fit((var('top name ' .. i):gsub('%s+$', '')), 17) .. '"', 8, ly, fg)
            put('PRG', 28, ly, COL.lgrey)
            put(string.format('%.1f', c), 39, ly, level(c, 40, 75, fg), 'r')
            put(string.format('%.1f', m), COLS - 1, ly, COL.lgrey, 'r')
        end
        put(conky_sp('fs_free', '/') .. ' BLOCKS FREE.', 0, y + 3 + (NPROCS + 1) * ROW, COL.lgrey)
    end
end

local function weather_card()
    return 24 + #CITIES * 38, function(y)
        title(y, 'WEATHER')
        for i, city in ipairs(CITIES) do
            local ly = y + 21 + (i - 1) * 38
            local function get(mode) return cmd(DIR .. "/weather.sh '" .. city .. "' x " .. mode, 60).text end
            local now = get('text')
            local cond, temp = now:match('^(.-)%s+([%+%-]?%d+°C)$')
            local hilo, hint = get('extra'):match('^(.-)%s*·%s*(.*)$')
            sprite(sky_for(cond or now), BORDER + CH, ly + 3, 3)
            put(city, 6, ly, COL.white)
            put((hilo or ''):gsub('%s%s+', ' '), 17, ly, COL.lgrey)
            put(temp and temp:gsub('^%+', '') or '', COLS - 1, ly, COL.yellow, 'r')
            put(fit(cond or now, 20), 6, ly + 17, COL.cyan)
            put(fit(hint or '', 18), COLS - 1, ly + 17, COL.lgrey, 'r')
        end
    end
end

local function ready_card()
    return 40 + BORDER, function(y)
        put('READY.', 0, y + 2, COL.lgrey)
        if os.time() % 2 == 0 then rect(BORDER, y + 2 + ROW, CH, 16, COL.lgrey) end
    end
end

-- mavi ekran ve kenarlık; kernel derlenirken kasetten yükleme çizgileri
local STRIPES = { COL.yellow, COL.blue, COL.cyan, COL.red, COL.lgreen, COL.purple, COL.white, COL.black, COL.orange }
local function paper(h)
    rect(0, 0, W, h, COL.lblue)
    if conky_kbon() == 1 and not conky_kbstate():find('paused') then
        local seed, y = os.time() % 9973 + 1, 0
        while y < h do
            seed = (seed * 1103515245 + 12345) % 2147483648
            local bh = 4 + seed // 65536 % 7 * 2
            rect(0, y, W, math.min(bh, h - y), STRIPES[seed // 1048576 % #STRIPES + 1])
            y = y + bh
        end
    end
    rect(BORDER, BORDER, W - 2 * BORDER, h - 2 * BORDER, COL.blue)
end

---------------------------------------------------------------------------
-- Ana çizim
---------------------------------------------------------------------------
local CARDS = { clock_card, system_card, net_card, disk_card, kernel_card, proc_card, weather_card, ready_card }
local proc_band = nil   -- "PROCESSES" bölümünün pencere içindeki y aralığı

function conky_c64()
    if conky_window == nil or conky_window.width < 10 then return end
    local ww, wh = conky_window.width, conky_window.height
    local cs = cairo_xlib_surface_create(conky_window.display, conky_window.drawable, conky_window.visual, ww, wh)
    cr = cairo_create(cs)
    cairo_set_antialias(cr, CAIRO_ANTIALIAS_NONE)      -- keskin pikseller

    local list, total = {}, -GAP
    for _, make in ipairs(CARDS) do
        local h, draw = make()
        if h then
            list[#list + 1] = { h = h, draw = draw, proc = make == proc_card }
            total = total + h + GAP
        end
    end
    -- sığmazsa (çok sayıda disk + kernel derlemesi) hafifçe küçült; dikeyde ortala
    local s = math.min(ww / W, wh / total)
    cairo_translate(cr, math.floor(ww - W * s), math.floor((wh - total * s) / 2))
    cairo_scale(cr, s, s)

    paper(total)
    local y = 0
    for _, c in ipairs(list) do
        if c.proc then
            local top = (wh - total * s) / 2
            proc_band = { top + y * s, top + (y + c.h) * s }
        end
        c.draw(y)
        y = y + c.h + GAP
    end

    cairo_destroy(cr)
    cairo_surface_destroy(cs)
    cr = nil
end

---------------------------------------------------------------------------
-- Fare: "PROCESSES" bölümüne sol tık görev yöneticisini root olarak açar
-- (pkexec parola sorar) ya da açıksa öne getirir. İmleç bölümde ele dönüşür.
---------------------------------------------------------------------------
local TASKMGR = SETTINGS.taskmanager
local wid, hand_on = nil, false

local function find_wid()
    local p = io.popen("for w in $(xdotool search --class '^Conky$' 2>/dev/null); do " ..
        "eval $(xdotool getwindowgeometry --shell $w); echo \"$((WIDTH*HEIGHT)) $w\"; done | sort -n | tail -1")
    local out = p and p:read('*a') or ''
    if p then p:close() end
    return out:match('%d+ (%d+)')
end

local function set_hand(on)
    if on == hand_on then return end
    hand_on = on
    wid = wid or find_wid()
    if not wid then return end
    os.execute("python3 -I '" .. DIR .. "/cursor.py' " .. wid .. (on and ' hand' or ' default') .. ' >/dev/null 2>&1 &')
end

local function over_procs(y)
    return y and proc_band and y >= proc_band[1] and y <= proc_band[2] or false
end

function conky_c64_mouse(ev)
    if ev.type == 'mouse_move' or ev.type == 'mouse_enter' then
        set_hand(over_procs(ev.y))
        return false
    elseif ev.type == 'mouse_leave' then
        set_hand(false)
        return false
    end
    if ev.type ~= 'button_down' or (ev.button ~= 1 and ev.button ~= 'left') or not over_procs(ev.y) then return false end
    local env = "DISPLAY='" .. (os.getenv('DISPLAY') or ':0') .. "' XAUTHORITY='" ..
        (os.getenv('XAUTHORITY') or (os.getenv('HOME') .. '/.Xauthority')) .. "'"
    os.execute("(xdotool search --class '" .. TASKMGR .. "' windowactivate 2>/dev/null" ..
        " || setsid pkexec env " .. env .. " " .. TASKMGR .. ") >/dev/null 2>&1 &")
    return true
end
