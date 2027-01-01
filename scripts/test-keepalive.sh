#!/bin/sh
# Runs a second dynamic wallpaper briefly. Only use with a local test video.
set -eu
cd "$(dirname "$0")/.."
bin=.build/release/dwall
video=${1:?Pass an absolute path to a test video}
DWALL_HOME="$(mktemp -d /tmp/dwall-test.XXXXXXXX)"
export DWALL_HOME
plist="$DWALL_HOME/Library/Application Support/dwall/renderer.plist"
[ "$("$bin" keepalive status)" = "Keepalive off" ]
[ "$("$bin" status)" = "Stopped" ]
cleanup() {
    "$bin" stop
    "$bin" keepalive off
    rm -rf "$DWALL_HOME"
}
trap cleanup EXIT
"$bin" keepalive on
[ "$("$bin" status)" = "Stopped" ]
"$bin" power performance
# Playlist mode ensures a single-frame file never changes the system wallpaper.
"$bin" set "$video" --order sequential --display all
"$bin" keepalive status
label=$(plutil -extract Label raw "$plist")
case "$label" in local.dwall.renderer.?*) ;; *) exit 1 ;; esac
job="gui/$(id -u)/$label"
pid() { "$bin" status | awk '/^PID /{print $2}'; }
old=$(pid)
[ -n "$old" ]
launchctl kill SIGKILL "$job"
for i in $(seq 1 20); do
    sleep 1
    if "$bin" status | grep -q '^Playlist sequential '; then
        new=$(pid)
        if [ -n "$new" ] && [ "$new" != "$old" ]; then break; fi
    fi
done
"$bin" status
[ -n "${new:-}" ] && [ "$old" != "$new" ] || exit 1
"$bin" stop
sleep 12
[ "$("$bin" status)" = "Stopped" ]
if launchctl print "$job" >/dev/null 2>&1; then exit 1; fi
"$bin" set "$video" --order sequential
"$bin" keepalive off
[ -n "$(pid)" ]
"$bin" keepalive on
[ -n "$(pid)" ]
launchctl kill SIGKILL "$job"
sleep 1
"$bin" stop
sleep 12
[ "$("$bin" status)" = "Stopped" ]
echo 'Keepalive recovery, explicit stop, live toggles and pending restart cancellation passed.'
