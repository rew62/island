-- Settings for the island. Restart it with ./island.sh after a change.
return {
  scale = 1.0,                 -- size of everything; 1.0 suits a 1440p screen

  -- Weather: "auto" finds you by IP address; or "City, CC"; or "lat, lon, Name".
  location = "auto",
  units = "auto",              -- "auto" goes by the location's country; or "imperial", "metric"
  weather_minutes = 15,

  -- "auto" is the system's language; or "en", "es": any file in lang/.
  language = "auto",

  -- "auto" follows the system's regional format.
  clock = "auto",              -- or "12h", "24h"
  week_starts = "auto",        -- or "sunday", "monday"
  disk = "/",                  -- mount point shown in the system view
  network = "auto",            -- "auto" is the busiest interface; or a name

  idle_close = 6,              -- seconds after the mouse leaves; 0 = never (off: commented out in island.lua)
  first_view = 1,              -- 1 calendar, 2 system, 3 weather, 4 music

  -- "auto" matches the wallpaper behind the island, checked when it starts.
  theme = "auto",              -- or "dark", "light"
  network_dots = true,         -- in the pill: red upload, green download
  music_bars = true,           -- music view: bars from the actual sound (needs cava)
  online_covers = true,        -- music view: look up a missing cover online (iTunes search)

  accent = {0.31, 0.76, 0.97},
  background = {0.045, 0.05, 0.07},
  light_accent = {0.02, 0.44, 0.80},
  light_background = {0.90, 0.92, 0.95},
  opacity = 0.95,
  font = "Inter Tight",        -- needs its Medium and SemiBold styles
}
