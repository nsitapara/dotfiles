-- Headless checks for the display profile menu; no live commands run.
local root = assert(arg[1], "Pass the repository path")
package.preload.colors = function() return { mauve=1, white=2, grey=3, bg1=4 } end
package.preload.settings = function() return { group_paddings = 5, font = { numbers = "Test", style_map = { Regular = "Regular", Semibold = "Semibold" } } } end
for _, profile in ipairs({"sketchybar", "sketchybar-docked"}) do
  local items, events, callbacks, commands = {}, {}, {}, {}
  sbar = {
    add = function(kind, name, props)
      if kind == "event" then return end
      local item = { name=name, props=props }
      function item:set(values)
        for k, v in pairs(values) do
          if type(v) == "table" and type(self.props[k]) == "table" then
            for kk, vv in pairs(v) do
              if k == "popup" and kk == "drawing" and vv == "toggle" then
                self.props[k][kk] = not self.props[k][kk]
              else self.props[k][kk] = vv end
            end
          else self.props[k] = v end
        end
      end
      function item:subscribe(names, callback)
        if type(names) == "string" then names = {names} end
        for _, event in ipairs(names) do events[name .. ":" .. event] = callback end
      end
      items[name] = item
      return item
    end,
    exec = function(command, callback)
      commands[#commands+1] = command
      if callback then callbacks[#callbacks+1] = callback end
    end,
  }
  dofile(root .. "/" .. profile .. "/.config/sketchybar/items/display_profile.lua")
  local menu = assert(items["display.profile"], "menu item exists")
  assert(menu.props.position == "right")
  assert(#callbacks == 1, "one status query at load")
  assert(menu.props.icon.string == "\u{100657}", "monitor icon")
  assert(items["display.profile.bracket"] and items["display.profile.padding"], "bordered pill and spacer like other widgets")
  callbacks[1]("docked laptop yabai\n") -- pinned docked, but only the laptop layout fit
  assert(menu.props.label.string == "2", menu.props.label.string)
  assert(menu.props.label.color == 3 and menu.props.icon.color == 3, "a pin that is not in effect shows grey")
  callbacks[1]("docked docked aerospace\n")
  assert(menu.props.label.color == 2 and menu.props.icon.color == 2, "a pin in effect is plain white")
  callbacks[1]("auto single aerospace\n") -- no pin yet: show the applied layout
  assert(menu.props.label.string == "1 A" and menu.props.label.color == 2, menu.props.label.string)
  callbacks[1]("laptop laptop yabai\n")
  assert(menu.props.label.string == "0")
  assert(items["display.profile.auto"] == nil, "no Auto row")
  local row = assert(items["display.profile.laptop"], "menu row exists")
  assert(row.props.position == "popup.display.profile")
  assert(row.props.label.color == 1, "active row highlighted")
  assert(items["display.profile.docked"].props.label.color == 2, "inactive row plain")
  events["display.profile:mouse.clicked"]()
  assert(menu.props.popup.drawing == true, "click opens the menu")
  -- SketchyBar closes popups itself when its bar hides for a native menu.
  menu.props.popup.drawing = false
  events["display.profile:mouse.clicked"]()
  assert(menu.props.popup.drawing == true, "first click reopens a popup hidden by SketchyBar")
  events["display.profile:mouse.exited.global"]()
  assert(menu.props.popup.drawing == false, "leaving the menu closes it")
  events["display.profile.bracket:mouse.clicked"]()
  assert(menu.props.popup.drawing == true, "the pill border opens the same menu")
  events["display.profile.laptop:mouse.clicked"]()
  assert(commands[#commands]:find('wm.sh" profile laptop', 1, true), commands[#commands])
  assert(menu.props.popup.drawing == false, "choosing a row closes the menu")
  assert(items["display.profile.manager_heading"].props.label.string == "Window manager")
  for _, manager in ipairs({"yabai", "aerospace"}) do
    assert(items["display.profile.manager." .. manager] == nil, "no manager switch rows")
  end
  events["display.profile.restart:mouse.clicked"]()
  assert(commands[#commands]:find('kickstart -k "gui/$(id -u)/local.dotfiles.yabai"', 1, true), commands[#commands])
  assert(commands[#commands]:find('pgrep -x AeroSpace', 1, true), "restart restarts AeroSpace when it runs")
  assert(commands[#commands]:find('wm.sh" quit && "$HOME/dotfiles/wm.sh" use aerospace --temporary', 1, true), commands[#commands])
  assert(not commands[#commands]:find('use yabai', 1, true), "restart never switches a running AeroSpace to yabai")
  assert(commands[#commands]:find('default status', 1, true), "after a quit, restart starts the saved login manager")
  assert(menu.props.popup.drawing == false, "restart closes the menu")
  events["display.profile.quit:mouse.clicked"]()
  assert(commands[#commands]:find('wm.sh" quit', 1, true))
end
print("Display profile menu checks passed for both profiles")
