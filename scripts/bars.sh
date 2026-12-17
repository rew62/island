#!/bin/sh
# Sound levels for the music view's bars, measured by cava. Started by
# lib/music.lua while a song plays on the open card; stops by itself when the
# island stops writing its heartbeat. Nothing is recorded or kept: cava only
# turns the sound output into twelve numbers, many times a second.
#   bars.sh RUNDIR      -> RUNDIR/bars: "count;level;level;..." (levels 0-100)
RUN=$1
[ -n "$RUN" ] || exit 2
mkdir -p "$RUN" || exit 1
exec 8>"$RUN/bars.lock"
flock -n 8 || exit 0
if ! command -v cava >/dev/null; then
    echo none >"$RUN/bars"
    exit 0
fi

cat >"$RUN/cava.conf" <<'EOF'
[general]
bars = 12
framerate = 30

[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
ascii_max_range = 100
bar_delimiter = 59
frame_delimiter = 10
channels = mono
EOF

# One write per frame, with shell builtins only. Once a second, the island's
# heartbeat is checked; three seconds without a change and the loop ends,
# which closes the pipe and stops cava.
cava -p "$RUN/cava.conf" 2>/dev/null | {
    count=0 seen="" still=0
    while IFS= read -r frame; do
        count=$((count + 1))
        printf '%s;%s\n' "$count" "$frame" >"$RUN/bars"
        [ $((count % 30)) -eq 0 ] || continue
        beat=""
        { read -r beat <"$RUN/beat"; } 2>/dev/null
        if [ "$beat" = "$seen" ]; then
            still=$((still + 1))
            [ "$still" -ge 3 ] && break
        else
            still=0 seen=$beat
        fi
    done
}
