hl.config({
  general = {
    gaps_in = 2,
    gaps_out = 2,
    layout = "scrolling",
  },
  misc = {
    -- A new window drops the fullscreen one out of fullscreen instead of
    -- taking fullscreen over from it (Omarchy's default, 1).
    on_focus_under_fullscreen = 2,
    -- Hyprland's default (Omarchy sets 0): an app's first window opens on the
    -- workspace it was launched from, even if you've switched away since.
    initial_workspace_tracking = 1,
  },
  scrolling = {
    -- A lone column keeps its width (3:2, set below) instead of filling the screen.
    fullscreen_on_one_column = false,
  },
  decoration = {
    rounding = 1,
    rounding_power = 4,
  },
  render = {
    -- Omarchy now defaults this to 1. Scanout skips the edid colour transform,
    -- which oversaturates fullscreen games (WoW) on this setup.
    direct_scanout = 0,
  },
})

-- Scrolling columns are Omarchy's column_width (just under half) so a third
-- window peeks in from the edge. With exactly two there is nothing to peek, so
-- they fill the screen instead. A lone column is sized to 3:2 and centred
-- (fullscreen_on_one_column is off), like dwindle's single_window_aspect_ratio.
-- A column the user widened to 0.9 or more is left alone.
local function tiled_count(workspace)
  local tiled = 0
  for _, window in ipairs(workspace:get_windows()) do
    if not window.floating then tiled = tiled + 1 end
  end
  return tiled
end

-- fullscreen_on_one_column is off for every scrolling workspace, special ones
-- included, so a lone window there (qconsole, scratchpad) is given the full
-- column it used to be drawn at. colresize acts on the focused window.
local function fill_lone_special()
  local active = hl.get_active_window()
  local workspace = active and active.workspace
  if not workspace or not workspace.special or active.floating then return false end
  if workspace.tiled_layout == "scrolling" and tiled_count(workspace) == 1 then
    hl.dispatch(hl.dsp.layout("colresize 1.0"))
  end
  return true
end

local function auto_sized_count()
  -- Special workspaces keep their own sizing (fill_lone_special).
  if hl.get_active_special_workspace() then return 0 end
  local active = hl.get_active_window()
  if active and active.workspace and active.workspace.special then return 0 end

  local workspace = hl.get_active_workspace()
  if not workspace or workspace.tiled_layout ~= "scrolling" then return 0 end

  local tiled = 0
  for _, window in ipairs(workspace:get_windows()) do
    if not window.floating then
      local column = window.layout and window.layout.column
      -- SUPER+SHIFT+F's peeking width (0.9, bindings.lua) counts as widened. Widths
      -- are 32-bit floats, so 0.9 reads back as 0.8999999762.
      if column and column.width > 0.89 then return 0 end
      tiled = tiled + 1
    end
  end
  return tiled
end

local LONE_ASPECT = 3 / 2

local function lone_width()
  local monitor = hl.get_active_monitor()
  if not monitor or monitor.width == 0 then return nil end
  return math.min(LONE_ASPECT * monitor.height / monitor.width, 0.88)
end

local function fit_columns()
  if fill_lone_special() then return end
  local count = auto_sized_count()
  if count == 2 then
    hl.dispatch(hl.dsp.layout("fit visible"))
  elseif count == 1 then
    local width = lone_width()
    if width then hl.dispatch(hl.dsp.layout(string.format("colresize %.3f", width))) end
  end
end

-- Shrink before the third column is placed so the view scrolls to show it with
-- the first column peeking in. A window that opens floating is undone by window.open.
-- The opening window is already counted here.
hl.on("window.open_early", function()
  if auto_sized_count() == 3 then
    hl.dispatch(hl.dsp.layout("colresize all " .. hl.get_config("scrolling.column_width")))
  end
end)
hl.on("window.open", fit_columns)
hl.on("window.destroy", fit_columns)
hl.on("window.move_to_workspace", fit_columns)
hl.on("workspace.active", fit_columns)
