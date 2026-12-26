-- Omarchy's defaults with the overrides from ../hypr/looknfeel.lua applied.

-- catppuccin-dark, from extensions/themes.txt.
local active_border = { colors = { "rgba(89b4faee)", "rgba(f5c2e7ee)" }, angle = 25 }
local inactive_border = "rgba(595959aa)"

hl.config({
  general = {
    -- Neighbours add up, so windows sit 4 apart like every other gap.
    gaps_in = 2,
    -- No gap on top, so the bar pills sit centered between the screen edge and the windows.
    gaps_out = { top = 0, right = 4, bottom = 4, left = 4 },
    border_size = 2,
    col = { active_border = active_border, inactive_border = inactive_border },
    resize_on_border = true,
    extend_border_grab_area = 8,
    layout = "dwindle",
  },
  decoration = {
    rounding = 8,
    shadow = { enabled = false },
    -- Omarchy's Glassy bar blur (default/hypr/glass.lua). It shows behind terminals and
    -- the Noctalia surfaces in windows.lua.
    blur = {
      enabled = true,
      size = 4,
      passes = 2,
      xray = false,
      contrast = 1.0,
      brightness = 0.75,
      noise = 0.01,
      vibrancy = 0.35,
      vibrancy_darkness = 0.35,
      popups = true,
    },
  },
  group = {
    col = { border_active = active_border, border_inactive = inactive_border },
    groupbar = {
      font_size = 12,
      height = 22,
      gaps_in = 5,
      gaps_out = 0,
      indicator_height = 1,
      gradients = true,
      gradient_rounding = 0,
      text_color = "rgb(ffffff)",
      col = { active = "rgba(00000040)", inactive = "rgba(00000020)" },
    },
  },
  dwindle = { preserve_split = true, force_split = 2 },
  scrolling = { column_width = 0.49 },
  misc = {
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    focus_on_activate = true,
    on_focus_under_fullscreen = 1,
    initial_workspace_tracking = 0,
    allow_session_lock_restore = true,
    key_press_enables_dpms = true,
    mouse_move_enables_dpms = true,
    vrr = 0,
  },
  cursor = { hide_on_key_press = true, warp_on_change_workspace = 1 },
  render = { cm_auto_hdr = 0 },
  binds = { hide_special_on_workspace_change = true },
})

hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1 } } })
hl.curve("quick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } })

hl.animation({ leaf = "global", enabled = true, speed = 8, bezier = "default" })
hl.animation({ leaf = "border", enabled = true, speed = 4.31, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows", enabled = true, speed = 3.03, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 3.28, bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.19, bezier = "linear", style = "popin 87%" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 1.38, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.17, bezier = "almostLinear" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.42, bezier = "quick" })
hl.animation({ leaf = "fadeSwitch", enabled = false })
hl.animation({ leaf = "layersIn", enabled = true, speed = 3.2, bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.2, bezier = "linear", style = "fade" })
hl.animation({ leaf = "workspaces", enabled = false })
