#!/bin/sh
# Reload the desktop config: niri (only if it validates), the notch and the Permen shell.
# Run it via systemd-run (power.sh does) so restarting the shell can't kill this script.
note() { notify-send -a Permen "$1" "$2" 2>/dev/null || true; }

if out=$(niri validate 2>&1); then
    niri msg action load-config-file >/dev/null 2>&1
    niri_msg="niri dimuat ulang"
else
    err=$(printf '%s\n' "$out" | grep -iE 'error' | head -n 2 | sed 's/\x1b\[[0-9;]*m//g')
    niri_msg="niri TIDAK dimuat ulang: config tidak valid"
fi

systemctl --user restart 'app-z4u10\x2dhost\x2dnotch@autostart.service' 2>/dev/null
systemctl --user restart permen-shell.service

# Wait for the shell (it owns notifications) before reporting.
i=0
while [ $i -lt 20 ] && ! qs -c permen ipc show >/dev/null 2>&1; do sleep 0.5; i=$((i + 1)); done
sleep 1
if systemctl --user is-active --quiet permen-shell.service; then
    note "Konfigurasi dimuat ulang" "$niri_msg, shell dan notch dimulai ulang.${err:+
$err}"
else
    note "Shell gagal dimulai ulang" "Cek: journalctl --user -u permen-shell -e"
fi
