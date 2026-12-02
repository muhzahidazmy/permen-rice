#!/usr/bin/env bash
# Refresh this repository's home/ tree from the live Permen setup in $HOME.
# Maintainer tool: run it on the machine where the rice is developed, review
# `git diff`, then commit. It never copies photos, caches, backups or secrets.
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
dest="$repo/home"
src="$HOME"

# Everything that makes up the rice, relative to $HOME.
paths=(
  .config/quickshell/permen
  .config/quickshell/permen-lock
  .config/quickshell/permen-login
  .config/quickshell/z4u10-host-notch
  .config/niri/permen.kdl
  .config/niri/permen-binds.kdl
  .config/niri/macshell-input.kdl
  .config/ghostty/config.ghostty
  .config/ghostty/permen.css
  .config/fish/permen-colors.fish
  .config/fish/permen-terminal.fish
  .config/starship.toml
  .config/fuzzel/fuzzel.ini
  .config/btop/btop.conf
  .config/btop/themes/permen.theme
  .config/cava/config
  .config/cava/shaders
  .config/fastfetch/config.jsonc
  .config/fastfetch/permen.png
  .config/fastfetch/permen.txt
  .config/fastfetch/generate-logo.py
  .config/gtk-3.0/gtk.css
  .config/gtk-3.0/settings.ini
  .config/gtk-4.0/gtk.css
  .config/gtk-4.0/settings.ini
  .config/kitty/permen.conf
  .config/environment.d/60-permen.conf
  .config/environment.d/95-permen-terminal.conf
  .config/xdg-terminals.list
  .config/systemd/user/permen-shell.service
  .config/systemd/user/permen-sleep-lock.service
  .config/systemd/user/permen-nightlight.service
  .local/bin/z4u10-host-notch
  .local/share/z4u10-host-notch
  .local/share/fonts/permen
)

excludes=(
  --exclude='.backups/' --exclude='__pycache__/' --exclude='*.pyc'
  --exclude='*.bak*' --exclude='*.backup*' --exclude='*.orig'
  # Personal pictures: the login screen reads AccountsService icons instead.
  --exclude='images/reference.png'
  --exclude='assets/permen/*.jpg' --exclude='assets/permen/*.jpeg' --exclude='assets/permen/*.png'
)

rm -rf "$dest"
for path in "${paths[@]}"; do
  if [[ ! -e "$src/$path" ]]; then
    echo "skip (missing): $path" >&2
    continue
  fi
  mkdir -p "$dest/$(dirname "$path")"
  if [[ -d "$src/$path" ]]; then
    rsync -a "${excludes[@]}" "$src/$path/" "$dest/$path/"
  else
    rsync -a "$src/$path" "$dest/$path"
  fi
done

# Docs and metadata may mention the maintainer's home folder; show it as ~.
grep -rlZ --include='*.md' --include='*.json' --include='*.txt' -e "$HOME" "$dest" 2>/dev/null \
  | xargs -0r sed -i "s|$HOME|~|g"

# Refuse to continue if a home path or secret-looking value slipped into code.
if grep -rIl --exclude-dir=DCommon -e "$HOME" "$dest" >/dev/null 2>&1; then
  echo "error: files still contain $HOME:" >&2
  grep -rIl --exclude-dir=DCommon -e "$HOME" "$dest" >&2
  exit 1
fi
if grep -rIEl --exclude-dir=DCommon '(\bgh[pousr]_[A-Za-z0-9]{36}\b|github_pat_[A-Za-z0-9_]{50,}|\bsk-[A-Za-z0-9_-]{20,}|\bAKIA[0-9A-Z]{16}\b|BEGIN [A-Z ]*PRIVATE KEY-----$)' "$dest" >/dev/null 2>&1; then
  echo "error: secret-looking value found; review before committing." >&2
  exit 1
fi

echo "home/ refreshed from $src ($(find "$dest" -type f | wc -l) files)."
