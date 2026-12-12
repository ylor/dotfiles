o.launch_on_start("hyprsunset")

o.exec_on_start("1password --silent")

o.exec_on_start("gsettings set org.gnome.desktop.wm.preferences button-layout ''")

-- Each workspace starts its apps one at a time, each once a window has opened
-- on it, so they open as columns in this order however fast each app starts.
-- Workspaces start in parallel and don't wait on each other. Hyprland puts each
-- app on its workspace by the process it launched, so an app has to open its
-- window from that process.
local terminal = "ghostty"
local browser = "zen-browser"
local agents = { "claude-desktop", "opencode-desktop" }

local chains = {
    -- Its own process, so it doesn't open its window through another Ghostty.
    -- The agents are unpacked last, since only a final unpack expands fully.
    { workspace = 1, commands = { terminal .. " --gtk-single-instance=false", browser, table.unpack(agents) } },
    { workspace = 2, commands = { "little-arms" } },
}

-- Starts commands[step] and, once a window opens on the workspace or 3s pass
-- (so an app that never opens a window doesn't stall the rest), the next one.
-- The step is passed along rather than stored. Whichever comes first removes
-- the listener, which tells the other one the step is done. The timer is left
-- to run out: a oneshot timer is only freed once it fires, and a disabled one
-- never fires.
local function start(workspace, commands, step)
    local command = commands[step]
    if not command then return end
    hl.exec_cmd(command, { workspace = workspace .. " silent" })

    local opened
    local function advance()
        if not opened:is_active() then return end
        opened:remove()
        start(workspace, commands, step + 1)
    end
    opened = hl.on("window.open", function(window)
        if window.workspace and window.workspace.id == workspace then advance() end
    end)
    hl.timer(advance, { type = "oneshot", timeout = 3000 })
end

hl.on("hyprland.start", function()
    for _, chain in ipairs(chains) do
        start(chain.workspace, chain.commands, 1)
    end
end)
