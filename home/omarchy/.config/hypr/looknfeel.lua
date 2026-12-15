-- Appearance and window behavior --------------------------------------------

hl.config({
  general = {
    gaps_in = 2,
    gaps_out = 2,
    layout = "scrolling",
  },

  cursor = {
    warp_on_change_workspace = 0,
  },

  decoration = {
    rounding = 1,
    rounding_power = 4,
  },

  scrolling = {
    -- A lone column keeps its width (3:2, set below) instead of filling the screen.
    fullscreen_on_one_column = false,
  },

  misc = {
    -- A new window drops the fullscreen one out of fullscreen instead of
    -- taking fullscreen over from it (Omarchy's default, 1).
    on_focus_under_fullscreen = 2,
    -- Hyprland's default (Omarchy sets 0): an app's first window opens on the
    -- workspace it was launched from, even if you've switched away since.
    initial_workspace_tracking = 1,
  },

  render = {
    -- Omarchy now defaults this to 1. Scanout skips the edid colour transform,
    -- which oversaturates fullscreen games (WoW) on this setup.
    direct_scanout = 0,
  },
})

-- Little Arms has no background opacity of its own. Fade the whole window
-- like Omarchy's terminals, before the Glassy toggle overrides the opacity.
o.transparent_window("little-arms")

-- Scrolling layout: column sizing -------------------------------------------

-- Derive both automatic sizing and the wide shortcut's reset from the
-- current workspace. A 90% column reads back as 0.8999999762.
local function tiles(workspace)
  local count, wide = 0, false
  for _, window in ipairs(workspace:get_windows()) do
    if not window.floating then
      count = count + 1
      local column = window.layout and window.layout.column
      if column and column.width > 0.89 then wide = true end
    end
  end
  return count, wide
end

local function normal_width(workspace, count)
  if count == 1 then
    if workspace.special then return 1 end
    local monitor = hl.get_active_monitor()
    if monitor and monitor.width > 0 then
      return math.min(1.5 * monitor.height / monitor.width, 0.88)
    end
  elseif count == 2 then
    return 0.5
  end
  return hl.get_config("scrolling.column_width")
end

local function resize(width)
  hl.dispatch(hl.dsp.layout(string.format("colresize %.3f", width)))
end

-- Automatic sizing on window and workspace changes --------------------------

local function fit_columns(early)
  local active = hl.get_active_window()
  local workspace = hl.get_active_special_workspace() or hl.get_active_workspace()
  if not workspace or workspace.tiled_layout ~= "scrolling" then return end

  local count, wide = tiles(workspace)
  if workspace.special then
    if not early and count == 1 and active and not active.floating
      and active.workspace and active.workspace.id == workspace.id then
      resize(1)
    end
  elseif wide then
    return
  elseif early then
    -- Shrink before placing the third tile so the first peeks into view.
    if count == 3 then
      hl.dispatch(hl.dsp.layout("colresize all " .. normal_width(workspace, count)))
    end
  elseif count == 2 then
    hl.dispatch(hl.dsp.layout("fit visible"))
  elseif count == 1 then
    resize(normal_width(workspace, count))
  end
end

hl.on("window.open_early", function() fit_columns(true) end)
for _, event in ipairs({ "window.open", "window.destroy", "window.move_to_workspace", "workspace.active" }) do
  hl.on(event, function() fit_columns(false) end)
end

-- Manual resizing shortcuts -------------------------------------------------

local function toggle_wide()
  local active = hl.get_active_window()
  local column = active and active.layout and active.layout.column
  if not column or not active.workspace then return end
  local count = tiles(active.workspace)
  if active.workspace.special and count == 1 then return end
  resize(column.width > 0.89 and normal_width(active.workspace, count) or 0.9)
end

-- Omarchy's SUPER -/= resize the window, which in the scrolling layout freezes the
-- view and stops the column at the screen's right edge, so a column that doesn't
-- start at the left edge can't reach full width. colresize allows widths up to 1.0
-- and scrolls the view to fit. Other layouts keep Omarchy's pixel resize.
local function resize_column(fraction, pixels)
  return function()
    local active = hl.get_active_window()
    if active and active.layout and active.layout.column then
      hl.dispatch(hl.dsp.layout(string.format("colresize %+.3f", fraction)))
    else
      hl.dispatch(hl.dsp.window.resize({ x = pixels, y = 0, relative = true }))
    end
  end
end

return { toggle_wide = toggle_wide, resize = resize_column }
