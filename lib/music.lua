-- The music view: Audacious, Pianobar, then any other MPRIS player; the first
-- one playing wins, else the first one paused. scripts/music.sh talks to the
-- players in the background; this reads what it leaves in the cache.
local M = {}
local D, SCRIPT, BARS, CACHE, RUN, SHOW_BARS, ONLINE
local polled, read_at = -1e9, -1e9
local song = {state = "none"}
local cover = {key = nil, gen = nil, surface = nil, album = nil}
local serial = 0
-- The real bars: levels from scripts/bars.sh, when the frame count last moved,
-- and the heartbeat that keeps it running. ok = false once cava is missing.
local bars = {levels = {}, count = nil, moved = -1e9, started = -1e9, beat = 0, beat_at = -1e9, ok = true}
local BAR_COUNT = 12

function M.setup(draw, dir, cache, settings)
  D, SCRIPT, BARS, CACHE = draw, dir .. "/scripts/music.sh", dir .. "/scripts/bars.sh", cache
  -- Frames are written many times a second, so they go to memory, not disk.
  RUN = (os.getenv("XDG_RUNTIME_DIR") or cache) .. "/conky-island"
  SHOW_BARS = not settings or settings.music_bars ~= false
  -- A song with no cover of its own may be looked up online by artist and title.
  ONLINE = not settings or settings.online_covers ~= false
end

local function clean(s) return (tostring(s or ""):gsub("%c", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")) end
local function decode(s) return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)) end
local function run(...)
  local words = {D.quote(SCRIPT)}
  for _, w in ipairs({...}) do words[#words + 1] = D.quote(w) end
  D.spawn(table.concat(words, " "))
end

local function audacious(lines)
  if lines[2] ~= "audacious" then return nil end
  local aud = {source = "audacious", state = clean(lines[3]):lower(), title = clean(lines[4]), artist = clean(lines[5]),
               album = clean(lines[6]), duration = tonumber(lines[7]) or 0, position = tonumber(lines[8]) or 0}
  if aud.state ~= "playing" and aud.state ~= "paused" then return {source = "audacious", state = "stopped"} end
  local file = clean(lines[9])
  aud.raw = aud.title
  -- "Artist - Song" is how stations send titles; the tuple's artist is the station.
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

-- "firefox.instance_1_42" -> "Firefox": shown when a player names no album.
local function player_name(instance)
  local name = (instance:match("^([^.]+)") or instance):gsub("[_-]", " ")
  return (name:gsub("^%l", string.upper))
end

-- One line from playerctl: tab-separated, lengths and positions in microseconds.
function M.mpris(line)
  local f = {}
  for field in (line .. "\t"):gmatch("([^\t]*)\t") do f[#f + 1] = field end
  local instance = clean(f[1])
  if instance == "" then return nil end
  local state = clean(f[2]):lower()
  local length = tonumber(f[6]) or 0
  local title, url = clean(f[3]), clean(f[9])
  local entry = {source = "mpris", player = instance, state = state, title = title, artist = clean(f[4]),
                 album = clean(f[5]), duration = length / 1e6, position = (tonumber(f[7]) or 0) / 1e6,
                 where = clean(f[8]), raw = title, stream = length <= 0}
  if entry.title == "" then
    entry.title = decode((url:gsub("[?#].*$", "")):match("([^/]+)$") or "")
  end
  -- Untagged files arrive as "Artist - Title.mp3" (Elisa sends the file name as
  -- the title): split it, for the card and for the cover search.
  if entry.artist == "" and url:match("^file://") then
    local name = entry.title:gsub("%.%a[%w]?[%w]?[%w]?[%w]?$", "")
    local who, what = name:match("^(.-)%s+%-%s+(.+)$")
    if who and who ~= "" then entry.artist, entry.title, entry.raw = who, what, what end
  end
  if entry.title == "" then entry.title = D.words.unknown_title end
  if entry.album == "" then entry.album = player_name(instance) end
  return entry
end

function M.parse(text)
  local lines = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
  local found = {}
  found[#found + 1] = audacious(lines)
  found[#found + 1] = M.piano(lines[1])
  local marker
  for i = 2, #lines do
    if lines[i] == "mpris" then marker = i break end
  end
  if marker then
    for i = marker + 1, #lines do found[#found + 1] = M.mpris(lines[i]) end
  end
  for _, want in ipairs({"playing", "paused"}) do
    for _, s in ipairs(found) do
      if s.state == want then return s end
    end
  end
  -- Nothing playing or paused: an open player can still be started from here.
  for _, s in ipairs(found) do
    if s.source == "audacious" then return {source = "audacious", state = "stopped"} end
  end
  for _, s in ipairs(found) do
    if s.source == "mpris" then return {source = "mpris", player = s.player, state = "stopped"} end
  end
  return {state = "none"}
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
  local key = table.concat({song.source, song.player or "", song.where, song.raw}, "\n")
  if key ~= cover.key then
    drop_cover()
    serial = serial + 1
    cover.key, cover.gen = key, os.time() .. "_" .. serial
    local f = io.open(CACHE .. "/cover.gen", "w")
    if f then f:write(cover.gen, "\n") f:close() end
    local kind = (song.source == "pianobar" or song.source == "mpris") and song.source or song.stream and "stream" or "file"
    run("art", cover.gen, kind, song.where, song.raw, song.player or "", ONLINE and song.artist or "")
  elseif not cover.surface then
    local path = CACHE .. "/cover-" .. cover.gen
    cover.album = cover.album or D.first_line(path .. ".album")
    if D.first_line(path .. ".png") then
      local s = cairo_image_surface_create_from_png(path .. ".png")
      if cairo_surface_status(s) == CAIRO_STATUS_SUCCESS then cover.surface = s else cairo_surface_destroy(s) end
    end
  end
end

-- The real bars run only while they can be seen: this view on screen and a
-- song playing. bars.sh stops itself once the heartbeat stops changing.
local function update_bars(now, showing)
  if not (SHOW_BARS and bars.ok and showing and song.state == "playing") then return end
  if now - bars.beat_at >= 1 or now < bars.beat_at then
    bars.beat, bars.beat_at = bars.beat + 1, now
    local f = io.open(RUN .. "/beat", "w")
    if f then f:write(bars.beat, "\n") f:close() end
  end
  local text = D.first_line(RUN .. "/bars")
  if text == "none" then bars.ok = false return end
  local count = text and tonumber(text:match("^(%d+);"))
  if count and count ~= bars.count then
    bars.count, bars.moved = count, now
    local i = 0
    for level in text:gmatch(";(%d+)") do
      i = i + 1
      if i > BAR_COUNT then break end
      bars.levels[i] = tonumber(level) / 100
    end
  end
  if now - bars.moved > 1.5 and (now - bars.started > 3 or now < bars.started) then
    bars.started = now
    D.spawn(D.quote(BARS) .. " " .. D.quote(RUN))
  end
end

-- True while real bars are moving, so the island draws at full speed.
function M.live(now) return song.state == "playing" and now - bars.moved <= 1.5 end

-- Called only while the card is open; showing: the music view is on screen.
function M.update(now, showing)
  if now - polled >= 1 or now < polled then polled = now run("poll") end
  if now - read_at >= 0.25 or now < read_at then
    read_at = now
    song = M.parse(D.read(CACHE .. "/music.state") or "")
    update_cover()
  end
  update_bars(now, showing)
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
      if enabled(b[1]) then run("ctl", song.source, b[1], song.player) end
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

-- Twelve bars from the sound when cava is there; low and faint until it is.
local function levels(cr, x, y, now)
  local live = M.live(now)
  D.source(cr, D.P.accent, live and 1 or 0.35)
  for i = 1, BAR_COUNT do
    local h = live and 4 + 26 * D.clamp(bars.levels[i] or 0, 0, 1) or 4
    D.capsule(cr, x + (i - 1) * 5, y - h / 2, 3, h)
    cairo_fill(cr)
  end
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
  if SHOW_BARS and bars.ok then levels(cr, 397, 62, t) else equalizer(cr, 400, 62, song.state == "playing", t) end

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
