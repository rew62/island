-- The system view. Readings come straight from /proc and /sys once a second,
-- as in Conky Mirage, and are eased towards between them.
local Y = {}
local D, S
local hw, prev_cpu, mark = nil, nil, nil
local goal = {cpu = 0, mem = 0, gpu = 0, disk = 0}
local shown = {cpu = 0, mem = 0, gpu = 0, disk = 0}
local info = {used = 0, total = 0, down = 0, up = 0}
local sampled, disk_at = -1e9, -1e9

function Y.setup(draw, settings) D, S = draw, settings end

local function first_match(pattern)
  local pipe = io.popen("ls -d " .. pattern .. " 2>/dev/null")
  local out = pipe and pipe:read("*l")
  if pipe then pipe:close() end
  return out
end

-- The busiest interface other than loopback, or the one named in the settings.
local function network()
  local best, rx, tx = nil, 0, 0
  for line in (D.read("/proc/net/dev") or ""):gmatch("[^\n]+") do
    local name, rest = line:match("^%s*([%w%-%.@_]+):%s*(.+)$")
    if name and name ~= "lo" then
      local f = {}
      for n in rest:gmatch("%d+") do f[#f + 1] = tonumber(n) end
      if #f >= 9 and (S.network == name or S.network == "auto" and f[1] + f[9] > rx + tx) then
        best, rx, tx = name, f[1], f[9]
      end
    end
  end
  if not best then mark, info.down, info.up = nil, 0, 0 return end
  -- /proc/uptime only goes forward, so a clock change is not a spike.
  local now = tonumber((D.first_line("/proc/uptime") or ""):match("^[%d%.]+")) or os.time()
  if mark and mark.name == best and now > mark.t then
    info.down = math.max(0, (rx - mark.rx) / (now - mark.t))
    info.up = math.max(0, (tx - mark.tx) / (now - mark.t))
  end
  if not mark or mark.name ~= best or now > mark.t then mark = {name = best, rx = rx, tx = tx, t = now} end
end

-- Bytes a second, down and up.
function Y.traffic() return info.down, info.up end

function Y.sample(now, dt)
  for k, v in pairs(goal) do shown[k] = shown[k] + (v - shown[k]) * (1 - math.exp(-dt / 0.35)) end
  if now - sampled < 1 and now >= sampled then return end
  sampled = now
  if not hw then hw = {gpu = first_match("/sys/class/drm/card*/device/gpu_busy_percent")} end

  local f = {}
  for n in (D.first_line("/proc/stat") or ""):gmatch("%d+") do f[#f + 1] = tonumber(n) end
  if #f >= 5 then
    local total, idle = 0, f[4] + f[5]
    for i = 1, math.min(#f, 8) do total = total + f[i] end
    if prev_cpu and total > prev_cpu[1] then
      goal.cpu = D.clamp(100 * (1 - (idle - prev_cpu[2]) / (total - prev_cpu[1])), 0, 100)
    end
    prev_cpu = {total, idle}
  end

  local mem = D.read("/proc/meminfo") or ""
  local total = tonumber(mem:match("MemTotal:%s+(%d+)")) or 1
  local used = total - (tonumber(mem:match("MemAvailable:%s+(%d+)")) or total)
  goal.mem, info.used, info.total = 100 * used / total, used / 1048576, total / 1048576

  if hw.gpu then goal.gpu = tonumber(D.first_line(hw.gpu) or "") or 0 end
  if now - disk_at > 10 or now < disk_at then
    disk_at = now
    goal.disk = tonumber(conky_parse("${fs_used_perc " .. S.disk .. "}")) or 0
  end
  network()
end

local function card(cr, col, row, glyph, name, value, percent)
  local w, h = 204, 50
  local x, y = 20 + col * (w + 10), 46 + row * (h + 8)
  D.panel(cr, x, y, w, h, 12)
  local hot = percent and percent >= 85
  local color = hot and D.P.bad or D.P.accent
  D.icon(cr, glyph, x + 21, y + 25, 16, color)
  D.label(cr, name, x + 42, y + 16, {font = D.medium, size = 10.5, alpha = D.MUTED, width = w - 54, shrink = 0.8})
  D.label(cr, value, x + 42, y + 33, {font = D.semibold, size = 15, width = w - 54})
  if percent then D.bar(cr, x + 42, y + 40, w - 56, 3, percent / 100, color) end
end

local function percent(v) return string.format("%d%%", math.floor(v + 0.5)) end
local function mbps(bytes) return D.decimal1(bytes * 8 / 1e6) .. " Mbps" end

function Y.draw(_, cr)
  local L = D.words
  D.label(cr, L.hardware, 24, 35, {font = D.semibold, size = 14})
  card(cr, 0, 0, 0xf2db, L.cpu, percent(shown.cpu), shown.cpu)
  card(cr, 0, 1, 0xf538, L.ram, D.decimal1(info.used) .. " / " .. D.decimal1(info.total) .. " GB", shown.mem)
  card(cr, 0, 2, 0xf390, L.gpu, hw and hw.gpu and percent(shown.gpu) or L.not_available, hw and hw.gpu and shown.gpu)
  card(cr, 1, 0, 0xf062, L.net_up, mbps(info.up))
  card(cr, 1, 1, 0xf063, L.net_down, mbps(info.down))
  card(cr, 1, 2, 0xf0a0, L.disk .. " " .. S.disk, percent(shown.disk), shown.disk)
end

return Y
