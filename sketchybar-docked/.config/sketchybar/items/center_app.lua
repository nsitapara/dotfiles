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

-- Chip after the name for a floating or fullscreen (Cmd+F) window, from yabai or
-- AeroSpace; hidden for tiled windows and when neither answers.
local center_float = sbar.add("item", "center_app.float", {
  position = "center",
  display = "active",
  drawing = false,
  -- Events reach a hidden item only with updates = true; the default
  -- (when_shown) left a hidden chip unable to show itself again.
  updates = true,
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

-- A generation counter, not a busy flag: a query whose callback never came back
-- (no output) left the flag set and froze the chip until the bar reloaded.
-- The trailing echo makes sure there is always output.
local float_generation, float_shown = 0, nil
local function update_float(env)
  float_generation = float_generation + 1
  local request = float_generation
  -- An app or workspace switch: ask AeroSpace afterwards, as a query during the
  -- switch can flip it back (see aerospace-retile.sh).
  local sender = env and env.SENDER
  local delay = (sender == "front_app_switched" or sender == "aerospace_workspace_change") and "sleep 0.5; " or ""
  sbar.exec('export PATH="$PATH:/opt/homebrew/bin"; if pgrep -xq yabai; then '
    .. 'yabai -m query --windows is-floating,has-fullscreen-zoom --window 2>/dev/null; '
    .. 'else ' .. delay .. 'aerospace list-windows --focused --format "%{window-layout} %{window-is-fullscreen}" 2>/dev/null; fi; echo .',
    function(result)
      if request ~= float_generation then return end
      local text = type(result) == "string" and result or ""
      local floating = text:match('"is%-floating"%s*:%s*true') ~= nil
        or text:match("^%s*floating%s") ~= nil
      local fullscreen = text:match('"has%-fullscreen%-zoom"%s*:%s*true') ~= nil
        or text:match("^%s*%S+ true%s") ~= nil
      local chip = (fullscreen and "full") or (floating and "float") or nil
      if chip ~= float_shown then
        float_shown = chip
        center_float:set(chip and { drawing = true, label = { string = chip },
          background = { color = fullscreen and colors.mauve or colors.yellow } } or { drawing = false })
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
