#!/bin/sh
# Usage: brightness.sh +5 | -5 | set 40   (percent). Uses logind, no root needed.
set -eu
step=${1:-+5}
dev=$(ls /sys/class/backlight | head -n1)
[ -n "$dev" ] || exit 0
max=$(cat "/sys/class/backlight/$dev/max_brightness")
cur=$(cat "/sys/class/backlight/$dev/brightness")
pct=$(( cur * 100 / max ))
if [ "$step" = "set" ]; then pct=${2:-$pct}; quiet=1; else pct=$(( pct + step )); quiet=0; fi
[ "$pct" -lt 1 ] && pct=1
[ "$pct" -gt 100 ] && pct=100
busctl call org.freedesktop.login1 /org/freedesktop/login1/session/auto \
    org.freedesktop.login1.Session SetBrightness ssu backlight "$dev" $(( max * pct / 100 ))
[ "$quiet" = 1 ] || qs -c permen ipc call osd brightness "$pct" >/dev/null 2>&1 || true
