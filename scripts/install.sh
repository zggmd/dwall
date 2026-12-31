#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
bin="$HOME/.local/bin"
if [ -e "$bin/dwall" ] && [ "${1:-}" != "--update" ]; then
    echo "Existing $bin/dwall. Use scripts/install.sh --update to replace it." >&2
    exit 1
fi
swift build --build-system native -c release -Xswiftc -Osize
mkdir -p "$bin"
install -m 755 .build/release/dwall "$bin/dwall"
echo "Installed $bin/dwall"
echo 'Add $HOME/.local/bin to PATH if needed.'
