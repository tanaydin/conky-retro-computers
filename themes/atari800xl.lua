-- Atari 800XL: Self Test ekranı; kahverengi zemin, altın yazı, renk geçişli saat.
-- Motor: retro8.lua (önce o yüklenir)
local h, rect, put, draw, var, W = R8.hex, R8.rect, R8.put, R8.draw, R8.var, R8.W

local C = {
    brown = h('3A1E04'), panel = h('4E2A08'), gold = h('F0C860'), amber = h('E89C30'), dim = h('C89858'),
    white = h('FFF4D8'), green = h('7CC850'), red = h('F0603C'), blue = h('78B4F0'), purple = h('C890E8'),
    dark = h('1E0F02'), teal = h('58C8B0'),
}
local X0 = 26
-- GTIA'nın renk geçişi; her satır bir ton
local HUES = { h('F85C50'), h('F88838'), h('F0B828'), h('C8D838'), h('78D858'), h('48D0A0'), h('48B8E0'), h('6890F8'), h('9878F8'), h('D068E0'), h('F060A8') }
local function hue(row) return HUES[(row + os.time()) % #HUES + 1] end

R8.theme {
    cols = 46, cw = 8, x0 = X0, font = 'thick',
    text = C.gold, dim = C.dim, label = C.white, first = C.white, warn = h('FFE850'), crit = h('FF8868'),
    bars = { cpu = C.green, core = C.green, ram = C.green, disk = C.blue, swap = C.purple, temp = C.amber },
    net = { C.teal, C.red }, io = { C.green, C.red },
    ink = { w = C.white, c = C.white, a = C.dim, b = C.blue, y = C.gold },
    names = { system = 'SYSTEM TEST', cpu = 'CPU', ram = 'RAM', disk = 'DISK', swap = 'SWAP', temp = 'TEMP',
        net = 'SIO', io = 'D1:', proc = 'DOS DIRECTORY', weather = 'WEATHER', kernel = 'BOOT LINUX' },
    title_h = 22,
    -- iki ucu renk geçişli başlık
    title = function(y, name, note, index)
        rect(X0 - 8, y, W - 2 * X0 + 16, 18, C.panel)
        for i = 0, 8 do rect(X0 - 8, y + i * 2, 5, 2, HUES[(i + index) % #HUES + 1]) end
        for i = 0, 8 do rect(W - X0 + 3, y + i * 2, 5, 2, HUES[(i + index) % #HUES + 1]) end
        put(name, 0, y + 2, C.white)
        if note then put(note, 46, y + 2, C.gold, 'r') end
    end,
    -- bellek testi kareleri
    bar = function(x, y, w, pct, c, ghost)
        local n = w // 8
        local on, back = math.floor(pct / 100 * n + 0.5), math.floor(ghost / 100 * n + 0.5)
        for i = 1, n do
            local bx = x + (i - 1) * 8
            if i <= on then rect(bx, y + 1, 6, 12, c)
            else
                rect(bx, y + 1, 6, 12, i <= back and c or C.panel, i <= back and 0.45 or 1)
                rect(bx + 2, y + 5, 2, 4, C.dark)
            end
        end
    end,
    header_h = 170,
    header = function(y)
        put('ATARI 800XL', 0, y + 18, C.white)
        put('up ' .. var('uptime_short'), 46, y + 18, C.dim, 'r')
        rect(X0 - 8, y + 42, W - 2 * X0 + 16, 88, C.dark)
        draw(var('time %H:%M'), X0 + 6, y + 58, nil, { px = 7, py = 8, row = hue })
        draw(var('time %S'), X0 + 298, y + 82, nil, { px = 4, py = 4, row = function(r) return hue(r + 4) end })
        put(var('time %A %d %B %Y'), 0, y + 142, C.white, 'c')
    end,
    proc_name = function(i, name) return (i == 1 and '* ' or '  ') .. name end,
    proc_trim = 2,
    proc_foot = function(y) put(var('fs_free /') .. ' FREE SECTORS', 0, y, C.dim) end,
    footer_h = 56,
    footer = function(y)
        put('READY', 0, y + 2)
        rect(X0, y + 20, 8, 16, C.gold)
        for i, k in ipairs({ 'HELP', 'START', 'SELECT', 'OPTION', 'RESET' }) do      -- konsol tuşları
            local x = X0 + 78 + (i - 1) * 60
            rect(x, y + 14, 56, 20, C.dark)
            rect(x + 1, y + 15, 54, 16, h('A8A098'))
            draw(k, x + (56 - #k * 8) / 2, y + 16, C.dark)
        end
    end,
    paper = function(height)
        rect(0, 0, W, height, R8.loading() and hue(0) or C.dark)
        rect(8, 8, W - 16, height - 16, C.brown)
    end,
}
