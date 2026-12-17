# island

A Dynamic Island for [Conky](https://github.com/brndnmtthws/conky), drawn with Lua and Cairo.

![The closed pill, and the calendar, system, weather and music views in dark mode, with the pill, another month and the weather in light mode below](screenshot.png)

*The closed pill and its four views. The card shows one view at a time.*

Closed, it is a small pill with the weather, time and temperature. Click it and it grows into a card with four views:

| View | Shows |
|---|---|
| Calendar | Today, and the month with today marked; arrows show other months |
| System | CPU, RAM, GPU, disk, and network up and down |
| Weather | Conditions, temperature, wind, feels-like and humidity |
| Music | Cover, track, progress and controls for Audacious, Pianobar or any MPRIS player (Spotify, browsers, VLC…), with bars that follow the sound |

> Runs on X11 and Wayland. `island.sh` picks the right version for your session; see [Wayland](#wayland) for what differs there.

## Controls

| Action | Result |
|---|---|
| Click the pill | Open |
| Mouse wheel over the card | Next or previous view |
| Click a dot on the right edge | Go to that view |
| Click an arrow beside the month | Previous or next month |
| Click "Today", shown on other months | Back to the current month |
| Click an empty part of the card | Close |
| Ctrl+left-click | Save the window's position to `island.conf` |
| Ctrl+right-click | Quit |

Clicks outside the visible pill or card pass through to the desktop.

## Requirements

- X11 with a compositor, or Wayland (see [Wayland](#wayland))
- Conky with Lua, Cairo, ARGB and mouse event support (developed on 1.19.8)
- Python 3, for the weather and the click region
- Fonts: Inter Tight (Regular, Medium, SemiBold) and Font Awesome 6 Free Solid
- `xdotool`, to save the position
- Optional, for `theme = "auto"`: Pillow (`python3-pil`), `xwininfo` and `xrandr`

For the music view: ImageMagick (`convert`); `audtool` for Audacious; `playerctl` (2.4 or later) for other players (Spotify, browsers, VLC and anything else that supports MPRIS) and for Audacious's embedded cover art; `curl` and `jq` for online covers; and optionally `cava`, for bars that follow the sound.

## Running it

```sh
git clone https://github.com/rew62/island.git
cd island
./island.sh        # start or restart in the background
./island.sh -f     # stay in the foreground and show errors
```

To start it at login, add `island.sh` to your desktop's startup applications. It sits below other windows, at the top centre of the screen. `alignment`, `gap_x` and `gap_y` in `island.conf` (on Wayland, `wayland/island.conf`) move it.

## Wayland

`island.sh` chooses like this:

| Session | Version |
|---|---|
| X11 | X11 |
| Wayland | Wayland |
| Wayland on GNOME, or with an unsuitable Conky | X11, through XWayland; it prints the reason |

`./island.sh --x11` uses the X11 version on any desktop. The Wayland version needs Conky 1.24 or later with Wayland support, and a compositor with `wlr-layer-shell`. It was tested on KDE Plasma 6.8 with Conky 1.24.2; Sway, Hyprland and similar should work but are untested. GNOME has no `wlr-layer-shell`.

The views, languages and `settings.lua` are shared with the X11 version. These things differ:

- `alignment`, `gap_x` and `gap_y` in `wayland/island.conf` set the position. Ctrl+left-click does nothing.
- Clicks beside the closed pill, within the area of the open card, don't reach the desktop.
- Conky 1.24.2 hangs on a normal exit on Wayland. `island.sh` and Ctrl+right-click get round this; to stop it by hand, use `pkill -KILL -f wayland/island.conf`.
- The log is `~/.cache/conky-island/island-wayland.log`.

## Settings

Edit `settings.lua`, then run `./island.sh`.

| Setting | Meaning |
|---|---|
| `scale` | Size of everything; 1.0 suits a 1440p screen |
| `location` | `"auto"` (by IP address), `"City, CC"` or `"lat, lon, Name"` |
| `language` | `"auto"` (the system's language) or a file in `lang/`: `"en"`, `"es"` |
| `units` | `"auto"` (by the location's country), `"imperial"` (°F, mph) or `"metric"` (°C, km/h). With `"auto"`, the UK gets °C and mph |
| `weather_minutes` | Minutes between weather updates |
| `clock` | `"auto"` (by the system's regional format, `LC_TIME`), `"12h"` or `"24h"` |
| `week_starts` | `"auto"` (as `clock`), `"sunday"` or `"monday"` |
| `disk` | Mount point in the system view |
| `network` | `"auto"` (busiest interface) or an interface name |
| `idle_close` | Seconds before auto-close; see below |
| `first_view` | 1 calendar, 2 system, 3 weather, 4 music |
| `theme` | `"auto"` (by the wallpaper, or on Wayland by the desktop's preference), `"dark"` or `"light"`; see below |
| `network_dots` | `true` or `false`: the network dots in the pill |
| `music_bars` | `true` or `false`: in the music view, bars that follow the sound (needs `cava`; without it, a simple animation) |
| `online_covers` | `true` or `false`: when a song has no cover image file or web link, look one up online by artist and title |
| `accent`, `background` | Colours in dark mode |
| `light_accent`, `light_background` | Colours in light mode |
| `opacity`, `font` | Appearance in both |

### Light and dark

With `theme = "auto"`, the island checks the wallpaper behind it once, when it starts. After changing the wallpaper, run `./island.sh`. If the wallpaper can't be read, it stays dark.

On Wayland the check can't find the island's window, so `"auto"` follows the desktop's preference instead: the colour scheme on KDE Plasma, or the `color-scheme` setting (`gsettings`) elsewhere. Without a preference, it stays dark. After switching the desktop between light and dark, run `./island.sh`.

### Network dots

In the pill, the red dot is upload and the green one below it is download. Each is faint grey when quiet and gets brighter with more traffic.

### Languages

English and Spanish are included; other systems get English. To add a language, copy `lang/en.lua` to its two-letter code, such as `lang/fr.lua`, and translate the text. Anything left out appears in English. The default font covers Latin, Greek and Cyrillic; other scripts need a different `font`, and right-to-left or joined scripts won't draw correctly.

Translations are welcome: open a pull request with your `lang/xx.lua`, or open an issue to ask for a language.

### Auto-close

Auto-close after the mouse leaves is currently off. To turn it on, uncomment the `S.idle_close` line in `island.lua`.

## Notes

- **GPU:** usage is read from `gpu_busy_percent`, which the amdgpu driver provides. Other cards show "n/a".
- **Pianobar:** track details come from `~/.cache/conky/pianobar-widget.status`, written by the bridge script in WindingRingsColorPianobar, which must be running. The buttons need a control FIFO at `~/.config/pianobar/ctl`. Pianobar has no "previous".
- **Network use:** weather comes from [Open-Meteo](https://open-meteo.com). With `location = "auto"`, an IP lookup service (ipinfo.io, or ipapi.co as a fallback, both over HTTPS) is also contacted. With `units = "auto"` and coordinates as the location, so is bigdatacloud.net, to find the country. Radio Paradise is contacted only while one of its streams plays and the card is open. A player's online cover (Spotify's, for example) is downloaded over HTTPS when its song changes while the card is open. With `online_covers = true`, a song with no cover image file or web link (for MPRIS players, a cover embedded in the song file is not used) has its artist and title sent to Apple's iTunes search, over HTTPS, the first time it plays on the open card; the answer is kept in `~/.cache/conky-island/art`, so each song is looked up once.
- **Sound levels:** while a song plays on the open music view, `cava` listens to the sound output to measure twelve levels for the bars. Nothing is recorded, saved or sent; cava stops within a few seconds of pausing, changing view or closing the card. Its frames go to `$XDG_RUNTIME_DIR/conky-island`, in memory.
- **Cache and logs:** `~/.cache/conky-island`. Look in `island.log` and `mirage.log` there if something is wrong.

## Files

| File | Purpose |
|---|---|
| `island.sh` | Starts or restarts the right version for the session |
| `island.conf` | Conky window on X11 |
| `island.lua` | Animation, scrolling and mouse handling |
| `settings.lua` | Settings |
| `lang/` | The words, one file per language |
| `lib/` | Drawing helpers, the light and dark colours (`theme.lua`) and one file per view |
| `scripts/mirage.py` | Weather fetching, the click region and the wallpaper check |
| `scripts/music.sh` | Player state, cover art and controls |
| `scripts/bars.sh` | Sound levels for the music view's bars, from cava |
| `wayland/` | Window and adapter for Wayland |

## Credits and licences

This project builds on other people's work:

- **Conky-Mirage** by [alexsson](https://github.com/alexsson-xexpanderx), from [Conky-themes](https://github.com/alexsson-xexpanderx/Conky-themes). `scripts/mirage.py` comes from it, modified here for automatic units and languages, and the weather icons, shapes, text helpers and system readings in `lib/draw.lua` and `lib/system.lua` are adapted from it. Its author gave permission to publish this modified version (December 2026). That repository has no licence, so its author keeps all other rights.
- **WindingRingsColorPianobar** by [Wolvrik](https://github.com/wolvrik-v1), from [conky-configs](https://github.com/wolvrik-v1/conky-configs). The music view (`lib/music.lua`, `scripts/music.sh`) is adapted from a version of it extended by rew62 with Audacious, Radio Paradise and MPRIS support. Most of that repository is MIT, but its author releases this widget's Lua under [CC BY-NC-SA 3.0](https://creativecommons.org/licenses/by-nc-sa/3.0/): credit, non-commercial use only, and share adaptations under the same terms.
- **Air Clock** and **Ring** (2009) by Alison Pitt ([londonali1010](http://www.deviantart.com/londonali1010)), the CC BY-NC-SA 3.0 designs that widget descends from.

Weather data is from [Open-Meteo](https://open-meteo.com).
