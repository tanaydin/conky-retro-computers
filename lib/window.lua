-- Window settings shared by all themes; each <theme>.conf calls this.
local DESIGN_W, DESIGN_H, BASE_HEIGHT = 420, 980, 1080   -- pixels on a 1080p screen

-- Scale with the screen height. Restart conky after changing the resolution.
local function screen_height()
    local p = io.popen('xrandr --current 2>/dev/null')
    if not p then return BASE_HEIGHT end
    local out = p:read('*a') or ''
    p:close()
    return tonumber(out:match('%d+x(%d+)%s+[%d%.]+%*')) or BASE_HEIGHT
end
local scale = math.max(0.65, math.min(2.5, screen_height() / BASE_HEIGHT))
local function px(n) return math.floor(n * scale + 0.5) end

-- themes with their own renderer; all others are drawn by lib/retro8.lua
local STANDALONE = { amiga = true, c64 = true }

return function(dir, theme)
    dofile(dir .. 'settings.lua')
    local scripts = { dir .. 'lib/detect.lua', dir .. 'lib/helpers.lua' }
    if not STANDALONE[theme] then scripts[#scripts + 1] = dir .. 'lib/retro8.lua' end
    scripts[#scripts + 1] = dir .. 'themes/' .. theme .. '.lua'
    local hook = STANDALONE[theme] and theme or 'retro8'

    conky.config = {
        alignment = SETTINGS.alignment,
        xinerama_head = SETTINGS.head,
        gap_x = px(SETTINGS.gap_x),
        gap_y = 0,
        minimum_width = px(DESIGN_W),
        maximum_width = px(DESIGN_W),
        minimum_height = px(DESIGN_H),
        border_width = 0,
        border_inner_margin = 0,
        border_outer_margin = 0,

        disable_auto_reload = true,      -- live reload can crash conky 1.19
        double_buffer = true,
        update_interval = 1,
        cpu_avg_samples = 4,
        net_avg_samples = 2,
        if_up_strictness = 'link',       -- only count interfaces with a link as up
        no_buffers = true,
        top_name_width = 24,

        own_window = true,
        own_window_class = 'Conky',
        own_window_type = 'dock',
        own_window_hints = 'undecorated,sticky,below,skip_taskbar,skip_pager',
        own_window_transparent = true,   -- needs a compositor (e.g. picom)
        own_window_argb_visual = true,
        own_window_argb_value = 255,

        out_to_x = true,
        out_to_console = false,
        out_to_stderr = false,
        use_xft = true,
        font = 'DejaVu Sans:size=1',
        draw_shades = false,
        draw_outline = false,
        draw_borders = false,

        lua_load = table.concat(scripts, ' '),
        lua_draw_hook_post = hook,
        -- conky 1.19 does not add the conky_ prefix to this hook
        lua_mouse_hook = 'conky_' .. hook .. '_mouse',
    }
    conky.text = ' '
end
