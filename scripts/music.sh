#!/bin/sh
# Player state, cover art and controls for the island. Always run detached.
#   music.sh poll                                    -> $CACHE/music.state
#   music.sh art GEN KIND LOCATION RAWTITLE [PLAYER [ARTIST]]
#                                                    -> $CACHE/cover-GEN.png (+ .album)
#     ARTIST, when given, allows an online search for a song with no cover.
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
        # Some players (Elisa) send the cover itself as a data: URL, often over
        # 100 KB, too long to pass on: trunc() keeps just its start.
        if command -v playerctl >/dev/null; then
            echo mpris
            timeout 3 playerctl -a -i audacious metadata --format "{{playerInstance}}$TAB{{status}}$TAB{{title}}$TAB{{artist}}$TAB{{album}}$TAB{{mpris:length}}$TAB{{position}}$TAB{{trunc(mpris:artUrl, 2000)}}$TAB{{xesam:url}}" 2>/dev/null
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
    gen=$1 kind=$2 where=$3 title=$4 player=$5 artist=$6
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
                # A cover sent as a data: URL (Elisa's embedded art) is left to
                # the online search below, for one method everywhere. To use the
                # embedded cover instead, uncomment this:
                # data:*)
                #     dl="$CACHE/cover-$gen.download"
                #     [ -n "$player" ] && timeout 3 playerctl -p "$player" metadata mpris:artUrl 2>/dev/null |
                #         sed -n '1s/^data:[^,]*;base64,//p' | base64 -d >"$dl" 2>/dev/null &&
                #         [ -s "$dl" ] && make_png "$dl"
                #     rm -f "$dl" ;;
                https://*)
                    dl="$CACHE/cover-$gen.download"
                    curl -s -f -m 10 "$where" -o "$dl" && make_png "$dl"
                    rm -f "$dl" ;;
            esac ;;
    esac
    case "$kind" in file|mpris)
        [ -f "$CACHE/cover-$gen.png" ] || online "$artist" "$title" ;;
    esac
}

# A song with no cover of its own: Apple's iTunes search, by artist and title.
# Each answer, found or not, is kept in $CACHE/art, so a song is looked up once
# (a miss is tried again after a week).
online() {
    [ -n "$1" ] && [ -n "$2" ] && command -v jq >/dev/null || return 0
    mkdir -p "$CACHE/art"
    key=$(printf '%s|%s' "$(norm "$1")" "$(norm "$2")" | md5sum | cut -c1-32)
    saved="$CACHE/art/$key.jpg"
    if [ -f "$saved" ]; then make_png "$saved"; return 0; fi
    [ -n "$(find "$CACHE/art" -name "$key.none" -mtime -7 2>/dev/null)" ] && return 0
    current || return 0
    json="$CACHE/cover-$gen.json" dl="$CACHE/cover-$gen.download"
    if curl -s -f -m 10 -G https://itunes.apple.com/search --data-urlencode "term=$1 $2" \
            -d media=music -d entity=song -d limit=10 -o "$json"; then
        # The first result by the same artist, its cover at 600 px.
        url=$(jq -r --arg a "$(norm "$1")" '[.results[]?
                | ((.artistName // "") | ascii_downcase | gsub("[^a-z0-9]"; "")) as $n
                | select($n != "" and (($n | contains($a)) or ($a | contains($n))))]
                | .[0].artworkUrl100 // "" | sub("/100x100bb"; "/600x600bb")' "$json" 2>/dev/null)
        case "$url" in
            https://*) curl -s -f -m 10 "$url" -o "$dl" && make_png "$dl" ;;
            *) : >"$CACHE/art/$key.none" ;;
        esac
    fi
    [ -f "$CACHE/cover-$gen.png" ] && convert "$CACHE/cover-$gen.png" -background black -flatten -quality 88 "$saved" 2>/dev/null
    rm -f "$json" "$dl"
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
