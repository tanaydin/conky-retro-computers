-- Amstrad CPC 464: lacivert ekran, parlak sarı yazı, kırmızı-yeşil-mavi tuşlar.
-- Motor: retro8.lua (önce o yüklenir)
local h, rect, put, draw, var, W = R8.hex, R8.rect, R8.put, R8.draw, R8.var, R8.W

local C = {
    navy = h('000080'), yellow = h('FFFF00'), white = h('FFFFFF'), cyan = h('00FFFF'), red = h('FF0000'),
    green = h('00C000'), blue = h('2050FF'), key = h('1C1C24'), orange = h('FF8000'), pink = h('FF80C0'),
    lime = h('80FF00'), sky = h('80C0FF'), deep = h('000050'),
}
local BORDER = 26
local KEYS = { C.red, C.green, C.blue }

-- 464 klavyesindeki gibi kabartmalı tuş
local function key(x, y, w, height, c)
    rect(x, y, w, height, h('000018'))
    rect(x + 1, y + 1, w - 3, height - 3, c)
    rect(x + 3, y + 2, w - 7, 2, C.white, 0.5)
end

R8.theme {
    cols = 46, cw = 8, x0 = BORDER, font = 'thick',
    text = C.yellow, dim = C.sky, label = C.cyan, first = C.white, warn = C.orange, crit = h('FF7070'),
    bars = { cpu = C.lime, core = C.green, ram = C.red, disk = C.cyan, swap = C.pink, temp = C.yellow },
    net = { C.cyan, C.orange }, io = { C.lime, C.pink },
    ink = { w = C.white, c = C.white, a = C.sky, b = C.cyan, y = C.yellow },
    names = { system = 'System', cpu = 'CPU', ram = 'RAM', disk = 'Disc', swap = 'Swap', temp = 'Temp',
        net = 'Network', io = 'Drive A:', proc = 'cat', weather = 'Weather', kernel = 'Loading LINUX' },
    title_h = 24,
    title = function(y, name, note)
        for i, c in ipairs(KEYS) do key(BORDER + (i - 1) * 17, y + 2, 16, 16, c) end
        draw(name, BORDER + 58, y + 3, C.white)
        if note then put(note, 46, y + 3, C.sky, 'r') end
        rect(BORDER + 58, y + 19, W - 2 * BORDER - 58, 2, C.blue)
    end,
    -- mode 0'ın geniş pikselleri
    bar = function(x, y, w, pct, c, ghost)
        local n = w // 8
        local on, back = math.floor(pct / 100 * n + 0.5), math.floor(ghost / 100 * n + 0.5)
        for i = 1, n do
            local bx = x + (i - 1) * 8
            rect(bx, y, 8, 14, C.deep)
            if i <= on then
                rect(bx, y, 7, 14, c)
                rect(bx, y + 10, 7, 4, C.navy, 0.45)
            elseif i <= back then rect(bx, y + 4, 7, 6, c, 0.6) end
        end
    end,
    header_h = 176,
    header = function(y)
        y = y + 20
        put('Amstrad 64K Microcomputer  (v1)', 1, y)
        put('BASIC 1.0', 1, y + 24)
        put('up ' .. var('uptime_short'), 45, y + 24, C.sky, 'r')
        -- saat, üç renkli tuşun üstünde
        local clock = { { var('time %H'), C.red }, { var('time %M'), C.green }, { var('time %S'), C.blue } }
        for i, k in ipairs(clock) do
            local x = BORDER + 8 + (i - 1) * 120
            key(x, y + 50, 112, 66, k[2])
            draw(k[1], x + 11, y + 63, h('000030'), { px = 6, py = 6 })
            draw(k[1], x + 9, y + 60, C.white, { px = 6, py = 6 })
        end
        put(var('time %A %d %B %Y'), 0, y + 126, C.white, 'c')
    end,
    proc_foot = function(y) put(var('fs_free /') .. ' free', 0, y, C.sky) end,
    footer_h = 56,
    footer = function(y)
        put('Ready', 0, y + 2)
        rect(BORDER, y + 20, 8, 16, C.yellow)
    end,
    paper = function(height)
        rect(0, 0, W, height, R8.loading() and KEYS[os.time() % 3 + 1] or C.navy)
        rect(10, 10, W - 20, height - 20, C.navy)
    end,
}
