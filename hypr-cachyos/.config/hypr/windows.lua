-- Omarchy's window rules for the apps used here, plus the ones Noctalia needs.

o.window(".*", { suppress_event = "maximize", opacity = "1 1" })
o.window({ class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false }, { no_focus = true })

-- Dialogs and small tools: float, centered.
local function dialog(match, size)
  o.window(match, { float = true, center = true, size = size })
end
dialog("^(org.omarchy.btop|xdg-desktop-portal-gtk|org.gnome.NautilusPreviewer)$", { 875, 600 })
dialog({ class = "^(org.gnome.Nautilus|org.kde.dolphin)$", title = "^(Open|Save|Choose|Moving|Copying|Extract|Compress|Properties|Configure).*" })
dialog({ title = "^(Authentication Required|Open File|File Upload.*|Save As|Winetricks.*|Protontricks.*)$" })
dialog("^(org.pulseaudio.pavucontrol|blueman-manager|nm-connection-editor|qt[56]ct|kvantummanager|nwg-look|hyprland-share-picker)$")
o.window("^(org.gnome.Calculator)$", { float = true })
o.window("^(.*swash)$", { float = true })
o.window("^(dev\\.)?(noctalia\\.Noctalia(\\.Settings)?)$", { float = true, size = { "monitor_w*0.70", "monitor_h*0.70" } })

-- Picture-in-picture, top right.
o.window({ title = "(Picture.?in.?[Pp]icture)" }, {
  float = true,
  pin = true,
  size = { 600, 338 },
  keep_aspect_ratio = true,
  border_size = 0,
  move = { "(monitor_w-window_w-40)", "(monitor_h*0.04)" },
})

-- Steam and games.
o.window("^steam$", { float = true, idle_inhibit = "fullscreen" })
o.window({ class = "^steam$", title = "^Steam$" }, { tile = true })
o.window({ class = "^steam$", title = "^Friends List$" }, { size = { 460, 800 } })
o.window("^steam_app_\\d+$", { float = true, idle_inhibit = "fullscreen" })
o.window({ content = "game" }, { idle_inhibit = "fullscreen" })
o.window("^steam_app_1174180$", { fullscreen = true })
-- Dota 2 on the LG monitor, regardless of the focused monitor. The mouse stays in it until
-- the focus moves with a key, such as Super+2 or Ctrl+Alt+Tab.
o.window("^dota2$", { monitor = "DP-1", confine_pointer = true })

hl.layer_rule({
  name = "noctalia",
  match = { namespace = "^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd|window-switcher)$" },
  no_anim = true,
  ignore_alpha = 0.3,
  blur = true,
  blur_popups = true,
})
