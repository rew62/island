#!/bin/sh
# Player state, cover art and controls for the island. Always run detached.
#   music.sh poll                                    -> $CACHE/music.state
#   music.sh art GEN KIND LOCATION RAWTITLE          -> $CACHE/cover-GEN.png (+ .album)
#   music.sh ctl audacious|pianobar|mpris prev|play|next [PLAYER]
CACHE="$HOME/.cache/conky-island"
PIANO="$HOME/.config/pianobar"
TAB=$(printf '\t')
mkdir -p "$CACHE"

poll() {
    exec 9>"$CACHE/music.lock"; flock -n 9 || exit 0
    tmp="$CACHE/music.state.tmp"
    piano=""
    if pidof pianobar >/dev/null; then piano=$(head -n1 "$HOME/.cache/conky/pianobar-widget.status" 2>/dev/null); fi
    {
        # Line 1 is Pianobar's (empty when it is not running), the rest Audacious's.
        printf '%s\n' "$piano"
        if pidof audacious >/dev/null; then
            echo audacious
            timeout 3 audtool playback-status current-song-tuple-data title \
                current-song-tuple-data artist current-song-tuple-data album \
                current-song-length-seconds current-song-output-length-seconds \
                current-song-filename 2>/dev/null
        fi
        # Every other player that speaks MPRIS (Spotify, browsers, VLC...), one
        # line each. Audacious is read above, with more detail about streams.
        if command -v playerctl >/dev/null; then
            echo mpris
            timeout 3 playerctl -a -i audacious metadata --format "{{playerInstance}}$TAB{{status}}$TAB{{title}}$TAB{{artist}}$TAB{{album}}$TAB{{mpris:length}}$TAB{{position}}$TAB{{mpris:artUrl}}$TAB{{xesam:url}}" 2>/dev/null
        fi
    } >"$tmp"
    mv -f "$tmp" "$CACHE/music.state"
}

current() { [ "$(cat "$CACHE/cover.gen" 2>/dev/null)" = "$gen" ]; }
norm() { printf '%s' "$1" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9'; }

make_png() {
    part="$CACHE/cover-$gen.part.png"
    convert "$1[0]" -resize '280x280^' -gravity center -extent 280x280 "png32:$part" 2>/dev/null &&
        current && mv -f "$part" "$CACHE/cover-$gen.png"
    rm -f "$part"
}

# Radio Paradise's streams carry no art; its public feed names the cover. The
# feed and the buffered stream can disagree for a while, hence the retries.
radio_paradise() {
    case "$1" in
        *mellow*) chan=1 ;; *rock*) chan=2 ;; *global*|*eclectic*) chan=3 ;; *) chan=0 ;;
    esac
    want=$(norm "$2"); json="$CACHE/rp-$gen.json"; jpg="$CACHE/rp-$gen.jpg"
    for _ in 1 2 3 4 5 6 7 8; do
        current || break
        if curl -s -f -m 10 "https://api.radioparadise.com/api/now_playing?chan=$chan" -o "$json"; then
            got=$(norm "$(jq -r '.title // ""' "$json")")
            cover=$(jq -r '.cover // ""' "$json")
            if [ -n "$got" ] && [ "${want#*"$got"}" != "$want" ]; then
                jq -r '(.album // "") + (if (.year // "") != "" then " (\(.year))" else "" end)' "$json" >"$CACHE/cover-$gen.album"
                case "$cover" in https://*) curl -s -f -m 10 "$cover" -o "$jpg" && make_png "$jpg" ;; esac
                break
            fi
        fi
        sleep 5
    done
    rm -f "$json" "$jpg"
}

art() {
    gen=$1 kind=$2 where=$3 title=$4
    find "$CACHE" -maxdepth 1 \( -name 'cover-*' -o -name 'rp-*' \) ! -name "*-$gen.*" -delete
    case "$kind" in
        pianobar) [ -f "$PIANO/coverArt.jpg" ] && { sleep 1; make_png "$PIANO/coverArt.jpg"; } ;;
        stream)   case "$where" in *[Rr]adioparadise.com*) radio_paradise "$where" "$title" ;; esac ;;
        file)
            url=$(playerctl -p audacious metadata mpris:artUrl 2>/dev/null)
            case "$url" in
                file://*) found=$(python3 -I -c 'import sys,urllib.parse as u; print(u.unquote(sys.argv[1][7:]))' "$url") ;;
                *) found="" ;;
            esac
            if [ ! -f "$found" ]; then
                found=$(find "$(dirname -- "$where")" -maxdepth 1 -type f 2>/dev/null |
                    grep -iE '/(cover|folder|front|album|albumart)\.(jpe?g|png)$' | head -n1)
            fi
            [ -f "$found" ] && make_png "$found" ;;
        mpris)
            case "$where" in
                file://*)
                    found=$(python3 -I -c 'import sys,urllib.parse as u; print(u.unquote(sys.argv[1][7:]))' "$where")
                    [ -f "$found" ] && make_png "$found" ;;
                https://*)
                    dl="$CACHE/cover-$gen.download"
                    curl -s -f -m 10 "$where" -o "$dl" && make_png "$dl"
                    rm -f "$dl" ;;
            esac ;;
    esac
}

ctl() {
    if [ "$1" = mpris ]; then
        case "$2" in prev) action=previous ;; play) action=play-pause ;; next) action=next ;; *) exit 0 ;; esac
        [ -n "$3" ] && timeout 3 playerctl -p "$3" "$action"
    elif [ "$1" = audacious ]; then
        case "$2" in
            prev) audtool playlist-reverse ;; play) audtool playback-playpause ;; next) audtool playlist-advance ;;
        esac
    elif [ -p "$PIANO/ctl" ]; then
        case "$2" in play) key=p ;; next) key=n ;; *) exit 0 ;; esac
        # Opening a FIFO nobody reads would hang, so it gets a second at most.
        timeout 1 sh -c 'printf %s "$1" >"$2"' _ "$key" "$PIANO/ctl"
    fi
    sleep 0.2; poll
}

cmd=$1; shift
case "$cmd" in poll|art|ctl) "$cmd" "$@" ;; *) exit 2 ;; esac
