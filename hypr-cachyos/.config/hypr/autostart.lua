hl.on("hyprland.start", function()
  hl.exec_cmd("dbus-update-activation-environment --systemd --all")
  hl.exec_cmd("noctalia")
  hl.exec_cmd("uwsm app -- steam -silent") -- starts in the tray
  hl.exec_cmd("xhost +SI:localuser:root") -- CachyOS default: lets root GUI tools open windows
end)
