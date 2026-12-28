#!/usr/bin/env bash
# The small pictures Settings and the console's Customize show beside each home
# screen, screen saver, backdrop and weather: drawn by the display itself from
# the demo data, light and dark. Run it again when one of them changes its look.
#
#   MCFLY_SHOT_APP=/usr/local/bin/mcfly-display display/scripts/previews.sh
#
# It needs a GPU (the backdrops are shaders) and ffmpeg. On a Pi, beside the
# running kiosk: set QT_QPA_PLATFORM=eglfs, QT_QPA_EGLFS_INTEGRATION=eglfs_kms and
# QT_QPA_EGLFS_KMS_CONFIG to a file with {"headless": "1280x800", "device": "/dev/dri/renderD128"}.
# Run it by day, so the calendar in the pictures still has something in it.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
app="${MCFLY_SHOT_APP:-$root/build/display/mcfly-display}"
out="$root/display/resources/previews"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$out" "$root/admin/public/previews"
export QT_QUICK_CONTROLS_STYLE=Basic MCFLY_VOICE_URL=ws://127.0.0.1:1 MCFLY_NIGHT_MODE=off MCFLY_MOOD=day
export app out tmp
shoot() { # <name> <light|dark> <screen> [VAR=value...]
    local file="$1-$2" dark=off screen="$3"
    if [ "$2" = dark ]; then dark=on; fi
    shift 3
    mkdir -p "$tmp/$file"
    # Settings of its own: never the ones of the display this may be running on.
    env HOME="$tmp/$file" XDG_CONFIG_HOME="$tmp/$file" MCFLY_DARK_MODE="$dark" MCFLY_BACKDROP=arc MCFLY_WEATHER=off "$@" \
        "$app" --demo --windowed --no-keyboard --size 1280x800 --screen "$screen" --screenshot "$tmp/$file.png" >"$tmp/$file.log" 2>&1 || { cat "$tmp/$file.log" >&2; return 1; }
    if grep -q "drawing in software" "$tmp/$file.log"; then echo "$file: no GPU, so no backdrop" >&2; return 1; fi
    ffmpeg -nostdin -v error -y -i "$tmp/$file.png" -vf scale=480:300:flags=lanczos -q:v 4 "$out/$file.jpg"
    echo "$file"
}
export -f shoot
for look in light dark; do
    for id in today bento assistant; do echo "home-$id $look home MCFLY_HOME_LAYOUT=$id"; done
    for id in ambient headlines clock poster split dayline bento dial ticker; do echo "saver-$id $look saver MCFLY_SCREENSAVER=$id"; done
    for id in mesh arc ribbons dawn silk pillars; do echo "backdrop-$id $look saver MCFLY_SCREENSAVER=clock MCFLY_BACKDROP=$id"; done
    for id in off snow petals fireflies leaves; do echo "weather-$id $look saver MCFLY_SCREENSAVER=clock MCFLY_WEATHER=$id"; done
done | xargs -P 2 -L 1 bash -euo pipefail -c 'shoot "$@"' _
cp "$out"/*.jpg "$root/admin/public/previews/"
