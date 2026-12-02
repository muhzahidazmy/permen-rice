# Permen lock screen

## Behavior

- Password painting is clipped to the input; native cursor scrolling and the full authentication value are preserved. Escape clears the input. PAM busy state disables edits.
- Error messages wrap within the authentication card. Short displays can scroll the card stack.
- The profile image is `~/.face`; an unavailable image falls back to the existing flower.
- Media uses already-running MPRIS players, preferring the playing one. Previous, play/pause and next obey player capabilities. There are no launch, raise, URI, notification-action or artwork links.
- History displays only application name and timestamp as plain text. It polls the existing `notifs.lockSnapshot` IPC endpoint in the Permen desktop process every five seconds, with a two-second request deadline. It never opens the notification archive or starts another notification server.
- Disabled, unavailable, malformed or not-yet-loaded history clears the lock-screen list. No fallback to message bodies or summaries is permitted. Existing desktop retention and privacy filtering remain authoritative; at most 30 entries are provided, with four visible rows and scrolling for the remainder.
- PAM configuration, password submission and session-lock lifecycle in `~/.config/quickshell/permen-lock/shell.qml` are unchanged.

## Safe checks

Preview only, without locking; it closes automatically after seven seconds:

```sh
PERMEN_LOCK_PREVIEW=1 qs -p ~/.config/quickshell/permen-lock
```

Isolated offscreen tests, without the real compositor, session bus, PAM or a session lock:

```sh
python3 -B -m unittest discover -s ~/.config/quickshell/permen-lock/tests -v
qmllint -I /usr/lib64/qt6/qml ~/.config/quickshell/permen-lock/LockView.qml ~/.config/quickshell/permen-lock/LockMedia.qml ~/.config/quickshell/permen-lock/LockHistory.qml
```

The tests reuse the existing harness under `~/.config/quickshell/permen/tests` and the local avatar. Media capability tests use a synthetic player, never a real transport action. A real password/unlock is intentionally not exercised by these checks.