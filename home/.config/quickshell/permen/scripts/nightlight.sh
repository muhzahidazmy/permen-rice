#!/bin/sh
# Warm screen from sunset to sunrise with wlsunset,
# installed by the Permen installer (package: wlsunset).
W=$(command -v wlsunset || echo "$HOME/.local/bin/wlsunset")
[ -x "$W" ] || { echo "wlsunset not found: install the wlsunset package" >&2; exit 1; }
# 3800 K at night, 6500 K by day; sunset 18:00, sunrise 06:00 (local time).
exec "$W" -t 3800 -T 6500 -s 18:00 -S 06:00 -d 1800
