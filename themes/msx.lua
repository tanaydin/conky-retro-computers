-- MSX: TMS9918 renkleri, mavi BASIC ekranı, altta fonksiyon tuşları.
-- Motor: retro8.lua (önce o yüklenir)
local h, rect, put, draw, var, W = R8.hex, R8.rect, R8.put, R8.draw, R8.var, R8.W

local C = {
    blue = h('4A4BD8'), dark = h('24247C'), white = h('FFFFFF'), cyan = h('65DBEF'), green = h('3EB849'),
    lgreen = h('74D07D'), red = h('DB6559'), lred = h('FF897D'), yellow = h('DED087'), lyellow = h('F0E8A0'),
    magenta = h('E08CD0'), grey = h('CCCCDC'), black = h('000000'),
}
local X0 = 18
local TABS = { C.lgreen, C.cyan, C.lyellow, C.lred, C.magenta, C.cyan }

R8.theme {
    cols = 32, cw = 12, x0 = X0, font = 'thin',
    text = C.white, dim = C.grey, label = C.lyellow, first = C.lyellow, warn = h('FFE040'), crit = h('FFA8A0'),
    bars = { cpu = C.lgreen, core = C.lgreen, ram = C.lred, disk = C.cyan, swap = C.magenta, temp = C.yellow },
    net = { C.cyan, C.lred }, io = { C.lgreen, C.magenta },
    ink = { w = C.white, c = C.white, a = C.grey, b = C.cyan, y = C.lyellow },
    names = { system = 'System', cpu = 'CPU', ram = 'RAM', disk = 'Disk', swap = 'Swap', temp = 'Temp',
        net = 'Net', io = 'Disk A:', proc = 'files', weather = 'Weather', kernel = 'bload"Linux' },
    title_h = 22,
    -- renkli sekme ve altında çizgi
    title = function(y, name, note, index)
        local c = TABS[index]
        rect(X0 - 6, y, utf8.len(name) * 12 + 10, 18, c)
        rect(X0 - 6, y + 17, W - 2 * X0 + 12, 2, c)
        put(name, 0, y + 2, C.dark)
        if note then put(note, 32, y, C.white, 'r') end
    end,
    -- parlak kenarlı hareketli resim (sprite) blokları
    bar = function(x, y, w, pct, c, ghost)
        rect(x, y, w, 14, C.dark)
        local n = w // 12
        local on, back = pct / 100 * n, ghost / 100 * n
        for i = 1, n do
            local bx, part = x + (i - 1) * 12 + 1, math.max(0, math.min(1, on - i + 1))
            if i - 0.5 <= back then rect(bx, y + 6, 10, 2, c) end
            if part > 0.05 then
                local bw = math.max(2, math.floor(part * 5 + 0.5) * 2)
                rect(bx, y + 2, bw, 10, c)
                rect(bx, y + 2, bw, 2, C.white, 0.7)
            end
        end
    end,
    header_h = 176,
    header = function(y)
        -- açılış logosu gibi beyaz bant
        rect(0, y + 14, W, 84, C.white)
        rect(0, y + 14, W, 4, C.cyan)
        rect(0, y + 94, W, 4, C.cyan)
        local t = var('time %H:%M')
        for i, c in ipairs({ C.cyan, C.blue, C.dark }) do draw(t, 48 - i * 3, y + 34 - i * 2, c, { px = 9, py = 7 }) end
        draw(var('time %S'), 324, y + 57, C.red, { px = 4, py = 4 })
        put('MSX BASIC version 1.0', 0, y + 108)
        put(var('memeasyfree') .. ' free', 0, y + 126)
        put('up ' .. var('uptime_short'), 32, y + 126, C.lyellow, 'r')
        put(var('time %a %d %b %Y'), 0, y + 148, C.cyan)
    end,
    footer_h = 70,
    footer = function(y)
        put('Ok', 0, y + 4)
        rect(X0, y + 22, 10, 14, C.white)
        for i, k in ipairs({ 'color', 'auto', 'goto', 'list', 'run' }) do
            local x = X0 - 6 + (i - 1) * 80
            rect(x, y + 44, 76, 18, C.white)
            draw(k, x + 6, y + 46, C.blue)
        end
    end,
    paper = function(height)
        rect(0, 0, W, height, R8.loading() and (os.time() % 2 == 0 and C.cyan or C.green) or C.dark)
        rect(6, 6, W - 12, height - 12, C.blue)
    end,
}
