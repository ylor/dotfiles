o.launch_on_start("hyprsunset")

o.exec_on_start("1password --silent")

-- Each app waits for the previous one's window, so workspace 1's columns land
-- terminal -> browser -> claude. 0.9 is SUPER+SHIFT+F's peeking width.
-- The second ghostty must be its own process: single-instance would hand the
-- window to the first one's PID, and the workspace rule follows the exec'd PID.
local startup = {
  { class = "com.mitchellh.ghostty", command = "[workspace 2 silent; no_initial_focus; suppress_event activate activatefocus] ghostty" },
  { class = "com.mitchellh.ghostty", command = "[workspace 1 silent; no_initial_focus; suppress_event activate activatefocus] ghostty --gtk-single-instance=false" },
  { class = "zen", command = "[workspace 1 silent; scrolling_width 0.9] zen-browser" },
  { class = "com.anthropic.Claude", command = "[workspace 1 silent; no_initial_focus] claude-desktop" },
}
local step = 0

local function launch_next()
  step = step + 1
  if startup[step] then hl.exec_cmd(startup[step].command) end
end

hl.on("hyprland.start", launch_next)
hl.on("window.open", function(window)
  local waiting = startup[step]
  if waiting and window.class == waiting.class then launch_next() end
end)

o.exec_on_start("gsettings set org.gnome.desktop.wm.preferences button-layout ''")
