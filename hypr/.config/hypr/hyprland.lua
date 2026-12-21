-- Learn how to configure Hyprland: https://wiki.hypr.land/Configuring/Start/

-- Omarchy's bootstrap keeps path setup out of this user config.
dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- Our dotfile directories are symlinks. A trailing slash makes Omarchy's find
-- follow directory symlinks while preserving its sorting and file exclusions.
local require_all = require("default.hypr.require_all")
local require_files = require_all.files
require_all.files = function(directory, ...)
  return require_files(directory .. "/", ...)
end

-- Disable all Omarchy default bindings. Add your own in hypr/bindings.lua.
-- omarchy_default_bindings = false
--
-- Or disable only bindings for Omarchy's preinstalled apps/web apps while
-- keeping core window-manager bindings:
-- omarchy_preinstalled_bindings = false

-- Load Omarchy defaults.
-- Keep the normal pointer at startup. Omarchy's temporary cursor theme triggers
-- a cursor-loading crash in Hyprland 0.56.2. Set this before its startup hook.
omarchy_startup_cursor_pending = false
require("hypr.global-workspaces")
require("default.hypr.omarchy")

-- Put your personal overrides in these files. They're loaded after Omarchy's
-- defaults so package updates can improve the defaults without rewriting your
-- ~/.config/hypr files.
require("hypr.monitors")
require("hypr.input")
require("hypr.bindings")
require("hypr.looknfeel")
require("hypr.autostart")

-- Toggle config flags dynamically.
require("default.hypr.toggles")

-- Fall back to Xcursor while Hyprland 0.56.2 crashes loading hyprcursor images.
-- Keep the crash workaround in the main config so it is tracked with dotfiles.
hl.config({ cursor = { enable_hyprcursor = false } })

-- Add any other personal Hyprland configuration below.
-- o.window("qemu", { workspace = "5" })

-- Launch Dota 2 on the LG monitor, regardless of the focused monitor.
o.window("^dota2$", { monitor = "DP-1" })
