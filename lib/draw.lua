-- Drawing: text, shapes and bars, plus Conky Mirage's weather icons.
require "cairo"
pcall(require, "cairo_xlib")

local D = {}
local floor, min, max, abs = math.floor, math.min, math.max, math.abs
local sin, cos, pi = math.sin, math.cos, math.pi
local TAU = 2 * pi

local P = {
  ink = {0.95, 0.96, 0.98}, accent = {0.31, 0.76, 0.97}, bad = {0.94, 0.36, 0.34},
  tint = {0.20, 0.27, 0.38}, cloud = {0.86, 0.90, 0.95}, sun = {1.00, 0.76, 0.30},
  rain = {0.35, 0.72, 1.00}, on_accent = {0.03, 0.08, 0.13},
  down = {0.30, 0.85, 0.45}, up = {0.97, 0.36, 0.34},          -- the network dots
}
D.P = P
D.STRONG, D.MUTED, D.FAINT = 0.97, 0.56, 0.30
D.font, D.medium, D.semibold = "Inter Tight", "Inter Tight Medium", "Inter Tight SemiBold"
D.icons = "Font Awesome 6 Free Solid"

function D.clamp(v, low, high) return max(low, min(high, v)) end
local function mixc(a, b, t)
  return {a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t}
end
local function source(cr, c, alpha) cairo_set_source_rgba(cr, c[1], c[2], c[3], alpha or 1) end
local font_options = nil

local function prepare(cr)
  if font_options == nil then
    font_options = cairo_font_options_create()
    cairo_font_options_set_antialias(font_options, CAIRO_ANTIALIAS_GRAY)
    cairo_font_options_set_hint_style(font_options, CAIRO_HINT_STYLE_SLIGHT)
    cairo_font_options_set_hint_metrics(font_options, CAIRO_HINT_METRICS_OFF)
  end
  cairo_set_font_options(cr, font_options)
  cairo_set_line_cap(cr, CAIRO_LINE_CAP_ROUND)
  cairo_set_line_join(cr, CAIRO_LINE_JOIN_ROUND)
end

local function face(cr, family, size)
  cairo_select_font_face(cr, family, CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_NORMAL)
  cairo_set_font_size(cr, size)
end

local extents = nil
local function advance(cr, text)
  extents = extents or cairo_text_extents_t:create()
  cairo_text_extents(cr, text, extents)
  return extents.x_advance
end

-- align: 0 left, 0.5 centre, 1 right. Returns the width drawn.
local function text(cr, s, x, y, align)
  local w = advance(cr, s)
  cairo_move_to(cr, x - w * (align or 0), y)
  cairo_show_text(cr, s)
  return w
end
local function squircle(cr, x, y, w, h, r)
  r = min(r * 1.35, w / 2, h / 2)
  local corners = {{x + w - r, y + r, 0}, {x + w - r, y + h - r, 90},
                   {x + r, y + h - r, 180}, {x + r, y + r, 270}}
  local e = 2 / 4.2
  cairo_new_path(cr)
  local first = true
  for _, c in ipairs(corners) do
    for i = 0, 14 do
      local a = math.rad(c[3] - 90 + 90 * i / 14)
      local ca, sa = cos(a), sin(a)
      local px = c[1] + r * (ca < 0 and -1 or 1) * abs(ca) ^ e
      local py = c[2] + r * (sa < 0 and -1 or 1) * abs(sa) ^ e
      if first then cairo_move_to(cr, px, py); first = false else cairo_line_to(cr, px, py) end
    end
  end
  cairo_close_path(cr)
end

-- A rounded bar along its longer side.
local function capsule(cr, x, y, w, h)
  cairo_new_path(cr)
  if w >= h then
    local r = h / 2
    cairo_arc(cr, x + w - r, y + r, r, -pi / 2, pi / 2)
    cairo_arc(cr, x + r, y + r, r, pi / 2, 3 * pi / 2)
  else
    local r = w / 2
    cairo_arc(cr, x + r, y + r, r, pi, TAU)
    cairo_arc(cr, x + r, y + h - r, r, 0, pi)
  end
  cairo_close_path(cr)
end

local function disc(cr, x, y, r)
  cairo_new_path(cr)
  cairo_arc(cr, x, y, r, 0, TAU)
end

local function glow(cr, x, y, r, c, alpha)
  local g = cairo_pattern_create_radial(x, y, 0, x, y, r)
  cairo_pattern_add_color_stop_rgba(g, 0, c[1], c[2], c[3], alpha)
  cairo_pattern_add_color_stop_rgba(g, 0.4, c[1], c[2], c[3], alpha * 0.35)
  cairo_pattern_add_color_stop_rgba(g, 1, c[1], c[2], c[3], 0)
  cairo_set_source(cr, g)
  disc(cr, x, y, r)
  cairo_fill(cr)
  cairo_pattern_destroy(g)
end

---------------- WEATHER ICONS ----------------

-- size, and the big one moves. Every icon is laid out on a 24-unit grid.

local function with_cutout(cr, back, front_path, gap)
  -- Draw `back`, then knock a gap round where the front shape will go, so a
  -- cloud reads as in front of the sun rather than pasted onto it.
  cairo_push_group(cr)
  back()
  cairo_set_operator(cr, CAIRO_OPERATOR_CLEAR)
  front_path()
  cairo_set_line_width(cr, gap)
  cairo_stroke_preserve(cr)
  cairo_fill(cr)
  cairo_set_operator(cr, CAIRO_OPERATOR_OVER)
  cairo_pop_group_to_source(cr)
  cairo_paint(cr)
end

local function cloud_path(cr, cx, cy, size)
  local u = size / 24
  local function blob(x, y, r)
    cairo_new_sub_path(cr)
    cairo_arc(cr, cx + (x - 12) * u, cy + (y - 12) * u, r * u, 0, TAU)
  end
  cairo_new_path(cr)
  blob(7.6, 14.4, 4.4)
  blob(12.6, 10.8, 6.0)
  blob(17.6, 14.0, 4.8)
  cairo_new_sub_path(cr)
  cairo_rectangle(cr, cx + (7.6 - 12) * u, cy + (13.0 - 12) * u, 10.0 * u, 5.8 * u)
end

local function fill_cloud(cr, cx, cy, size, shade)
  local u = size / 24
  local top, bottom = mixc(P.cloud, P.tint, shade or 0), mixc(P.cloud, P.tint, (shade or 0) + 0.22)
  local g = cairo_pattern_create_linear(0, cy - 7 * u, 0, cy + 7 * u)
  cairo_pattern_add_color_stop_rgba(g, 0, top[1], top[2], top[3], 1)
  cairo_pattern_add_color_stop_rgba(g, 1, bottom[1], bottom[2], bottom[3], 1)
  cloud_path(cr, cx, cy, size)
  cairo_set_source(cr, g)
  cairo_fill(cr)
  cairo_pattern_destroy(g)
end

local function sun_icon(cr, cx, cy, size, t, halo)
  local u = size / 24
  if halo then glow(cr, cx, cy, 13 * u, P.sun, 0.30 + 0.05 * sin(t * 1.3)) end
  cairo_set_line_width(cr, 1.8 * u)
  source(cr, P.sun, 1)
  local turn = t * 0.10
  cairo_new_path(cr)
  for i = 0, 7 do
    local a = turn + i * TAU / 8
    cairo_move_to(cr, cx + cos(a) * 7.6 * u, cy + sin(a) * 7.6 * u)
    cairo_line_to(cr, cx + cos(a) * 10.0 * u, cy + sin(a) * 10.0 * u)
  end
  cairo_stroke(cr)
  local hot = mixc(P.sun, {1, 1, 1}, 0.45)
  local g = cairo_pattern_create_radial(cx - 1.5 * u, cy - 1.5 * u, 0, cx, cy, 5.2 * u)
  cairo_pattern_add_color_stop_rgb(g, 0, hot[1], hot[2], hot[3])
  cairo_pattern_add_color_stop_rgb(g, 1, P.sun[1], P.sun[2], P.sun[3])
  cairo_set_source(cr, g)
  disc(cr, cx, cy, 5.2 * u)
  cairo_fill(cr)
  cairo_pattern_destroy(g)
end

-- A crescent: the disc, minus a second disc clipped to it (even-odd inside a
-- clip needs no intermediate surface).
local function moon_icon(cr, cx, cy, size, t, halo)
  local u = size / 24
  local moon = mixc(P.cloud, P.sun, 0.18)
  if halo then glow(cr, cx, cy, 12 * u, moon, 0.20 + 0.04 * sin(t * 1.1)) end
  cairo_save(cr)
  disc(cr, cx, cy, 7.4 * u)
  cairo_clip(cr)
  cairo_new_path(cr)
  cairo_arc(cr, cx, cy, 7.4 * u, 0, TAU)
  cairo_new_sub_path(cr)
  cairo_arc(cr, cx + 4.4 * u, cy - 3.4 * u, 6.4 * u, 0, TAU)
  cairo_set_fill_rule(cr, CAIRO_FILL_RULE_EVEN_ODD)
  source(cr, moon, 1)
  cairo_fill(cr)
  cairo_restore(cr)
  if halo then
    source(cr, moon, 0.55 + 0.45 * (0.5 + 0.5 * sin(t * 2.1)))
    disc(cr, cx + 7.5 * u, cy - 7 * u, 0.8 * u); cairo_fill(cr)
    source(cr, moon, 0.55 + 0.45 * (0.5 + 0.5 * sin(t * 1.7 + 2)))
    disc(cr, cx + 10 * u, cy - 1.8 * u, 0.55 * u); cairo_fill(cr)
  end
end

local function celestial(cr, day, cx, cy, size, t, halo)
  if day then sun_icon(cr, cx, cy, size, t, halo) else moon_icon(cr, cx, cy, size, t, halo) end
end

-- Precipitation falls from under the cloud. Animated, each streak loops on
-- its own phase; static, they sit at staggered heights so they still read as
-- falling.
local function precipitation(cr, kind, level, cx, cy, size, t, live)
  local u = size / 24
  local count = (level or 2) >= 3 and 5 or ((level or 2) == 1 and 3 or 4)
  local spread = 11
  for i = 1, count do
    local x0 = cx + (-spread / 2 + spread * (i - 0.5) / count) * u + 0.6 * u
    local phase = live and ((t * (kind == "snow" and 0.45 or 1.15) + i * 0.37) % 1) or ((i * 0.37) % 1) * 0.6 + 0.2
    local fade = live and sin(phase * pi) or 1
    local snowy = kind == "snow" or (kind == "sleet" and i % 2 == 0)
    if snowy then
      local sway = live and sin(t * 1.4 + i) * 0.8 * u or 0
      source(cr, P.cloud, 0.95 * fade)
      disc(cr, x0 + sway - phase * 1.2 * u, cy + (7.2 + phase * 6) * u, 1.05 * u)
      cairo_fill(cr)
    else
      local len = kind == "drizzle" and 1.1 or 2.6
      local y = cy + (7.0 + phase * 6) * u
      local x = x0 - phase * 2.0 * u
      source(cr, P.rain, 0.95 * fade)
      cairo_set_line_width(cr, 1.5 * u)
      cairo_new_path(cr)
      cairo_move_to(cr, x, y)
      cairo_line_to(cr, x - 0.7 * u * len / 2.6, y + len * u)
      cairo_stroke(cr)
    end
  end
end

local function bolt(cr, cx, cy, size, t, live)
  local u = size / 24
  local flash = 1
  if live then
    local p = t % 4.2
    flash = (p < 0.12 or (p > 0.22 and p < 0.32)) and 1 or 0.55
    if flash == 1 then glow(cr, cx, cy + 6 * u, 10 * u, P.sun, 0.35) end
  end
  local pts = {{13.4, 14.6}, {9.8, 19.6}, {12.4, 19.6}, {10.8, 23.6}, {15.4, 17.6}, {12.8, 17.6}, {14.6, 14.6}}
  cairo_new_path(cr)
  for i, p in ipairs(pts) do
    local x, y = cx + (p[1] - 12) * u, cy + (p[2] - 12) * u
    if i == 1 then cairo_move_to(cr, x, y) else cairo_line_to(cr, x, y) end
  end
  cairo_close_path(cr)
  source(cr, P.sun, flash)
  cairo_fill(cr)
end

local function weather_icon(cr, kind, level, day, cx, cy, size, t, live)
  local u = size / 24
  t = live and t or 0
  local drift = live and sin(t * 0.5) * 0.7 * u or 0
  local gap = 1.6 * u
  day = day ~= false and day ~= 0

  if kind == "clear" then
    celestial(cr, day, cx, cy, size, t, size >= 40)

  elseif kind == "few" or kind == "partly" or kind == "showers" then
    local few = kind == "few"
    local bx, by = few and cx - 1.5 * u or cx - 3.6 * u, few and cy - 1.5 * u or cy - 3.8 * u
    local bs = few and size * 0.9 or size * 0.74
    local fx, fy, fs = few and cx + 4.2 * u or cx + 1.2 * u, few and cy + 4.4 * u or cy + 1.8 * u, few and size * 0.58 or size * 0.9
    if kind == "showers" then fy = fy - 2.2 * u end
    with_cutout(cr, function() celestial(cr, day, bx, by, bs, t, size >= 40) end,
                function() cloud_path(cr, fx + drift, fy, fs) end, gap)
    fill_cloud(cr, fx + drift, fy, fs)
    if kind == "showers" then precipitation(cr, "rain", level, fx + drift, fy, fs, t, live) end

  elseif kind == "cloudy" then
    with_cutout(cr, function() fill_cloud(cr, cx + 3.4 * u - drift * 0.6, cy - 3.0 * u, size * 0.72, 0.30) end,
                function() cloud_path(cr, cx - 1.0 * u + drift, cy + 1.6 * u, size * 0.94) end, gap)
    fill_cloud(cr, cx - 1.0 * u + drift, cy + 1.6 * u, size * 0.94)

  elseif kind == "fog" then
    fill_cloud(cr, cx + drift, cy - 2.6 * u, size * 0.86, 0.08)
    cairo_set_line_width(cr, 1.6 * u)
    for i, row in ipairs({{-7.5, 5.5, 6.2}, {-5.0, 7.5, 9.0}}) do
      local slide = live and sin(t * 0.7 + i * 1.7) * 1.2 * u or 0
      source(cr, P.cloud, 0.8)
      cairo_new_path(cr)
      cairo_move_to(cr, cx + row[1] * u + slide, cy + row[3] * u)
      cairo_line_to(cr, cx + row[2] * u + slide, cy + row[3] * u)
      cairo_stroke(cr)
    end

  else   -- drizzle, rain, sleet, snow, thunder
    local shade = kind == "thunder" and 0.28 or 0.06
    if kind == "thunder" then bolt(cr, cx + drift, cy - 2.4 * u, size * 0.95, t, live) end
    if kind ~= "thunder" or level >= 3 then
      precipitation(cr, kind == "thunder" and "rain" or kind, kind == "thunder" and 1 or level,
                    cx + drift, cy - 2.4 * u, size * 0.95, t, live)
    end
    fill_cloud(cr, cx + drift, cy - 2.4 * u, size * 0.95, shade)
  end
end


-- Cut `s` to `width` at the current face, with an ellipsis.
local function fit(cr, s, width)
  if advance(cr, s) <= width then return s end
  local ends = {}
  for at in s:gmatch("()[%z\1-\127\194-\244][\128-\191]*") do ends[#ends + 1] = at - 1 end
  local low, high = 1, #ends
  while low < high do
    local mid = floor((low + high + 1) / 2)
    if advance(cr, s:sub(1, ends[mid]) .. "…") <= width then low = mid else high = mid - 1 end
  end
  return (s:sub(1, ends[low] or 0):gsub("%s+$", "")) .. "…"
end

-- One decimal place with the region's mark, whatever mark Lua itself uses.
function D.decimal1(v) return (string.format("%.1f", v):gsub("[.,]", D.decimal or ".")) end

-- One call for the usual label. `o`: font, size, color, alpha, align, width,
-- and shrink: how small, as a fraction, the text may get before it is cut.
function D.label(cr, s, x, y, o)
  face(cr, o.font or D.font, o.size or 13)
  s = tostring(s or "")
  if o.width then
    local w = o.shrink and advance(cr, s) or 0
    if w > o.width then cairo_set_font_size(cr, (o.size or 13) * max(o.shrink, o.width / w * 0.995)) end
    s = fit(cr, s, o.width)
  end
  source(cr, o.color or P.ink, o.alpha or D.STRONG)
  return text(cr, s, x, y, o.align)
end

function D.icon(cr, code, cx, cy, size, color, alpha)
  face(cr, D.icons, size)
  source(cr, color or P.accent, alpha or 1)
  text(cr, utf8.char(code), cx, cy + size * 0.36, 0.5)
end

function D.bar(cr, x, y, w, h, fraction, color)
  source(cr, P.ink, 0.13)
  capsule(cr, x, y, w, h)
  cairo_fill(cr)
  fraction = D.clamp(fraction or 0, 0, 1)
  if fraction > 0 then
    source(cr, color or P.accent, 1)
    capsule(cr, x, y, max(h, w * fraction), h)
    cairo_fill(cr)
  end
end

-- The island's own outline: `n` is 2 for true round ends, more for squarer
-- corners, so a pill can grow into a card.
function D.outline(cr, x, y, w, h, r, n)
  r = min(r, w / 2, h / 2)
  local e = 2 / n
  local corners = {{x + w - r, y + r, -90}, {x + w - r, y + h - r, 0}, {x + r, y + h - r, 90}, {x + r, y + r, 180}}
  cairo_new_path(cr)
  for _, c in ipairs(corners) do
    for i = 0, 16 do
      local a = math.rad(c[3] + 90 * i / 16)
      local ca, sa = cos(a), sin(a)
      cairo_line_to(cr, c[1] + r * (ca < 0 and -1 or 1) * abs(ca) ^ e, c[2] + r * (sa < 0 and -1 or 1) * abs(sa) ^ e)
    end
  end
  cairo_close_path(cr)
end

-- The faint panel the readings sit on.
function D.panel(cr, x, y, w, h, r)
  source(cr, P.ink, 0.065)
  squircle(cr, x, y, w, h, r or 12)
  cairo_fill(cr)
end

D.prepare, D.face, D.advance, D.text, D.fit = prepare, face, advance, text, fit
D.source, D.mix, D.squircle, D.capsule, D.disc = source, mixc, squircle, capsule, disc
D.weather_icon = weather_icon

---------------- FILES AND PROCESSES ----------------

function D.first_line(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local s = f:read("*l")
  f:close()
  return s
end

function D.read(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

function D.quote(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end

-- Never waited for, so a slow command cannot hold up a frame.
function D.spawn(command) os.execute("(" .. command .. ") >/dev/null 2>&1 &") end

return D
