-- The music view: Audacious first, then Pianobar. scripts/music.sh talks to
-- the players in the background; this reads what it leaves in the cache.
local M = {}
local D, SCRIPT, CACHE
local polled, read_at = -1e9, -1e9
local song = {state = "none"}
local cover = {key = nil, gen = nil, surface = nil, album = nil}
local serial = 0

function M.setup(draw, dir, cache) D, SCRIPT, CACHE = draw, dir .. "/scripts/music.sh", cache end

local function clean(s) return (tostring(s or ""):gsub("%c", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")) end
local function decode(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
local function run(...)
  local words = {D.quote(SCRIPT)}
  for _, w in ipairs({...}) do words[#words + 1] = D.quote(w) end
  D.spawn(table.concat(words, " "))
end

-- "Artist - Song" is how stations send titles; the tuple's artist is the station.
function M.parse(text)
  local lines = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
  local aud = nil
  if lines[2] == "audacious" then
    aud = {source = "audacious", state = clean(lines[3]):lower(), title = clean(lines[4]), artist = clean(lines[5]),
           album = clean(lines[6]), duration = tonumber(lines[7]) or 0, position = tonumber(lines[8]) or 0}
    if aud.state ~= "playing" and aud.state ~= "paused" then return M.piano(lines[1]) or {state = "stopped", source = "audacious"} end
    local file = clean(lines[9])
    aud.raw = aud.title
    aud.stream = file:match("^%a[%w+.-]*://") and not file:match("^file://") and true or false
    if aud.stream then
      local station = aud.artist ~= "" and aud.artist or aud.album
      local who, what = aud.title:match("^(.-)%s+%-%s+(.+)$")
      if who and who ~= "" then aud.artist, aud.title = who, what end
      aud.album = station
      aud.where = file
    else
      aud.where = decode(file:gsub("^file://", ""))
    end
    if aud.title == "" then aud.title = decode(file:match("([^/]+)$") or D.words.unknown_title) end
    return aud
  end
  return M.piano(lines[1]) or {state = "none"}
end

function M.piano(line)
  local title, artist, album, duration, position, state = (line or ""):match("^([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)$")
  state = clean(state):lower()
  if not title or state ~= "playing" and state ~= "paused" or title .. artist == "" then return nil end
  return {source = "pianobar", state = state, title = clean(title), artist = clean(artist), album = clean(album),
          duration = tonumber(duration) or 0, position = tonumber(position) or 0, where = "", raw = clean(title)}
end

local function drop_cover()
  if cover.surface then cairo_surface_destroy(cover.surface) end
  cover.surface, cover.album = nil, nil
end

local function update_cover()
  if song.state == "none" or song.state == "stopped" then
    drop_cover()
    cover.key = nil
    return
  end
  local key = table.concat({song.source, song.where, song.raw}, "\n")
  if key ~= cover.key then
    drop_cover()
    serial = serial + 1
    cover.key, cover.gen = key, os.time() .. "_" .. serial
    local f = io.open(CACHE .. "/cover.gen", "w")
    if f then f:write(cover.gen, "\n") f:close() end
    run("art", cover.gen, song.source == "pianobar" and "pianobar" or song.stream and "stream" or "file", song.where, song.raw)
  elseif not cover.surface then
    local path = CACHE .. "/cover-" .. cover.gen
    cover.album = cover.album or D.first_line(path .. ".album")
    if D.first_line(path .. ".png") then
      local s = cairo_image_surface_create_from_png(path .. ".png")
      if cairo_surface_status(s) == CAIRO_STATUS_SUCCESS then cover.surface = s else cairo_surface_destroy(s) end
    end
  end
end

-- Called only while the card is open.
function M.update(now)
  if now - polled >= 1 or now < polled then polled = now run("poll") end
  if now - read_at >= 0.25 or now < read_at then
    read_at = now
    song = M.parse(D.read(CACHE .. "/music.state") or "")
    update_cover()
  end
end

local BUTTONS = {{"prev", 170, 0xf04a}, {"play", 228, 0xf04b}, {"next", 286, 0xf04e}}
local BUTTON_Y = 190

local function enabled(name)
  if song.state == "none" then return false end
  if song.source == "pianobar" then return name ~= "prev" end
  return true
end

-- x, y in card units. True when the click was on a button, working or not.
function M.click(x, y)
  for _, b in ipairs(BUTTONS) do
    if (x - b[2]) ^ 2 + (y - BUTTON_Y) ^ 2 <= 24 ^ 2 then
      if enabled(b[1]) then run("ctl", song.source, b[1]) end
      return true
    end
  end
  return false
end

local function clock(s)
  s = math.max(0, math.floor(s))
  if s >= 3600 then return string.format("%d:%02d:%02d", s // 3600, s % 3600 // 60, s % 60) end
  return string.format("%d:%02d", s // 60, s % 60)
end

local function equalizer(cr, x, y, moving, now)
  D.source(cr, D.P.accent, moving and 1 or 0.35)
  for i = 0, 5 do
    local h = moving and 8 + 14 * math.abs(math.sin(now * (2.1 + i * 0.43) + i * 1.9)) or 6
    D.capsule(cr, x + i * 6, y - h / 2, 3, h)
    cairo_fill(cr)
  end
end

function M.draw(_, cr, _, _, t)
  local L = D.words
  local active = song.state == "playing" or song.state == "paused"
  cairo_save(cr)
  D.squircle(cr, 24, 24, 92, 92, 14)
  cairo_clip(cr)
  if active and cover.surface then
    cairo_translate(cr, 24, 24)
    cairo_scale(cr, 92 / 280, 92 / 280)
    cairo_set_source_surface(cr, cover.surface, 0, 0)
    cairo_paint(cr)
  else
    D.source(cr, D.P.ink, 0.08)
    cairo_paint(cr)
    D.icon(cr, 0xf001, 70, 70, 32, D.P.ink, 0.35)
  end
  cairo_restore(cr)

  D.label(cr, active and song.title or L.nothing_playing, 134, 54, {font = D.semibold, size = 18, width = 250})
  local artist = active and song.artist or (song.state == "none" and L.start_player or L.press_play)
  D.label(cr, artist, 134, 77, {font = D.medium, size = 14, alpha = 0.72, width = 250})
  if active then D.label(cr, cover.album or song.album, 134, 98, {size = 12.5, alpha = D.MUTED, width = 250}) end
  equalizer(cr, 400, 62, song.state == "playing", t)

  local known = active and song.duration > 0
  local left = active and clock(song.position) or "-:--"
  local right = known and "-" .. clock(song.duration - song.position) or active and song.stream and L.live or "-:--"
  D.label(cr, left, 24, 147, {font = D.medium, size = 12, alpha = 0.72})
  D.label(cr, right, 434, 147, {font = D.medium, size = 12, alpha = 0.72, align = 1})
  local fraction = known and D.clamp(song.position / song.duration, 0, 1) or 0
  D.bar(cr, 72, 141, 314, 4, fraction)
  if known then
    D.source(cr, D.P.ink, 1)
    D.disc(cr, 72 + 314 * fraction, 143, 5)
    cairo_fill(cr)
  end

  for _, b in ipairs(BUTTONS) do
    local on = enabled(b[1])
    local play = b[1] == "play"
    D.source(cr, D.P.ink, play and 0.12 or 0.06)
    D.disc(cr, b[2], BUTTON_Y, play and 24 or 20)
    cairo_fill(cr)
    local glyph = play and song.state == "playing" and 0xf04c or b[3]
    D.icon(cr, glyph, b[2], BUTTON_Y, play and 19 or 15, D.P.accent, on and 1 or 0.25)
  end
end

return M
