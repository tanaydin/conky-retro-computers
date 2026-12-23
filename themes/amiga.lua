-- "Amiga" görünümü: Amiga 500, Workbench 1.3 masaüstü. Yazı tipi ve resimler
-- bu dosyada piksel piksel tanımlıdır, dışarıdan font gerekmez.
-- conky.conf tarafından helpers.lua'dan SONRA yüklenir; ext*, kb*, net* gibi
-- veri fonksiyonları helpers.lua'dan gelir.
-- Ölçüler 1080p pikselidir; pencereye göre otomatik ölçeklenir.

require 'cairo'
pcall(require, 'cairo_xlib')

---------------------------------------------------------------------------
-- Ayarlar
---------------------------------------------------------------------------
local W      = 420          -- tasarım genişliği (conky.conf -> DESIGN_W ile aynı)
local X0     = 14           -- pencere içeriğinin sol kenarı
local COLS   = 49           -- pencere içindeki sütun sayısı (8 piksellik karakterler)
local GAP    = 6            -- pencereler arası boşluk
local DISK   = SETTINGS.disk        -- / bölümünün bulunduğu disk
local WIRED, WIFI = SETTINGS.wired, SETTINGS.wifi
local CITIES = SETTINGS.cities
local NPROCS = SETTINGS.processes
local HIST   = COLS         -- ağ grafiğindeki sütun sayısı (saniye)
local GURU   = { temp = 90, mem = 95, disk = 95 }   -- Guru Meditation sınırları
local DIR    = SETTINGS.dir .. 'scripts'

local function hex(s)
    return { tonumber(s:sub(1, 2), 16) / 255, tonumber(s:sub(3, 4), 16) / 255, tonumber(s:sub(5, 6), 16) / 255 }
end
-- Workbench 1.3'ün dört rengi, birkaç ek renkle
local COL = {
    blue = hex('0055AA'), white = hex('FFFFFF'), black = hex('000022'), orange = hex('FF8800'),
    pale = hex('A9CCF2'), shade = hex('003E80'), grey = hex('AAAAAA'), dgrey = hex('666666'), grid = hex('AA00AA'),
    red = hex('EE1111'), green = hex('22DD44'), yellow = hex('FFDD33'),
}
COL.warn, COL.crit = COL.yellow, hex('FFA090')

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
-- Karakter setleri, her satır iki onaltılık rakam (Topaz benzeri).
-- BIG: 8x8 (büyük saat); TEXT: aynı biçimlerin 8x14 yumuşatılmış hali (metin)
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
a 00003C063E663E  b 60607C6666667C  c 00003C6660663C  d 06063E6666663E  e 00003C667E603C
f 1C363078303030  g 00003E66663E063C  h 60607C66666666  i 1800381818183C  j 0C001C0C0C0C0C78
k 6060666C786C66  l 3818181818183C  m 0000767F6B6B63  n 00007C66666666  o 00003C6666663C
p 00007C66667C6060  q 00003E66663E0606  r 00007C66606060  s 00003E603C067C  t 30307C3030361C
u 0000666666663E  v 00006666663C18  w 0000636B6B7F36  x 0000663C183C66  y 00006666663E063C
z 00007E0C18307E  | 1818181818181818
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
· 0000000000183C3C180000000000  & 3C7E66663C38387C6F6666667F3B  a 000000003C3E06063E7E66667E3E
b 606060607C7E6666666666667E7C  c 000000003C7E6660606060667E3C  d 060606063E7E6666666666667E3E
e 000000003C7E66667E7E60627E3C  f 1C3E363078783030303030303030  g 000000003E7E666666667E3E06067E3C
h 606060607C7E6666666666666666  i 1818180038381818181818183C3C  j 0C0C0C001C1C0C0C0C0C0C0C0C0C7C78
k 6060606066666C6C78786C6C6666  l 3838181818181818181818183C3C  m 00000000767F7F6B6B6B6B6B6363
n 000000007C7E6666666666666666  o 000000003C7E6666666666667E3C  p 000000007C7E666666667E7C60606060
q 000000003E7E666666667E3E06060606  r 000000006C7E7666606060606060  s 000000003E7E60703C0E06067E7C
t 303030307C7C3030303030303E1C  u 0000000066666666666666667E3E  v 000000006666666666663C3C1818
w 000000006363636B6B6B7F7F3636  x 0000000066663C3C18183C3C6666  y 000000006666666666667E3E06067E3C
z 000000007E7E0C0C181830307E7E  | 18181818181818181818181818181818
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
    s = tostring(s)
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
    draw_text(s, X0 + col * CH, y, c or COL.white)
end

local function fit(s, n)
    if not utf8.len(s) then s = s:gsub('[\128-\255]', '?') end
    if utf8.len(s) <= n then return s end
    return s:sub(1, utf8.offset(s, n) - 1) .. '…'
end

-- üst üste binen iki kare: derinlik düğmesi
local function depth_gadget(x, y, front)
    rect(x, y, 20, 16, COL.white)
    local a, b = { x + 3, y + 2 }, { x + 7, y + 6 }
    rect(a[1], a[2], 10, 8, COL.blue)
    rect(a[1] + 2, a[2] + 2, 6, 4, front and COL.white or COL.black)
    rect(b[1], b[2], 10, 8, COL.blue)
    rect(b[1] + 2, b[2] + 2, 6, 4, front and COL.black or COL.white)
end

-- Workbench penceresi: çizgili başlık, kapatma ve derinlik düğmeleri (süs)
local TITLE_H = 20
local function window(y, h, name, note)
    rect(4, y, W - 8, h, COL.white)
    rect(6, y + TITLE_H - 1, W - 12, h - TITLE_H - 1, COL.blue)
    rect(6, y + 17, W - 12, 2, COL.blue)
    for i = 0, 3 do rect(28, y + 3 + i * 4, W - 28 - 50, 2, COL.blue) end
    rect(6, y + 2, 18, 14, COL.blue)
    rect(8, y + 4, 14, 10, COL.white)
    rect(12, y + 6, 6, 6, COL.black)
    rect(25, y + 1, 2, 16, COL.blue)
    rect(28, y + 1, utf8.len(name) * CH + 8, 16, COL.white)
    draw_text(name, 32, y + 2, COL.blue)
    if note then
        local w = utf8.len(note) * CH
        rect(W - 54 - w - 4, y + 1, w + 8, 16, COL.white)
        draw_text(note, W - 54 - w, y + 2, COL.blue)
    end
    depth_gadget(W - 48, y + 1, false)
    rect(W - 28, y + 1, 2, 16, COL.blue)
    depth_gadget(W - 26, y + 1, true)
end

-- çerçeveli gösterge; ghost = taralı kısım (dosya önbelleği)
local function gauge(col, y, cells, pct, c, ghost)
    local x, w = X0 + col * CH, cells * CH
    rect(x, y, w, 14, COL.white)
    rect(x + 1, y + 2, w - 2, 10, COL.shade)
    pct = math.max(0, math.min(100, pct))
    local on = math.floor((w - 2) * pct / 100 + 0.5)
    local back = math.floor((w - 2) * math.min(100, ghost or 0) / 100 + 0.5)
    for gx = on + on % 2, back - 1, 2 do rect(x + 1 + gx, y + 2 + gx // 2 % 2 * 2, 1, 8, COL.pale) end
    if on > 0 then rect(x + 1, y + 2, on, 10, c) end
end

local INK = { w = COL.white, c = COL.white, a = COL.grey, b = COL.pale, y = COL.yellow }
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

-- kareli Boing topu; spin: dönüş açısı (radyan)
local function boing(cx, cy, r, spin)
    local LAT, LON, TILT = 8, math.pi / 8, 0.3
    local ct, st = math.cos(TILT), math.sin(TILT)
    local function point(lat, lon)
        local x, y = math.cos(lat) * math.sin(lon), math.sin(lat)
        cairo_line_to(cr, cx + (x * ct - y * st) * r, cy + (x * st + y * ct) * r)
    end
    local first = math.floor((-math.pi / 2 - spin) / LON)
    for i = 0, LAT - 1 do
        local a, b = -math.pi / 2 + i * math.pi / LAT, -math.pi / 2 + (i + 1) * math.pi / LAT
        for j = first, first + 9 do
            local l1 = math.max(-math.pi / 2, j * LON + spin)
            local l2 = math.min(math.pi / 2, (j + 1) * LON + spin)
            if l2 > l1 then
                cairo_new_path(cr)
                for k = 0, 3 do point(a, l1 + (l2 - l1) * k / 3) end
                for k = 3, 0, -1 do point(b, l1 + (l2 - l1) * k / 3) end
                cairo_close_path(cr)
                color((i + j) % 2 == 0 and COL.red or COL.white)
                cairo_fill(cr)
            end
        end
    end
end

-- ekranın en üstündeki Workbench çubuğu
local function screen_card()
    return 20, function(y)
        rect(0, y, W, 18, COL.white)
        draw_text('Workbench  ' .. conky_sp('memeasyfree') .. ' free memory', 8, y + 2, COL.blue)
        depth_gadget(W - 46, y + 1, false)
        rect(W - 26, y, 2, 18, COL.blue)
        depth_gadget(W - 24, y + 1, true)
    end
end

-- yalnızca kritik durumda: ısı, bellek ya da disk GURU sınırını aşınca
local function guru_card()
    local t, m, d = temperature() or 0, num('memperc'), num('fs_used_perc /')
    local msg, code
    if t >= GURU.temp then msg, code = string.format('Overheating.  CPU at %d°C.', math.floor(t + 0.5)), 'DEAD' .. string.format('%04d', math.floor(t + 0.5))
    elseif m >= GURU.mem then msg, code = 'Not enough memory.  ' .. m .. '% in use.', '0001' .. string.format('%04d', m)
    elseif d >= GURU.disk then msg, code = 'Disk is full.  ' .. d .. '% in use.', '0007' .. string.format('%04d', d)
    else return nil end
    return 62, function(y)
        rect(0, y, W, 62, COL.black)
        if os.time() % 2 == 0 then
            rect(4, y + 4, W - 8, 54, COL.red)
            rect(10, y + 10, W - 20, 42, COL.black)
        end
        put(msg, math.floor((COLS - utf8.len(msg)) / 2), y + 14, COL.red)
        local g = 'Guru Meditation #' .. code .. '.' .. string.format('%08d', tonumber((var('top pid 1'):gsub('%s', ''))) or 0)
        put(g, math.floor((COLS - #g) / 2), y + 33, COL.red)
    end
end

local function clock_card()
    return 152, function(y)
        window(y, 152, 'Boing!', var('time %A'))
        local top, h = y + 20, 130
        rect(6, top, W - 12, h, COL.grey)
        -- mor ızgara ve perspektif zemin
        local wall = 104
        for gx = 18, W - 18, 16 do
            rect(gx, top + 4, 1, wall, COL.grid)
            cairo_new_path(cr)
            cairo_move_to(cr, gx + 0.5, top + 4 + wall)
            cairo_line_to(cr, W / 2 + (gx - W / 2) * 1.05, top + h)
            color(COL.grid)
            cairo_set_line_width(cr, 1)
            cairo_stroke(cr)
        end
        for gy = 0, wall, 13 do rect(18, top + 4 + gy, 385, 1, COL.grid) end
        for _, gy in ipairs({ 6, 15 }) do rect(14, top + 4 + wall + gy, W - 28, 1, COL.grid) end
        -- top: iki yana gider gelir, her seferinde zıplar
        local t = os.time()
        local side = math.abs(t % 8 - 4) / 4
        local cx = 56 + side * 44
        local cy = top + 74 - math.abs(math.sin(t * 1.1)) * 26
        cairo_new_path(cr)
        cairo_arc(cr, cx + 13, cy + 5, 38, 0, 2 * math.pi)
        color(COL.black, 0.35)
        cairo_fill(cr)
        boing(cx, cy, 38, t * 0.35 % (math.pi / 4))
        -- saat
        local x = 170
        rect(x - 8, top + 18, 228, 92, COL.grey)
        draw_text(var('time %H:%M'), x + 2, top + 26, COL.white, 5, 6)
        draw_text(var('time %H:%M'), x, top + 24, COL.black, 5, 6)
        draw_text(var('time %S'), x + 200, top + 52, COL.blue)
        draw_text(var('time %d-%b-%Y'), x, top + 74, COL.black)
        local up = 'up ' .. var('uptime_short')
        draw_text(up, x + 212 - #up * CH, top + 74, COL.black)
        draw_text(fit(var('kernel'), 26), x, top + 92, COL.blue)
    end
end

local function system_card()
    local n = 0
    for i = 1, EXT_SLOTS do if conky_exthas(i) == 1 then n = n + 1 end end
    local h = 26 + (5 + math.ceil(NCPU / 2) + n) * ROW
    return h, function(y)
        window(y, h, 'System', var('processes') .. ' tasks, ' .. var('running_processes') .. ' running')
        local ly = y + 23
        local function row(name, pct, warn, crit, c, right, ghost, unit)
            put(name, 0, ly)
            gauge(5, ly, 24, pct, level(pct, warn, crit, c), ghost)
            put(math.floor(pct + 0.5) .. (unit or '%'), 34, ly, level(pct, warn, crit, COL.white), 'r')
            put(right, COLS, ly, COL.pale, 'r')
            ly = ly + ROW
        end
        row('CPU', num('cpu cpu0'), 60, 85, COL.orange, var('freq_g') .. ' GHz')
        for i = 1, NCPU do
            local col = (i - 1) % 2 * 25
            local cy = ly + math.floor((i - 1) / 2) * ROW
            local v = num('cpu cpu' .. i)
            put('#' .. i, col, cy, COL.pale)
            gauge(col + (col == 0 and 5 or 3), cy, col == 0 and 14 or 16, v, level(v, 60, 85, COL.orange))
            put(v .. '%', col + 24, cy, COL.white, 'r')
        end
        ly = ly + math.ceil(NCPU / 2) * ROW
        row('RAM', num('memperc'), 70, 90, COL.orange, conky_ut('mem', '|', 'memmax'), conky_memcache())
        row('DH0:', num('fs_used_perc /'), 80, 90, COL.orange, conky_ut('fs_used /', '|', 'fs_size /'))
        for i = 1, n do      -- takılı harici diskler
            row(fit(conky_extname(i), 4), conky_extperc(i), 80, 90, COL.orange, conky_extut(i))
        end
        row('Swap', num('swapperc'), 25, 60, COL.orange, conky_ut('swap', '|', 'swapmax'))
        row('Temp', temperature() or 0, 75, 90, COL.orange, 'core', nil, '°')
    end
end

local function net_card()
    local wired = conky_parse('${if_up ' .. WIRED .. '}1${endif}') == '1'
    local ifc = wired and WIRED or WIFI
    local h = wired and 120 or 138
    return h, function(y)
        window(y, h, 'Network ' .. ifc, var('tcp_portmon 1 65535 count') .. ' connections')
        local pub = cmd(DIR .. '/pubip.sh', 5)
        put('Local', 0, y + 23, COL.pale)
        put(var('addr ' .. ifc), 6, y + 23)
        put(pub.text, COLS, y + 23, pub.raw:find('c dim', 1, true) and COL.pale or COL.white, 'r')
        put('Public', COLS - 1 - (utf8.len(pub.text) or 0), y + 23, COL.pale, 'r')
        if not wired then
            put('Wifi', 0, y + 41, COL.pale)
            put(fit(var('wireless_essid ' .. WIFI), 34), 6, y + 41)
            put(var('wireless_link_qual_perc ' .. WIFI) .. '%', COLS, y + 41, COL.white, 'r')
            y = y + 18
        end
        for i, d in ipairs({ { '↓', 'downspeedf', 'totaldown', COL.white }, { '↑', 'upspeedf', 'totalup', COL.orange } }) do
            local ly = y + 23 + i * ROW
            put(d[1], 0, ly, d[4])
            put(conky_netrate(d[2], ifc), 2, ly)
            put('peak ' .. conky_netpeak(d[2], ifc), 16, ly, COL.pale)
            put(conky_sp(d[3], ifc), COLS, ly, COL.pale, 'r')
        end
        -- log ölçek (1 KiB/s .. 100 MiB/s): indirme yukarı, yükleme aşağı
        local base = y + 100
        local dn = push('dn' .. ifc, conky_netbar('downspeedf', ifc))
        local up = push('up' .. ifc, conky_netbar('upspeedf', ifc))
        for i = 1, HIST do
            local x = X0 + (i - 1) * CH
            local a, b = dn[#dn - HIST + i], up[#up - HIST + i]
            rect(x, base, CH - 1, 2, COL.pale, 0.6)
            if a and a > 0 then local bh = math.ceil(a / 100 * 10) * 2 rect(x, base - bh, CH - 1, bh, COL.white) end
            if b and b > 0 then local bh = math.ceil(b / 100 * 6) * 2 rect(x, base + 2, CH - 1, bh, COL.orange) end
        end
    end
end

local function disk_card()
    return 62, function(y)
        window(y, 62, 'Drive DH0: ' .. DISK)
        for i, d in ipairs({ { 'diskio_read', 'Read', COL.green }, { 'diskio_write', 'Write', COL.orange } }) do
            local col = (i - 1) * 25
            local v = bytes(var(d[1] .. ' ' .. DISK))
            -- sürücü ışığı
            rect(X0 + col * CH, y + 25, 14, 10, COL.black)
            rect(X0 + col * CH + 2, y + 27, 10, 6, v > 0 and d[3] or COL.dgrey)
            put(d[2], col + 3, y + 23, COL.pale)
            put(conky_iorate(d[1], DISK), col + 24, y + 23, COL.white, 'r')
            gauge(col, y + 42, 24, log_io(v), d[3])
        end
    end
end

-- yalnızca çekirdek derlenirken görünür (settings.lua -> kernel_dir)
local function kernel_card()
    if conky_kbon() ~= 1 then return nil end
    return 62, function(y)
        local pct = conky_kbpct()
        window(y, 62, 'Installing Linux ' .. conky_kbver(), conky_kbelapsed())
        put((conky_kbstate():gsub('%${[^}]*}', '')), 0, y + 23)
        put(conky_kbobj() .. ' objects  ' .. conky_kbpcttext(), COLS, y + 23, COL.white, 'r')
        gauge(0, y + 42, COLS, pct, COL.orange)
    end
end

-- süreçler: CLI penceresi
local function proc_card()
    local h = 28 + (NPROCS + 2) * ROW
    return h, function(y)
        window(y, h, 'AmigaDOS', 'CLI 1')
        put('1> status', 0, y + 23)
        put('CPU%', 42, y + 23, COL.pale, 'r')
        put('MEM%', COLS, y + 23, COL.pale, 'r')
        for i = 1, NPROCS do
            local ly = y + 23 + i * ROW
            local c, m = num('top cpu ' .. i), num('top mem ' .. i)
            local fg = i == 1 and COL.orange or COL.white
            put((var('top pid ' .. i):gsub('%s', '')), 7, ly, COL.pale, 'r')
            put(fit((var('top name ' .. i):gsub('%s+$', '')), 26), 9, ly, fg)
            put(string.format('%.1f', c), 42, ly, level(c, 40, 75, fg), 'r')
            put(string.format('%.1f', m), COLS, ly, COL.pale, 'r')
        end
        put('1>', 0, y + 23 + (NPROCS + 1) * ROW)
        rect(X0 + 3 * CH, y + 23 + (NPROCS + 1) * ROW, CH, 16, COL.orange)
    end
end

local function weather_card()
    local h = 26 + #CITIES * 38
    return h + 4, function(y)
        window(y, h, 'Weather')
        for i, city in ipairs(CITIES) do
            local ly = y + 23 + (i - 1) * 38
            local function get(mode) return cmd(DIR .. "/weather.sh '" .. city .. "' x " .. mode, 60).text end
            local now = get('text')
            local cond, temp = now:match('^(.-)%s+([%+%-]?%d+°C)$')
            local hilo, hint = get('extra'):match('^(.-)%s*·%s*(.*)$')
            sprite(sky_for(cond or now), X0, ly + 4, 3)
            put(city, 6, ly)
            put((hilo or ''):gsub('%s%s+', ' '), 17, ly, COL.pale)
            put(temp and temp:gsub('^%+', '') or '', COLS, ly, COL.orange, 'r')
            put(fit(cond or now, 22), 6, ly + 17, COL.pale)
            put(fit(hint or '', 19), COLS, ly + 17, COL.pale, 'r')
        end
    end
end

-- Workbench masaüstü
local function paper(h)
    rect(0, 0, W, h, COL.blue)
end

---------------------------------------------------------------------------
-- Ana çizim
---------------------------------------------------------------------------
local CARDS = { screen_card, guru_card, clock_card, system_card, net_card, disk_card, kernel_card, proc_card, weather_card }
local proc_band = nil   -- AmigaDOS bölümünün pencere içindeki y aralığı

function conky_amiga()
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
-- Fare: AmigaDOS bölümüne sol tık görev yöneticisini root olarak açar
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

function conky_amiga_mouse(ev)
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
