# Permen rice

Lavender `#8FB3D1`, ink `#0E1620`, acid `#D4FF3F`, orange `#FF7A2D`, cream `#EEF0EC`.
Fonts: Gabarito (UI) and JetBrains Mono, in `~/.local/share/fonts/permen/`.

## What runs

| Service (systemd --user, started with niri) | Job |
|---|---|
| `permen-shell` | `qs -c permen`: bar, tray, launcher, notifications, OSD, control center, polkit dialog, idle policy |
| `permen-sleep-lock` | locks before suspend/lid close and on `loginctl lock-session` |
| `permen-nightlight` | wlsunset 3800 K from 18:00 to 06:00 |

niri: `~/.config/niri/permen.kdl` (look) and `permen-binds.kdl` (keys), both included from `config.kdl`.

## Keys worth remembering

| Key | Does |
|---|---|
| `Mod+Space` | launcher |
| `Mod+Comma` | control center (Wi-Fi, Bluetooth, audio output/input, power profile, night light, Kafein) |
| `Mod+N` | notification history |
| `Mod+V` | clipboard history |
| `Mod+Alt+S` | persistent appearance settings |
| `Mod+Alt+W` | workspace presets |
| `Mod+Alt+C` | screenshot, annotation, and recording panel |
| `Mod+Alt+R` | start/stop recording without audio |
| `Mod+F1` | Permen shortcuts and help |
| `Super+X` | power menu |
| `Mod+Alt+L` | lock (Permen) |
| `Mod+Ctrl+Alt+L` | lock with MacLock (fallback) |
| `Print` / `Ctrl+Print` / `Alt+Print` | screenshot region / screen / window |

## Launcher and privacy

`Mod+Space` opens application search. Prefixes select a provider:

- `= (24+8)/2`: bounded arithmetic, without `eval` or arbitrary code execution.
- `/ filename`: bounded search below home, skipping hidden directories and symlink traversal.
- `: query`: session-only text clipboard history.
- `> settings`, `> capture`, `> help`: allowlisted shell actions, not a command prompt.

Use arrows/Tab and Enter; Escape closes. The clipboard watcher stores at most 40
entries for one hour in RAM behind a private runtime socket. It does not write
clipboard contents to disk or use a remote service. Sensitive hints and common
secret patterns are filtered, **but unmarked passwords can still be captured**.
Use `Ctrl+Delete` in clipboard mode to clear its session history. Shell/session
restart loses that history. No `cliphist` dependency is required.

## Preferences, themes, and workspace presets

Settings save automatically to `~/.local/share/permen/settings.json`.
The helper validates ranges and the four approved accents; writes are atomic and
mode `0600`. Malformed existing files are preserved with an `.invalid-*.json`
name on the next successful save. Appearance reset does not reset DND/history.

Accent selection synchronizes GTK 3, GTK 4, and Fuzzel with backups before writes.
Existing apps may require reopening to adopt GTK colors. File-manager/dialog
appearance follows the GTK toolkit; third-party custom-rendered apps may ignore
it. Terminal colors remain their existing Permen palette. The lock screen reads
the saved accent without writing preferences. Browser profiles are never edited:
see `~/.config/quickshell/permen/assets/browser-theme/README.md` for the
optional Firefox theme and its manual, temporary loading limitations.

Presets **Kerja**, **Jelajah**, and **Santai** reuse a matching named workspace or
an empty unnamed one. They never close or move existing windows and skip apps
that are already open anywhere. If no empty workspace is available, they report
that instead of repurposing an occupied workspace. Activating a preset changes
focus only when explicitly requested.

## Notifications and controls

DND persists through `Settings.dnd`; it suppresses popups, not live tracking.
Notification history is a local text-only archive at
`~/.local/share/permen/notifications.json`, mode `0600`, capped at 100
entries and seven days by default. Disabling history clears the archive. Known
transient/private/secret hints are excluded; notifications without privacy hints
may contain sensitive text, so disable history if that is unsuitable. Actions
and images are never persisted. Archived cards have no live actions. “Bersihkan”
dismisses live notifications and clears history; verification never activates it
against real notifications.

The control center has output and microphone input device pickers with separate
gain/mute controls. Power profiles use the installed system D-Bus service
(`tuned-ppd` on this host), with readback/errors and an unavailable state. Wi-Fi
passwords are passed through stdin, never query arguments or shell interpolation.
Blank passwords allow NetworkManager to reuse saved credentials.

## Capture and annotation

The Capture panel uses niri's native region UI, focused-screen screenshot, or
focused-window screenshot. It hides the shell panel before capture. Saved PNGs
are under `~/Pictures/Screenshots/` unless `XDG_PICTURES_DIR` is set.
Niri also copies screenshots to the clipboard; this is a user-triggered write,
not a clipboard read. Existing Print shortcuts remain niri's direct actions and
use the compositor's configured screenshot destination instead.

After a panel screenshot, choose **Anotasi screenshot terakhir**. The local
editor provides pen, rectangle, single-line text, undo (`Ctrl+Z`), fit/original
size, scrolling, and save (`Ctrl+S`). It creates a new private `*-annotated-*.png`
beside the source, never overwriting it. Annotations are saved with Pillow;
Canvas renders the preview. Text/font rendering may differ slightly between Qt
and Pillow. The editor accepts PNGs up to 16 million pixels and 8192 pixels per
side. Annotation does not automatically copy the edited image to the clipboard.

Recording uses an owned `wf-recorder` child, VP8 WebM, and optional Opus audio.
Audio is **off by default**. The bar shows elapsed time and a Stop action; the
Capture panel and `Mod+Alt+R` can also stop it. Only that child is signaled—never
other recorders. Files go to `~/Pictures/Recordings/` with mode `0600`.
Availability checks tools, encoders, and the Wayland screencopy protocol; controls
disable honestly when prerequisites are absent. This host advertises
`zwlr_screencopy_manager_v1` and has the required encoders. **Actual desktop
recording/audio has not been run during verification**; tests use synthetic
recorder processes. Recording can still fail on driver/runtime issues and reports
that rather than claiming a saved file. Shell reload/restart stops its recorder.

Useful content-free diagnostics:

```sh
qs -c permen ipc call desktop metrics
qs -c permen ipc call launcher metrics
qs -c permen ipc call notifs metrics
qs -c permen ipc call capture metrics
```

Offline tests (including isolated offscreen QML preference restart roundtrip):

```sh
python3 -B -m unittest discover -s ~/.config/quickshell/permen/tests -v
niri validate
```

## Idle policy

Lock at 5 min, screens off at 5.5 min, suspend at 15 min only on battery.
Apps that inhibit idle (video) and the Kafein toggle pause all of it.
Change the numbers in `Idle.qml`.

## If the lock screen ever gets stuck

1. Switch to a text console: `Ctrl+Alt+F3`, log in.
2. Start a fresh lock client on the session and unlock it with your password:
   ```sh
   WAYLAND_DISPLAY=wayland-1 XDG_RUNTIME_DIR=/run/user/$(id -u) qs -c permen-lock
   ```
   or the old one:
   ```sh
   WAYLAND_DISPLAY=wayland-1 XDG_RUNTIME_DIR=/run/user/$(id -u) qs -c MacLock
   ```
3. Back to the desktop: `Ctrl+Alt+F2` (or the console niri runs on).

Preview the lock without locking: `PERMEN_LOCK_PREVIEW=1 qs -c permen-lock` (quits after 7 s).

## Going back to MacShell

```sh
systemctl --user disable --now permen-shell permen-sleep-lock permen-nightlight
systemctl --user enable --now macshell-niri
```
Then restore `~/.config/niri/config.kdl` from a snapshot in `~/.local/share/rice-snapshots/`.

## Playground desktop

Original wallpaper: `~/.config/quickshell/permen/assets/permen-fold.png` (3840×2160).
Permen / Fold is an abstract architectural composition in lavender/plum, without characters or slogans.
Regenerate with `python3 ~/.config/quickshell/permen/scripts/generate-wallpaper.py`.
The generator uses the existing Pillow installation; no fonts or downloads required.

Five desktop widgets: clock/date, Indonesian calendar, a unified music/lyrics card with cover and artist,
live CPU/RAM/uptime, and a focus shortcut. Calendar, system and focus open the corresponding
Dynamic Island page. Music controls require an active MPRIS player; unavailable actions dim.
All widgets stay on the background layer, below app windows. Sampling (every 3 seconds) and
lyric motion stop on occupied workspaces. Layout scales proportionally to the output.

Toggle decoration for output eDP-1: `qs -c permen ipc call wall-eDP-1 toggle`.
Inspect actual state: `qs -c permen ipc call wall-eDP-1 metrics`.

The Dynamic Island uses paginated shelf/reminder/lyric pages instead of scrolling;
wheel-up/down over the header no longer changes audio volume.

### Desktop lyrics

The unified cream music card replaces the separate cassette and lyrics widgets.
Cover art, track title and artist appear above an auto-follow lyric reel; playback controls are below it.
The card starts at y470, leaving clear space below the clock; no stacked near-touching tiles.
Timestamped lines move together over 380 ms with eased vertical motion and active-line emphasis.
There is no manual scroll and no simulated word-level karaoke. Untimed lyrics remain paginated.
The compact notch uses the same line motion without requiring hover.
It reads the central Dynamic Island service with
`/usr/bin/qs -c z4u10-host-notch ipc call lyrics snapshot`; it does not fetch lyrics
or run a second playback clock. Snapshot polling is every 100 ms only while the
desktop is visible and widgets are shown; multiple outputs share one bridge.
Unavailable IPC clears old lines and shows an offline state instead of the previous song.
Action failures preserve the current lyrics, set the bridge's `actionError`, and
request a fresh snapshot; only snapshot failure clears stale lyrics.

Lyrics lookup sends track title/artist metadata to **LRCLIB**, then **lyrics.ovh**
if no usable text was found. No audio, file URL, or playback history is uploaded.
Japanese quotes, fullwidth presentation labels, and CJK artist spacing are normalized.
Search widens to the base title and title-only queries, but LRCLIB candidates still
must match the song title and artist. Known recording qualifiers are removed only
for the untimed fallback: a different-duration/drama/live recording can supply text,
never unverified timestamps. Vocal fallbacks are disabled for instrumental/karaoke tracks.
The lookup retains its 14-second hard deadline, bounded responses, provider cooldowns,
and shared cache. Cache schema v3 invalidates old lookup misses without deleting files.
Coverage, matching, and timing are not guaranteed. A local override can be placed at
`~/.local/share/permen/lyrics/Artist - Title.lrc` (the central backend owns lookup).
Source and sync labels distinguish timed lyrics from plain text; untimed text has
previous/next pages, never simulated time. Loading, missing lyrics, missing metadata,
instrumental tracks and disconnected service are shown explicitly in Indonesian.

Timing controls change the per-track offset in 0.25-second steps. **Positive offset
means lyrics earlier** (`position + offset`); Reset clears the offset and Ulangi
requests another lookup. Buttons support Tab, Space and Enter and have accessible
names. Timing is disabled when the central service cannot provide a playback time.
The same commands are available through `lyrics adjust 0.25`, `lyrics reset`, and
`lyrics retry` on the notch IPC target. Wall metrics include bridge status, reader
count, polling, track key, line index and offset for diagnostics.

## Bar location and type

Open **Pengaturan → Tampilan → Bar** with **Mod+Alt+S**. Changes apply
immediately on every output and save automatically to the existing local settings
file. Choose Atas/Bawah/Kiri/Kanan and Floating/Menyatu/Ringkas. The native preview
uses illustrative values, not a second set of live desktop services.

- **Floating horizontal — Permen Ribbon:** launcher and scrollable workspaces share
  one cream navigation ribbon; the active workspace uses ink and its real name
  (unnamed workspaces use “Ruang N”). The focused app/title sit outside a tile and
  elide. Tray, Wi-Fi, volume, battery and a lime Control Center button share a
  second ribbon. Hidden/narrow statuses remain accessible through Control Center.
  Tray icons keep their native activation, secondary activation and menu actions.
  The bar uses real system values, never the browser mockup placeholders.
- **Notch coexistence:** top Floating reads the existing output-specific notch
  metrics through local IPC every two seconds, with a 1.2-second deadline. Only
  availability and width are retained. The duplicate bar clock is hidden while
  the notch is available; failure restores a centered clock. Bottom Floating keeps
  its own clock. The central notch area is kept clear, including room for its
  morphing width and secondary activity bubble on normal desktop widths. The
  notch backend and styling are unchanged. Transparent gaps pass pointer input
  through. Extremely narrow outputs necessarily have reduced detail/clearance.
- **Floating vertical:** retains the established stacked tile layout.
- **Menyatu:** one full-edge cream panel, always flush with the screen. The saved
  floating gap is remembered when switching back.
- **Ringkas:** centered launcher, workspaces and clock; hides tray/status/title.
  The clock opens Control Center. An active recording always retains its Stop
  button, including compact and vertical bars.
- Bar spacing is **8–36 px**, independent of the existing panel/widget gap.
  Vertical bars stack workspaces/tray/status and hide application names.
  Long workspace/tray lists scroll rather than expanding beyond the screen.
- All modes reserve space on their chosen screen edge. Transparent margins and
  unused compact surface areas pass pointer input through to the desktop.
- **Reset bar** restores Atas/Floating/20 px without changing other preferences.
  Existing version-1 settings remain valid; missing bar options get compatible
  defaults, inheriting the existing panel gap as the initial bar gap.

Ribbon height remains within the existing 62 px reserved content area; the
navigation/status faces are 52 px high with a 4 px ink shadow, aligned with the
existing notch top inset. The saved bar gap and preferences are not rewritten.
The Settings preview uses these same native components. The original composition
is retained in `ClassicBarContent.qml` for docked, compact and vertical layouts;
service routing remains in `Bar.qml`. `RibbonBarContent.qml` is presentation-only.

Tests: `python3 -B -m unittest discover -s ~/.config/quickshell/permen/tests`.
The bar suite checks 12 layouts at five widths, with recording idle/active (120
cases), plus 12 short-screen/many-workspace stress cases, and exercises settings
controls. Status and tray hide when the available space is too small; the clock
always opens Control Center when present. A further 84 Ribbon cases exercise
notch presence/width, recording, long titles and 24 workspaces. Probe tests cover
success, malformed output, timeout, recovery and disabling. PanelWindow anchor/reservation smoke
uses an **invisible, unmapped** Wayland window if a compositor is available; it
skips that check on headless machines. All service state and settings paths are
isolated. These tests do not start a real recording, inspect clipboard content,
or clear notifications.

Diagnostics: `qs -c permen ipc call bar-eDP-1 metrics` reports the output-specific
geometry, anchors, exclusive zone and Ribbon/notch status (replace `eDP-1` with the output name).
`qs -c permen ipc call desktop configureBar top floating 20` is a validated,
persistent equivalent of the Settings controls; invalid choices are rejected.

## Dotfiles

Tracked in a bare repo, so nothing had to move:
```sh
dot status
dot add <file> && dot commit -m "..."
```
(`dot` is `git --git-dir=$HOME/.dotfiles --work-tree=$HOME`.)
