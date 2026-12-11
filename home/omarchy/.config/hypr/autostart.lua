o.launch_on_start("hyprsunset")

o.exec_on_start("1password --silent")

o.exec_on_start("gsettings set org.gnome.desktop.wm.preferences button-layout ''")

-- Start the apps one at a time, each once the previous one's window is up, so
-- they open as columns in this order however fast each app starts. Each window
-- is moved to its workspace by class, which also covers apps that hand off to
-- a child process.
local startup = {
  { command = "claude-desktop", class = "com.anthropic.Claude", workspace = 1 },
  { command = "zen-browser", class = "zen", workspace = 1 },
  { command = "ghostty", class = "com.mitchellh.ghostty", workspace = 1 },
  { command = "ghostty", class = "com.mitchellh.ghostty", workspace = 2 },
}

hl.on("hyprland.start", function()
  local step, subscription = 0, nil

  local function next_app()
    step = step + 1
    local app = startup[step]
    if not app then
      subscription:remove()
      return
    end
    hl.exec_cmd(app.command)
    -- Don't stall the rest if an app never opens a window.
    local this = step
    hl.timer(function()
      if step == this then next_app() end
    end, { type = "oneshot", timeout = 3000 })
  end

  subscription = hl.on("window.open", function(window)
    local app = startup[step]
    if not (app and window and window.class == app.class) then return end
    hl.dispatch(hl.dsp.window.move({
      workspace = tostring(app.workspace),
      follow = false,
      window = "address:" .. window.address,
    }))
    next_app()
  end)

  next_app()
end)
