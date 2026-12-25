-- A small version of Omarchy's `o` helpers, without its commands.
o = {}

local scripts = os.getenv("HOME") .. "/.config/hypr/scripts/"

local function quote(value)
  return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

-- Shell command or dispatcher, with a description for the Super+K list.
function o.bind(keys, description, action, options)
  options = options or {}
  options.description = description
  if type(action) == "string" then
    action = hl.dsp.exec_cmd(action)
  end
  hl.bind(keys, action, options)
end

-- Noctalia command, see `noctalia msg --help`.
function o.shell(command)
  return "noctalia msg " .. command
end

-- Run the first installed command. Says so if none of them is.
function o.launch(...)
  local command = scripts .. "launch app"
  for _, candidate in ipairs({ ... }) do
    command = command .. " " .. quote(candidate)
  end
  return command
end

-- Focus the window whose class or title matches, or launch it.
function o.focus(pattern, ...)
  local _, prefix_end = o.launch():find("launch app", 1, true)
  return scripts .. "launch focus " .. quote(pattern) .. o.launch(...):sub(prefix_end + 1)
end

function o.webapp(url)
  return scripts .. "launch webapp " .. quote(url)
end

function o.tui(command)
  return scripts .. "launch tui " .. quote(command)
end

function o.script(name)
  return scripts .. name
end

function o.window(match, rule)
  rule.match = type(match) == "string" and { class = match } or match
  hl.window_rule(rule)
end
