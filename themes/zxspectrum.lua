-- ZX Spectrum 48K: gri kâğıt, siyah mürekkep, gökkuşağı şeritleri.
-- Motor: retro8.lua (önce o yüklenir)
local h, rect, poly, put, draw, var, W = R8.hex, R8.rect, R8.poly, R8.put, R8.draw, R8.var, R8.W

local C = {
    paper = h('D7D7D7'), ink = h('000000'), blue = h('0000D7'), red = h('D70000'), magenta = h('B000B0'),
    green = h('007800'), cyan = h('00A8A8'), yellow = h('FFFF00'), white = h('FFFFFF'), dim = h('505050'),
    bgreen = h('00FF00'), bcyan = h('00FFFF'), bred = h('FF0000'),
}
local BORDER = 18
local RAINBOW = { C.bred, C.yellow, C.bgreen, C.bcyan }

-- sağa yatık dört renkli şerit
local function rainbow(x, y, height, w)
    for i, c in ipairs(RAINBOW) do
        local x1 = x + (i - 1) * w
        poly({ x1 + height / 2, y, x1 + height / 2 + w, y, x1 + w, y + height, x1, y + height }, c)
    end
end

R8.theme {
    cols = 32, cw = 12, x0 = BORDER, font = 'thin',
    text = C.ink, dim = C.dim, label = C.blue, first = C.red, warn = h('A05000'), crit = C.bred,
    bars = { cpu = C.green, core = C.green, ram = C.red, disk = C.blue, swap = C.magenta, temp = h('A05000') },
    net = { C.blue, C.red }, io = { C.green, C.magenta },
    ink = { w = C.white, c = C.white, a = C.dim, b = C.blue, y = h('E0B000') },
    names = { system = 'System', cpu = 'CPU', ram = 'RAM', disk = 'Disk', swap = 'Swap', temp = 'Temp',
        net = 'Net', io = 'Microdrive', proc = 'Programs', weather = 'Weather', kernel = 'LOAD "Linux"' },
    title_h = 18,
    title = function(y, name, note)
        rect(BORDER - 4, y, W - 2 * BORDER + 8, 17, C.ink)
        put(name, 0, y + 2, C.white)
        if note then put(note, 32, y + 2, C.white, 'r')
        else rainbow(W - BORDER - 62, y, 17, 12) end
    end,
    -- 8x8 renk hücreleri
    bar = function(x, y, w, pct, c, ghost)
        rect(x, y, w, 14, C.white)
        local n = w // 6
        local on, back = math.floor(pct / 100 * n + 0.5), math.floor(ghost / 100 * n + 0.5)
        for i = on + 1, back do for k = 0, 6 do rect(x + (i - 1) * 6 + k % 2 * 3, y + k * 2, 3, 2, c, 0.55) end end
        rect(x, y, on * 6, 14, c)
    end,
    header_h = 154,
    header = function(y)
        rect(BORDER - 4, y + BORDER, W - 2 * BORDER + 8, 126, C.ink)
        rainbow(W - 146, y + BORDER, 126, 17)
        draw(var('time %H:%M'), 28, y + 36, C.white, { px = 7, py = 8 })
        draw(var('time %S'), 246, y + 64, C.yellow, { px = 3, py = 4 })
        put(var('time %a %d %b %Y'), 1, y + 104, C.bcyan)
        put('up ' .. var('uptime_short'), 1, y + 124, C.yellow)
    end,
    proc_name = function(i, name) return name end,
    footer_h = 26 + BORDER,
    footer = function(y)
        put('0 OK, 0:1', 0, y + 6)
        if os.time() % 2 == 0 then
            rect(R8.X(10), y + 4, 12, 18, C.ink)
            draw('K', R8.X(10), y + 6, C.white)
        end
    end,
    -- kernel derlenirken kasetten yükleme çizgileri
    paper = function(height)
        rect(0, 0, W, height, C.paper)
        if R8.loading() then
            local seed, y = os.time() % 9973 + 1, 0
            while y < height do
                seed = (seed * 1103515245 + 12345) % 2147483648
                local bh = 4 + seed // 65536 % 4 * 3
                rect(0, y, W, math.min(bh, height - y), seed // 1048576 % 2 == 0 and C.yellow or C.blue)
                y = y + bh
            end
            rect(BORDER - 4, BORDER, W - 2 * BORDER + 8, height - 2 * BORDER, C.paper)
        end
    end,
}
