-- Fills in the "auto" settings from the system: the clock, the week start and
-- the decimal mark from its regional format, the words from its language.
local function capture(command)
  local pipe = io.popen(command .. " 2>/dev/null")
  local out = pipe and pipe:read("*a") or ""
  if pipe then pipe:close() end
  return "\n" .. out
end

local function set(name)
  local value = os.getenv(name)
  return value ~= "" and value or nil
end

local function load_language(dir, code)
  if not code:match("^%l%l%l?$") then return nil end
  local chunk = loadfile(dir .. "/lang/" .. code .. ".lua", "t", {})
  return chunk and chunk()
end

-- The languages to try, first choice first: LANGUAGE's list, then the locale.
local function wanted()
  local system = set("LC_ALL") or set("LC_MESSAGES") or set("LANG") or "C"
  local list = {}
  if not (system:match("^C$") or system:match("^C%.") or system == "POSIX") then
    for name in (set("LANGUAGE") or ""):gmatch("[^:]+") do list[#list + 1] = name end
  end
  list[#list + 1] = system
  return list
end

return function(S, dir)
  local info = capture("locale -k LC_TIME LC_NUMERIC")

  if S.clock == "auto" then
    -- A 12-hour format uses %r, %I, %l or %p.
    local format = info:match('\nt_fmt="([^"\n]*)"') or ""
    S.clock = format:match("%%[%-_0^#EO]*[rIlpP]") and "12h" or "24h"
  end

  if S.week_starts == "auto" then
    -- first_weekday counts from week-1stday, which is a Sunday or a Monday.
    local first = tonumber(info:match("\nfirst_weekday=(%d+)")) or 1
    if info:match("\nweek%-1stday=19971201") then first = first + 1 end
    S.week_starts = first % 7 == 2 and "monday" or "sunday"
  end

  local decimal = info:match('\ndecimal_point="([^"\n]+)"') or "."

  local setting = S.language or "auto"
  local english = load_language(dir, "en")
  local code, words = "en", nil
  for _, name in ipairs(setting == "auto" and wanted() or {setting}) do
    local short = name:lower():match("^%l+") or ""
    words = load_language(dir, short)
    if words then code = short break end
  end
  words = words or english
  if words ~= english then
    setmetatable(words, {__index = english})
    if words.conditions then setmetatable(words.conditions, {__index = english.conditions}) end
  end
  S.language = code
  return S, words, decimal
end
