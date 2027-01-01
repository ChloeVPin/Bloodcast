#!/bin/sh
# Opens the Bloodcast that was built on two displays of a Sway without a screen. It opens where the keyboard is, also after
# Settings was closed on the other one.
set -eu
cd "$(dirname "$0")/../.."
for tool in sway swaymsg grim; do command -v $tool > /dev/null || { echo "skip display: this needs $tool"; exit 0; }; done
if [ "${1:-}" != inside ]; then
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    mkdir -p -m700 "$tmp/home/.config/bloodcast" "$tmp/run"
    : > "$tmp/home/.config/bloodcast/settings.txt"
    printf '#!/bin/sh\n"%s" inside > "%s" 2>&1\nswaymsg exit\n' "$PWD/tests/native/display_linux.sh" "$tmp/said" > "$tmp/start"
    chmod +x "$tmp/start"
    printf 'output * bg #285577 solid_color\nexec %s\n' "$tmp/start" > "$tmp/config"
    env -u DISPLAY -u WAYLAND_DISPLAY -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_CACHE_HOME -u XDG_STATE_HOME HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" XDG_CURRENT_DESKTOP=sway LIBGL_ALWAYS_SOFTWARE=1 \
        WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=2 WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman timeout 40 dbus-run-session -- sway -c "$tmp/config" > "$tmp/log" 2>&1 || true
    cat "$tmp/said"
    ! grep -q FAIL "$tmp/said" && grep -q ok "$tmp/said"
    exit
fi

shoot() { for i in 1 2; do grim -t ppm -o HEADLESS-$i "$XDG_RUNTIME_DIR/$1-$i"; done; }
opens_on() { # DISPLAY WHAT
    swaymsg -q focus output "HEADLESS-$1"
    sleep 0.3
    shoot before
    ./bloodcast toggle
    sleep 1.5
    shoot after
    on=
    for i in 1 2; do cmp -s "$XDG_RUNTIME_DIR/before-$i" "$XDG_RUNTIME_DIR/after-$i" || on="$on$i"; done
    if [ "$on" = "$1" ]; then echo "ok   display: $2"; else echo "FAIL display: $2 (it is on <$on>, the keyboard on $1)"; fi
    ./bloodcast toggle
    sleep 0.7
}
./bloodcast --autostart > /dev/null 2>&1 &
n=0
until [ -S "$XDG_RUNTIME_DIR/bloodcast.sock" ] || [ $n -ge 50 ]; do n=$((n + 1)); sleep 0.1; done
sleep 2
./bloodcast toggle
sleep 1.5
./bloodcast toggle
sleep 0.7
opens_on 1 "the search opens on the first display"
opens_on 2 "it opens on the second one"
swaymsg -q focus output HEADLESS-1
./bloodcast settings
sleep 2
swaymsg -q '[title="Bloodcast Settings"] kill'
sleep 1
opens_on 2 "it opens where the keyboard is after Settings was closed on the other one"
./bloodcast quit
