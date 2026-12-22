local colors = require("colors")
local settings = require("settings")

local spaces = {}
local space_brackets = {}
local space_icon_slots = {} -- native macOS app-icon image items, per workspace
local space_trails = {}     -- trailing pad so the last icon isn't flush to the edge

-- Same shared policy as yabai: external odds/evens, plus laptop 7-9 when
-- both externals are connected. Match physical IDs instead of fixed bar indices.
local workspace_to_display = require("items.workspace_layout")()
local WORKSPACE_COUNT = workspace_to_display[9] and 9 or 6

-- App icons are native macOS images (background.image = "app.<name>"). Unlike a
-- text label, an image does NOT auto-size its item, so each icon needs an
-- explicit box width >= the rendered icon (scale * native) or the images
-- overflow and overlap. One constant size for all states keeps spacing stable.
local SLOTS_PER_SPACE = 5
local ICON_SCALE = 0.7
local ICON_CELL = 29 -- box width per icon; with 0 padding this alone sets icon spacing
local PILL_HEIGHT = 30 -- resting pill height
local PILL_HEIGHT_FOCUSED = 36 -- focused pill grows taller so it stands out (bar is 40)
local PILL_RADIUS = 9
local PILL_RADIUS_FOCUSED = 11
local NUMBER_SIZE = 14.0
local NUMBER_SIZE_FOCUSED = 18.0 -- focused workspace number grows with the pill

for i = 1, WORKSPACE_COUNT, 1 do
  -- Space item carries the workspace number; the bracket below is the visible
  -- pill (so the highlight wraps the number AND the icons as one element).
  local space = sbar.add("item", "space." .. i, {
    display = workspace_to_display[i],
    icon = {
      font = { family = settings.font.numbers, size = 14.0 },
      string = i,
      padding_left = 10,
      padding_right = 5,
      color = colors.white,
      highlight_color = colors.mauve,
    },
    label = { drawing = false },
    background = { color = colors.transparent, border_width = 0 },
    padding_left = 2,
    padding_right = 2,
    popup = { background = { border_width = 5, border_color = colors.black } }
  })
  spaces[i] = space

  -- one fixed-width image slot per app (drawn on demand)
  local slots = {}
  local bracket_members = { space.name }
  for s = 1, SLOTS_PER_SPACE do
    local slot = sbar.add("item", "space." .. i .. ".icon." .. s, {
      position = "left",
      display = workspace_to_display[i],
      drawing = false,
      width = ICON_CELL,
      padding_left = 0,  -- explicit: don't inherit the global 5/5 item padding
      padding_right = 0, -- so ICON_CELL is the ONLY thing setting icon spacing
      icon = { drawing = false },
      -- Corner F (floating) or M (minimized), as the yabai bar drew them. A label
      -- background would span the whole slot, so a shadow keeps it readable.
      label = {
        drawing = false, string = "F", width = ICON_CELL, align = "right",
        font = "SF Pro:Heavy:10.0", color = colors.yellow,
        y_offset = -7, padding_left = 0, padding_right = 1,
        shadow = { drawing = true, color = colors.black, distance = 1, angle = 270 },
      },
      background = {
        drawing = true,
        color = colors.transparent,
        border_width = 0,
        height = 24,
        image = { scale = ICON_SCALE, corner_radius = 5, drawing = true },
      },
    })
    slots[s] = slot
    bracket_members[#bracket_members + 1] = slot.name
  end
  space_icon_slots[i] = slots

  -- trailing pad so the last icon isn't flush against the pill's right edge
  -- (kept small so the right gap matches the spacing between icons)
  local trail = sbar.add("item", "space." .. i .. ".trail", {
    position = "left",
    display = workspace_to_display[i],
    drawing = false,
    width = 4,
    padding_left = 0,
    padding_right = 0,
    icon = { drawing = false },
    label = { drawing = false },
    background = { drawing = false },
  })
  space_trails[i] = trail
  bracket_members[#bracket_members + 1] = trail.name

  -- The bracket IS the pill: fill + border + focus highlight. Matches the
  -- right-side widget pills (default.lua): bg1 fill + soft bg2 2px border.
  local space_bracket = sbar.add("bracket", "space.bracket." .. i, bracket_members, {
    display = workspace_to_display[i],
    background = {
      color = colors.bg1,
      border_color = colors.bg2,
      border_width = 2,
      height = PILL_HEIGHT,
      corner_radius = PILL_RADIUS,
    }
  })
  space_brackets[i] = space_bracket

  -- Padding space between pills
  sbar.add("item", "space.padding." .. i, {
    display = workspace_to_display[i],
    script = "",
    width = settings.group_paddings,
  })

  local space_popup = sbar.add("item", {
    position = "popup." .. space.name,
    padding_left = 5,
    padding_right = 0,
    background = { drawing = true, image = { corner_radius = 9, scale = 0.2 } }
  })

  -- Click anywhere on the pill (number or any icon) acts on the space
  local function on_click(env)
    if env.BUTTON == "other" then
      space_popup:set({ background = { image = "space." .. env.SID } })
      space:set({ popup = { drawing = "toggle" } })
    elseif env.BUTTON == "right" then
      sbar.exec("aerospace workspace " .. i .. " && aerospace close-all-windows-but-current")
    else
      sbar.exec("aerospace workspace " .. i)
    end
  end
  space:subscribe("mouse.clicked", on_click)
  for _, slot in ipairs(slots) do
    slot:subscribe("mouse.clicked", on_click)
  end

  space:subscribe("mouse.exited", function(_)
    space:set({ popup = { drawing = false } })
  end)
end

-- Highlight the focused workspace (number + pill); the focused pill grows
-- taller and the whole transition is animated so it visibly "pops" on switch.
local function set_focus(focused)
  sbar.animate("sin", 14, function()
    for i = 1, WORKSPACE_COUNT do
      local is_focused = (focused == i)
      if spaces[i] then
        spaces[i]:set({
          icon = {
            highlight = is_focused,
            font = { size = is_focused and NUMBER_SIZE_FOCUSED or NUMBER_SIZE },
          },
        })
      end
      if space_brackets[i] then
        space_brackets[i]:set({
          background = {
            color = is_focused and colors.bg2 or colors.bg1,
            border_color = is_focused and colors.mauve or colors.bg2,
            border_width = 2,
            height = is_focused and PILL_HEIGHT_FOCUSED or PILL_HEIGHT,
            corner_radius = is_focused and PILL_RADIUS_FOCUSED or PILL_RADIUS,
          }
        })
      end
    end
  end)
end

local workspace_handler = sbar.add("item", { drawing = false, updates = true })
workspace_handler:subscribe("aerospace_workspace_change", function(env)
  set_focus(tonumber(env.FOCUSED_WORKSPACE))
end)

-- seed the focus highlight on load (the event only fires on change)
sbar.exec("aerospace list-workspaces --focused", function(result)
  set_focus(tonumber(result))
end)

-- Show Chrome once per window; group other apps. Keep the existing icon cap.
-- One query covers every workspace. AeroSpace drops minimized windows, so
-- aerospace-place.py lists them for the bar as id|workspace|app|minimized.
local space_window_observer = sbar.add("item", { drawing = false, updates = true })
local ICONS_COMMAND = "aerospace list-windows --all --format '%{window-id}|%{workspace}|%{app-name}|%{window-layout}|%{window-is-fullscreen}' 2>/dev/null; "
  .. 'cat "$HOME/.local/state/dotfiles-wm/aerospace-minimized.txt" 2>/dev/null'
local function update_workspace_icons(delay)
  sbar.exec((delay or "") .. ICONS_COMMAND, function(result)
    if type(result) ~= "string" then return end
    local windows = {}
    for line in result:gmatch("[^\r\n]+") do
      -- Minimized windows come from the file, without the last field.
      local id, space, app, layout, fullscreen = line:match("^(%d+)|([^|]*)|([^|]*)|([^|]*)|?(.*)$")
      local index = tonumber(space)
      -- A hidden app (Cmd+H) is not on screen; the yabai bar left it out too.
      if id and index and app ~= "" and layout ~= "macos_native_window_of_hidden_app" then
        windows[#windows + 1] = { id = tonumber(id), space = index, app = app,
          -- Z: fullscreen (Cmd+F), which covers the workspace's other windows.
          badge = (layout == "minimized" and "M") or (fullscreen == "true" and "Z") or (layout == "floating" and "F") or nil }
      end
    end
    -- Window ids keep icon positions stable when focus or minimizing reorders the list.
    table.sort(windows, function(a, b) return a.id < b.id end)
    local by_space, seen = {}, {}
    for _, window in ipairs(windows) do
      local i = window.space
      by_space[i], seen[i] = by_space[i] or {}, seen[i] or {}
      local entry = window.app ~= "Google Chrome" and seen[i][window.app]
      if entry then
        -- A grouped icon keeps a badge only if all of that app's windows share it.
        if entry.badge ~= window.badge then entry.badge = nil end
      else
        entry = { app = window.app, badge = window.badge }
        seen[i][window.app] = entry
        table.insert(by_space[i], entry)
      end
    end
    for i = 1, WORKSPACE_COUNT do
      local slots = space_icon_slots[i]
      local idx = 0
      for _, entry in ipairs(by_space[i] or {}) do
        if idx < #slots then
          idx = idx + 1
          slots[idx]:set({ drawing = true, background = { image = "app." .. entry.app },
            label = { drawing = entry.badge ~= nil, string = entry.badge or "" } })
        end
      end
      for s = idx + 1, #slots do
        slots[s]:set({ drawing = false })
      end
      if space_trails[i] then
        space_trails[i]:set({ drawing = idx > 0 })
      end
      -- empty space: center the number; occupied: left-bias it so icons follow
      if spaces[i] then
        if idx == 0 then
          spaces[i]:set({ icon = { padding_left = 12, padding_right = 12 } })
        else
          spaces[i]:set({ icon = { padding_left = 10, padding_right = 5 } })
        end
      end
    end
  end)
end
-- Opening or closing a window does not change workspace, so the pills also
-- refresh when aerospace-poll.sh sees the window list change.
space_window_observer:subscribe({ "aerospace_workspace_change", "aerospace_windows_change" },
  function(env)
    -- After a switch, not during it: a query then can flip it back (see
    -- aerospace-retile.sh). The pills' highlight doesn't wait for this.
    update_workspace_icons(env.SENDER == "aerospace_workspace_change" and "sleep 0.5; " or nil)
  end)

-- workspace_to_display above is resolved once at load, so a display appearing or
-- disappearing (monitor hotplug, or Screen Sharing's virtual display) leaves
-- these pills pinned to a stale display index. The script diffs the monitor list
-- and only reloads when it really changed — see aerospace-monitor-sync.sh.
space_window_observer:subscribe("display_change", function(env)
  sbar.exec(os.getenv("HOME") .. "/dotfiles/aerospace-monitor-sync.sh")
end)

update_workspace_icons()
