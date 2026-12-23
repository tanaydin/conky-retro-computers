-- Apple II: yeşil fosforlu monitör; tek renk, büyük harf, tarama çizgileri.
-- Motor: retro8.lua (önce o yüklenir)
local h, rect, put, draw, var, W = R8.hex, R8.rect, R8.put, R8.draw, R8.var, R8.W

local G  = h('33FF66')      -- fosfor
local D  = h('1FB347')      -- sönük
local O  = h('0C4A1E')      -- çok sönük
local BG = h('04140A')
local X0 = 18

R8.theme {
    cols = 32, cw = 12, x0 = X0, font = 'thin', upper = true,
    text = G, dim = D, label = G, first = h('B8FFC8'), warn = h('B8FFC8'), crit = h('F0FFF4'),
    bars = { cpu = G, core = G, ram = G, disk = G, swap = G, temp = G },
    net = { G, D }, io = { G, G },
    ink = { w = G, c = G, a = D, b = G, y = G },
    names = { system = 'System', cpu = 'CPU', ram = 'RAM', disk = 'Disk', swap = 'Swap', temp = 'Temp',
        net = 'Net', io = 'Disk ][', proc = 'Catalog', weather = 'Weather', kernel = 'BRUN Linux' },
    title_h = 20,
    -- ters (INVERSE) başlık, yalnızca yazının arkasında
    title = function(y, name, note)
        rect(X0 - 2, y, utf8.len(name) * 12 + 4, 18, G)
        put(name, 0, y + 2, BG)
        if note then put(note, 32, y + 2, D, 'r') end
    end,
    -- düşük çözünürlüklü blok grafik
    bar = function(x, y, w, pct, c, ghost)
        local n = w // 6
        local on, back = math.floor(pct / 100 * n + 0.5), math.floor(ghost / 100 * n + 0.5)
        rect(x, y, 2, 14, D)
        rect(x + w - 2, y, 2, 14, D)
        for i = 1, n - 1 do
            local bx = x + 4 + (i - 1) * 6
            if i <= on then rect(bx, y + 2, 4, 10, c) elseif i <= back then rect(bx, y + 4, 4, 6, O)
            else rect(bx, y + 10, 4, 2, O) end
        end
    end,
    header_h = 162,
    header = function(y)
        put('Apple ][', 0, y + 20, G, 'c')
        draw(var('time %H:%M'), 40, y + 50, O, { px = 9, py = 8 })
        draw(var('time %H:%M'), 36, y + 46, G, { px = 9, py = 8, gap = 1 })
        draw(var('time %S'), 318, y + 74, D, { px = 4, py = 4 })
        put(var('time %a %d %b %Y'), 0, y + 118)
        put('up ' .. var('uptime_short'), 32, y + 118, D, 'r')
        put('DOS 3.3  Linux ' .. var('kernel'):match('^[%d%.]+'), 0, y + 136, D)
    end,
    proc_name = function(i, name) return (i == 1 and '*' or ' ') .. name end,
    proc_trim = 1,
    footer_h = 40,
    footer = function(y)
        put(']', 0, y + 4)
        if os.time() % 2 == 0 then      -- damalı imleç
            for r = 0, 6 do for c = 0, 4 do
                if (r + c) % 2 == 0 then rect(R8.X(1) + c * 2, y + 4 + r * 2, 2, 2, G) end
            end end
        end
    end,
    paper = function(height)
        rect(0, 0, W, height, h('1A1C1A'))
        rect(4, 4, W - 8, height - 8, BG)
    end,
    overlay = function(height)      -- tarama çizgileri
        for y = 5, height - 6, 4 do rect(4, y, W - 8, 1, h('000000'), 0.35) end
    end,
}
