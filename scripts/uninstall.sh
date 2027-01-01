#!/bin/sh
set -eu
bin="$HOME/.local/bin/dwall"
if [ ! -x "$bin" ]; then
    echo "No installation at $bin"
    exit 0
fi
"$bin" autostart off
"$bin" stop
if "$bin" --help | grep -q 'dwall keepalive '; then
    "$bin" keepalive off
fi
rm -f "$bin"
echo 'Removed dwall. Settings and optimized files were kept.'
