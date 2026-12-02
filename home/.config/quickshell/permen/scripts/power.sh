#!/bin/sh
# Small power menu via fuzzel.
choice=$(printf 'Kunci layar\nMuat ulang konfigurasi\nTidur\nKeluar dari niri\nMulai ulang\nMatikan\n' | fuzzel --dmenu --prompt "daya  " --lines 6 --width 26) || exit 0
case "$choice" in
    "Kunci layar") "$HOME/.config/quickshell/permen/scripts/lock.sh" ;;
    "Muat ulang konfigurasi")
        # Own transient unit: survives the shell restart it triggers.
        systemd-run --user --collect --quiet --unit="permen-reload-$(date +%s)" \
            "$HOME/.config/quickshell/permen/scripts/reload-config.sh" ;;
    "Tidur") systemctl suspend ;;
    "Keluar dari niri") niri msg action quit --skip-confirmation ;;
    "Mulai ulang") systemctl reboot ;;
    "Matikan") systemctl poweroff ;;
esac
