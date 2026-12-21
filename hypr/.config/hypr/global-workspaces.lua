-- Keep global workspace numbers and the odd/even monitor rules in monitors.lua.
-- Omarchy's per-monitor workspace manager otherwise renumbers and moves them.
require("default.hypr.helpers")

local workspaces = {}

function workspaces.focus(workspace)
  return hl.dsp.focus({ workspace = tostring(workspace) })
end

function workspaces.move_window(workspace, follow)
  return hl.dsp.window.move({ workspace = tostring(workspace), follow = follow ~= false })
end

function workspaces.move_to_monitor(direction)
  return hl.dsp.workspace.move({ monitor = direction })
end

function workspaces.move_window_to_monitor(direction)
  return hl.dsp.window.move({ monitor = direction })
end

-- Omarchy's monitor panel (default/hypr/monitor-settings.lua) keys its saved
-- settings by each monitor's identity and asks the workspace manager for them.
-- Same naming as Omarchy's: the description, or the connector name without one,
-- with " #2", " #3" for monitors that report the same description.
function workspaces.identities()
  local monitors = {}
  for _, monitor in ipairs(hl.get_monitors()) do
    if not monitor.is_mirror then
      monitors[#monitors + 1] = monitor
    end
  end
  table.sort(monitors, function(left, right) return left.name < right.name end)

  local identities = {}
  local taken = {}
  for _, monitor in ipairs(monitors) do
    local description = monitor.description or ""
    local described = description ~= "" and description or monitor.name
    local identity = described
    local count = 1
    while taken[identity] do
      count = count + 1
      identity = described .. " #" .. count
    end
    identities[monitor.name] = identity
    taken[identity] = true
  end

  return identities
end

-- Install before Omarchy loads its defaults, so their existing shortcuts use
-- these dispatchers without registering the per-monitor reconciliation hooks.
o.workspaces = workspaces
package.loaded["default.hypr.monitor-workspaces"] = workspaces

return workspaces
