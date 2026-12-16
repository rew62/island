-- English, and the fallback for anything missing from another language.
-- To add a language, copy this file to its two-letter code (fr.lua, de.lua)
-- and translate the text on the right. Keep %d and %s where they are.
return {
  months = {"January", "February", "March", "April", "May", "June", "July",
            "August", "September", "October", "November", "December"},
  -- Both lists start on Sunday.
  days = {"Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"},
  days_short = {"Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"},
  am = "AM",
  pm = "PM",
  today = "Today",

  hardware = "Hardware monitor",
  cpu = "CPU",
  ram = "RAM",
  gpu = "GPU",
  net_up = "NET UP",
  net_down = "NET DOWN",
  disk = "DISK",
  not_available = "n/a",

  weather = "Weather",
  wind = "Wind",
  feels_like = "Feels like",
  humidity = "Humidity",
  updated_hours = "Updated %d h ago",
  weather_waiting = "Getting the weather…",
  weather_missing = "Weather unavailable",
  weather_retry = "It will try again in a few minutes",

  nothing_playing = "Nothing playing",
  start_player = "Start Audacious or Pianobar",
  press_play = "Press play to resume",
  unknown_title = "Unknown title",
  live = "LIVE",

  -- By WMO weather code.
  conditions = {
    [0] = "Clear", [1] = "Mostly clear", [2] = "Partly cloudy", [3] = "Overcast",
    [45] = "Fog", [48] = "Freezing fog",
    [51] = "Light drizzle", [53] = "Drizzle", [55] = "Heavy drizzle",
    [56] = "Freezing drizzle", [57] = "Freezing drizzle",
    [61] = "Light rain", [63] = "Rain", [65] = "Heavy rain",
    [66] = "Freezing rain", [67] = "Freezing rain",
    [71] = "Light snow", [73] = "Snow", [75] = "Heavy snow", [77] = "Snow grains",
    [80] = "Light showers", [81] = "Showers", [82] = "Heavy showers",
    [85] = "Snow showers", [86] = "Heavy snow showers",
    [95] = "Thunderstorm", [96] = "Thunderstorm with hail", [99] = "Thunderstorm with hail",
  },
}
