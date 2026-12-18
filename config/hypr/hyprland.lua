------------------------------------------------------------
-- HYPRLAND LUA CONFIG (Hyprland 0.55+)
------------------------------------------------------------

------------------------------------------------------------
-- MONITORS
------------------------------------------------------------

-- Посмотреть реальные имена мониторов: hyprctl monitors all

-- 144 Hz by default
local monitors = {
    { output = "eDP-1",    mode = "1920x1080@144",    scale = 1.5 }, -- laptop screen
    { output = "HDMI-A-5", mode = "1920x1080@144.01", scale = 1, vrr = 1 },
    { output = "DP-1",     mode = "1920x1080@144",    scale = 1 },
}

-- Refresh rate / scale picked in the bar's Display panel override the defaults.
-- ~/.config/hypr/monitors.conf, one line per screen: "<output> <mode> <scale>"
local overrides = io.open(os.getenv("HOME") .. "/.config/hypr/monitors.conf", "r")
if overrides then
    for line in overrides:lines() do
        -- "<output> disabled": turned off in the bar / Fuji Settings (stays off after a reload)
        local offOutput = line:match("^(%S+)%s+disabled%s*$")
        if offOutput then
            local found = false
            for _, m in ipairs(monitors) do
                if m.output == offOutput then m.disabled = true; found = true end
            end
            if not found then table.insert(monitors, { output = offOutput, disabled = true }) end
        end
        -- "<output> <mode> <scale> [transform] [vrr] [mirror]" (the last three from Fuji Settings)
        local output, mode, scale, rest = line:match("^(%S+)%s+(%S+)%s+(%S+)%s*(.*)$")
        if output and not offOutput then
            local monitor
            for _, m in ipairs(monitors) do
                if m.output == output then monitor = m end
            end
            if not monitor then
                monitor = { output = output }
                table.insert(monitors, monitor)
            end
            monitor.mode  = mode
            monitor.scale = tonumber(scale)
            local transform, vrr, mirror = (rest or ""):match("^(%d)%s+(%d)%s*(%S*)")
            if transform then
                monitor.transform = tonumber(transform)
                monitor.vrr       = tonumber(vrr)
                monitor.mirror    = (mirror ~= "" and mirror ~= "-") and mirror or nil
            end
        end
    end
    overrides:close()
end

-- Arrangement: left to right in this order, tops aligned (laptop screen left of the ASUS).
-- Each screen starts where the previous one ends, using its scaled width, so changing a scale in
-- the Display panel keeps them side by side (instead of Hyprland's "auto", which swapped them).
local screenOrder = { "eDP-1", "HDMI-A-5", "DP-1" }
local screenAlign = "top" -- top / center / bottom
local screenPos = {} -- name → { x, y }: placed by dragging in Fuji Settings (wins over order / align)
local primaryScreen = nil -- "main screen": workspaces 1–5, the cursor at login, X11 apps / games
-- Fuji Settings → Displays → Arrangement: ~/.config/hypr/screen_layout
--   order eDP-1 HDMI-A-5
--   align top
--   pos HDMI-A-5 0 0        (optional, one per screen: its exact logical position)
--   primary HDMI-A-5        (optional: the main screen)
do
    local f = io.open(os.getenv("HOME") .. "/.config/hypr/screen_layout", "r")
    if f then
        for line in f:lines() do
            local key, value = line:match("^(%S+)%s+(.+)$")
            if key == "order" then
                screenOrder = {}
                for name in value:gmatch("%S+") do table.insert(screenOrder, name) end
            elseif key == "align" then
                screenAlign = value
            elseif key == "primary" then
                primaryScreen = value:match("^(%S+)")
            elseif key == "pos" then
                local name, x, y = value:match("^(%S+)%s+(-?%d+)%s+(-?%d+)$")
                if name then screenPos[name] = { tonumber(x), tonumber(y) } end
            end
        end
        f:close()
    end
end

local function screenRank(name)
    for i, n in ipairs(screenOrder) do
        if n == name then return i end
    end
    return #screenOrder + 1
end

-- Logical size of a screen (scale and rotation applied)
local function logicalSize(w, h, scale, transform)
    if transform and transform % 2 == 1 then w, h = h, w end -- 90° / 270°
    return math.floor(w / (scale or 1) + 0.5), math.floor(h / (scale or 1) + 0.5)
end

local function alignedY(h, tallest)
    if screenAlign == "center" then return math.floor((tallest - h) / 2) end
    if screenAlign == "bottom" then return tallest - h end
    return 0
end

table.sort(monitors, function(a, b) return screenRank(a.output) < screenRank(b.output) end)
do
    local sizes, tallest = {}, 0
    for _, m in ipairs(monitors) do
        local w, h = (m.mode or ""):match("^(%d+)x(%d+)")
        local lw, lh = logicalSize(tonumber(w) or 1920, tonumber(h) or 1080, m.scale, m.transform)
        sizes[m] = { lw, lh }
        tallest = math.max(tallest, lh)
    end
    local nextX = 0
    for _, m in ipairs(monitors) do
        if m.disabled then
            hl.monitor({ output = m.output, disabled = true })
            goto continue
        end
        if not m.mirror then
            local p = screenPos[m.output]
            if p then
                m.position = p[1] .. "x" .. p[2]
            else
                m.position = nextX .. "x" .. alignedY(sizes[m][2], tallest)
            end
            nextX = nextX + sizes[m][1]
        end
        hl.monitor(m)
        ::continue::
    end
end

-- The main screen: workspaces 1–5 open there, the cursor starts there, X11 apps (games) see it as
-- primary
if primaryScreen then
    hl.config({ cursor = { default_monitor = primaryScreen } })
    for i = 1, 5 do
        hl.workspace_rule({ workspace = tostring(i), monitor = primaryScreen, default = (i == 1) })
    end
    hl.exec_cmd("sh -c 'sleep 2; xrandr --output " .. primaryScreen .. " --primary'")
end

-- Same, for the screens actually connected right now (global: the Display panel calls it after a
-- change, and it runs when a screen is plugged in or out)
function layoutMonitors()
    local ms = {}
    for _, m in ipairs(hl.get_monitors()) do
        local mirrored = false
        for _, c in ipairs(monitors) do
            if c.output == m.name and c.mirror then mirrored = true end
        end
        if not mirrored then table.insert(ms, m) end
    end
    table.sort(ms, function(a, b) return screenRank(a.name) < screenRank(b.name) end)
    local tallest = 0
    for _, m in ipairs(ms) do
        local _, lh = logicalSize(m.width, m.height, m.scale, m.transform)
        tallest = math.max(tallest, lh)
    end
    local x = 0
    for _, m in ipairs(ms) do
        local lw, lh = logicalSize(m.width, m.height, m.scale, m.transform)
        local y = alignedY(lh, tallest)
        local px = x
        if screenPos[m.name] then px, y = screenPos[m.name][1], screenPos[m.name][2] end
        if m.x ~= px or m.y ~= y then
            local spec = {
                output    = m.name,
                mode      = string.format("%dx%d@%.2f", m.width, m.height, m.refresh_rate),
                position  = px .. "x" .. y,
                scale     = m.scale,
                transform = m.transform,
            }
            for _, c in ipairs(monitors) do
                if c.output == m.name then
                    if c.vrr then spec.vrr = c.vrr end
                    -- the configured mode string, if it's what's running: only the position changes
                    -- (a re-typed refresh rate like 143.98 can make Hyprland switch modes and flicker)
                    local w, h, r = (c.mode or ""):match("^(%d+)x(%d+)@([%d.]+)")
                    if w and tonumber(w) == m.width and tonumber(h) == m.height and math.abs(tonumber(r) - m.refresh_rate) < 0.5 then
                        spec.mode = c.mode
                    end
                end
            end
            hl.monitor(spec)
        end
        x = x + lw
    end
end

-- Fuji Settings changed the arrangement: re-read the file, then lay the screens out again
function reloadScreenLayout()
    local f = io.open(os.getenv("HOME") .. "/.config/hypr/screen_layout", "r")
    screenPos = {}
    if f then
        for line in f:lines() do
            local key, value = line:match("^(%S+)%s+(.+)$")
            if key == "order" then
                screenOrder = {}
                for name in value:gmatch("%S+") do table.insert(screenOrder, name) end
            elseif key == "align" then
                screenAlign = value
            elseif key == "pos" then
                local name, x, y = value:match("^(%S+)%s+(-?%d+)%s+(-?%d+)$")
                if name then screenPos[name] = { tonumber(x), tonumber(y) } end
            end
        end
        f:close()
    end
    layoutMonitors()
end

hl.on("monitor.added", layoutMonitors)
hl.on("monitor.removed", layoutMonitors)


------------------------------------------------------------
-- PROGRAMS
------------------------------------------------------------

------------------------------------------------------------
-- FUJI SETTINGS
------------------------------------------------------------

-- Values from the Fuji Settings app (Quickshell, ~/.config/quickshell/SettingsApp.qml), written to
-- ~/.config/hypr/fuji.lua. Defaults here; the app re-applies them live with applyFuji().
FUJI = {
    gaps_in = 8, gaps_out = 28, border_size = 2, rounding = 14,
    accent = "33ccff", accent2 = "00ff99", gradient_border = true,
    glow = true, glow_strength = 0.55, glow_range = 20, shadow = true, shadow_range = 28,
    dim_inactive = true, dim_strength = 0.22, inactive_opacity = 1.0,
    blur = true, blur_size = 7, blur_passes = 3, animations = true, anim_speed = "smooth",
    sensitivity = 0, speed = 1.0, flat_accel = false, natural_scroll = false, touchpad_natural_scroll = false,
    tap_to_click = true, scroll_factor = 1.0, touchpad_scroll_factor = 1.0, left_handed = false,
    middle_emulation = false, disable_while_typing = true, numlock = false, kb_options = "",
    repeat_rate = 25, repeat_delay = 600, follow_mouse = true,
    cursor_size = 30, terminal = "kitty", file_manager = "dolphin", browser = "zen-browser", editor = "kate",
    bind_overrides = {}, custom_binds = {}, volume_limit = 1.0, volume_step = 5,
}

local function loadFuji()
    local ok, user = pcall(dofile, os.getenv("HOME") .. "/.config/hypr/fuji.lua")
    if not ok then ok, user = pcall(dofile, os.getenv("HOME") .. "/.config/hypr/eden.lua") end
    if ok and type(user) == "table" then
        for k, v in pairs(user) do FUJI[k] = v end
    end
end
loadFuji()

local terminal    = FUJI.terminal
local fileManager = FUJI.file_manager


------------------------------------------------------------
-- CURSOR
------------------------------------------------------------

local cursorTheme = "Sweet-cursors"
local cursorSize  = tostring(FUJI.cursor_size) -- Sweet ships 24 / 36 / 48; others are scaled from those

hl.env("XCURSOR_THEME", cursorTheme)

-- Dark apps in this session only (KDE Plasma keeps its own look): Qt / KDE apps via qt6ct
-- (Breeze style, Breeze Dark colors, Papirus-Dark icons), GTK 3 apps via Breeze-Dark
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")
hl.env("QT_QPA_PLATFORMTHEME_QT6", "qt6ct")
hl.env("GTK_THEME", "Fuji-Dark") -- Breeze Dark in the Fuji colors (~/.themes, fuji-assets.py)
hl.env("XCURSOR_SIZE", cursorSize)
hl.env("HYPRCURSOR_SIZE", cursorSize)

-- The pointer stays where you put it (like Windows / macOS): no jumping to the focused window on
-- Alt+Tab, opening an app, switching workspace or toggling a special workspace
hl.config({ cursor = { no_warps = true, persistent_warps = false, warp_on_change_workspace = 0, warp_on_toggle_special = 0 } })
-- Focus follows the mouse, but only when it moves into another window: after Alt+Tab a tiny nudge
-- inside the old window doesn't take focus back
hl.config({ input = { mouse_refocus = false } })


------------------------------------------------------------
-- AUTOSTART
------------------------------------------------------------

hl.on("hyprland.start", function()
    -- GTK apps read the cursor from gsettings, not XCURSOR_THEME
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-theme " .. cursorTheme)
    hl.exec_cmd("gsettings set org.gnome.desktop.interface cursor-size " .. cursorSize)

    -- Tell systemd / D-Bus about this session, then start it: portals (Flatpak file dialogs, dark
    -- mode, screen sharing) need graphical-session.target (~/.config/systemd/user/fuji-session.target)
    hl.exec_cmd("sh -c 'dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE HYPRLAND_INSTANCE_SIGNATURE DISPLAY && systemctl --user start fuji-session.target'")

    hl.exec_cmd("qs") -- Quickshell (~/.config/quickshell): bar, app launcher, Alt+Tab switcher
    -- Password prompts for admin actions: Fuji's own (Quickshell PolkitDialog.qml); it starts
    -- hyprpolkitagent itself if it can't register
    hl.exec_cmd("hypridle") -- lock / screen off / sleep when idle (settings: bar → Display panel)
    -- Logitech mice (Solaar): runs their button rules, e.g. the MX Master's gesture button → play / pause
    -- (~/.config/solaar/rules.yaml). No window, only when it's installed.
    hl.exec_cmd("sh -c 'command -v solaar >/dev/null && exec solaar --window=hide'")

    -- hl.exec_cmd("waybar")
    -- hl.exec_cmd("hyprpaper")
    -- hl.exec_cmd("nm-applet")
end)


------------------------------------------------------------
-- PERMISSIONS
------------------------------------------------------------

-- Изменения permissions требуют перезапуска Hyprland.
-- Screen capture for screenshots / recordings (Quickshell capture panel, Print keys)
-- (quickshell: window previews in the Alt+Tab switcher)
for _, tool in ipairs({ "grim", "wf-recorder", "hyprpicker", "quickshell" }) do
    hl.permission({ binary = "/usr/bin/" .. tool, type = "screencopy", mode = "allow" })
end


------------------------------------------------------------
-- SETTINGS
------------------------------------------------------------

-- Keyboard layouts live in their own file so the Quickshell bar can add/remove them
local function readLayouts()
    local f = io.open(os.getenv("HOME") .. "/.config/hypr/kb_layouts", "r")
    if not f then return "us,ru" end
    local layouts = f:read("*l")
    f:close()
    return (layouts and layouts ~= "") and layouts or "us,ru"
end

hl.config({
    ecosystem = {
        enforce_permissions = true,
        no_donation_nag     = true,
    },

    general = {
        gaps_in     = 8,  -- между окнами
        gaps_out    = 28, -- от окон до края экрана (wallpaper shows around the windows)
        border_size = 2,
        col = {
            -- Same cyan → green as the bar; unfocused windows get a faint glass edge
            active_border   = { colors = { "rgba(33ccffff)", "rgba(00ff99ff)" }, angle = 45 },
            inactive_border = "rgba(ffffff14)",
        },
        resize_on_border        = true,
        extend_border_grab_area = 10,
        allow_tearing           = false,
        layout                  = "dwindle",
        snap = {
            enabled        = true,
            window_gap     = 10,
            monitor_gap    = 10,
            border_overlap = false,
            respect_gaps   = false,
        },
    },

    decoration = {
        rounding         = 14,
        rounding_power   = 3,    -- smooth "squircle" corners
        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        dim_inactive     = true,
        dim_strength     = 0.06, -- a hint, so the focused window stands out
        -- Soft shadow, lifted a little
        shadow = {
            enabled        = true,
            range          = 28,
            render_power   = 3,
            offset         = "0 6",
            color          = "rgba(00000077)",
            color_inactive = "rgba(00000044)",
        },
        -- Cyan halo around the focused window only
        glow = {
            enabled        = true,
            range          = 14,
            render_power   = 3,
            color          = "rgba(33ccff2e)",
            color_inactive = "rgba(00000000)",
        },
        -- Frosted glass for the bar, panels, launcher, Spotlight, notifications (see layer rules)
        blur = {
            enabled           = true,
            size              = 7,
            passes            = 3,
            new_optimizations = true,
            noise             = 0.012,
            contrast          = 1.0,
            brightness        = 0.9,
            vibrancy          = 0.2,
            popups            = true,
        },
    },

    animations = { enabled = true },
    -- Triple buffering when a frame would be late (helps a lot when frames are copied between
    -- GPUs), and no color-management pass (an extra shader on every frame; no HDR here)
    render     = { new_render_scheduling = true, cm_enabled = false },
    dwindle    = { preserve_split = true, precise_mouse_move = true }, -- drop dragged windows where the mouse is
    master     = { new_status = "master" },
    scrolling  = { fullscreen_on_one_column = true },

    misc = {
        force_default_wallpaper  = -1,
        disable_splash_rendering = true,
        disable_hyprland_logo    = true,
        middle_click_paste       = true,
        enable_swallow           = true,
    },

    input = {
        kb_layout    = readLayouts(), -- edited from the bar (right click the layout)
        kb_variant   = "",
        kb_model     = "",
        kb_options   = "",
        kb_rules     = "",
        follow_mouse = 1,
        sensitivity  = 0,
        touchpad = {
            natural_scroll       = false,
            clickfinger_behavior = true,
        },
    },

    group = {
        auto_group           = true,
        drag_into_group      = 2,
        merge_groups_on_drag = true,
        col = {
            border_active   = { colors = { "rgba(33ccffff)", "rgba(00ff99ff)" }, angle = 45 },
            border_inactive = "rgba(ffffff14)",
        },
        groupbar = {
            enabled       = true,
            height        = 16,
            font_size     = 10,
            font_family   = "Inter Variable",
            render_titles = true,
            scrolling     = true,
            rounding      = 6,
            gradients     = true,
            col = {
                active   = "rgba(33ccff55)",
                inactive = "rgba(ffffff14)",
            },
            text_color = "rgb(cdd6f4)",
        },
    },
})

-- The Fuji Settings values on top of the config above. Global: the settings app runs
-- `hyprctl eval 'applyFuji()'` after saving fuji.lua, so changes show up instantly.
function applyFuji()
    loadFuji()
    local e = FUJI
    local border = e.gradient_border
        and { colors = { "rgba(" .. e.accent .. "ff)", "rgba(" .. e.accent2 .. "ff)" }, angle = 45 }
        or "rgba(" .. e.accent .. "ff)"
    local glowAlpha = string.format("%02x", math.floor(math.max(0, math.min(1, e.glow_strength)) * 200 + 0.5))
    -- Pointer speed beyond Hyprland's -1..1: a straight custom acceleration curve (speed × movement)
    local accel = e.flat_accel and "flat" or "adaptive"
    if math.abs((e.speed or 1) - 1) > 0.01 then
        accel = string.format("custom 1 0 %.3f %.3f", e.speed, e.speed * 2)
    end
    local cfg = {
        general = {
            border_size = e.border_size,
            col = { active_border = border },
        },
        decoration = {
            rounding         = e.rounding,
            dim_inactive     = e.dim_inactive,
            dim_strength     = e.dim_strength,
            inactive_opacity = e.inactive_opacity,
            shadow           = { enabled = e.shadow, range = e.shadow_range },
            glow             = { enabled = e.glow, range = e.glow_range, color = "rgba(" .. e.accent .. glowAlpha .. ")" },
            blur             = { enabled = e.blur, size = e.blur_size, passes = e.blur_passes },
        },
        animations = { enabled = e.animations },
        input = {
            sensitivity        = e.sensitivity,
            accel_profile      = accel,
            natural_scroll     = e.natural_scroll,
            scroll_factor      = e.scroll_factor,
            left_handed        = e.left_handed,
            numlock_by_default = e.numlock,
            kb_options         = e.kb_options,
            follow_mouse       = e.follow_mouse and 1 or 2,
            repeat_rate        = e.repeat_rate,
            repeat_delay       = e.repeat_delay,
            touchpad = {
                natural_scroll         = e.touchpad_natural_scroll,
                tap_to_click           = e.tap_to_click,
                scroll_factor          = e.touchpad_scroll_factor,
                middle_button_emulation = e.middle_emulation,
                disable_while_typing   = e.disable_while_typing,
            },
        },
        group = {
            col = { border_active = border },
            groupbar = { col = { active = "rgba(" .. e.accent .. "55)" } },
        },
    }
    if not maxMode then -- max mode keeps its own gaps until it's turned off
        cfg.general.gaps_in  = e.gaps_in
        cfg.general.gaps_out = e.gaps_out
    end
    hl.config(cfg)
    if applyAnimations then applyAnimations() end
end
applyFuji()
applyEden = applyFuji -- old name

hl.gesture({
    fingers                    = 3,
    direction                  = "horizontal",
    action                     = "workspace",
    workspace_swipe_forever    = true,
    workspace_swipe_create_new = true,
})

-- Per-device пример: hl.device({ name = "epic-mouse-v1", sensitivity = -0.5 })


------------------------------------------------------------
-- TITLE BARS (hyprbars)
------------------------------------------------------------

-- Self-built from hyprland-plugins commit 2e03a09 (pinned for 0.57.2; was 7644cec for 0.56.2).
-- Never unload / load plugins in a running session (hyprctl plugin …): swapping it live crashed
-- Hyprland once. Plugin changes take effect at the next login.
-- The Hyprland version libhyprbars-fuji.so was built for (install.sh writes it next to the plugin).
-- After a Hyprland update: rebuild (SKIP_PACKAGES=1 ./install.sh), then log in again.
local hyprbarsFor = "0.57.2"
do
    local f = io.open(os.getenv("HOME") .. "/.local/lib/hyprland/libhyprbars-fuji.version", "r")
    if f then hyprbarsFor = f:read("*l") or hyprbarsFor f:close() end
end
local hyprbarsMarker = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/hypr/" .. (os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "x") .. "/hyprbars-path"
local hyprbarsSkip = false -- a session that started without the plugin stays without it ("skip" in the marker)
do
    local f = io.open(hyprbarsMarker, "r")
    if f then hyprbarsSkip = (f:read("*l") == "skip") f:close() end
end
if hl.version() == hyprbarsFor and not hyprbarsSkip then
    -- Fuji build (hyprland-plugins 2e03a09 + ~/.config/fuji/system/hyprbars-fuji.patch): on a
    -- window's border, left drag moves and right drag resizes. The plain build is libhyprbars.so.
    local wanted = os.getenv("HOME") .. "/.local/lib/hyprland/libhyprbars-fuji.so"
    -- A running session keeps the plugin file it started with: loading a different one here would
    -- make Hyprland swap plugins live on the next config reload (that crashed it once). The
    -- choice is remembered in this session's runtime folder, so a new login picks up `wanted`.
    local marker = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/hypr/" .. (os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "x") .. "/hyprbars-path"
    local hyprbarsPath = wanted
    local mf = io.open(marker, "r")
    if mf then
        hyprbarsPath = mf:read("*l") or wanted
        mf:close()
    else
        mf = io.open(marker, "w")
        if mf then mf:write(wanted) mf:close() end
    end
    if hyprbarsPath == wanted then
        -- the Fuji bars handle border drags; Hyprland's own left-drag-resizes-on-border would fight it
        hl.config({ general = { resize_on_border = false } })
    end
    -- enforce_permissions blocks config-loaded plugins unless their path is allowed
    hl.permission({ binary = hyprbarsPath, type = "plugin", mode = "allow" })
    -- Hyprland keeps config-loaded plugins across reloads (same path = no-op) and unloads ones the
    -- config no longer loads, so this is always called
    hl.plugin.load(hyprbarsPath)

    hl.config({
        plugin = {
            hyprbars = {
                bar_height                 = 28,
                bar_color                  = "rgba(161622ff)", -- solid: see-through bars flickered on the NVIDIA output (blended over stale pixels)
                ["col.text"]               = "rgb(cdd6f4)",
                bar_text_size              = 11,
                bar_text_font              = "Inter Variable",
                bar_text_weight            = "medium",
                bar_padding                = 12,
                bar_button_padding         = 8,
                bar_blur                   = false, -- its blur is a plain rectangle: a square patch showed behind rounded corners
                bar_precedence_over_border = true,             -- the border wraps bar + window as one
                inactive_button_color      = "rgba(ffffff26)", -- grey dots on unfocused windows, like macOS
                icon_on_hover              = true,             -- ✕ − ⤢ appear on hover
                on_double_click = "hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = \"maximized\" })'",
            },
        },
    })

    -- Buttons are added right to left: red = close, yellow = minimize, green = fullscreen.
    -- Plain dots; the symbols show on hover, like macOS. Minimized windows come back with Alt+Tab.
    -- Guarded: if the plugin isn't loaded yet, erroring here would skip the rest of the config.
    local bars = hl.plugin.hyprbars
    if bars then
        bars.add_button({
            bg_color = "rgb(ff5f57)", fg_color = "rgb(4d0000)", size = 13, icon = "✕",
            action   = "hyprctl dispatch 'hl.dsp.window.close()'",
        })
        bars.add_button({
            bg_color = "rgb(febc2e)", fg_color = "rgb(5a3d00)", size = 13, icon = "−",
            action   = "hyprctl dispatch 'hl.dsp.window.move({ workspace = \"special:minimized\", follow = false })'",
        })
        bars.add_button({
            bg_color = "rgb(28c840)", fg_color = "rgb(003d00)", size = 13, icon = "⤢",
            action   = "hyprctl dispatch 'hl.dsp.window.fullscreen()'",
        })
    end
elseif not hyprbarsSkip then
    -- Started without the plugin (version mismatch): stay without it even if it's rebuilt now
    local f = io.open(hyprbarsMarker, "w")
    if f then f:write("skip") f:close() end
end


------------------------------------------------------------
-- ANIMATIONS
------------------------------------------------------------

hl.curve("easeOutQuint",   { type = "bezier", points = { { 0.23, 1 },    { 0.32, 1 } } })
hl.curve("easeOutExpo",    { type = "bezier", points = { { 0.16, 1 },    { 0.3, 1 } } })
hl.curve("easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } })
hl.curve("linear",         { type = "bezier", points = { { 0, 0 },       { 1, 1 } } })
hl.curve("almostLinear",   { type = "bezier", points = { { 0.5, 0.5 },   { 0.75, 1 } } })
hl.curve("quick",          { type = "bezier", points = { { 0.15, 0 },    { 0.1, 1 } } })
hl.curve("easy",           { type = "spring", mass = 1, stiffness = 238.1191, dampening = 24.21279333 })
hl.curve("soft",           { type = "spring", mass = 1, stiffness = 180, dampening = 22 })

-- Speeds are in tenths of a second at "Smooth"; Fuji Settings → Windows → Animation speed scales
-- them (Relaxed = slower, Snappy = faster).
local animations = {
    { leaf = "global",           speed = 10,  bezier = "default" },
    { leaf = "border",           speed = 5.4, bezier = "easeOutQuint" },
    { leaf = "windows",          speed = 4.8, spring = "easy" },
    { leaf = "windowsIn",        speed = 4.2, spring = "soft",         style = "popin 88%" },
    { leaf = "windowsOut",       speed = 1.8, bezier = "easeOutQuint", style = "popin 90%" },
    { leaf = "windowsMove",      speed = 3.2, bezier = "easeOutExpo" },  -- no spring overshoot when moving/dragging
    { leaf = "fadeIn",           speed = 2,   bezier = "easeOutQuint" },
    { leaf = "fadeOut",          speed = 1.6, bezier = "almostLinear" },
    { leaf = "fade",             speed = 3,   bezier = "quick" },
    { leaf = "fadeSwitch",       speed = 3,   bezier = "easeOutQuint" },
    { leaf = "fadeDim",          speed = 3,   bezier = "easeOutQuint" },
    { leaf = "layers",           speed = 3.8, bezier = "easeOutQuint" },
    { leaf = "layersIn",         speed = 3,   bezier = "easeOutExpo",  style = "fade" },
    { leaf = "layersOut",        speed = 1.6, bezier = "easeOutQuint", style = "fade" },
    { leaf = "fadeLayersIn",     speed = 2,   bezier = "easeOutQuint" },
    { leaf = "fadeLayersOut",    speed = 1.6, bezier = "almostLinear" },
    -- Workspaces glide sideways (vertically for the scratchpad) with a slight fade
    { leaf = "workspaces",       speed = 4.2, bezier = "easeOutExpo",  style = "slidefade 18%" },
    { leaf = "specialWorkspace", speed = 3.8, bezier = "easeOutExpo",  style = "slidefadevert 20%" },
    { leaf = "zoomFactor",       speed = 7,   bezier = "quick" },
}

-- Global: applyFuji() re-runs it when the speed setting changes
function applyAnimations()
    local factor = ({ relaxed = 1.3, smooth = 1, snappy = 0.7 })[FUJI.anim_speed or "smooth"] or 1
    for _, anim in ipairs(animations) do
        local a = {}
        for k, v in pairs(anim) do a[k] = v end
        a.speed = anim.speed * factor
        a.enabled = true
        hl.animation(a)
    end
end
applyAnimations()


------------------------------------------------------------
-- KEYBINDINGS
------------------------------------------------------------

local mainMod = "SUPER"

-- Shortcuts can be changed or turned off in Fuji Settings → Shortcuts (FUJI.bind_overrides, by
-- the shortcut's name). Every hl.bind below goes through this.
local rawBind = hl.bind
local function bind(keys, action, opts)
    local name = opts and opts.description
    local override = name and FUJI.bind_overrides and FUJI.bind_overrides[name]
    if override == "" then return end -- turned off
    rawBind(override or keys, action, opts)
end

-- Apps
bind(mainMod .. " + Return", function() hl.exec_cmd(FUJI.terminal) end, { description = "Open terminal" })
bind(mainMod .. " + E",      function() hl.exec_cmd(FUJI.file_manager) end, { description = "Open file manager" })
bind(mainMod .. " + R",      hl.dsp.global("quickshell:launcher"), { description = "App launcher" }) -- Quickshell app launcher

-- Tapping Super on its own opens the launcher too. Only a quick tap counts: pressing any other
-- key (or dragging a window) while Super is held, or holding it for long, doesn't.
local SUPER_KEYCODES = { [133] = true, [134] = true } -- Super_L, Super_R
local superTap = { alone = false, since = 0 }

hl.on("input.keyboard.key", function(keycode, timeMs, state)
    if state == 1 then
        superTap.alone = SUPER_KEYCODES[keycode] == true
        superTap.since = timeMs
    elseif SUPER_KEYCODES[keycode] and superTap.alone then
        superTap.alone = false
        if timeMs - superTap.since < 400 then
            hl.dispatch(hl.dsp.global("quickshell:launcher"))
        end
    end
end)
bind(mainMod .. " + SPACE",  hl.dsp.exec_cmd("hyprctl switchxkblayout current next"), { description = "Next keyboard layout" })

-- Windows
bind(mainMod .. " + W",  hl.dsp.window.close(), { description = "Close window" })
bind(mainMod .. " + T",  hl.dsp.window.float({ action = "toggle" }), { description = "Float / tile window" })
bind(mainMod .. " + P",  hl.dsp.window.pseudo(), { description = "Pseudo-tile window" })
bind(mainMod .. " + J",  hl.dsp.layout("togglesplit"), { description = "Toggle split direction" })
bind(mainMod .. " + F",  hl.dsp.window.fullscreen(), { description = "Fullscreen" })
bind(mainMod .. " + M",  hl.dsp.window.fullscreen({ mode = "maximized" }), { description = "Maximize" })
bind(mainMod .. " + F1", function() hl.dispatch(hl.dsp.exit()) end, { description = "Log out (quit Hyprland)" })
bind(mainMod .. " + L",  hl.dsp.exec_cmd("loginctl lock-session"), { description = "Lock screen" }) -- hyprlock

-- Focus
for _, dir in ipairs({ "left", "right", "up", "down" }) do
    bind(mainMod .. " + " .. dir, hl.dsp.focus({ direction = dir }), { description = "Focus window " .. dir })
end

-- Workspaces: SUPER + 1..0 switch, SUPER + SHIFT + 1..0 move window
for i = 1, 10 do
    local key = i % 10
    bind(mainMod .. " + " .. key,         hl.dsp.focus({ workspace = i }), { description = "Go to workspace " .. i })
    bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }), { description = "Move window to workspace " .. i })
end

-- Spotlight: apps, calculator, ask Claude (Quickshell, ~/.config/quickshell/Spotlight.qml)
bind("ALT + SPACE", hl.dsp.global("quickshell:spotlight"), { description = "Spotlight search" })

-- System monitor (Quickshell, ~/.config/quickshell/SystemMonitor.qml)
bind(mainMod .. " + ESCAPE", hl.dsp.global("quickshell:monitor"), { description = "System monitor" })
bind(mainMod .. " + I", hl.dsp.global("quickshell:settings"), { description = "Fuji Settings" })

-- Alt+Tab switcher (Quickshell, ~/.config/quickshell/AltTab.qml)
bind("ALT + Tab",         hl.dsp.global("quickshell:alttab-next"), { description = "Switch windows" })
bind("ALT + SHIFT + Tab", hl.dsp.global("quickshell:alttab-prev"), { description = "Switch windows (back)" })
-- Backup for releasing Alt; normally the switcher sees the release itself
bind("ALT + Alt_L", hl.dsp.exec_cmd("qs ipc call alttab confirm"), { release = true, non_consuming = true })

-- Screenshots / recording (~/.config/quickshell/scripts/capture.sh) and dictation
local capture = os.getenv("HOME") .. "/.config/quickshell/scripts/capture.sh"
bind("Print",           hl.dsp.exec_cmd(capture .. " shot area"), { description = "Screenshot: area" })
bind("SHIFT + Print",   hl.dsp.exec_cmd(capture .. " shot screen"), { description = "Screenshot: screen" })
bind("CTRL + Print",    hl.dsp.exec_cmd(capture .. " shot window"), { description = "Screenshot: window" })
bind(mainMod .. " + SHIFT + C", hl.dsp.exec_cmd(capture .. " pick"), { description = "Pick a color (copied as #hex)" })
bind(mainMod .. " + Print", hl.dsp.global("quickshell:record"), { description = "Record screen (start / stop)" })
bind(mainMod .. " + SHIFT + D", hl.dsp.global("quickshell:dictate"), { description = "Dictation" })

-- SUPER + D: show the desktop (hide every window on this workspace); press again to bring them back.
-- Hidden windows wait on the special "desktop" workspace (Alt+Tab shows them in yellow), tagged with
-- the workspace they came from. The tags live on the windows, so this keeps working after a config
-- reload or when you switch workspaces in between.
local function hasTag(w, tag)
    if type(w.tags) == "table" then
        for _, t in ipairs(w.tags) do
            if t == tag or t == tag .. "*" then return true end
        end
        return false
    end
    return w.tags ~= nil and string.find(tostring(w.tags), tag, 1, true) ~= nil
end

function toggleShowDesktop()
    local ws = hl.get_active_workspace()
    if not ws or ws.special then return end
    local tag = "desktop-ws-" .. ws.id

    -- Windows here: hide them
    local here = ws:get_windows()
    if #here > 0 then
        for _, w in ipairs(here) do
            local sel = "address:" .. w.address
            hl.dispatch(hl.dsp.window.tag({ tag = "+" .. tag, window = sel }))
            hl.dispatch(hl.dsp.window.move({ workspace = "special:desktop", window = sel, follow = false }))
        end
        return
    end

    -- Nothing here: bring back what was hidden from this workspace
    for _, w in ipairs(hl.get_windows()) do
        if w.workspace and w.workspace.name == "special:desktop" and hasTag(w, tag) then
            local sel = "address:" .. w.address
            hl.dispatch(hl.dsp.window.tag({ tag = "-" .. tag, window = sel }))
            hl.dispatch(hl.dsp.window.move({ workspace = ws.id, window = sel, follow = false }))
        end
    end
end

bind(mainMod .. " + D", toggleShowDesktop, { description = "Show desktop" })

-- Hidden windows (Super+D above, the title bar's minimize button) wait on special workspaces.
-- Hyprland reveals such a workspace whenever focus goes back to one of its windows, e.g. when the
-- Super menu closes, so hidden windows popped up while still "hidden". Never show those two:
-- Alt+Tab brings a hidden window back to the workspace instead of opening them.
local hiddenSpecial = { ["special:desktop"] = "desktop", ["special:minimized"] = "minimized" }
hl.on("workspace.special_active", function(ws)
    local ok, name = pcall(function() return ws and ws.name end)
    local which = ok and name and hiddenSpecial[name]
    if which then
        -- a moment later, as its own command: closing it inside the event itself doesn't stick
        hl.exec_cmd(string.format("sleep 0.05; hyprctl dispatch 'hl.dsp.workspace.toggle_special(\"%s\")'", which))
    end
end)

-- Scratchpad
bind(mainMod .. " + S",         hl.dsp.workspace.toggle_special("magic"), { description = "Scratchpad" })
bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }), { description = "Move window to scratchpad" })

-- Mouse: SUPER + LMB move, SUPER + RMB resize
-- Hyprland's own drag re-centers a tiled window on the cursor. Instead, float it in place
-- first so it moves with the cursor from where it was grabbed, then re-tile it on release.
local draggedTiled = nil -- address of the tiled window being dragged

bind(mainMod .. " + mouse:272", function()
    superTap.alone = false -- a Super+drag isn't a Super tap
    -- Second call = button released (drag already ended): put the window back into tiling
    if draggedTiled then
        local w = hl.get_window("address:" .. draggedTiled)
        draggedTiled = nil
        if w and w.floating then
            hl.dispatch(hl.dsp.window.float({ action = "disable", window = "address:" .. w.address }))
        end
        return
    end

    local w = hl.get_active_window()
    if w and not w.floating and w.fullscreen == 0 then
        local x, y, width, height = w.at.x, w.at.y, w.size.x, w.size.y
        hl.dispatch(hl.dsp.window.float({ action = "enable" }))
        hl.dispatch(hl.dsp.window.resize({ x = width, y = height }))
        hl.dispatch(hl.dsp.window.move({ x = x, y = y }))
        draggedTiled = w.address
    end
    hl.dispatch(hl.dsp.window.drag())
end, { description = "Move window (drag)" })
bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Resize window (drag)" })

-- Volume / mic / brightness
local function withDesc(opts, description) -- same options plus a description (Fuji Settings → Shortcuts)
    local o = { description = description }
    for k, v in pairs(opts) do o[k] = v end
    return o
end
local repeatLocked = { locked = true, repeating = true }
-- Step and upper limit from Fuji Settings → Sound
bind("XF86AudioRaiseVolume",  function() hl.exec_cmd(string.format("wpctl set-volume -l %.2f @DEFAULT_AUDIO_SINK@ %d%%+", FUJI.volume_limit, FUJI.volume_step)) end, withDesc(repeatLocked, "Volume up"))
bind("XF86AudioLowerVolume",  function() hl.exec_cmd(string.format("wpctl set-volume @DEFAULT_AUDIO_SINK@ %d%%-", FUJI.volume_step)) end, withDesc(repeatLocked, "Volume down"))
bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"),     withDesc(repeatLocked, "Mute"))
bind("XF86AudioMicMute",      hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"),   withDesc(repeatLocked, "Mute microphone"))
bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"),                  withDesc(repeatLocked, "Brightness up"))
bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"),                  withDesc(repeatLocked, "Brightness down"))

-- Media keys → the shell's current player (built-in music player included); playerctl if the shell is down
local locked = { locked = true }
bind("XF86AudioNext",  hl.dsp.exec_cmd("qs ipc call media next || playerctl next"),       withDesc(locked, "Next track"))
bind("XF86AudioPause", hl.dsp.exec_cmd("qs ipc call media playPause || playerctl play-pause"), withDesc(locked, "Play / pause"))
bind("XF86AudioPlay",  hl.dsp.exec_cmd("qs ipc call media playPause || playerctl play-pause"), withDesc(locked, "Play / pause"))
bind("XF86AudioPrev",  hl.dsp.exec_cmd("qs ipc call media previous || playerctl previous"),   withDesc(locked, "Previous track"))


------------------------------------------------------------
-- LAYER RULES (Quickshell surfaces)
------------------------------------------------------------

-- Frosted glass behind the bar and popups; ignore_alpha keeps fully transparent areas clear
-- (0.5 for the launcher: its dimmed backdrop isn't blurred, which kept opening it smooth)
for ns, alpha in pairs({ bar = 0.3, panel = 0.3, menu = 0.3, launcher = 0.5, spotlight = 0.3, notifications = 0.3, dictation = 0.3 }) do
    hl.layer_rule({
        name         = "blur-" .. ns,
        match        = { namespace = ns },
        blur         = true,
        ignore_alpha = alpha,
    })
end

-- Launcher / Spotlight fade in; bar panels and right-click menus appear instantly (their cards
-- have their own quick fade, and a compositor animation on top made them feel laggy)
-- Menu and Spotlight animate themselves (quick fade + scale); a compositor fade on top made them slower
hl.layer_rule({ name = "instant-launcher",  match = { namespace = "launcher" },  no_anim = true })
hl.layer_rule({ name = "instant-spotlight", match = { namespace = "spotlight" }, no_anim = true })
hl.layer_rule({ name = "instant-panel",  match = { namespace = "panel" },     no_anim = true })
hl.layer_rule({ name = "instant-menu",   match = { namespace = "menu" },      no_anim = true })
-- Screenshot selection (slurp) and screen freeze (hyprpicker): no fade, or the fading selection
-- ends up tinted in the picture
hl.layer_rule({ name = "instant-selection", match = { namespace = "selection" },  no_anim = true })
hl.layer_rule({ name = "instant-freeze",    match = { namespace = "hyprpicker" }, no_anim = true })


------------------------------------------------------------
-- WINDOW RULES
------------------------------------------------------------

-- Включить/выключить: suppressMaximizeRule:set_enabled(false)
local suppressMaximizeRule = hl.window_rule({
    name           = "suppress-maximize-events",
    match          = { class = ".*" },
    suppress_event = "maximize",
})

hl.window_rule({
    name     = "fix-xwayland-drags",
    match    = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
    no_focus = true,
})

hl.window_rule({
    name   = "fuji-settings",
    match  = { title = "^Fuji Settings$" },
    float  = true,
    size   = "1100 820",
    center = true,
})

-- Dialogs always float, centered: file pickers ("Choose a profile picture", Open / Save as…),
-- the system file dialog (portal), kdialog / zenity, and any window an app opens as a modal dialog
hl.window_rule({
    name   = "fuji-dialogs-class",
    match  = { class = "^(kdialog|org\\.kde\\.kdialog|zenity|xdg-desktop-portal-gtk|xdg-desktop-portal-kde|org\\.freedesktop\\.impl\\.portal\\.desktop\\.kde|org\\.kde\\.polkit-kde-authentication-agent-1|hyprpolkitagent|gcr-prompter|org\\.gnome\\.Nautilus\\.FileChooser)$" },
    float  = true,
    center = true,
})
hl.window_rule({
    name   = "fuji-dialogs-title",
    match  = { title = "^(Open|Open File|Open Files|Open Folder|Save|Save As|Save File|Choose|Select|Pick|Export|Import|Upload|File Upload|Enter name of file|Authentication Required|Unlock).*" },
    float  = true,
    center = true,
})
hl.window_rule({
    name   = "fuji-dialogs-modal",
    match  = { modal = true },
    float  = true,
    center = true,
})

-- Screenshot editor (the notification's "Edit" button): floats, centered
hl.window_rule({
    name   = "fuji-satty",
    match  = { class = "^(com\\.gabm\\.satty|satty)$" },
    float  = true,
    center = true,
})

-- "Open ff in a terminal" (Fuji Settings → About): a floating terminal, wide enough for logo + info
hl.window_rule({
    name   = "fuji-ff",
    match  = { class = "^fuji-ff$" },
    float  = true,
    size   = "1080 620",
    center = true,
})

hl.window_rule({
    name   = "system-monitor",
    match  = { title = "^System monitor$" },
    float  = true,
    size   = "1120 840",
    center = true,
})

hl.window_rule({
    name  = "move-hyprland-run",
    match = { class = "hyprland-run" },
    move  = "20 monitor_h-120",
    float = true,
})

-- Hyprland re-checks what's under the pointer only when the mouse moves. Quickshell calls this
-- after a panel or menu opens/closes, so the very next click (without moving) hits the right thing.
function refreshPointer()
    local p = hl.get_cursor_pos()
    if p then
        hl.dispatch(hl.dsp.cursor.move({ x = p.x, y = p.y }))
    end
end

-- SUPER + SHIFT + T: newly opened windows float by default (toggle)
local floatModeRule = hl.window_rule({
    name    = "float-mode",
    match   = { class = ".*" },
    float   = true,
    enabled = false,
})

-- Floating mode (Super+Shift+T). On: every tiled window becomes floating right where it is (same
-- position and size) and new windows open floating. Off: all of them go back to tiling.
-- Global so the bar's "Floating" chip can call it: hyprctl eval 'toggleFloatMode()'
local floatedByMode = {} -- address -> true: windows this mode made floating

local function floatInPlace(g)
    local sel = "address:" .. g.address
    hl.dispatch(hl.dsp.window.float({ action = "enable", window = sel }))
    hl.dispatch(hl.dsp.window.resize({ x = g.w, y = g.h, window = sel }))
    hl.dispatch(hl.dsp.window.move({ x = g.x, y = g.y, window = sel }))
    floatedByMode[g.address] = true
end

function toggleFloatMode()
    local on = not floatModeRule:is_enabled()
    floatModeRule:set_enabled(on)

    if on then
        -- Record every tiled window's place first: floating one makes the others grow into the gap
        local places = {}
        for _, w in ipairs(hl.get_windows({ floating = false })) do
            if w.mapped and w.fullscreen == 0 and w.workspace and not w.workspace.special then
                table.insert(places, { address = w.address, x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y })
            end
        end
        for _, g in ipairs(places) do
            floatInPlace(g)
        end
    else
        for addr in pairs(floatedByMode) do
            local sel = "address:" .. addr
            local w = hl.get_window(sel)
            if w and w.floating then
                hl.dispatch(hl.dsp.window.float({ action = "disable", window = sel }))
            end
        end
        floatedByMode = {}
    end

    hl.exec_cmd("qs ipc call modes setFloat " .. tostring(on)) -- bar indicator + Fuji's mode pill (ModeOsd.qml)
end

-- Windows opened while floating mode is on also go back to tiling when it's turned off
hl.on("window.open", function(w)
    if floatModeRule:is_enabled() and w and w.floating then
        floatedByMode[w.address] = true
    end
end)

bind(mainMod .. " + SHIFT + T", toggleFloatMode, { description = "Floating mode" })

-- SUPER + SHIFT + BACKSPACE: max mode (toggle). Tiled windows switch to the monocle layout, so
-- every window fills the screen (Alt+Tab to switch), with no gaps. Floating windows (also ones
-- opened while it's on) are stretched to the full screen and restored when it's turned off.
maxMode = false -- global: applyFuji() leaves the gaps alone while max mode is on
local maxSaved = {} -- address -> { x, y, w, h } before stretching

local barHeight = 28 -- keep in sync with hyprbars bar_height
local border    = 1  -- keep in sync with general.border_size

local function stretchFloating(w)
    local m = w.monitor
    if not m or w.fullscreen ~= 0 then return end
    local r   = m.reserved
    local sel = "address:" .. w.address
    maxSaved[w.address] = maxSaved[w.address] or { x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y }
    local mw, mh = m.width / m.scale, m.height / m.scale
    hl.dispatch(hl.dsp.window.resize({ x = mw - r.left - r.right - 2 * border,
                                       y = mh - r.top - r.bottom - barHeight - 2 * border, window = sel }))
    hl.dispatch(hl.dsp.window.move({ x = m.x + r.left + border, y = m.y + r.top + barHeight + border, window = sel }))
end

-- Global so the bar's "Max" chip can call it: hyprctl eval 'toggleMaxMode()'
function toggleMaxMode()
    maxMode = not maxMode

    if maxMode then
        -- Every window full size (one at a time; Super+Tab / Alt+Tab to switch), thin wallpaper frame
        hl.config({ general = { layout = "monocle", gaps_in = 0, gaps_out = 8 } })
        for _, w in ipairs(hl.get_windows({ floating = true })) do
            stretchFloating(w)
        end
    else
        hl.config({ general = { layout = "dwindle", gaps_in = FUJI.gaps_in, gaps_out = FUJI.gaps_out } })
        for addr, g in pairs(maxSaved) do
            local sel = "address:" .. addr
            local w = hl.get_window(sel)
            if w and w.floating then
                hl.dispatch(hl.dsp.window.resize({ x = g.w, y = g.h, window = sel }))
                hl.dispatch(hl.dsp.window.move({ x = g.x, y = g.y, window = sel }))
            end
        end
        maxSaved = {}
    end

    hl.exec_cmd("qs ipc call modes setMax " .. tostring(maxMode)) -- bar indicator + Fuji's mode pill (ModeOsd.qml)
end

bind(mainMod .. " + SHIFT + BACKSPACE", toggleMaxMode, { description = "Max mode" })

-- Super+Tab / Super+Shift+Tab: next / previous window on this workspace (handy in max mode and
-- floating mode). Hyprland's own cycle_next does nothing in this version, so it's done here:
-- windows in a stable order (by when they opened), focused and raised to the front.
function cycleWindows(step) -- global: also callable with hyprctl eval
    local ws = hl.get_active_workspace()
    if not ws then return end
    local wins = ws:get_windows()
    if #wins < 2 then return end
    table.sort(wins, function(a, b) return a.stable_id < b.stable_id end)
    local active = hl.get_active_window()
    local idx = 1
    for i, w in ipairs(wins) do
        if active and w.address == active.address then idx = i end
    end
    local target = wins[((idx - 1 + step) % #wins) + 1]
    local sel = "address:" .. target.address
    hl.dispatch(hl.dsp.focus({ window = sel }))
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = sel }))
end

bind(mainMod .. " + TAB",         function() cycleWindows(1) end, { description = "Next window" })
bind(mainMod .. " + SHIFT + TAB", function() cycleWindows(-1) end, { description = "Previous window" })

hl.on("window.open", function(w)
    if maxMode and w and w.floating then
        stretchFloating(w)
    end
end)


------------------------------------------------------------
-- YOUR OWN SHORTCUTS (Fuji Settings → Shortcuts → Add)
------------------------------------------------------------

for _, b in ipairs(FUJI.custom_binds or {}) do
    if b.keys and b.keys ~= "" and b.command and b.command ~= "" then
        local command = b.command
        rawBind(b.keys, function() hl.exec_cmd(command) end, { description = b.name ~= "" and b.name or command })
    end
end
