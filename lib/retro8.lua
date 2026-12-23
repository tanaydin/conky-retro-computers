-- 8-bit bilgisayar temalarının ortak motoru: veri, yazı tipleri, bölümler.
-- Tek başına bir şey çizmez; her tema (zxspectrum.lua, cpc464.lua, ...) bundan
-- SONRA yüklenir ve R8.theme{...} ile görünümünü tanımlar.
-- Yükleme sırası: helpers.lua, retro8.lua, <tema>.lua
-- Ölçüler 1080p pikselidir; pencereye göre otomatik ölçeklenir.

require 'cairo'
pcall(require, 'cairo_xlib')

---------------------------------------------------------------------------
-- Ayarlar (tüm 8-bit temaları için ortak)
---------------------------------------------------------------------------
local W      = 420          -- tasarım genişliği (conky.conf -> DESIGN_W ile aynı)
local GAP    = 0
local DISK   = SETTINGS.disk        -- / bölümünün bulunduğu disk
local WIRED, WIFI = SETTINGS.wired, SETTINGS.wifi
local CITIES = SETTINGS.cities
local NPROCS = SETTINGS.processes
local HIST   = 70           -- saklanan ağ örneği (saniye)
local DIR    = SETTINGS.dir .. 'scripts'

local function hex(s)
    return { tonumber(s:sub(1, 2), 16) / 255, tonumber(s:sub(3, 4), 16) / 255, tonumber(s:sub(5, 6), 16) / 255 }
end
local COL = { warn = hex('FFFF00'), crit = hex('FF0000') }      -- tema değiştirir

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
-- Yazı tipleri: her satır iki onaltılık rakam. thick 8x8, thin 5x7 (6 hücre).
-- Bunlar büyük saat gibi iri pikselli yazılar içindir; metin için `fine` kullanılır:
-- thick için aşağıdaki 8x14 set, thin için iki katına çıkarılıp yumuşatılmış hali.
---------------------------------------------------------------------------
local FONTS = {
    thick = { bits = 8, cell = 8, px = 1, src = [[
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
]] },
    thin = { bits = 5, cell = 6, px = 2, src = [[
A 0E11111F111111  B 1E11111E11111E  C 0E11101010110E  D 1E11111111111E  E 1F10101E10101F
F 1F10101E101010  G 0E11101711110F  H 1111111F111111  I 0E04040404040E  J 0702020202120C
K 11121418141211  L 1010101010101F  M 111B1515111111  N 11191513111111  O 0E11111111110E
P 1E11111E101010  Q 0E11111115120D  R 1E11111E141211  S 0F10100E01011E  T 1F040404040404
U 1111111111110E  V 11111111110A04  W 11111115151B11  X 11110A040A1111  Y 11110A04040404
Z 1F01020408101F  0 0E11131519110E  1 040C040404040E  2 0E11010608101F  3 1E01010E01011E
4 02060A121F0202  5 1F101E0101110E  6 0608101E11110E  7 1F010204080808  8 0E11110E11110E
9 0E11110F01020C  . 00000000000C0C  , 000000000C0408  : 000C0C000C0C00  / 01010204081010
- 0000000E000000  + 0004041F040400  % 18190204081303  ° 0C12120C000000  _ 0000000000001F
( 02040808080402  ) 08040202020408  ! 04040404040004  ? 0E110102040004  > 08040201020408
< 02040810080402  ~ 00000815020000  # 0A0A1F0A1F0A0A  * 0004150E150400  @ 0E11171517100E
= 00001F001F0000  ' 04040800000000  [ 0E08080808080E  ] 0E02020202020E  … 00000000000015
↓ 040404041F0E04  ↑ 040E1F04040404  · 0000000C0C0000
a 00000E010F110F  b 1010161911111E  c 00000E1010110E  d 01010D1311110F  e 00000E111F100E
f 0609081C080808  g 00000F11110F010E  h 10101619111111  i 04000C0404040E  j 0200060202120C
k 10101214181412  l 0C04040404040E  m 00001A15151111  n 00001619111111  o 00000E1111110E
p 00001E11111E1010  q 00000F11110F0101  r 00001619101010  s 00000E100E011E  t 08081C08080906
u 0000111111130D  v 00001111110A04  w 0000111115150A  x 0000110A040A11  y 00001111110F010E
z 00001F0204081F  " 0A0A0A00000000  | 04040404040404
]] },
}
local THICK_FINE = [[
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
]]

-- bitleri satır satır parçalara çevirir: { başlangıç, uzunluk }
local function to_runs(rows, bits)
    local g = {}
    for i, v in ipairs(rows) do
        local runs, start = {}, nil
        for col = 0, bits do
            local on = col < bits and v[col]
            if on and not start then start = col end
            if not on and start then runs[#runs + 1] = { start, col - start } start = nil end
        end
        g[i] = runs
    end
    return g
end

-- iki katına çıkarır ve basamaklı çaprazların arasını doldurur. Köşesi dolu
-- dönüşlere dokunmaz; yoksa D harfi O'ya, B harfi 8'e benzer.
local function smooth(rows, bits)
    local out = {}
    local function at(i, col) return rows[i] and rows[i][col] or false end
    for i = 1, #rows do
        for half = 0, 1 do
            local row, dy = {}, half * 2 - 1
            for col = 0, bits - 1 do
                for side = 0, 1 do
                    local dx = side * 2 - 1
                    row[col * 2 + side] = at(i, col)
                        or at(i + dy, col) and at(i, col + dx) and not at(i + dy, col + dx)
                end
            end
            out[#out + 1] = row
        end
    end
    return out
end

local function load_font(font, src, scaled)
    for ch, hexes in src:gmatch('(%S+)%s+(%x+)') do
        local rows = {}
        for i = 1, #hexes // 2 do
            local v, row = tonumber(hexes:sub(i * 2 - 1, i * 2), 16), {}
            for col = 0, font.bits - 1 do row[col] = v // 2 ^ (font.bits - 1 - col) % 2 == 1 end
            rows[i] = row
        end
        font[utf8.codepoint(ch)] = to_runs(rows, font.bits)
        if scaled then scaled[utf8.codepoint(ch)] = to_runs(smooth(rows, font.bits), font.bits * 2) end
    end
    font[32] = {}
end
FONTS.thick.fine = { bits = 8, cell = 8 }
FONTS.thin.fine = { cell = 12, [32] = {} }
load_font(FONTS.thick, FONTS.thick.src)
load_font(FONTS.thick.fine, THICK_FINE)
load_font(FONTS.thin, FONTS.thin.src, FONTS.thin.fine)

---------------------------------------------------------------------------
-- Çizim yardımcıları
---------------------------------------------------------------------------
local cr
local T                     -- etkin tema
local ROW = 18              -- satır aralığı

local function color(c, a) cairo_set_source_rgba(cr, c[1], c[2], c[3], a or 1) end

local function rect(x, y, w, h, c, a)
    color(c, a)
    cairo_rectangle(cr, x, y, w, h)
    cairo_fill(cr)
end

local function poly(points, c)
    cairo_new_path(cr)
    for i = 1, #points, 2 do cairo_line_to(cr, points[i], points[i + 1]) end
    cairo_close_path(cr)
    color(c)
    cairo_fill(cr)
end

local function clean(s)
    s = tostring(s)
    if T.upper then s = s:upper() end
    if not utf8.len(s) then s = s:gsub('[\128-\255]', '?') end
    return s
end

-- o: { px, py, font = 'thin' | 'thick', gap = pikseller arası boşluk,
--      row = function(satır) -> renk }  (hepsi isteğe bağlı; hiçbiri yoksa ince metin)
local function draw_text(s, x, y, c, o)
    o = o or {}
    local font = FONTS[o.font or T.font]
    local px, py = o.px or font.px, o.py or 2
    if not (o.px or o.py or o.gap or o.row) then font, px, py = font.fine, 1, 1 end      -- düz metin
    local gap = o.gap or 0
    s = clean(s)
    for pass = 1, o.row and 7 or 1 do      -- satır renkleri için satır satır çiz
        local gx = x
        cairo_new_path(cr)
        for _, cp in utf8.codes(s) do
            for row, runs in ipairs(font[cp] or font[63]) do
                if not o.row or row == pass then
                    for _, r in ipairs(runs) do
                        if gap > 0 then
                            for k = r[1], r[1] + r[2] - 1 do
                                cairo_rectangle(cr, gx + k * px, y + (row - 1) * py, px - gap, py - gap)
                            end
                        else
                            cairo_rectangle(cr, gx + r[1] * px, y + (row - 1) * py, r[2] * px, py)
                        end
                    end
                end
            end
            gx = gx + font.cell * px
        end
        color(o.row and o.row(pass) or c)
        cairo_fill(cr)
    end
end

-- sütun numarasıyla yazar (0 = sol). align: 'r' bu sütunda biter, 'c' ortalı
local function put(s, col, y, c, align)
    s = clean(s)
    local n = utf8.len(s)
    if align == 'r' then col = col - n elseif align == 'c' then col = math.floor((T.cols - n) / 2) end
    draw_text(s, T.x0 + col * T.cw, y, c or T.text)
end

local function fit(s, n)
    if not utf8.len(s) then s = s:gsub('[\128-\255]', '?') end
    if utf8.len(s) <= n then return s end
    return s:sub(1, utf8.offset(s, n) - 1) .. '…'
end

local INK = {}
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
-- Tema iki ızgaradan birini kullanır: dar (32 sütun, 12 px) ya da geniş
-- (46 sütun, 8 px). N dar ızgarada doğrudur.
---------------------------------------------------------------------------
local EXT_SLOTS = 4
local N = false

local function X(col) return T.x0 + col * T.cw end
local function bar(col, y, cells, pct, c, ghost)
    T.bar(X(col), y, cells * T.cw, math.max(0, math.min(100, pct)), c, ghost or 0)
end
local function ext_count()
    local n = 0
    for i = 1, EXT_SLOTS do if conky_exthas(i) == 1 then n = n + 1 end end
    return n
end

local function header_card()
    return T.header_h, T.header
end

local function system_card()
    local n = ext_count()
    return T.title_h + 8 + (5 + math.ceil(NCPU / 2) + n) * ROW, function(y)
        T.title(y, T.names.system, var('processes') .. ' proc ' .. var('running_processes') .. ' run', 1)
        local ly = y + T.title_h + 2
        local function row(name, pct, warn, crit, c, right, ghost, unit)
            put(name, 0, ly, T.label)
            bar(5, ly, N and 10 or 21, pct, level(pct, warn, crit, c), ghost)
            put(math.floor(pct + 0.5) .. (unit or '%'), N and 20 or 31, ly, level(pct, warn, crit, T.text), 'r')
            put(right, T.cols, ly, T.dim, 'r')
            ly = ly + ROW
        end
        row(T.names.cpu, num('cpu cpu0'), 60, 85, T.bars.cpu, var('freq_g') .. ' GHz')
        for i = 1, NCPU do
            local col = (i - 1) % 2 * (N and 17 or 24)
            local cy = ly + math.floor((i - 1) / 2) * ROW
            local v = num('cpu cpu' .. i)
            put('#' .. i, col, cy, T.dim)
            bar(col + 3, cy, N and 7 or 13, v, level(v, 60, 85, T.bars.core))
            put(v .. '%', col + (N and 15 or 22), cy, T.text, 'r')
        end
        ly = ly + math.ceil(NCPU / 2) * ROW
        row(T.names.ram, num('memperc'), 70, 90, T.bars.ram, conky_ut('mem', '|', 'memmax'), conky_memcache())
        row(T.names.disk, num('fs_used_perc /'), 80, 90, T.bars.disk, conky_ut('fs_used /', '|', 'fs_size /'))
        for i = 1, n do      -- takılı harici diskler
            row(fit(conky_extname(i), 4), conky_extperc(i), 80, 90, T.bars.disk, (conky_extut(i):gsub('^(%d+)%.%d+', '%1')))
        end
        row(T.names.swap, num('swapperc'), 25, 60, T.bars.swap, conky_ut('swap', '|', 'swapmax'))
        row(T.names.temp, temperature() or 0, 75, 90, T.bars.temp, 'core', nil, '°')
    end
end

local function net_card()
    local wired = conky_parse('${if_up ' .. WIRED .. '}1${endif}') == '1'
    local ifc = wired and WIRED or WIFI
    return T.title_h + (N and 110 or 92) + (wired and 0 or ROW), function(y)
        T.title(y, T.names.net .. ' ' .. ifc, var('tcp_portmon 1 65535 count') .. ' conn', 2)
        local ly = y + T.title_h + 2
        local pub = cmd(DIR .. '/pubip.sh', 5)
        local pc = pub.raw:find('c dim', 1, true) and T.dim or T.text
        put('LAN', 0, ly, T.label)
        put(var('addr ' .. ifc), 4, ly)
        if N then
            ly = ly + ROW
            put('WAN', 0, ly, T.label)
            put(pub.text, 4, ly, pc)
        else
            put(pub.text, T.cols, ly, pc, 'r')
            put('WAN', T.cols - 1 - (utf8.len(pub.text) or 0), ly, T.label, 'r')
        end
        if not wired then
            ly = ly + ROW
            put('Wifi', 0, ly, T.label)
            put(fit(var('wireless_essid ' .. WIFI), N and 21 or 34), 5, ly)
            put(var('wireless_link_qual_perc ' .. WIFI) .. '%', T.cols, ly, T.text, 'r')
        end
        for i, d in ipairs({ { '↓', 'downspeedf', 'totaldown' }, { '↑', 'upspeedf', 'totalup' } }) do
            ly = ly + ROW
            put(d[1], 0, ly, T.net[i])
            put(conky_netrate(d[2], ifc), 2, ly)
            local peak = 'top ' .. conky_netpeak(d[2], ifc)
            if N then put(peak, T.cols, ly, T.dim, 'r')
            else
                put(peak, 15, ly, T.dim)
                put(conky_sp(d[3], ifc), T.cols, ly, T.dim, 'r')
            end
        end
        -- log ölçek (1 KiB/s .. 100 MiB/s): indirme yukarı, yükleme aşağı
        local base = ly + ROW + 22
        local dn = push('dn' .. ifc, conky_netbar('downspeedf', ifc))
        local up = push('up' .. ifc, conky_netbar('upspeedf', ifc))
        local step = N and 6 or 8
        local n = T.cols * T.cw // step
        for i = 1, n do
            local x = T.x0 + (i - 1) * step
            local a, b = dn[#dn - n + i], up[#up - n + i]
            rect(x, base, step - 2, 2, T.dim, 0.6)
            if a and a > 0 then local bh = math.ceil(a / 100 * 10) * 2 rect(x, base - bh, step - 2, bh, T.net[1]) end
            if b and b > 0 then local bh = math.ceil(b / 100 * 5) * 2 rect(x, base + 2, step - 2, bh, T.net[2]) end
        end
    end
end

local function disk_card()
    return T.title_h + 44, function(y)
        T.title(y, T.names.io .. ' ' .. DISK, nil, 3)
        local ly = y + T.title_h + 2
        for i, d in ipairs({ { 'diskio_read', 'RD' }, { 'diskio_write', 'WR' } }) do
            local col, w = (i - 1) * (N and 17 or 24), N and 15 or 22
            put(d[2], col, ly, T.io[i])
            put(conky_iorate(d[1], DISK), col + w, ly, T.text, 'r')
            bar(col, ly + ROW, w, log_io(bytes(var(d[1] .. ' ' .. DISK))), T.io[i])
        end
    end
end

-- yalnızca çekirdek derlenirken görünür (settings.lua -> kernel_dir)
local function kernel_card()
    if conky_kbon() ~= 1 then return nil end
    return T.title_h + 44, function(y)
        local pct = conky_kbpct()
        T.title(y, (T.names.kernel or 'Loading') .. ' ' .. conky_kbver(), conky_kbelapsed(), 4)
        local ly = y + T.title_h + 2
        put((conky_kbstate():gsub('%${[^}]*}', '')), 0, ly)
        put(conky_kbobj() .. ' ' .. conky_kbpcttext(), T.cols, ly, T.text, 'r')
        bar(0, ly + ROW, T.cols, pct, T.bars.cpu)
    end
end

local function proc_card()
    local foot = T.proc_foot and ROW or 0
    return T.title_h + 8 + NPROCS * ROW + foot, function(y)
        T.title(y, T.names.proc, N and 'pid  cpu  mem' or 'pid    cpu    mem', 5)
        local ly = y + T.title_h + 2
        for i = 1, NPROCS do
            local c, m = num('top cpu ' .. i), num('top mem ' .. i)
            local fg = i == 1 and T.first or T.text
            local name = fit((var('top name ' .. i):gsub('%s+$', '')), (N and 14 or 24) - (T.proc_trim or 0))
            put(T.proc_name and T.proc_name(i, name) or name, 0, ly, fg)
            put((var('top pid ' .. i):gsub('%s', '')), N and 21 or 32, ly, T.dim, 'r')
            put(string.format('%.1f', c), N and 27 or 39, ly, level(c, 40, 75, fg), 'r')
            put(string.format('%.1f', m), T.cols, ly, T.dim, 'r')
            ly = ly + ROW
        end
        if T.proc_foot then T.proc_foot(ly) end
    end
end

local function weather_card()
    return T.title_h + 6 + #CITIES * 38, function(y)
        T.title(y, T.names.weather, nil, 6)
        for i, city in ipairs(CITIES) do
            local ly = y + T.title_h + 2 + (i - 1) * 38
            local function get(mode) return cmd(DIR .. "/weather.sh '" .. city .. "' x " .. mode, 60).text end
            local now = get('text')
            local cond, temp = now:match('^(.-)%s+([%+%-]?%d+°C)$')
            local hilo, hint = get('extra'):match('^(.-)%s*·%s*(.*)$')
            local hi, lo = (hilo or ''):match('H%s*(%-?%d+)'), (hilo or ''):match('L%s*(%-?%d+)')
            local col = N and 4 or 6
            sprite(sky_for(cond or now), T.x0, ly + 4, 3)
            put(city, col, ly)
            put(temp and temp:gsub('^%+', '') or '', T.cols, ly, T.first, 'r')
            if hi and lo then put(lo .. '-' .. hi .. '°', N and 26 or 28, ly, T.dim, 'r') end
            put(fit(cond or now, N and 28 or 20), col, ly + 17, T.dim)
            if not N then put(fit(hint or '', 19), T.cols, ly + 17, T.dim, 'r') end
        end
    end
end

local function footer_card()
    if not T.footer then return nil end
    return T.footer_h, T.footer
end

local function paper(h) T.paper(h) end

---------------------------------------------------------------------------
-- Tema arayüzü
-- Zorunlu alanlar: cols, cw, x0, font, text, dim, label, first, warn, crit,
-- bars, net, io, ink, names, title_h, title(y, ad, not, sıra),
-- bar(x, y, w, yüzde, renk, önbellek), header_h, header(y), paper(h)
-- İsteğe bağlı: upper, footer_h + footer(y), proc_name, proc_trim, proc_foot, overlay(h)
---------------------------------------------------------------------------
R8 = {
    W = W, hex = hex, rect = rect, poly = poly, put = put, draw = draw_text, var = var, X = X,
    loading = function() return conky_kbon() == 1 and not conky_kbstate():find('paused') end,
}
function R8.theme(t)
    T, N = t, t.cols < 40
    COL.warn, COL.crit = t.warn, t.crit
    INK = t.ink
end

---------------------------------------------------------------------------
-- Ana çizim
---------------------------------------------------------------------------
local CARDS = { header_card, system_card, net_card, disk_card, kernel_card, proc_card, weather_card, footer_card }
local proc_band = nil   -- süreç bölümünün pencere içindeki y aralığı

function conky_retro8()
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

    if T.overlay then T.overlay(total) end
    cairo_destroy(cr)
    cairo_surface_destroy(cs)
    cr = nil
end

---------------------------------------------------------------------------
-- Fare: süreç bölümüne sol tık görev yöneticisini root olarak açar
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

function conky_retro8_mouse(ev)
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
