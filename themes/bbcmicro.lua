-- BBC Micro: Mode 7 teletext sayfası; siyah zemin, yedi renk, mozaik bloklar.
-- Motor: retro8.lua (önce o yüklenir)
local h, rect, put, draw, var, W = R8.hex, R8.rect, R8.put, R8.draw, R8.var, R8.W

local C = {
    black = h('000000'), red = h('FF0000'), green = h('00FF00'), yellow = h('FFFF00'), blue = h('0000FF'),
    magenta = h('FF50FF'), cyan = h('00FFFF'), white = h('FFFFFF'), grey = h('B8B8B8'), off = h('303030'),
}
local X0 = 26
local BANDS = { { C.blue, C.yellow }, { C.red, C.white }, { C.green, C.black }, { C.magenta, C.black }, { C.blue, C.white }, { C.cyan, C.black } }

R8.theme {
    cols = 46, cw = 8, x0 = X0, font = 'thick',
    text = C.white, dim = C.grey, label = C.cyan, first = C.yellow, warn = C.yellow, crit = h('FF6060'),
    bars = { cpu = C.green, core = C.green, ram = C.cyan, disk = C.magenta, swap = C.yellow, temp = C.red },
    net = { C.green, C.magenta }, io = { C.cyan, C.yellow },
    ink = { w = C.white, c = C.white, a = C.grey, b = C.cyan, y = C.yellow },
    names = { system = 'SYSTEM', cpu = 'CPU', ram = 'RAM', disk = 'Disc', swap = 'Swap', temp = 'Temp',
        net = 'NETWORK', io = 'DRIVE', proc = 'TOP TASKS', weather = 'WEATHER', kernel = 'NEWSFLASH: LINUX' },
    title_h = 22,
    title = function(y, name, note, index)
        local b = BANDS[index]
        rect(X0 - 8, y, W - 2 * X0 + 16, 18, b[1])
        put(name, 0, y + 2, b[2])
        if note then put(note, 46, y + 2, b[2], 'r') end
    end,
    -- ayrık 2x3 mozaik bloklar
    bar = function(x, y, w, pct, c, ghost)
        local n = w // 4
        local on, back = math.floor(pct / 100 * n + 0.5), math.floor(ghost / 100 * n + 0.5)
        for i = 1, n do
            for k = 0, 2 do
                rect(x + (i - 1) * 4, y + k * 5, 3, 4, i <= on and c or i <= back and k == 1 and c or C.off)
            end
        end
    end,
    header_h = 176,
    header = function(y)
        put('P100', 0, y + 14)
        put('CEEFAX 1 100', 6, y + 14)
        put(var('time %a %d %b'), 21, y + 14, C.white)
        put(var('time %H:%M/%S'), 46, y + 14, C.yellow, 'r')
        rect(X0 - 8, y + 38, W - 2 * X0 + 16, 98, C.blue)
        -- mozaikten saat
        draw(var('time %H:%M'), X0 + 22, y + 49, C.yellow, { px = 8, py = 11, gap = 1 })
        for i, c in ipairs({ C.red, C.green, C.yellow, C.magenta, C.cyan, C.white }) do
            rect(X0 - 8 + (i - 1) * 64, y + 138, 62, 5, c)
        end
        put(var('time %A %d %B %Y'), 0, y + 150, C.cyan)
        put('up ' .. var('uptime_short'), 46, y + 150, C.green, 'r')
    end,
    proc_name = function(i, name) return string.format('%d  %s', 100 + i, name) end,
    proc_trim = 5,
    footer_h = 58,
    footer = function(y)
        local keys = { { 'Red', C.red }, { 'Green', C.green }, { 'Yellow', C.yellow }, { 'Cyan', C.cyan } }
        local labels = { 'System', 'Network', 'Tasks', 'Weather' }
        for i, k in ipairs(keys) do put(labels[i], (i - 1) * 12 + 1, y + 6, k[2]) end
        put('BASIC', 0, y + 26)
        put('>', 6, y + 26)
        if os.time() % 2 == 0 then rect(R8.X(7), y + 38, 8, 3, C.white) end
    end,
    paper = function(height) rect(0, 0, W, height, C.black) end,
}
