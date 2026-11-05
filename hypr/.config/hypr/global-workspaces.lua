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

-- Install before Omarchy loads its defaults, so their existing shortcuts use
-- these dispatchers without registering the per-monitor reconciliation hooks.
o.workspaces = workspaces
package.loaded["default.hypr.monitor-workspaces"] = workspaces

return workspaces
