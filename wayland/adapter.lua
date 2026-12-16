-- Runs ../island.lua, unchanged, on Wayland: the few X11-only pieces it looks
-- up by name are replaced here before and after it loads.
local HERE = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."
local DIR = HERE:match("^(.+)/[^/]+$") or HERE .. "/.."
package.path = DIR .. "/?.lua;" .. package.path

local D = require "lib.draw"

-- The click region is set through X11, so that command is dropped. Conky gives
-- Lua no way to set one on Wayland.
local spawn = D.spawn
function D.spawn(command)
  if command:find("/scripts/mirage.py' input ", 1, true) then return end
  return spawn(command)
end

-- Stands in for lib/window.lua. Saving the position needs xdotool, which can't
-- see the pointer on Wayland and would save a wrong place, so Ctrl+left-click
-- does nothing. Ctrl+right-click quits with SIGKILL, as Conky 1.24.2 hangs on a
-- normal exit on Wayland.
package.loaded["lib.window"] = {handle_mouse = function(event)
  if event.type ~= "button_down" or not (event.mods and event.mods.control) then return false end
  if event.button == "right" then
    local pid = (D.first_line("/proc/self/stat") or ""):match("^%d+")
    if pid then os.execute("kill -9 " .. pid) end
  end
  return event.button == "left" or event.button == "right"
end}

-- Conky owns its surface, so island.lua gets that one and must not destroy it.
local frame = nil
local destroy = cairo_surface_destroy
function cairo_xlib_surface_create() return frame end
function cairo_surface_destroy(surface)
  if surface ~= frame then destroy(surface) end
end

dofile(DIR .. "/island.lua")

local draw = conky_island
function conky_island()
  frame = conky_surface()
  if frame then draw() end       -- there is none until the window is set up
  frame = nil
end

-- A touchpad sends many small scroll events; take one view per STEP seconds.
local STEP, scrolled_at = 0.15, -1
local mouse = conky_island_mouse
function conky_island_mouse(event)
  if event.type == "mouse_scroll" then
    local now = tonumber((D.first_line("/proc/uptime") or ""):match("^[%d%.]+")) or 0
    if now - scrolled_at < STEP then return true end
    scrolled_at = now
  end
  return mouse(event)
end
