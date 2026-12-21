local colors = require("colors")
local settings = require("settings")

-- Center: focused app's native icon + name, grouped in one pill.
-- (position = "center" lays items out left-to-right in add order, so the icon
-- is added before the label to read [icon] [name].)

local center_icon = sbar.add("item", "center_app.icon", {
  position = "center",
  display = "active",
  icon = { drawing = false },
  label = { drawing = false },
  width = 26, -- background.image does NOT auto-size; pin a box so it can't overflow
  padding_left = 8,
  padding_right = 4,
  background = {
    color = colors.transparent,
    border_width = 0,
    image = { scale = 0.6, corner_radius = 5, drawing = true },
  },
  updates = true,
})

local center_label = sbar.add("item", "center_app.label", {
  position = "center",
  display = "active",
  icon = { drawing = false },
  label = {
    font = { style = settings.font.style_map["Black"], size = 12.0 },
    color = colors.white,
  },
  padding_left = 0,
  padding_right = 10,
  updates = true,
})

-- Floating-window chip after the name, from yabai or AeroSpace; hidden for
-- tiled windows and when neither answers.
local center_float = sbar.add("item", "center_app.float", {
  position = "center",
  display = "active",
  drawing = false,
  icon = { drawing = false },
  label = {
    string = "float",
    font = { style = settings.font.style_map["Bold"], size = 10.0 },
    color = colors.black,
    padding_left = 6,
    padding_right = 6,
  },
  background = { color = colors.yellow, corner_radius = 5, height = 18 },
  padding_left = -4,
  padding_right = 8,
})

-- the bracket IS the pill grouping icon + name. Matches the right-side widget
-- pills (default.lua): bg1 fill + soft bg2 2px border.
sbar.add("bracket", "center_app.bracket", { center_icon.name, center_label.name, center_float.name }, {
  background = {
    color = colors.bg1,
    border_color = colors.bg2,
    border_width = 2,
    height = 30,
    corner_radius = 9,
  },
})

-- The lock screen has no app bundle; skip it and repeats so no failed image
-- lookups get logged.
local shown
local function set_app(name)
  name = (name or ""):gsub("%s+$", "")
  if name == "" or name == shown or name == "SecurityAgentHelper" or name == "loginwindow" then return end
  shown = name
  center_icon:set({ background = { image = "app." .. name } })
  center_label:set({ label = { string = name } })
end

center_label:subscribe("front_app_switched", function(env)
  set_app(env.INFO)
end)

local float_busy, float_pending, float_shown = false, false, false
local function update_float()
  if float_busy then float_pending = true; return end
  float_busy = true
  sbar.exec('export PATH="$PATH:/opt/homebrew/bin"; if pgrep -xq yabai; then '
    .. 'yabai -m query --windows is-floating --window 2>/dev/null; '
    .. 'else aerospace list-windows --focused --format "%{window-layout}" 2>/dev/null; fi',
    function(window)
      local floating = (type(window) == "table" and window["is-floating"] == true)
        or (type(window) == "string" and window:match("^%s*floating") ~= nil)
      if floating ~= float_shown then
        float_shown = floating
        center_float:set({ drawing = floating })
      end
      float_busy = false
      if float_pending then
        float_pending = false
        update_float()
      end
    end)
end
-- The *_windows_change(d) events cover focus changes and float toggles.
center_float:subscribe({ "front_app_switched", "yabai_windows_changed", "aerospace_windows_change",
  "aerospace_workspace_change" }, update_float)
update_float()

-- Seed the current front app on load (the event only fires on change)
sbar.exec(
  "osascript -e 'tell application \"System Events\" to get name of first process whose frontmost is true'",
  function(result)
    set_app(result)
  end
)
