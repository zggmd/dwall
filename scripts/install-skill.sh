#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
dest="${CODEX_HOME:-$HOME/.codex}/skills/dwall"
if [ ! -x "$HOME/.local/bin/dwall" ] && ! command -v dwall >/dev/null 2>&1; then
    echo 'Install dwall first with ./scripts/install.sh' >&2
    exit 1
fi
if [ -e "$dest" ] || [ -L "$dest" ]; then
    echo "Skill already exists at $dest. No files changed." >&2
    exit 1
fi
mkdir -p "$(dirname "$dest")"
mkdir "$dest" "$dest/agents" "$dest/scripts"
install -m 644 skills/dwall/SKILL.md "$dest/SKILL.md"
install -m 644 skills/dwall/agents/openai.yaml "$dest/agents/openai.yaml"
install -m 644 skills/dwall/scripts/check-animation.swift "$dest/scripts/check-animation.swift"
echo "Installed $dest"
