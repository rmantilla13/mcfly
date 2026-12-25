#!/usr/bin/env bash
# Pictures of every screen at every panel size, from the demo data, for a
# layout review (and the docs). Builds first unless --no-build. --busy fills
# the demo up to a real account's size (busy_feed.py); --dark turns Dark mode on.
#
#   display/scripts/screenshots.sh [out-dir] [--no-build] [--busy] [--dark]
#
# Sizes: the 10.1" panel at scale 1.5 (1280x800), an HDMI monitor or TV
# (1920x1080), the 7" Touch Display (800x480) and the Touch Display 2 in
# portrait (720x1280). Screens: the --screen names the app takes. Needs the
# Qt the app was built with; on a Mac, CMAKE_PREFIX_PATH=/opt/homebrew/opt/qt.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
out="${1:-$root/build/screenshots}"
build=1
busy=0
for arg in "$@"; do
    case "$arg" in
        --no-build) build=0 ;;
        --busy) busy=1 ;;
        --dark) export MCFLY_DARK_MODE=on ;;
    esac
done
if [ "$build" = 1 ]; then
    cmake -S "$root/display" -B "$root/build/display" -DCMAKE_BUILD_TYPE=Release \
        ${CMAKE_PREFIX_PATH:+-DCMAKE_PREFIX_PATH="$CMAKE_PREFIX_PATH"} >/dev/null
    cmake --build "$root/build/display" --target mcfly-display -j"$(sysctl -n hw.ncpu 2>/dev/null || nproc)" >/dev/null
fi
app="${MCFLY_SHOT_APP:-$root/build/display/mcfly-display}"
mkdir -p "$out"
if [ "$busy" = 1 ]; then
    python3 "$root/display/scripts/busy_feed.py" "$out/busy-feed.json"
    export MCFLY_DEMO_FEED="$out/busy-feed.json"
fi
sizes="${MCFLY_SHOT_SIZES:-1280x800 1920x1080 800x480 720x1280}"
screens="${MCFLY_SHOT_SCREENS:-home briefs markets news projects boards calendar games messages more setup saver ask settings}"
export QT_QPA_PLATFORM=offscreen QT_QUICK_CONTROLS_STYLE=Basic
shoot() { # one picture: <screen> <size>
    local file="$out/${1//\//-}-$2.png"
    if "$app" --demo --windowed --no-keyboard --size "$2" --screen "$1" --screenshot "$file" >"${file%.png}.log" 2>&1; then
        echo "ok    $file"
    else
        echo "FAIL  $1 at $2 (see ${file%.png}.log)"
    fi
}
export -f shoot
export app out
# Six at a time: each waits a few seconds for its data and first frames.
for size in $sizes; do
    for screen in $screens; do
        echo "$screen $size"
    done
done | xargs -P 6 -L 1 bash -c 'shoot "$0" "$1"'
