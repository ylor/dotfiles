o.launch_on_start("hyprsunset")
o.exec_on_start("1password --silent")
o.exec_on_start("gsettings set org.gnome.desktop.wm.preferences button-layout ''")

hl.on("hyprland.start", function()
  hl.dispatch(hl.dsp.focus({ workspace = "1" }))
  for _, command in ipairs({
    "ghostty --gtk-single-instance=false", -- Own process for workspace placement.
    "zen-browser",
    "claude-desktop",
    "opencode-desktop",
  }) do
    hl.exec_cmd(command, { workspace = "1 silent" })
  end
  hl.exec_cmd("little-arms", { workspace = "2 silent" })
end)
