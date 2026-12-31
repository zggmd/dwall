#!/bin/sh
# Run after "dwall set" to sample the renderer without changing the desktop.
set -eu
cd "$(dirname "$0")/.."
seconds=${1:-60}
bin=.build/release/dwall
if [ ! -x "$bin" ]; then bin=./dwall; fi
if [ ! -x "$bin" ]; then bin=dwall; fi
pid=$("$bin" status | awk '/^PID /{print $2;exit}')
if [ -z "$pid" ]; then echo 'Start a wallpaper first.' >&2; exit 1; fi
tmp=$(mktemp -d)
trap 'rm -f "$tmp/sample"; rmdir "$tmp"' EXIT
clang -O2 scripts/sample.c -o "$tmp/sample"
"$tmp/sample" "$pid" "$seconds"
