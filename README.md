# Permen rice

A complete Wayland desktop on **niri** with a custom **Quickshell** shell, in the
"Bengkel" palette: steel blue, ink, acid green and orange, with hard sticker shadows.

| Part | What it is |
| --- | --- |
| `quickshell/permen` | Bar, launcher (`Mod+Space`), control center, notifications, OSD, clipboard history, desktop widgets (clock, calendar, music + lyrics, system stats), screenshot/recording, settings |
| `quickshell/permen-lock` | Bento-style lock screen: password, profile picture, music with lyrics, notifications, battery |
| `quickshell/z4u10-host-notch` | Dynamic Island notch: media, synced lyrics (LRCLIB), live tasks, focus timer |
| `quickshell/permen-login` | Optional greetd login screen (based on the DankMaterialShell greeter) |
| `niri/permen*.kdl` | Layout, animations, window rules and keybinds |
| Terminal & CLI | Ghostty, fish, Starship, fastfetch, btop, cava, kitty colours |
| GTK / fuzzel | Matching GTK 3/4 colours and the fuzzel launcher theme |
| Services | `permen-shell`, `permen-sleep-lock` (lock before suspend), `permen-nightlight` (wlsunset) |

## Install

```bash
git clone https://github.com/muhzahidazmy/permen-rice.git
cd permen-rice
./install.sh --dry-run   # see what will happen
./install.sh
```

The installer prints every step (`[1/7] ...`), each package (✓ installed, + to install, - unavailable), every command it runs (`$ ...`) with its output, and each file it copies or backs up.

Then log out and pick the **niri** session.

The installer:

1. installs packages for **Fedora**, **Arch** (and derivatives), **Debian** and **Ubuntu**;
2. copies the configs into `~/.config` and `~/.local`, moving every file it replaces to
   `~/.local/share/permen-backup/<time>/`;
3. adds `include "permen-binds.kdl"` / `include "permen.kdl"` to the end of your
   `~/.config/niri/config.kdl` (or creates one), then checks it with `niri validate`;
4. switches to fallbacks when something is missing: Papirus/Adwaita icons instead of
   MacTahoe, the Adwaita cursor, and kitty/foot/alacritty when Ghostty is not available;
5. enables the user services, which start together with niri.

It never edits your `config.fish`; the fish theme is a separate
`~/.config/fish/conf.d/permen.fish`.

### Options

| Option | Effect |
| --- | --- |
| `-n`, `--dry-run` | Print the plan, change nothing |
| `-y`, `--yes` | Don't ask for confirmation |
| `--no-packages` | Configs only |
| `--no-services` | Don't enable the systemd user services |
| `--start` | Start Permen right away (when already inside niri) |
| `--icons` | Also install the MacTahoe icon theme for your user |
| `--build-missing` | Build Quickshell from source when there is no package (Debian/Ubuntu) |
| `--greeter` | Also install the login screen (greetd + dms-greeter, uses sudo) |

### Notes per distro

- **Fedora**: Quickshell and Ghostty come from the `avengemedia/danklinux` COPR and
  Starship from `atim/starship`. The installer enables both.
- **Arch**: everything comes from the official repos. If `paru` or `yay` is installed,
  it is used for anything that is only in the AUR.
- **Debian / Ubuntu**: niri must be in your release (Debian testing/unstable, newer
  Ubuntu releases), or [install it yourself](https://github.com/YaLTeR/niri/wiki/Getting-Started).
  Quickshell has no package there: use `--build-missing`. Without a Ghostty package,
  kitty becomes the terminal.

## Keys

| Key | Action |
| --- | --- |
| `Mod+Space` | Launcher |
| `Mod+T` | Terminal |
| `Mod+Alt+L` | Lock screen |
| `Mod+Shift+/` | All shortcuts |

## Profile picture

Save a square photo as `~/.face`. The lock screen reads it directly.
For the login screen, `./install.sh --greeter` copies it to
`/var/lib/AccountsService/icons/$USER`.

## Undo

Copy the files you want back from `~/.local/share/permen-backup/<time>/` and turn the
services off:

```bash
systemctl --user disable --now permen-shell permen-sleep-lock permen-nightlight
```

Then remove the three `// Permen` include lines from `~/.config/niri/config.kdl`.

## For the maintainer

`scripts/sync-from-home.sh` refreshes `home/` from the live setup. It skips
photos, backups and caches, and stops if a home path or secret-looking value
would be committed. Review the diff and commit.

## Credits

- [niri](https://github.com/YaLTeR/niri), [Quickshell](https://quickshell.org),
  [Ghostty](https://ghostty.org)
- Lyrics: [LRCLIB](https://lrclib.net)
- The login screen is based on the
  [DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell) greeter (MIT,
  see `home/.config/quickshell/permen-login/LICENSE.dms`). Bundled fonts keep their
  own licences (SIL OFL / MIT), as listed in [THIRD_PARTY.md](THIRD_PARTY.md).
