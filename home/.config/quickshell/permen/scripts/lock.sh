#!/bin/sh
# Lock the session with the Permen lock screen (one instance at a time).
# Emergency fallback if it ever misbehaves: Mod+Ctrl+Alt+L runs MacLock.
if pgrep -f 'qs -c permen-lock' >/dev/null 2>&1; then exit 0; fi
exec setsid qs -c permen-lock >/dev/null 2>&1
