-- The colours for dark and light. With theme = "auto", scripts/mirage.py looks
-- once at the wallpaper behind the island and leaves its answer in the cache.
local T = {}
local D, S, DIR, CACHE
local asked, checked = nil, nil

local LIGHT = {
  ink = {0.09, 0.11, 0.15}, on_accent = {1, 1, 1}, bad = {0.80, 0.20, 0.18},
  tint = {0.30, 0.38, 0.50}, cloud = {0.60, 0.68, 0.78}, sun = {0.95, 0.61, 0.08},
  rain = {0.10, 0.48, 0.85}, down = {0.10, 0.62, 0.30}, up = {0.85, 0.20, 0.18},
}
local DARK = {}

local function apply(mode)
  if mode == T.mode then return end
  T.mode = mode
  local light = mode == "light"
  for k, v in pairs(light and LIGHT or DARK) do D.P[k] = v end
  D.P.accent = light and S.light_accent or S.accent
  local b = light and S.light_background or S.background
  -- The body's gradient, then how strong the hairline and the shadow are.
  T.top = light and D.mix(b, {1, 1, 1}, 0.7) or {b[1] * 1.7, b[2] * 1.7, b[3] * 1.8}
  T.bottom = b
  T.edge, T.shadow = light and 0.14 or 0.10, light and 0.035 or 0.06
end

local function answer()
  local chunk = loadfile(CACHE .. "/theme.lua", "t", {})
  local ok, found = pcall(chunk or error)
  return ok and type(found) == "table" and found.mode == "light" and "light" or "dark"
end

function T.setup(draw, settings, dir, cache)
  D, S, DIR, CACHE = draw, settings, dir, cache .. "/wallpaper"
  for k in pairs(LIGHT) do DARK[k] = D.P[k] end
  apply(S.theme == "auto" and answer() or S.theme == "light" and "light" or "dark")
end

-- Asks once, when the window is there to be found, and watches ten seconds.
function T.update(now, title)
  if S.theme ~= "auto" or asked and now - asked > 10 then return end
  if not asked then
    asked, checked = now, now
    D.spawn("python3 " .. D.quote(DIR .. "/scripts/mirage.py") .. " theme --title " .. title ..
            " --cache " .. D.quote(CACHE))
  elseif now - checked >= 1 then
    checked = now
    apply(answer())
  end
end

return T
