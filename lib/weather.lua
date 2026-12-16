-- The weather view. scripts/mirage.py fetches from Open-Meteo and leaves
-- weather.lua in the cache; old data stays up until new data replaces it.
local W = {}
local D, S, DIR, CACHE
local data, tried, checked = nil, -1e9, -1e9

function W.setup(draw, settings, dir, cache) D, S, DIR, CACHE = draw, settings, dir, cache end

function W.update(now)
  if now - checked < 2 and now >= checked then return end
  checked = now
  local chunk = loadfile(CACHE .. "/weather.lua", "t", {})
  local ok, fresh = pcall(chunk or error)
  if ok and type(fresh) == "table" and fresh.current then data = fresh end
  local key = S.location .. "|" .. S.units .. "|" .. S.language
  local same = D.first_line(CACHE .. "/weather.key") == key
  if not same then data = nil end
  local stale = not data or now - (data.fetched or 0) > S.weather_minutes * 60
  if stale and now - tried > 300 then      -- also the wait after a failure
    tried = now
    if not same then os.remove(CACHE .. "/weather.lua") end
    local f = io.open(CACHE .. "/weather.key", "w")
    if f then f:write(key, "\n") f:close() end
    D.spawn("python3 " .. D.quote(DIR .. "/scripts/mirage.py") .. " weather --cache " .. D.quote(CACHE) ..
            " --location " .. D.quote(S.location) .. " --units " .. D.quote(S.units) ..
            " --language " .. S.language .. " --clock " .. D.quote(S.clock) .. (S.units == "imperial" and " --aqi us" or ""))
  end
end

local function degrees(v)
  return string.format("%d°", math.floor(v + 0.5))
end

-- For the pill: the current conditions and the temperature as text, or nil.
function W.current()
  if data then return data.current, degrees(data.current.temp) end
end

local function card(cr, row, glyph, name, value, heading)
  local x, y, w, h = 256, 20 + row * 66, 180, 60
  D.panel(cr, x, y, w, h, 14)
  D.icon(cr, glyph, x + 24, y + 30, 18)
  D.label(cr, name, x + 48, y + 23, {font = D.medium, size = 11.5, alpha = D.MUTED, width = w - 60, shrink = 0.8})
  local vw = D.label(cr, value, x + 48, y + 44, {font = D.semibold, size = 17})
  if heading then                          -- points the way the wind blows
    cairo_save(cr)
    cairo_translate(cr, x + 48 + vw + 15, y + 38)
    cairo_rotate(cr, math.rad(heading))
    D.source(cr, D.P.accent, 1)
    cairo_new_path(cr)
    cairo_move_to(cr, 0, -7)
    cairo_line_to(cr, 5, 5.5)
    cairo_line_to(cr, 0, 2.8)
    cairo_line_to(cr, -5, 5.5)
    cairo_close_path(cr)
    cairo_fill(cr)
    cairo_restore(cr)
  end
end

function W.draw(_, cr, _, now, t)
  local L = D.words
  if not data then
    local waiting = now - tried < 20
    D.label(cr, waiting and L.weather_waiting or L.weather_missing, 228, 112,
            {font = D.semibold, size = 16, align = 0.5})
    if not waiting then
      D.label(cr, L.weather_retry, 228, 134, {size = 12, alpha = D.MUTED, align = 0.5})
    end
    return
  end
  local c = data.current
  D.label(cr, data.place ~= "" and data.place or L.weather, 26, 44, {font = D.medium, size = 14, alpha = 0.75, width = 200})
  D.weather_icon(cr, c.kind, c.level, c.is_day == 1, 68, 112, 74, t, true)
  D.label(cr, degrees(c.temp), 118, 130, {font = D.semibold, size = 50})
  D.label(cr, L.conditions[c.code] or c.desc, 26, 190, {font = D.semibold, size = 16, width = 204, shrink = 0.8})
  local age = now - data.fetched
  if age > 3600 then
    D.label(cr, string.format(L.updated_hours, math.floor(age / 3600)), 26, 208, {size = 11, alpha = D.MUTED})
  end
  D.source(cr, D.P.ink, 0.10)
  cairo_rectangle(cr, 240, 30, 1, 172)
  cairo_fill(cr)
  card(cr, 0, 0xf72e, L.wind, string.format("%d %s", math.floor(c.wind + 0.5), data.units.wind), c.wind_dir + 180)
  card(cr, 1, 0xf2c9, L.feels_like, degrees(c.feels))
  card(cr, 2, 0xf043, L.humidity, string.format("%d%%", math.floor(c.humidity + 0.5)))
end

return W
