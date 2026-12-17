-- A Dynamic Island for conky. Closed it is a pill with the time and the
-- temperature; a click opens a card with four views, changed with the wheel.
-- Settings are in settings.lua, the window in island.conf.
local DIR = debug.getinfo(1, "S").source:match("^@(.*)/[^/]*$") or "."
package.path = DIR .. "/?.lua;" .. package.path

local S, words, decimal = require "lib.locale" (dofile(DIR .. "/settings.lua"), DIR)
local D = require "lib.draw"
D.words, D.decimal = words, decimal
local calendar, system = require "lib.calendar", require "lib.system"
local weather, music = require "lib.weather", require "lib.music"
local window, theme = require "lib.window", require "lib.theme"

local TITLE = "conky-island"
local CACHE = os.getenv("HOME") .. "/.cache/conky-island"      -- music.sh uses the same place
os.execute("mkdir -p " .. D.quote(CACHE))

D.font, D.medium, D.semibold = S.font, S.font .. " Medium", S.font .. " SemiBold"
theme.setup(D, S, DIR, CACHE)
system.setup(D, S)
weather.setup(D, S, DIR, CACHE)
music.setup(D, DIR, CACHE, S)

-- Sizes in units; the window is WIN_W wide, set in island.conf.
local WIN_W, TOP = 504, 4
local CARD_W, CARD_H, CARD_R = 480, 232, 48
local PILL_W, PILL_H = 212, 42
local OPEN_TIME, CLOSE_TIME = 0.34, 0.26
local FAST, WEATHER_RATE, REST = 1 / 30, 1 / 15, 1 / 5

local VIEWS = {calendar, system, weather, music}
local open, amount = false, 0                      -- amount: 0 pill, 1 card
local view = D.clamp(S.first_view, 1, #VIEWS)
local scroll = view                                -- eased towards view
local inside, left_at = false, 0
local last_now, rate = nil, nil
local shape_sent, shape_at = nil, -1e9

-- Seconds since boot, with fractions; unlike the wall clock it never jumps.
local function clock()
  return tonumber((D.first_line("/proc/uptime") or ""):match("^[%d%.]+")) or 0
end

local function lerp(a, b, t) return a + (b - a) * t end
local function ease(t) return 1 - (1 - t) ^ 3 end
local function set_rate(r)
  if r ~= rate then
    rate = r
    conky_set_update_interval(r)
  end
end

-- Start moving: the pause since the last slow frame is not part of the motion.
local function wake()
  if rate ~= FAST then last_now = nil end
  set_rate(FAST)
end

-- Only the visible shape takes the mouse; the rest of the window lets clicks
-- through. It grows as the card opens and shrinks once it has closed.
local function send_shape(now)
  local w, h = PILL_W, PILL_H
  if open or amount > 0 then w, h = CARD_W, CARD_H end
  local k = S.scale
  local rect = string.format("%d,%d,%d,%d", (WIN_W - w) / 2 * k // 1, TOP * k // 1, w * k // 1, h * k // 1)
  if rect == shape_sent and now - shape_at < 15 then return end
  shape_sent, shape_at = rect, now
  D.spawn("python3 " .. D.quote(DIR .. "/scripts/mirage.py") .. " input --cache " .. D.quote(CACHE) ..
          " --title " .. TITLE .. " --input " .. rect)
end

local function set_open(value)
  open = value
  if open then calendar.reset() end
  left_at = clock()
  send_shape(clock())
  wake()
end

local function time_text(wall)
  if S.clock == "24h" then return os.date("%H:%M", wall) end
  local t = os.date("*t", wall)
  return string.format("%d:%02d %s", (t.hour + 11) % 12 + 1, t.min, t.hour < 12 and words.am or words.pm)
end

-- The network dots: red for upload above green for download. Each is faint when
-- quiet and brighter with more traffic, from 2 KB/s to 10 MB/s.
local dots = {up = {active = 0, level = 0}, down = {active = 0, level = 0}}
local function update_dots(dt)
  local k = 1 - math.exp(-dt / 0.35)
  local down, up = system.traffic()
  for name, rate in pairs{down = down, up = up} do
    local dot, busy = dots[name], rate > 2000
    local level = busy and D.clamp(math.log(rate / 2000) / math.log(5000), 0, 1) or 0
    dot.active = dot.active + ((busy and 1 or 0) - dot.active) * k
    dot.level = dot.level + (level - dot.level) * k
  end
end

local function draw_dot(cr, x, y, name)
  local dot = dots[name]
  D.source(cr, D.mix(D.P.ink, D.P[name], dot.active), lerp(0.22, lerp(0.5, 1, dot.level), dot.active))
  D.disc(cr, x, y, 2.5)
  cairo_fill(cr)
end

local function draw_pill(cr, wall)
  local cx, cy = WIN_W / 2, TOP + PILL_H / 2
  local now, temp = weather.current()
  if now then
    D.weather_icon(cr, now.kind, now.level, now.is_day == 1, cx - PILL_W / 2 + 25, cy, 24, 0, false)
  else
    D.icon(cr, 0xf017, cx - PILL_W / 2 + 25, cy, 17)
  end
  if S.network_dots then
    draw_dot(cr, cx - PILL_W / 2 + 53, cy - 4.5, "up")
    draw_dot(cr, cx - PILL_W / 2 + 53, cy + 4.5, "down")
  end
  D.label(cr, time_text(wall), cx, cy + 6, {font = D.semibold, size = 17, align = 0.5})
  D.label(cr, temp or "--°", cx + PILL_W / 2 - 18, cy + 6, {font = D.semibold, size = 16, align = 1, color = D.P.accent})
end

local DOT_X, DOT_STEP = 460, 15
local function dot_y(i) return CARD_H / 2 + (i - (#VIEWS + 1) / 2) * DOT_STEP end

local function draw_card(cr, wall)
  for i, v in ipairs(VIEWS) do
    local off = i - scroll
    if math.abs(off) < 0.999 then
      cairo_save(cr)
      cairo_translate(cr, 0, off * CARD_H)
      v.draw(D, cr, S, wall, last_now)
      cairo_restore(cr)
    end
  end
  for i = 1, #VIEWS do
    local near = math.max(0, 1 - math.abs(i - scroll))
    D.source(cr, D.P.ink, lerp(0.28, 0.95, near))
    local h = lerp(5, 12, near)
    D.capsule(cr, DOT_X - 2.5, dot_y(i) - h / 2, 5, h)
    cairo_fill(cr)
  end
end

local function faded(cr, alpha, draw)
  if alpha <= 0 then return end
  if alpha >= 1 then return draw() end
  cairo_push_group(cr)
  draw()
  cairo_pop_group_to_source(cr)
  cairo_paint_with_alpha(cr, alpha)
end

local function draw_frame(cr, wall)
  local e = open and ease(amount) or 1 - ease(1 - amount)
  local w, h = lerp(PILL_W, CARD_W, e), lerp(PILL_H, CARD_H, e)
  local x, y, r, n = (WIN_W - w) / 2, TOP, lerp(PILL_H / 2, CARD_R, e), lerp(2, 2.7, e)
  D.prepare(cr)
  -- A soft shadow, then the body and a hairline that lifts it off the wallpaper.
  for i = 4, 1, -1 do
    D.source(cr, {0, 0, 0}, theme.shadow)
    D.outline(cr, x - i, y - i + 2, w + 2 * i, h + 2 * i, r + i, n)
    cairo_fill(cr)
  end
  local top = cairo_pattern_create_linear(0, y, 0, y + h)
  local a, b = theme.top, theme.bottom
  cairo_pattern_add_color_stop_rgba(top, 0, a[1], a[2], a[3], S.opacity)
  cairo_pattern_add_color_stop_rgba(top, 1, b[1], b[2], b[3], S.opacity)
  cairo_set_source(cr, top)
  D.outline(cr, x, y, w, h, r, n)
  cairo_fill_preserve(cr)
  cairo_pattern_destroy(top)
  D.source(cr, D.P.ink, theme.edge)
  cairo_set_line_width(cr, 1)
  cairo_stroke(cr)

  cairo_save(cr)
  D.outline(cr, x, y, w, h, r, n)
  cairo_clip(cr)
  faded(cr, 1 - e * 3, function() draw_pill(cr, wall) end)
  faded(cr, D.clamp((e - 0.4) / 0.6, 0, 1), function()
    local k = lerp(0.85, 1, e)
    cairo_save(cr)
    cairo_translate(cr, WIN_W / 2 - CARD_W / 2 * k, TOP)
    cairo_scale(cr, k, k)
    draw_card(cr, wall)
    cairo_restore(cr)
  end)
  cairo_restore(cr)
end

function conky_island()
  if conky_window == nil or conky_window.width < 40 then return end
  local now, wall = clock(), os.time()
  local dt = D.clamp(now - (last_now or now), 0, 0.2)
  last_now = now

  -- Auto-close after the mouse leaves, off for now; uncomment to bring it back
  -- (the delay is idle_close in settings.lua).
  -- if open and not inside and S.idle_close > 0 and now - left_at > S.idle_close then set_open(false) end
  amount = D.clamp(amount + (open and dt / OPEN_TIME or -dt / CLOSE_TIME), 0, 1)
  scroll = scroll + (view - scroll) * (1 - math.exp(-dt / 0.085))
  if math.abs(view - scroll) < 0.004 then scroll = view end

  send_shape(now)
  weather.update(wall)
  system.sample(now, dt)
  theme.update(now, TITLE)
  if S.network_dots then update_dots(dt) end
  if open then music.update(now, view == 4 and scroll == view) end

  local moving = amount ~= (open and 1 or 0) or scroll ~= view
  if moving or open and view == 4 and music.live(now) then set_rate(FAST)   -- also while the bars follow the sound
  elseif open and view >= 3 then set_rate(WEATHER_RATE)      -- the icon and the equalizer move
  else set_rate(REST) end

  local cs = cairo_xlib_surface_create(conky_window.display, conky_window.drawable, conky_window.visual,
                                       conky_window.width, conky_window.height)
  local cr = cairo_create(cs)
  cairo_scale(cr, S.scale, S.scale)
  draw_frame(cr, wall)
  cairo_destroy(cr)
  cairo_surface_destroy(cs)
end

function conky_island_mouse(event)
  if window.handle_mouse(event) then return true end
  local kind = event.type
  if kind == "mouse_leave" then
    inside, left_at = false, clock()
    return false
  end
  inside = true
  if kind == "mouse_scroll" then
    if open then
      local step = event.direction == "down" and 1 or event.direction == "up" and -1 or 0
      view = D.clamp(view + step, 1, #VIEWS)
      wake()
    end
    return true
  end
  if kind ~= "button_down" or event.button ~= "left" then return false end
  if not open then
    set_open(true)
    return true
  end
  local x = event.x / S.scale - (WIN_W - CARD_W) / 2
  local y = event.y / S.scale - TOP
  if x >= DOT_X - 14 then
    for i = 1, #VIEWS do
      if math.abs(y - dot_y(i)) <= DOT_STEP / 2 then
        view = i
        wake()
        return true
      end
    end
  end
  if VIEWS[view].click and VIEWS[view].click(x, y) then
    wake()
    return true
  end
  set_open(false)
  return true
end
