-- lua tests/test_fullscreen_badge.lua <repo>: the bar tells fullscreen, floating and minimized apart.
local root = assert(arg[1], "Pass the repository path")
local any = setmetatable({}, { __index = function(t) return t end, __call = function() return "x" end })
package.preload.colors = function() return setmetatable({}, { __index = function(_, k) return k end }) end
package.preload.settings = function() return { font = { numbers = "f", text = "f", style_map = any }, icons = "" } end

local function load_item(profile, name)
  local items, execs = {}, {}
  sbar = setmetatable({
    add = function(_, id, props)
      local item = { name = id, props = props or {} }
      function item:set(values)
        for k, v in pairs(values) do
          if type(v) == "table" and type(self.props[k]) == "table" then
            for kk, vv in pairs(v) do self.props[k][kk] = vv end
          else self.props[k] = v end
        end
      end
      function item:subscribe() end
      items[id] = item
      return item
    end,
    exec = function(command, callback) execs[#execs + 1] = { command = command, callback = callback } end,
    animate = function(_, _, f) f() end,
  }, { __index = function() return function() end end })
  package.loaded["items.workspace_layout"] = function() return { 1, 1, 1, 1, 1, 1 } end
  dofile(root .. "/" .. profile .. "/.config/sketchybar/items/" .. name .. ".lua")
  local function answer(pattern, result)
    for _, e in ipairs(execs) do if e.command:find(pattern, 1, true) and e.callback then e.callback(result) end end
  end
  return items, answer
end

for _, profile in ipairs({ "sketchybar", "sketchybar-docked" }) do
  local items, answer = load_item(profile, "spaces")
  answer("list-windows --all", table.concat({
    "1|4|Slack|h_tiles|true", "2|4|Mail|h_tiles|false", "3|4|Clock|floating|false", "4|4|Notes|minimized" }, "\n") .. "\n")
  local badges = {}
  for _, item in pairs(items) do
    local image = item.props.background and item.props.background.image
    if item.props.drawing and type(image) == "string" then
      badges[image] = item.props.label.drawing and item.props.label.string or "none"
    end
  end
  for app, badge in pairs({ Slack = "Z", Mail = "none", Clock = "F", Notes = "M" }) do
    assert(badges["app." .. app] == badge, profile .. ": " .. app .. " shows " .. tostring(badges["app." .. app]) .. ", not " .. badge)
  end

  for result, expected in pairs({
    ["h_tiles true\n.\n"] = "full", ["floating false\n.\n"] = "float", ["h_tiles false\n.\n"] = false, [".\n"] = false,
    ['{"is-floating":false,"has-fullscreen-zoom":true}\n.\n'] = "full",
    ['{"is-floating":true,"has-fullscreen-zoom":false}\n.\n'] = "float",
  }) do
    local center, reply = load_item(profile, "center_app")
    reply("list-windows --focused", result)
    local chip = center["center_app.float"].props
    assert((chip.drawing and chip.label.string) == expected, profile .. ": chip for " .. result .. "is " .. tostring(chip.label.string))
  end
end
print("fullscreen badge: ok")
