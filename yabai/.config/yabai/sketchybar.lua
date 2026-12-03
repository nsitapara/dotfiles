-- Shared workspace renderer. Rift supplies its own queries and click handler.
local adapter = ...
local namespace = adapter and adapter.name or "yabai"
local colors = require("colors")
local settings = require("settings")
local pills = {}
local busy = false
local pending = false
local topology
local topology_stale = false -- keep the old mapping for instant renders until refreshed
local topology_epoch = 0
local retry_count, retry_token = 0, 0
local retry_delays = { 0.1, 0.25, 0.5 }
local last_snapshot
local removed_windows = {}
local window_epoch, settle_token = 0, 0
local focus_epoch = 0

-- sbar.exec runs in a launchd environment that may omit Homebrew.
local prefix = "export PATH=\"$PATH:/opt/homebrew/bin:/usr/local/bin\"; "
sbar.add("event", namespace .. "_windows_changed")
sbar.add("event", namespace .. "_mode_changed")
sbar.add("event", namespace .. "_space_focus")
sbar.add("event", namespace .. "_window_moved")

local mode = sbar.add("item", namespace .. ".mode", {
  position = "left", drawing = false, updates = true,
  icon = { drawing = false },
  label = { string = "", color = colors.mauve },
})
mode:subscribe(namespace .. "_mode_changed", function(env)
  local value = env.MODE or "default"
  mode:set({ drawing = value ~= "default" and value ~= "service", label = { string = value } })
end)

local function create_pill(index)
  local item = sbar.add("item", namespace .. ".space." .. index, {
    position = "left", drawing = false,
    icon = {
      font = { family = settings.font.numbers, size = 14.0 },
      padding_left = 10, padding_right = 10,
    },
    label = { drawing = false },
    background = { drawing = false },
    padding_left = 2, padding_right = 2,
  })
  local pill = { item = item, slots = {} }
  local members = { item.name }
  local function clicked()
    -- The index comes from yabai's numeric JSON, never from an app title.
    if adapter then
      adapter.click(pill.index, index)
    elseif pill.index then
      sbar.exec(prefix .. '/usr/bin/python3 "$HOME/.config/yabai/scripts/focus-space.py" ' .. pill.index)
    else
      sbar.exec(prefix .. '"$HOME/.config/yabai/scripts/ensure-spaces.sh" && sketchybar --trigger yabai_windows_changed')
    end
  end
  item:subscribe("mouse.clicked", clicked)
  for slot_index = 1, 5 do
    local slot = sbar.add("item", namespace .. ".space." .. index .. ".app." .. slot_index, {
      position = "left", drawing = false, width = 29,
      padding_left = 0, padding_right = 0,
      icon = { drawing = false },
      -- Corner F (floating) or M (minimized). A label background would span the
      -- whole slot and ignore y_offset, so a shadow keeps it readable instead.
      label = {
        drawing = false, string = "F", width = 29, align = "right",
        font = "SF Pro:Heavy:10.0", color = colors.yellow,
        y_offset = -7, padding_left = 0, padding_right = 1,
        shadow = { drawing = true, color = colors.black, distance = 1, angle = 270 },
      },
      background = {
        drawing = true, color = colors.transparent, border_width = 0, height = 24,
        image = { drawing = true, scale = 0.7, corner_radius = 5 },
      },
    })
    slot:subscribe("mouse.clicked", clicked)
    pill.slots[slot_index] = slot
    members[#members + 1] = slot.name
  end
  pill.trail = sbar.add("item", namespace .. ".space." .. index .. ".trail", {
    position = "left", drawing = false, width = 4,
    padding_left = 0, padding_right = 0,
    icon = { drawing = false }, label = { drawing = false },
    background = { drawing = false },
  })
  members[#members + 1] = pill.trail.name
  pill.bracket = sbar.add("bracket", namespace .. ".space." .. index .. ".bracket", members, {
    drawing = false,
    background = { color = colors.bg1, border_color = colors.bg2,
      border_width = 2, height = 30, corner_radius = 9 },
  })
  pill.padding = sbar.add("item", namespace .. ".space." .. index .. ".padding", {
    position = "left", drawing = false, width = settings.group_paddings,
    icon = { drawing = false }, label = { drawing = false },
    background = { drawing = false },
  })
  pills[index] = pill
  return pill
end

-- Reserve the workspace group before the rest of the theme adds its widgets.
-- Creating these only in the asynchronous query callback put them at the end.
for index = 1, 9 do create_pill(index) end

-- Remember the properties sent to each item, including nested image/style fields.
local rendered = {}
local function changed_properties(previous, values)
  local changed = {}
  for key, value in pairs(values) do
    if type(value) == "table" then
      if type(previous[key]) ~= "table" then previous[key] = {} end
      local nested = changed_properties(previous[key], value)
      if next(nested) then changed[key] = nested end
    elseif previous[key] ~= value then
      previous[key], changed[key] = value, value
    end
  end
  return changed
end
local function set_changed(item, values)
  rendered[item.name] = rendered[item.name] or {}
  local changed = changed_properties(rendered[item.name], values)
  if next(changed) then item:set(changed) end
end

local function render(spaces, windows, displays, bar_displays, layout)
  -- Join by CoreGraphics display ID. Yabai's arrangement order need not match
  -- SketchyBar's arrangement order, especially when the laptop lid opens.
  local arrangement_by_id, display_map = {}, {}
  for _, display in ipairs(bar_displays) do
    local id = display.DirectDisplayID or display.id
    if id then arrangement_by_id[id] = display["arrangement-id"] end
  end
  for _, display in ipairs(displays) do
    display_map[display.index] = arrangement_by_id[display.id]
  end
  local ordered = {}
  for _, display in ipairs(displays) do ordered[#ordered + 1] = display end
  table.sort(ordered, function(a, b)
    if a.frame.x == b.frame.x then return a.frame.y < b.frame.y end
    return a.frame.x < b.frame.x
  end)
  local planned = {}
  for _, screen in ipairs(layout or {}) do
    for _, workspace in ipairs(screen.workspaces or {}) do
      planned[workspace] = arrangement_by_id[screen.id]
    end
  end
  local apps_by_space, seen_apps, layouts = {}, {}, {}
  for _, space in ipairs(spaces) do layouts[space.index] = space.type end
  -- Query order can change with focus and minimization. Window IDs keep icon
  -- positions stable while retaining one icon per Chrome window.
  local ordered_windows = {}
  for index, window in ipairs(windows) do
    ordered_windows[#ordered_windows + 1] = { window = window, order = window.id or index }
  end
  table.sort(ordered_windows, function(a, b) return a.order < b.order end)
  for _, entry in ipairs(ordered_windows) do
    local window = entry.window
    local id, app = window.space, window.app
    apps_by_space[id] = apps_by_space[id] or {}
    seen_apps[id] = seen_apps[id] or {}
    -- Chrome gets one icon per window; other apps remain grouped. A grouped
    -- icon gets a badge only if all of that app's windows share the state.
    -- Chrome tooltips are AXHelpTag windows; Rift windows carry no role.
    local badge = window["is-minimized"] and "M" or window["is-floating"] and "F" or nil
    -- On a tiling Space, a tiled window with no tree node ("split-child" none;
    -- a lone root reports second_child) was closed by an app that keeps it
    -- alive, such as Spotify or LibreOffice. It is not on screen.
    local closed = not badge and window["split-child"] == "none" and layouts[id] ~= "float"
    if app and app ~= "" and not window["is-hidden"] and not closed
      and (window.role or "AXWindow") == "AXWindow" then
      local entry = app ~= "Google Chrome" and seen_apps[id][app]
      if entry then
        if entry.badge ~= badge then entry.badge = nil end
      else
        entry = { app = app, badge = badge }
        seen_apps[id][app] = entry
        table.insert(apps_by_space[id], entry)
      end
    end
  end
  local seen = {}
  for _, space in ipairs(spaces) do
    if not space["is-native-fullscreen"] and type(space.index) == "number" then
      local number = tonumber((space.label or ""):match("^ws([1-9])$"))
      local key = number or ("native" .. space.index)
      seen[key] = true
      local pill = pills[key] or create_pill(key)
      pill.index = space.index
      local display = display_map[space.display]
      local visible = display ~= nil
      local focused = space["has-focus"]
      local label = (space.label or ""):match("^ws([1-9])$") or ("D" .. space.index)
      local apps = apps_by_space[space.index] or {}
      set_changed(pill.item, { drawing = visible, display = display or "active", icon = {
        string = label,
        padding_left = #apps == 0 and 12 or 10,
        padding_right = #apps == 0 and 12 or 5,
      } })
      set_changed(pill.bracket, { drawing = visible, display = display or "active" })
      if not pill.present or pill.focused ~= focused then
        sbar.animate("sin", 6, function()
          set_changed(pill.item, { icon = { color = focused and colors.mauve or colors.white,
            font = { size = focused and 18.0 or 14.0 },
          } })
          set_changed(pill.bracket, { background = {
            color = focused and colors.bg2 or colors.bg1,
            border_color = focused and colors.mauve or colors.bg2,
            height = focused and 36 or 30, corner_radius = focused and 11 or 9,
          } })
        end)
      end
      pill.present, pill.focused = true, focused
      set_changed(pill.trail, { drawing = visible and #apps > 0, display = display or "active" })
      set_changed(pill.padding, { drawing = visible, display = display or "active" })
      for i, slot in ipairs(pill.slots) do
        local entry = apps[i]
        local app = entry and entry.app
        set_changed(slot, { drawing = visible and app ~= nil, display = display or "active",
          label = { drawing = entry ~= nil and entry.badge ~= nil, string = entry and entry.badge or "F",
            color = entry and entry.badge == "M" and colors.blue or colors.yellow },
          background = { image = app and ("app." .. app) or "" } })
      end
    end
  end
  for index, pill in pairs(pills) do
    if not seen[index] then
      -- Match AeroSpace's persistent workspace bar. Missing native Spaces
      -- are dimmed; clicking one retries automatic desktop setup.
      local target = type(index) == "number" and index <= 6 and ordered[(#ordered >= 2 and index % 2 == 0) and 2 or 1] or nil
      local display = planned[index]
      if not layout or #layout == 0 then display = target and display_map[target.index] end
      local visible = display ~= nil
      pill.index = nil
      pill.present = false
      set_changed(pill.item, { drawing = visible, display = display or "active", icon = {
        string = tostring(index), color = colors.grey or colors.white,
        font = { size = 14.0 }, padding_left = 12, padding_right = 12,
      } })
      set_changed(pill.bracket, { drawing = visible, display = display or "active", background = {
        color = colors.bg1, border_color = colors.bg2, height = 30, corner_radius = 9,
      } })
      set_changed(pill.trail, { drawing = false })
      set_changed(pill.padding, { drawing = visible, display = display or "active" })
      for _, slot in ipairs(pill.slots) do set_changed(slot, { drawing = false }) end
    end
  end
end

if adapter then
  adapter.start(render)
  return
end

local function remaining_windows(windows, prune)
  local remaining, seen = {}, {}
  for _, window in ipairs(windows) do
    if window.id then seen[window.id] = true end
    if not removed_windows[window.id] then remaining[#remaining + 1] = window end
  end
  if prune then
    for id in pairs(removed_windows) do
      if not seen[id] then removed_windows[id] = nil end
    end
  end
  return remaining
end

local update, keep_announced
local function labels_ready(spaces, layout)
  -- During daemon startup and profile changes, managed desktops temporarily
  -- lose their labels. Keep the previous frame until spaces.sh finishes;
  -- otherwise these desktops create duplicate D pills beside the fixed slots.
  for _, screen in ipairs(layout or {}) do
    local managed = {}
    for _, space in ipairs(spaces) do
      local label = space.label or ""
      if space.display == screen.index and not space["is-native-fullscreen"]
        and (label == "" or label:match("^ws[1-9]$")) then
        managed[#managed + 1] = space
      end
    end
    table.sort(managed, function(a, b) return a.index < b.index end)
    for i, workspace in ipairs(screen.workspaces or {}) do
      if managed[i] and managed[i].label ~= "ws" .. workspace then return false end
    end
  end
  return true
end

update = function()
  if busy then pending = true; return end
  busy = true
  retry_token = retry_token + 1
  local token = retry_token
  local epoch = topology_epoch
  local windows_at_start = window_epoch
  local focus_at_start = focus_epoch
  local refresh_topology = topology == nil or topology_stale
  -- Combine JSON once, and let SbarLua decode it. A failed query leaves the
  -- last complete frame visible instead of clearing the bar during a hotplug.
  local command = prefix .. [[
    spaces=$(yabai -m query --spaces index,label,display,type,is-visible,has-focus,is-native-fullscreen) &&
    windows=$(yabai -m query --windows id,pid,space,app,is-minimized,is-floating,is-hidden,split-child,role) &&
  ]]
  if refresh_topology then
    command = command .. [[
    displays=$(yabai -m query --displays id,index,frame) &&
    bar_displays=$(sketchybar --query displays) &&
    layout=$(cat "$HOME/.local/state/dotfiles-wm/display-layout.json" 2>/dev/null || echo '[]') &&
    jq -n --argjson spaces "$spaces" --argjson windows "$windows" \
      --argjson displays "$displays" --argjson bar_displays "$bar_displays" --argjson layout "$layout" \
      '{spaces:$spaces, windows:$windows, displays:$displays, bar_displays:$bar_displays, layout:$layout}'
  ]]
  else
    command = command .. [[
      printf '{"spaces":%s,"windows":%s}\n' "$spaces" "$windows"
    ]]
  end
  sbar.exec(command, function(result)
    local valid = false
    if epoch == topology_epoch and type(result) == "table"
      and type(result.spaces) == "table" and #result.spaces > 0
      and type(result.windows) == "table" then
      if refresh_topology and type(result.displays) == "table"
        and #result.displays > 0 and type(result.bar_displays) == "table"
        and #result.bar_displays > 0 then
        topology = { displays = result.displays, bar_displays = result.bar_displays,
          layout = result.layout }
        topology_stale = false
      end
      if topology and not topology_stale and labels_ready(result.spaces, topology.layout) then
        if focus_at_start == focus_epoch then
          keep_announced(result.spaces)
          local windows = remaining_windows(result.windows, windows_at_start == window_epoch)
          last_snapshot = { spaces = result.spaces, windows = windows }
          render(result.spaces, windows, topology.displays, topology.bar_displays, topology.layout)
        else
          pending = true -- the focus moved after this query began; ask again
        end
        valid = true
      end
    end
    busy = false
    if valid then retry_count = 0 end
    if pending then
      pending = false
      update()
    elseif not valid and retry_count < #retry_delays then
      retry_count = retry_count + 1
      sbar.delay(retry_delays[retry_count], function()
        -- A newer query supersedes this timer. There is no idle polling.
        if token == retry_token then update() end
      end)
    end
  end)
end
local observer = sbar.add("item", "yabai.observer", { drawing = false, updates = true })
local function requested_update()
  retry_count = 0
  update()
end
-- The WindowServer holds every yabai query for ~0.5 s while a Space slides in
-- or display 2 takes focus, so a pill driven by the query trails the screen.
-- SketchyBar's own events already say what changed: move the highlight on the
-- last frame at once and let the following query reconcile. A query that
-- started before the event would report the old focus, so its frame is dropped.
local function pin_focus(spaces, focused)
  for _, space in ipairs(spaces) do
    if space.display == focused.display then space["is-visible"] = space == focused end
    space["has-focus"] = space == focused
  end
end
local function show_focus(focused)
  pin_focus(last_snapshot.spaces, focused)
  focus_epoch = focus_epoch + 1
  render(last_snapshot.spaces, last_snapshot.windows,
    topology.displays, topology.bar_displays, topology.layout)
end
-- yabai_space_focus TARGET: focus-space.py names its target (label or index)
-- before it switches, so keyboard and click switches never wait for an event,
-- even across displays. yabai reports the old focus for a few hundred ms more,
-- so frames keep the announced focus until one agrees or the announcement expires.
local announced, announce_token = nil, 0
local function apply_space_focus(target)
  if not (topology and last_snapshot) then return end
  for _, space in ipairs(last_snapshot.spaces) do
    if space.label == tostring(target) or space.index == tonumber(target) then
      announced = space.index
      announce_token = announce_token + 1
      local token = announce_token
      sbar.delay(1.5, function() if token == announce_token then announced = nil end end)
      return show_focus(space)
    end
  end
end
keep_announced = function(spaces)
  for _, space in ipairs(spaces) do
    if announced and space.index == announced then
      if space["has-focus"] then announced = nil else pin_focus(spaces, space) end
    end
  end
end
-- space_change INFO: the active Mission Control index per display, decoded by
-- SbarLua into a table. The index that was not visible before is the new focus.
local function apply_space_change(info)
  if not (topology and last_snapshot and type(info) == "table") then return end
  local active = {}
  for _, index in pairs(info) do active[tonumber(index)] = true end
  for _, space in ipairs(last_snapshot.spaces) do
    if active[space.index] and not space["is-visible"] then return show_focus(space) end
  end
end
-- display_change INFO: the arrangement id of the display that took focus. Its
-- visible Space is the new focus. Hotplug also fires this; the topology refresh
-- that follows corrects any guess made from a stale mapping.
local function apply_display_change(info)
  if not (topology and last_snapshot) then return end
  local display_id
  for _, display in ipairs(topology.bar_displays) do
    if display["arrangement-id"] == tonumber(info) then display_id = display.DirectDisplayID or display.id end
  end
  local index
  for _, display in ipairs(topology.displays) do
    if display.id == display_id then index = display.index end
  end
  for _, space in ipairs(last_snapshot.spaces) do
    if space.display == index and space["is-visible"] then return show_focus(space) end
  end
end
observer:subscribe({ "space_change", "space_windows_change",
  "yabai_windows_changed" }, function(env)
  local event = env.EVENT or env.SENDER
  -- Pills show workspace focus and app membership, not per-window focus.
  -- Space/display changes already fire space_change / display_change.
  if event == "window_focused" then return end
  if event == "space_change" then apply_space_change(env.INFO) end
  local id, pid = tonumber(env.WINDOW_ID), tonumber(env.PROCESS_ID)
  if event == "window_created" and id then removed_windows[id] = nil end
  if event == "window_destroyed" and id then removed_windows[id] = true end
  if event == "application_terminated" and pid and last_snapshot then
    for _, window in ipairs(last_snapshot.windows) do
      if window.pid == pid and window.id then removed_windows[window.id] = true end
    end
  end
  if event == "window_destroyed" or event == "application_terminated"
    or event == "space_windows_change" then
    window_epoch = window_epoch + 1
    if topology and last_snapshot then
      last_snapshot.windows = remaining_windows(last_snapshot.windows, false)
      render(last_snapshot.spaces, last_snapshot.windows,
        topology.displays, topology.bar_displays, topology.layout)
    end
    -- CoreGraphics can list a closing window during its exit animation. Recheck
    -- once after the burst; never wait for the user to change Space or focus.
    settle_token = settle_token + 1
    local token = settle_token
    sbar.delay(0.12, function()
      if token == settle_token then requested_update() end
    end)
  end
  requested_update()
end)
observer:subscribe(namespace .. "_space_focus", function(env)
  apply_space_focus(env.TARGET)
  -- Asking at once can read the old state before the WindowServer starts
  -- holding queries; a little later the answer waits for the switch to land.
  sbar.delay(0.2, requested_update)
end)
-- yabai_window_moved WINDOW_ID SPACE: window.sh and wm-direction.py name the
-- window and its destination Space before yabai moves it, and focus follows.
-- yabai answers no query for 1-2 s after a cross-display move, so the icon
-- would otherwise trail the window by that long.
observer:subscribe(namespace .. "_window_moved", function(env)
  local id, target = tonumber(env.WINDOW_ID), tonumber(env.SPACE)
  if not (last_snapshot and id and target) then return end
  for _, window in ipairs(last_snapshot.windows) do
    if window.id == id then window.space = target end
  end
  apply_space_focus(target)
  sbar.delay(0.2, requested_update)
end)
observer:subscribe({ "display_change", "system_woke" }, function(env)
  if env.SENDER == "display_change" then apply_display_change(env.INFO) end
  topology_epoch = topology_epoch + 1
  topology_stale = true
  requested_update()
end)
update()
