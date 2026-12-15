-- Binding settings ----------------------------------------------------------

local columns = require("hypr.looknfeel")
local hyper = "CTRL + ALT + SUPER"

hl.config({
  binds = {
    movefocus_cycles_fullscreen = true,
    -- The default 300ms drops wheel ticks for volume and brightness.
    scroll_event_delay = 30,
  },
})

-- Mouse controls over the middle 80% of the Omarchy bar.
local function over_bar()
  local cursor = hl.get_cursor_pos()
  local monitor = hl.get_monitor_at_cursor()
  if not cursor or not monitor then return false end

  local width = monitor.width / monitor.scale
  local x = cursor.x - monitor.x
  local within_x = x >= width * 0.1 and x < width * 0.9
  local within_y = cursor.y - monitor.y < monitor.reserved.top
  return within_x and within_y
end

local function bar_action(key, description, command)
  o.bind(key, description .. " over Omarchy bar", function()
    if over_bar() then hl.exec_cmd(command) end
  end, { locked = true, non_consuming = true })
end

-- Either button can start the chord. Expire missed releases after one second.
local held = {}
local function chord_button(key, other)
  o.bind(key, "Switch audio output over Omarchy bar (with " .. other .. ")", function()
    if held[key] then held[key]:set_enabled(false) end
    held[key] = hl.timer(function() held[key] = nil end, { timeout = 1000, type = "oneshot" })
    if held[other] and over_bar() then hl.exec_cmd("omarchy-audio-output-switch") end
  end, { locked = true, non_consuming = true })
  hl.bind(key, function()
    if held[key] then held[key]:set_enabled(false) end
    held[key] = nil
  end, { release = true, transparent = true, ignore_mods = true, non_consuming = true, locked = true })
end

-- Workspace navigation ------------------------------------------------------

-- Keep one wheel flick from skipping several workspaces.
local workspace_scroll_cooling = false

local function scroll_workspace(direction)
  if workspace_scroll_cooling then return end
  workspace_scroll_cooling = true
  hl.timer(function() workspace_scroll_cooling = false end, { timeout = 300, type = "oneshot" })
  hl.dispatch(hl.dsp.focus({ workspace = direction }))
end

-- Display controls ----------------------------------------------------------

-- Show the target while the monitor applies it. DDC floors 0% to 1%.
local function brightness_step(key, description, target)
  local command = [[monitor=$(omarchy-hyprland-monitor-focused) || exit
    p=$(omarchy-brightness-display --monitor "$monitor") || exit
    [ "$p" -le 1 ] && p=0
    t=$(( ]] .. target .. [[ ))
    [ "$t" -ge 0 ] && [ "$t" -le 100 ] || exit
    omarchy-osd -i brightness -p "$t" &
    omarchy-brightness-display --monitor "$monitor" --no-osd "$t%"]]
  o.bind(hyper .. " + " .. key, description, command, { locked = true })
end

-- The LG ignores standard input switching (VCP 0x60), so use its private 0xF4: 0x90 = HDMI-1, 0xD0 = DP-1.
-- It also can't report the current input, so remember the last choice here.
local on_hdmi = false
local function toggle_input()
  on_hdmi = not on_hdmi
  local code = on_hdmi and "0x90" or "0xD0"
  hl.exec_cmd("ddcutil --sn 409NTHM0S137 --noverify --i2c-source-addr=0x50 setvcp 0xF4 " .. code)
end

-- Window focus --------------------------------------------------------------

-- Raising fullscreen alone leaves floating windows allowed above it.
local function raise_active()
  local active = hl.get_active_window()
  if not active then return end

  if active.fullscreen ~= 0 then
    for _, window in ipairs(active.workspace:get_windows()) do
      if window.floating and window.address ~= active.address and not window.pinned then
        hl.dispatch(hl.dsp.window.alter_zorder({ mode = "bottom", window = window }))
      end
    end
  end
  hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = active }))
end

-- Hyprland ranks the most recently focused window first.
local function focus_recent(accepts)
  local active = hl.get_active_window()
  local best
  for _, window in ipairs(hl.get_windows()) do
    if window.workspace and accepts(window.workspace)
      and (not active or window.address ~= active.address)
      and window.focus_history_id >= 0
      and (not best or window.focus_history_id < best.focus_history_id) then
      best = window
    end
  end
  if best then
    hl.dispatch(hl.dsp.focus({ window = "address:" .. best.address }))
    raise_active()
  end
end

-- Keybindings --------------------------------------------------------------

-- Launchers
hl.unbind("SUPER + W")
o.rebind("SUPER + I", "Browser", { omarchy = "browser" })
o.rebind("SUPER + SHIFT + N", "Browser (private)", { omarchy = "browser --private" })

o.rebind("ALT + SPACE", "omacast launcher", hl.dsp.global("omacast:toggle"))
o.rebind("SUPER + SPACE", "omacast launcher", hl.dsp.global("omacast:toggle"))
o.bind(hyper .. " + SPACE", "Omarchy menu", { menu = "root" })

hl.unbind("SUPER + ALT + SHIFT + F")
o.rebind("SUPER + E", "File manager", { omarchy = "files" })
o.rebind("SUPER + SHIFT + E", "File manager (cwd)", { omarchy = "files-cwd" })

-- System
o.bind(hyper .. " + L", "Lock system", "omarchy-system-lock")

-- Audio
o.bind(hyper .. " + A", "Switch audio output", "omarchy-audio-output-switch", { locked = true })
o.bind(hyper .. " + V", "Volume mixer", { panel = "omarchy.audio" })
bar_action("mouse_up", "Volume up", "omarchy-audio-output-volume raise")
bar_action("mouse_down", "Volume down", "omarchy-audio-output-volume lower")
chord_button("mouse:272", "mouse:273")
chord_button("mouse:273", "mouse:272")

-- Workspaces
o.rebind("SUPER + mouse_down", "Scroll active workspace forward", function() scroll_workspace("m+1") end)
o.rebind("SUPER + mouse_up", "Scroll active workspace backward", function() scroll_workspace("m-1") end)

-- Display
o.bind(hyper .. " + UP", "Brightness up", { brightness = "raise" }, { locked = true, repeating = true })
o.bind(hyper .. " + DOWN", "Brightness down", { brightness = "lower" }, { locked = true, repeating = true })
o.bind(hyper .. " + BACKSPACE", "Brightness 0%", "omarchy-brightness-display 0%", { locked = true })
brightness_step("RIGHT", "Brightness step up 10%", "(p / 10 + 1) * 10")
brightness_step("LEFT", "Brightness step down 10%", "((p + 9) / 10 - 1) * 10")
o.bind(hyper .. " + I", "Toggle monitor input DP-1/HDMI-1", toggle_input, { locked = true })

-- Focus
o.rebind("ALT + TAB", "Last window in active workspace", function()
  local workspace = hl.get_active_workspace()
  if not workspace then return end
  focus_recent(function(candidate) return candidate.id == workspace.id end)
end)
o.rebind("SUPER + TAB", "Last window outside special workspaces", function()
  focus_recent(function(workspace) return not workspace.special end)
end)

-- Layout
-- Swap columns, not windows: Omarchy's window swap makes each take the other's width.
o.rebind("SUPER + SHIFT + LEFT", "Move column left", hl.dsp.layout("swapcol l"))
o.rebind("SUPER + SHIFT + RIGHT", "Move column right", hl.dsp.layout("swapcol r"))
o.rebind("SUPER + SHIFT + F", "Toggle wide column", columns.toggle_wide)

o.rebind("SUPER + code:20", "Narrow column", columns.resize(-0.1, -100))
o.rebind("SUPER + code:21", "Widen column", columns.resize(0.1, 100))
o.rebind("SUPER + ALT + code:20", "Narrow column a little", columns.resize(-0.025, -25))
o.rebind("SUPER + ALT + code:21", "Widen column a little", columns.resize(0.025, 25))
o.rebind("SUPER + CTRL + code:20", "Narrow column a lot", columns.resize(-0.3, -300))
o.rebind("SUPER + CTRL + code:21", "Widen column a lot", columns.resize(0.3, 300))
