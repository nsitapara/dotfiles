-- Omarchy's keys plus the personal ones from ../hypr/bindings.lua, on Noctalia.
-- Super+K lists them all.

local d = hl.dsp

-- ── Apps ───────────────────────────────────────────────────────────────────

o.bind("SUPER + RETURN", "Terminal", o.script("launch terminal"))
o.bind("SUPER + SHIFT + RETURN", "Browser", o.launch("google-chrome-stable", "chromium", "firefox"))
o.bind("SUPER + SHIFT + B", "Zen Browser", o.launch("zen-browser", "firefox"))
o.bind("SUPER + SHIFT + ALT + B", "Browser (private)",
  o.launch("google-chrome-stable --incognito", "chromium --incognito", "firefox --private-window"))
o.bind("SUPER + SHIFT + F", "File manager", o.launch("nautilus --new-window", "dolphin --new-window"))
o.bind("SUPER + SHIFT + G", "GitHub Desktop", o.focus("github desktop", "github-desktop"))
o.bind("SUPER + SHIFT + S", "Slack", o.launch("slack"))
o.bind("SUPER + SHIFT + N", "Nuvio", o.launch("/opt/nuvio-desktop/nuvio-desktop.AppImage"))
o.bind("SUPER + SHIFT + M", "Music", o.focus("spotify", "spotify", "spotify-launcher"))
o.bind("SUPER + SHIFT + D", "Docker", o.tui("lazydocker"))
o.bind("SUPER + SHIFT + T", "Activity", o.tui("btop"))
o.bind("SUPER + SHIFT + Q", "Calculator", o.launch("gnome-calculator"))
o.bind("XF86Calculator", "Calculator", o.launch("gnome-calculator"))

o.bind("SUPER + SHIFT + A", "ChatGPT", o.webapp("https://chatgpt.com"))
o.bind("SUPER + SHIFT + ALT + A", "Grok", o.webapp("https://grok.com"))
o.bind("SUPER + SHIFT + C", "Calendar", o.webapp("https://app.hey.com/calendar/weeks/"))
o.bind("SUPER + SHIFT + E", "Email", o.webapp("https://app.hey.com"))
o.bind("SUPER + SHIFT + Y", "YouTube", o.webapp("https://youtube.com/"))
o.bind("SUPER + SHIFT + ALT + G", "WhatsApp", o.webapp("https://web.whatsapp.com/"))
o.bind("SUPER + SHIFT + CTRL + G", "Google Messages", o.webapp("https://messages.google.com/web/conversations"))
o.bind("SUPER + SHIFT + X", "X", o.webapp("https://x.com/"))
o.bind("SUPER + SHIFT + ALT + X", "X Post", o.webapp("https://x.com/compose/post"))

-- ── Shell ──────────────────────────────────────────────────────────────────

-- Always on the LG. Noctalia opens it on the focused monitor, so focus that first.
local function launcher()
  -- Without moving the mouse there.
  local no_warps = hl.get_config("cursor.no_warps")
  hl.config({ cursor = { no_warps = true } })
  hl.dispatch(hl.dsp.focus({ monitor = "DP-1" }))
  hl.config({ cursor = { no_warps = no_warps } })
  hl.dispatch(hl.dsp.exec_cmd(o.shell("panel-toggle launcher")))
end
o.bind("SUPER + SPACE", "Launcher", launcher)
o.bind("SUPER + ALT + SPACE", "Apps", launcher)
o.bind("SUPER + CTRL + SPACE", "Control center", o.shell("panel-toggle control-center"))
o.bind("SUPER + CTRL + O", "Control center", o.shell("panel-toggle control-center"))
o.bind("CTRL + TAB", "Window switcher", o.shell("window-switcher"))
o.bind("SUPER + ESCAPE", "System menu", o.shell("panel-toggle session"))
o.bind("XF86PowerOff", "Power menu", o.shell("panel-toggle session"))
o.bind("SUPER + K", "Keybindings", o.script("keybindings"))
o.bind("SUPER + CTRL + L", "Lock system", o.shell("session lock"))
o.bind("SUPER + SHIFT + SPACE", "Toggle top bar", o.shell("bar-toggle"))
o.bind("SUPER + CTRL + W", "Background switcher", o.shell("panel-toggle wallpaper"))
o.bind("SUPER + CTRL + T", "Theme settings", o.shell("settings-toggle appearance"))
o.bind("SUPER + CTRL + E", "Emojis", o.shell("panel-toggle launcher /emo"))
o.bind("SUPER + CTRL + V", "Clipboard manager", o.shell("panel-toggle clipboard"))
o.bind("SUPER + CTRL + I", "Toggle staying awake", o.shell("caffeine-toggle"))
o.bind("SUPER + CTRL + A", "Audio", o.shell("panel-toggle control-center audio"))
o.bind("SUPER + CTRL + B", "Bluetooth", o.shell("panel-toggle control-center bluetooth"))
o.bind("SUPER + CTRL + D", "Display", o.shell("panel-toggle control-center monitor"))
o.bind("SUPER + CTRL + N", "Network", o.shell("panel-toggle control-center network"))
o.bind("SUPER + CTRL + P", "Power", o.shell("panel-toggle control-center power"))
o.bind("SUPER + CTRL + ALT + D", "Calendar", o.shell("panel-toggle control-center calendar"))
o.bind("SUPER + CTRL + ALT + W", "Weather", o.shell("panel-toggle control-center weather"))

o.bind("SUPER + comma", "Open last notification", o.shell("notification-invoke-latest"))
o.bind("SUPER + SHIFT + comma", "Dismiss all notifications", o.shell("notification-clear-active"))
o.bind("SUPER + SHIFT + ALT + comma", "Notification history", o.shell("panel-toggle control-center notifications"))
o.bind("SUPER + CTRL + ALT + comma", "Toggle silencing notifications", o.shell("notification-dnd-toggle"))

-- ── Screenshots ────────────────────────────────────────────────────────────

-- Print opens the editor; Shift+Alt+4 saves to Pictures and copies, like macOS.
o.bind("PRINT", "Screenshot", o.shell("screenshot-region"))
o.bind("SUPER + CTRL + ALT + C", "Screenshot", o.shell("screenshot-region"))
o.bind("SHIFT + ALT + 4", "Screenshot (region)", o.shell(
  "screenshot-region --save-to-file --copy-to-clipboard --no-pipe-to-command --directory \"$HOME/Pictures\""))
o.bind("SUPER + PRINT", "Color picker", "hyprpicker -a -n")

-- ── Clipboard ──────────────────────────────────────────────────────────────

-- Send with explicit mods to the focused surface. The down/up split works
-- around send_shortcut leaving keys stuck:
-- https://github.com/hyprwm/Hyprland/discussions/14099
local function send(mods, key)
  hl.dispatch(d.send_key_state({ mods = mods, key = key, state = "down" }))
  hl.timer(function()
    hl.dispatch(d.send_key_state({ mods = mods, key = key, state = "up" }))
  end, { timeout = 50, type = "oneshot" })
end

local terminals = { kitty = true, Alacritty = true, ["com.mitchellh.ghostty"] = true }

local function clipboard(key)
  return function()
    local window = hl.get_active_window()
    local class = window and window.class or ""
    local terminal = terminals[class] or class:match("^org%.omarchy%.")
    send(terminal and "CTRL SHIFT" or "CTRL", key)
  end
end

o.bind("SUPER + C", "Universal copy", clipboard("C"))
o.bind("SUPER + V", "Universal paste", clipboard("V"))
o.bind("SUPER + X", "Universal cut", function() send("CTRL", "X") end)
o.bind("SUPER + A", "Select all", function() send("CTRL", "A") end)

-- ── Windows ────────────────────────────────────────────────────────────────

o.bind("SUPER + W", "Close window", d.window.close())
o.bind("SUPER + Q", "Close window", d.window.close())
o.bind("CTRL + ALT + DELETE", "Close all windows", function()
  for _, window in ipairs(hl.get_windows()) do
    hl.dispatch(d.window.close({ window = window }))
  end
end)
o.bind("SUPER + J", "Toggle window split", d.layout("togglesplit"))
o.bind("SUPER + T", "Toggle window floating/tiling", d.window.float({ action = "toggle" }))
o.bind("SUPER + F", "Full screen", d.window.fullscreen({ mode = "fullscreen" }))
o.bind("SUPER + ALT + F", "Full width", d.window.fullscreen({ mode = "maximized" }))
o.bind("SUPER + CTRL + F", "Tiled full screen", function()
  local window = hl.get_active_window()
  if window then
    hl.dispatch(d.window.fullscreen_state({ internal = 0, client = window.fullscreen_client == 2 and 0 or 2 }))
  end
end)
o.bind("SUPER + O", "Pop window out (float & pin)", function()
  local window = hl.get_active_window()
  if not window then
    return
  end
  if window.pinned then
    hl.dispatch(d.window.pin({ window = window }))
    hl.dispatch(d.window.float({ window = window, action = "off" }))
  else
    hl.dispatch(d.window.float({ window = window, action = "on" }))
    hl.dispatch(d.window.resize({ window = window, x = 1300, y = 900 }))
    hl.dispatch(d.window.center({ window = window }))
    hl.dispatch(d.window.pin({ window = window }))
  end
end)
o.bind("SUPER + L", "Toggle workspace layout (tiling/scrolling)", function()
  local workspace = hl.get_active_workspace()
  if workspace and not workspace.special then
    local layout = workspace.tiled_layout == "scrolling" and "dwindle" or "scrolling"
    hl.workspace_rule({ workspace = tostring(workspace.id), layout = layout })
  end
end)

local gapless = false
o.bind("SUPER + SHIFT + BACKSPACE", "Toggle window gaps", function()
  gapless = not gapless
  hl.config({
    general = { gaps_in = gapless and 0 or 2, gaps_out = gapless and 0 or { top = 0, right = 4, bottom = 4, left = 4 }, border_size = gapless and 0 or 2 },
    decoration = { rounding = gapless and 0 or 8 },
  })
end)

for key, side in pairs({ LEFT = "left", RIGHT = "right", UP = "up", DOWN = "down" }) do
  local dir = side:sub(1, 1)
  o.bind("SUPER + " .. key, "Focus window " .. side, d.focus({ direction = dir }))
  o.bind("SUPER + SHIFT + " .. key, "Swap window " .. side, d.window.swap({ direction = dir }))
  o.bind("SUPER + SHIFT + CTRL + " .. key, "Move window to monitor " .. side, d.window.move({ monitor = dir }))
  o.bind("SUPER + SHIFT + ALT + " .. key, "Move workspace to monitor " .. side, d.workspace.move({ monitor = dir }))
  o.bind("SUPER + ALT + " .. key, "Move window to group " .. side, d.window.move({ into_group = dir }))
end

o.bind("ALT + TAB", "Focus on next window", d.window.cycle_next())
o.bind("ALT + TAB", "Reveal active window on top", d.window.bring_to_top())
o.bind("ALT + SHIFT + TAB", "Reveal active window on top", d.window.alter_zorder({ mode = "bottom" }))
o.bind("ALT + SHIFT + TAB", "Focus on previous window", d.window.cycle_next({ next = false }))
o.bind("CTRL + ALT + TAB", "Focus on next monitor", d.focus({ monitor = "+1" }))
o.bind("CTRL + ALT + SHIFT + TAB", "Focus on previous monitor", d.focus({ monitor = "-1" }))

-- Resize with - and =: normal, a little (Alt), a lot (Ctrl). Shift for height.
for mods, step in pairs({ ["SUPER"] = 100, ["SUPER + ALT"] = 25, ["SUPER + CTRL"] = 300 }) do
  o.bind(mods .. " + code:20", "Narrower by " .. step, d.window.resize({ x = -step, y = 0, relative = true }))
  o.bind(mods .. " + code:21", "Wider by " .. step, d.window.resize({ x = step, y = 0, relative = true }))
  o.bind(mods .. " + SHIFT + code:20", "Shorter by " .. step, d.window.resize({ x = 0, y = -step, relative = true }))
  o.bind(mods .. " + SHIFT + code:21", "Taller by " .. step, d.window.resize({ x = 0, y = step, relative = true }))
end

o.bind("SUPER + mouse:272", "Move window", d.window.drag(), { mouse = true })
o.bind("SUPER + mouse:273", "Resize window", d.window.resize(), { mouse = true })

o.bind("SUPER + G", "Toggle window grouping", d.group.toggle())
o.bind("SUPER + ALT + G", "Move window out of group", d.window.move({ out_of_group = true }))
o.bind("SUPER + ALT + TAB", "Next window in group", d.group.next())
o.bind("SUPER + ALT + SHIFT + TAB", "Previous window in group", d.group.prev())
o.bind("SUPER + CTRL + LEFT", "Previous window in group", d.group.prev())
o.bind("SUPER + CTRL + RIGHT", "Next window in group", d.group.next())
for index = 1, 5 do
  o.bind("SUPER + ALT + code:" .. index + 9, "Group window " .. index, d.group.active({ index = index }))
end

-- ── Workspaces ─────────────────────────────────────────────────────────────

-- Global numbers; monitors.lua puts odd ones on the LG and even ones on the ASUS.
for workspace = 1, 10 do
  local key, id = "code:" .. workspace + 9, tostring(workspace)
  o.bind("SUPER + " .. key, "Switch to workspace " .. id, d.focus({ workspace = id }))
  o.bind("SUPER + SHIFT + " .. key, "Move window to workspace " .. id, d.window.move({ workspace = id }))
  o.bind("SUPER + SHIFT + ALT + " .. key, "Move window silently to workspace " .. id,
    d.window.move({ workspace = id, follow = false }))
end

o.bind("SUPER + TAB", "Next workspace", d.focus({ workspace = "m+1" }))
o.bind("SUPER + SHIFT + TAB", "Previous workspace", d.focus({ workspace = "m-1" }))
o.bind("SUPER + CTRL + TAB", "Former workspace", d.focus({ workspace = "previous_per_monitor" }))
o.bind("SUPER + mouse_down", "Next workspace", d.focus({ workspace = "m+1" }))
o.bind("SUPER + mouse_up", "Previous workspace", d.focus({ workspace = "m-1" }))
o.bind("SUPER + S", "Toggle scratchpad", d.workspace.toggle_special("scratchpad"))
o.bind("SUPER + ALT + S", "Move window to scratchpad", d.window.move({ workspace = "special:scratchpad", follow = false }))

-- ── Zoom ───────────────────────────────────────────────────────────────────

o.bind("SUPER + CTRL + Z", "Zoom in", function()
  hl.config({ cursor = { zoom_factor = (hl.get_config("cursor.zoom_factor") or 1) + 1 } })
end)
o.bind("SUPER + CTRL + ALT + Z", "Reset zoom", function()
  hl.config({ cursor = { zoom_factor = 1 } })
end)

-- ── Media keys ─────────────────────────────────────────────────────────────

local held = { locked = true, repeating = true }
local locked = { locked = true }
local function media(keys, description, command, options)
  o.bind(keys, description, o.shell(command), { locked = options.locked, repeating = options.repeating })
end

media("XF86AudioRaiseVolume", "Volume up", "volume-up", held)
media("XF86AudioLowerVolume", "Volume down", "volume-down", held)
media("ALT + XF86AudioRaiseVolume", "Volume up precise", "volume-up 1", held)
media("ALT + XF86AudioLowerVolume", "Volume down precise", "volume-down 1", held)
media("XF86AudioMute", "Mute", "volume-mute", locked)
media("XF86AudioMicMute", "Mute microphone", "mic-mute", locked)
media("XF86MonBrightnessUp", "Brightness up", "brightness-up", held)
media("XF86MonBrightnessDown", "Brightness down", "brightness-down", held)
media("XF86AudioPlay", "Play", "media toggle", locked)
media("XF86AudioPause", "Pause", "media toggle", locked)
media("XF86AudioNext", "Next track", "media next", locked)
media("XF86AudioPrev", "Previous track", "media previous", locked)
