#!/usr/bin/env bash
# Permen rice installer — Fedora, Arch (and derivatives), Debian, Ubuntu.
#
#   ./install.sh                 install packages + configs, enable services
#   ./install.sh --dry-run       show what would happen, change nothing
#   ./install.sh --help          all options
#
# Existing files are moved to ~/.local/share/permen-backup/<time>/ before being
# replaced, so every change can be undone by copying them back.
set -euo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
STAMP=$(date +%Y%m%d-%H%M%S)
BACKUP="${XDG_DATA_HOME:-$HOME/.local/share}/permen-backup/$STAMP"
QS_VERSION="v0.3.2"

DRY=0 YES=0 PACKAGES=1 SERVICES=1 GREETER=0 BUILD_MISSING=0 ICONS=0 START=0

c_ok=$'\e[38;2;212;255;63m' c_info=$'\e[38;2;143;179;209m' c_warn=$'\e[38;2;255;122;45m' c_dim=$'\e[2m' c_off=$'\e[0m'
[[ -t 1 ]] || { c_ok=; c_info=; c_warn=; c_dim=; c_off=; }
STEP=0 STEPS=0
say()  { printf '%s==>%s %s\n' "$c_info" "$c_off" "$*"; }
ok()   { printf '%s ok%s %s\n' "$c_ok" "$c_off" "$*"; }
warn() { printf '%s !!%s %s\n' "$c_warn" "$c_off" "$*" >&2; }
die()  { warn "$*"; exit 1; }
# Every command is printed before it runs, and its own output is shown.
run()  {
  if ((DRY)); then printf '   %s[dry-run] $ %s%s\n' "$c_dim" "$*" "$c_off"
  else printf '   %s$ %s%s\n' "$c_dim" "$*" "$c_off"; "$@"; fi
}
step() { STEP=$((STEP + 1)); printf '\n%s[%d/%d]%s %s\n' "$c_ok" "$STEP" "$STEPS" "$c_off" "$*"; }
item() { printf '   %s %s\n' "$1" "$2"; }
have() { command -v "$1" >/dev/null 2>&1; }

usage() {
  cat <<EOF
Permen rice installer

Usage: ./install.sh [options]

  -y, --yes          do not ask for confirmation
  -n, --dry-run      print the plan, change nothing
  --no-packages      skip distro packages (configs only)
  --no-services      do not enable the systemd user services
  --start            start the shell now (only inside a running niri session)
  --icons            also install the MacTahoe icon theme (git clone, user-local)
  --build-missing    build Quickshell ${QS_VERSION} from source when the distro has
                     no package (Debian/Ubuntu)
  --greeter          also install the Permen login screen for greetd + dms-greeter
                     (system-wide, uses sudo)
  -h, --help         this help
EOF
}

for arg in "$@"; do
  case "$arg" in
    -y|--yes) YES=1 ;;
    -n|--dry-run) DRY=1 ;;
    --no-packages) PACKAGES=0 ;;
    --no-services) SERVICES=0 ;;
    --start) START=1 ;;
    --icons) ICONS=1 ;;
    --build-missing) BUILD_MISSING=1 ;;
    --greeter) GREETER=1 ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "unknown option: $arg" ;;
  esac
done

[[ $EUID -ne 0 ]] || die "run as your normal user, not root (sudo is used only where needed)."
[[ -d "$REPO/home" ]] || die "missing $REPO/home — run from a full checkout."

confirm() {
  ((YES || DRY)) && return 0
  local reply
  read -r -p "$1 [Y/n] " reply || return 1
  [[ -z "$reply" || "$reply" =~ ^[YyJj] ]]
}

SUDO=""
need_sudo() {
  [[ -n "$SUDO" ]] && return 0
  if have sudo; then SUDO=sudo; elif have doas; then SUDO=doas; else die "sudo or doas is required for $1."; fi
}
root() { need_sudo "${ROOT_REASON:-system changes}"; run $SUDO "$@"; }

# ---------------------------------------------------------------- distro ---
detect_distro() {
  [[ -r /etc/os-release ]] || die "cannot read /etc/os-release."
  # shellcheck disable=SC1091
  . /etc/os-release
  local ids=" ${ID:-} ${ID_LIKE:-} "
  case "$ids" in
    *" fedora "*|*" rhel "*) DISTRO=fedora ;;
    *" arch "*|*" archlinux "*) DISTRO=arch ;;
    *" ubuntu "*) DISTRO=ubuntu ;;
    *" debian "*) DISTRO=debian ;;
    *) DISTRO=unknown ;;
  esac
  DISTRO_NAME="${PRETTY_NAME:-$ID}"
}

# Packages per distro. "a|b" means: skip if any of them is installed (they are
# alternatives that conflict, e.g. tuned-ppd vs power-profiles-daemon, or
# rpmfusion ffmpeg vs ffmpeg-free), otherwise install the first that exists.
# Required ones stop the install when they cannot be found.
pkgs_required() {
  case "$DISTRO" in
    fedora) echo "niri quickshell python3 python3-gobject" ;;
    arch)   echo "niri quickshell python python-gobject" ;;
    debian|ubuntu) echo "niri quickshell python3 python3-gi" ;;
  esac
}
pkgs_optional() {
  case "$DISTRO" in
    fedora) echo "ghostty kitty fuzzel python3-pillow playerctl wireplumber brightnessctl wlsunset
      wl-clipboard wf-recorder ffmpeg-free|ffmpeg libnotify NetworkManager bluez upower tuned-ppd|power-profiles-daemon|tlp
      polkit fish starship fastfetch btop cava qt6-qtmultimedia qt6-qtsvg qt6-qtwayland
      papirus-icon-theme xdg-desktop-portal-gnome gnome-keyring xwayland-satellite rsync git
      google-noto-color-emoji-fonts" ;;
    arch) echo "ghostty kitty fuzzel python-pillow playerctl wireplumber brightnessctl wlsunset
      wl-clipboard wf-recorder ffmpeg libnotify networkmanager bluez bluez-utils upower
      power-profiles-daemon|tuned-ppd|tlp polkit fish starship fastfetch btop cava qt6-multimedia qt6-svg
      qt6-wayland papirus-icon-theme xdg-desktop-portal-gnome gnome-keyring xwayland-satellite rsync
      git noto-fonts-emoji" ;;
    debian|ubuntu) echo "ghostty kitty fuzzel python3-pil playerctl wireplumber brightnessctl wlsunset
      wl-clipboard wf-recorder ffmpeg libnotify-bin network-manager bluez upower power-profiles-daemon|tuned-ppd|tlp
      polkitd|policykit-1 fish starship fastfetch btop cava qml6-module-qtmultimedia
      qt6-svg-plugins|libqt6svg6 qt6-wayland xdg-desktop-portal-gnome gnome-keyring xwayland-satellite
      papirus-icon-theme rsync git fonts-noto-color-emoji
      qml6-module-qtquick qml6-module-qtquick-controls qml6-module-qtquick-layouts
      qml6-module-qtquick-effects qml6-module-qtquick-dialogs qml6-module-qtquick-window
      qml6-module-qtqml-models qml6-module-qtquick-shapes" ;;
  esac
}

pkg_exists() {
  case "$DISTRO" in
    # Fedora: no slow metadata query up front; dnf skips unavailable names itself
    # and the result is checked after installing.
    fedora) return 0 ;;
    arch)   pacman -Si "$1" >/dev/null 2>&1 || pacman -Qi "$1" >/dev/null 2>&1 ;;
    debian|ubuntu) [[ -n "$(apt-cache policy "$1" 2>/dev/null | awk '/Candidate:/ {print $2}' | grep -v '(none)')" ]] ;;
  esac
}
pkg_installed() {
  case "$DISTRO" in
    fedora) rpm -q "$1" >/dev/null 2>&1 ;;
    arch)   pacman -Qi "$1" >/dev/null 2>&1 ;;
    debian|ubuntu) dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q 'install ok installed' ;;
  esac
}

install_pkgs() {
  case "$DISTRO" in
    fedora)
      local skip=(--setopt=strict=0)
      dnf --version 2>/dev/null | grep -q dnf5 && skip=(--skip-unavailable)
      ROOT_REASON="installing packages" root dnf -y install "${skip[@]}" "$@" ;;
    arch)   ROOT_REASON="installing packages" root pacman -S --needed --noconfirm "$@" ;;
    debian|ubuntu) ROOT_REASON="installing packages" root env DEBIAN_FRONTEND=noninteractive apt-get install -y "$@" ;;
  esac
}

AUR_HELPER=""
prepare_repos() {
  case "$DISTRO" in
    fedora)
      # Quickshell, Ghostty (and dms-greeter) are packaged in the danklinux COPR.
      if ! pkg_installed quickshell || ! pkg_installed ghostty; then
        say "Enabling COPR avengemedia/danklinux (Quickshell, Ghostty)"
        ROOT_REASON="enabling COPR" root dnf -y install 'dnf-command(copr)'
        ROOT_REASON="enabling COPR" root dnf -y copr enable avengemedia/danklinux
      fi
      if ! pkg_installed starship; then
        say "Enabling COPR atim/starship (prompt)"
        ROOT_REASON="enabling COPR" root dnf -y copr enable atim/starship || warn "starship COPR unavailable; prompt stays default."
      fi ;;
    arch)
      for helper in paru yay; do have "$helper" && { AUR_HELPER=$helper; break; }; done
      ROOT_REASON="syncing pacman" root pacman -Sy --noconfirm ;;
    debian|ubuntu)
      ROOT_REASON="updating apt" root apt-get update ;;
  esac
}

install_packages() {
  local -a want=() want_required=() missing=() missing_required=() aur=()
  local spec name pick required
  say "Checking packages"
  for required in 1 0; do
    local list
    if ((required)); then list=$(pkgs_required); else list=$(pkgs_optional); fi
    for spec in $list; do
      pick=""
      IFS='|' read -r -a names <<<"$spec"
      for name in "${names[@]}"; do
        if pkg_installed "$name"; then pick="-"; break; fi
      done
      if [[ -z "$pick" ]]; then
        for name in "${names[@]}"; do
          if pkg_exists "$name"; then pick=$name; break; fi
        done
      fi
      if [[ "$pick" == "-" ]]; then item "${c_ok}✓${c_off}" "$name ${c_dim}(installed)${c_off}"
      elif [[ -n "$pick" ]]; then want+=("$pick"); ((required)) && want_required+=("$pick"); item "${c_info}+${c_off}" "$pick ${c_dim}(will install)${c_off}"
      elif [[ "$DISTRO" == arch && -n "$AUR_HELPER" ]]; then aur+=("${names[0]}"); item "${c_info}+${c_off}" "${names[0]} ${c_dim}(AUR)${c_off}"
      elif ((required)); then missing_required+=("${names[0]}"); item "${c_warn}✗${c_off}" "${names[0]} ${c_warn}(required, not found)${c_off}"
      else missing+=("${names[0]}"); item "${c_dim}-${c_off}" "${names[0]} ${c_dim}(not available, skipped)${c_off}"
      fi
    done
  done

  if ((${#want[@]})); then
    say "Installing ${#want[@]} packages: ${want[*]}"
    if ! install_pkgs "${want[@]}"; then
      # One conflicting package must not block the rest: retry one at a time.
      warn "The package manager refused the whole set (conflict?). Installing one by one:"
      for name in "${want[@]}"; do
        pkg_installed "$name" && continue
        install_pkgs "$name" || warn "skipped $name (conflicts with something installed, or unavailable)"
      done
    fi
  else
    ok "all available packages already installed"
  fi
  if ((${#aur[@]})); then
    say "From the AUR via $AUR_HELPER: ${aur[*]}"
    run "$AUR_HELPER" -S --needed --noconfirm "${aur[@]}" || warn "some AUR packages failed: ${aur[*]}"
  fi
  # What did not get installed after all (names the repos do not have).
  if ((!DRY)); then
    for name in "${want[@]}"; do
      pkg_installed "$name" && continue
      if [[ " ${want_required[*]} " == *" $name "* ]]; then missing_required+=("$name"); else missing+=("$name"); fi
    done
  fi
  ((${#missing[@]})) && warn "not available here (optional, skipped): ${missing[*]}"

  for name in "${missing_required[@]}"; do
    case "$name" in
      quickshell)
        if ((BUILD_MISSING)); then build_quickshell
        else warn "Quickshell has no package on $DISTRO_NAME. Re-run with --build-missing to build ${QS_VERSION} from source."; MISSING_CORE=1
        fi ;;
      niri)
        warn "niri has no package on $DISTRO_NAME. Install it first: https://github.com/YaLTeR/niri/wiki/Getting-Started"
        MISSING_CORE=1 ;;
      *) warn "required package missing: $name"; MISSING_CORE=1 ;;
    esac
  done
}

build_quickshell() {
  have qs && { ok "qs already on PATH"; return; }
  say "Building Quickshell ${QS_VERSION} from source (takes a few minutes)"
  local deps="cmake ninja-build pkg-config git spirv-tools qt6-base-dev qt6-base-private-dev
    qt6-declarative-dev qt6-declarative-private-dev qt6-shadertools-dev qt6-wayland-dev
    qt6-wayland-private-dev libwayland-dev wayland-protocols libpipewire-0.3-dev libpam0g-dev
    libpolkit-agent-1-dev libpolkit-gobject-1-dev libglib2.0-dev libdrm-dev libgbm-dev
    libcli11-dev libjemalloc-dev libxcb1-dev"
  local -a avail=()
  for name in $deps; do pkg_exists "$name" && avail+=("$name"); done
  ROOT_REASON="installing build tools" root env DEBIAN_FRONTEND=noninteractive apt-get install -y "${avail[@]}"
  local src="${XDG_CACHE_HOME:-$HOME/.cache}/permen/quickshell"
  if ((DRY)); then printf '   [dry-run] git clone + cmake build %s in %s\n' "$QS_VERSION" "$src"; return; fi
  rm -rf "$src"; mkdir -p "$(dirname "$src")"
  git clone --depth 1 --branch "$QS_VERSION" https://git.outfoxxed.me/quickshell/quickshell.git "$src" \
    || git clone --depth 1 --branch "$QS_VERSION" https://github.com/quickshell-mirror/quickshell.git "$src"
  cmake -S "$src" -B "$src/build" -G Ninja -DCMAKE_BUILD_TYPE=RelWithDebInfo \
    -DCRASH_REPORTER=OFF -DDISTRIBUTOR="Permen installer (source build)"
  cmake --build "$src/build"
  ROOT_REASON="installing Quickshell" root cmake --install "$src/build"
  ok "Quickshell installed to /usr/local"
}

# ---------------------------------------------------------------- files ----
backup_path() {
  local target="$HOME/$1"
  [[ -e "$target" || -L "$target" ]] || return 0
  item "${c_warn}↺${c_off}" "backup ~/$1 → ${BACKUP/#$HOME/\~}/$1"
  mkdir_q "$BACKUP/$(dirname "$1")"
  ((DRY)) || mv "$target" "$BACKUP/$1"
  BACKED_UP=1
}

install_files() {
  BACKED_UP=0
  local top
  # Replace each top-level item of home/ that Permen owns as a whole
  # (quickshell configs, notch helpers) and individual files elsewhere.
  while IFS= read -r -d '' top; do
    top=${top#"$REPO/home/"}
    if [[ -d "$REPO/home/$top" ]] && [[ "$top" == .config/quickshell/* || "$top" == .local/share/z4u10-host-notch || "$top" == .local/share/fonts/permen ]]; then
      if [[ -e "$HOME/$top" ]] && ! diff -rq "$REPO/home/$top" "$HOME/$top" >/dev/null 2>&1; then backup_path "$top"; fi
      mkdir_q "$HOME/$(dirname "$top")"
      item "${c_info}→${c_off}" "~/$top/ ${c_dim}($(find "$REPO/home/$top" \( -type f -o -type l \) | wc -l) files)${c_off}"
      if ((DRY)); then :; else
        rsync -a --delete --out-format="     ${c_dim}%o %n${c_off}" "$REPO/home/$top/" "$HOME/$top/" | awk -v max=12 'NR<=max {print} END {if (NR>max) printf "     ... +%d more\n", NR-max; if (NR==0) print "     (no changes)"}'
      fi
    fi
  done < <(find "$REPO/home/.config/quickshell" "$REPO/home/.local/share" -mindepth 1 -maxdepth 2 -type d -print0 \
           | grep -zE '/(quickshell/[^/]+|share/z4u10-host-notch|fonts/permen)$')

  while IFS= read -r -d '' file; do
    local rel=${file#"$REPO/home/"}
    case "$rel" in .config/quickshell/*|.local/share/z4u10-host-notch/*|.local/share/fonts/permen/*) continue ;; esac
    if [[ -e "$HOME/$rel" ]] && cmp -s "$file" "$HOME/$rel"; then continue; fi
    backup_path "$rel"
    mkdir_q "$HOME/$(dirname "$rel")"
    item "${c_info}+${c_off}" "~/$rel"
    ((DRY)) || cp -a "$file" "$HOME/$rel"
  done < <(find "$REPO/home" -type f -print0)

  ((DRY)) || chmod +x "$HOME/.local/bin/z4u10-host-notch" 2>/dev/null || true
  ((BACKED_UP)) && ok "previous files saved in $BACKUP"
  ok "configs copied"
}

mkdir_q() { ((DRY)) || mkdir -p "$1"; }

replace_in() { # file sed-expression
  [[ -f "$1" ]] || return 0
  run sed -i "$2" "$1"
}

adapt_to_system() {
  # Terminal: Ghostty is the default; fall back to what is installed.
  TERMINAL_APP=ghostty
  if ! have ghostty; then
    for t in kitty foot alacritty; do have "$t" && { TERMINAL_APP=$t; break; }; done
    if [[ "$TERMINAL_APP" != ghostty ]]; then
      warn "Ghostty not found; using $TERMINAL_APP as the terminal."
      replace_in "$HOME/.config/niri/permen-binds.kdl" "s|spawn \"ghostty\"|spawn \"$TERMINAL_APP\"|"
      replace_in "$HOME/.config/environment.d/60-permen.conf" "s|^TERMINAL=ghostty|TERMINAL=$TERMINAL_APP|"
      replace_in "$HOME/.config/environment.d/95-permen-terminal.conf" "s|^TERMINAL=ghostty|TERMINAL=$TERMINAL_APP|"
      replace_in "$HOME/.config/fish/permen-terminal.fish" "s|^set -gx TERMINAL ghostty|set -gx TERMINAL $TERMINAL_APP|"
      replace_in "$HOME/.config/quickshell/permen/LauncherWindow.qml" "s|\[\"ghostty\", \"-e\"\]|[\"$TERMINAL_APP\", \"-e\"]|"
    fi
  fi

  # Icons: MacTahoe-dark if present, otherwise Papirus-Dark, otherwise Adwaita.
  local icons=MacTahoe-dark
  if ! theme_exists icons MacTahoe-dark; then
    if theme_exists icons Papirus-Dark; then icons=Papirus-Dark; else icons=Adwaita; fi
    say "Icon theme MacTahoe-dark not installed; using $icons (re-run with --icons to get it)."
    for f in .config/gtk-3.0/settings.ini .config/gtk-4.0/settings.ini .config/fuzzel/fuzzel.ini .config/systemd/user/permen-shell.service; do
      replace_in "$HOME/$f" "s|MacTahoe-dark|$icons|g"
    done
  fi

  # Cursor: volantes if present, otherwise Adwaita at a normal size.
  CURSOR_THEME=volantes_cursors CURSOR_SIZE=36
  if ! theme_exists icons volantes_cursors; then
    CURSOR_THEME=Adwaita CURSOR_SIZE=24
    for f in .config/gtk-3.0/settings.ini .config/gtk-4.0/settings.ini; do
      replace_in "$HOME/$f" "s|^gtk-cursor-theme-name=.*|gtk-cursor-theme-name=Adwaita|; s|^gtk-cursor-theme-size=.*|gtk-cursor-theme-size=24|"
    done
    replace_in "$HOME/.config/environment.d/60-permen.conf" "s|^XCURSOR_THEME=.*|XCURSOR_THEME=Adwaita|; s|^XCURSOR_SIZE=.*|XCURSOR_SIZE=24|"
  fi
}

theme_exists() { # kind name
  local d
  for d in "$HOME/.local/share/$1" "$HOME/.$1" /usr/share/"$1" /usr/local/share/"$1"; do
    [[ -d "$d/$2" ]] && return 0
  done
  return 1
}

install_icons() {
  theme_exists icons MacTahoe-dark && { ok "MacTahoe icons already installed"; return; }
  have git || { warn "git is needed for --icons"; return; }
  say "Installing MacTahoe icon theme (user-local)"
  local src="${XDG_CACHE_HOME:-$HOME/.cache}/permen/MacTahoe-icon-theme"
  if ((DRY)); then printf '   [dry-run] git clone MacTahoe-icon-theme and run its install.sh\n'; return; fi
  rm -rf "$src"; mkdir -p "$(dirname "$src")"
  git clone --depth 1 https://github.com/vinceliuice/MacTahoe-icon-theme.git "$src"
  (cd "$src" && ./install.sh -d "$HOME/.local/share/icons") || warn "MacTahoe install failed; keeping fallback icons."
}

setup_niri() {
  local cfg="$HOME/.config/niri/config.kdl"
  if [[ ! -f "$cfg" ]]; then
    say "Creating niri config"
    if ((DRY)); then printf '   [dry-run] write %s from template\n' "$cfg"; return; fi
    sed -e "s|@CURSOR_THEME@|$CURSOR_THEME|; s|@CURSOR_SIZE@|$CURSOR_SIZE|; s|@TERMINAL@|$TERMINAL_APP|" \
      "$REPO/templates/niri-config.kdl" >"$cfg"
  else
    local inc line added=0
    for inc in macshell-input.kdl permen-binds.kdl permen.kdl; do
      line="include \"$inc\""
      grep -qF "$line" "$cfg" && continue
      if ((!added)); then backup_copy .config/niri/config.kdl; fi
      if ((DRY)); then printf '   [dry-run] append %s to %s\n' "$line" "$cfg"
      else printf '\n%s // Permen\n' "$line" >>"$cfg"; fi
      added=1
    done
    ((added)) && say "Added Permen includes to the end of your niri config"
  fi
  if ((!DRY)) && have niri; then
    printf '   %s$ niri validate -c %s%s\n' "$c_dim" "$cfg" "$c_off"
    if NO_COLOR=1 niri validate -c "$cfg" >/dev/null 2>&1; then ok "niri config is valid"
    else
      warn "niri rejects the config:"; NO_COLOR=1 niri validate -c "$cfg" 2>&1 | tail -5 | sed 's/^/     /' >&2
      warn "Your previous config is in $BACKUP — fix duplicates (often keybinds) or restore it."
    fi
  fi
}

backup_copy() { # keep a copy without moving the original
  [[ -e "$HOME/$1" ]] || return 0
  run mkdir -p "$BACKUP/$(dirname "$1")"
  run cp -a "$HOME/$1" "$BACKUP/$1"
}

setup_shell_bits() {
  # fish: a conf.d snippet instead of touching config.fish.
  if have fish; then
    run mkdir -p "$HOME/.config/fish/conf.d"
    run cp "$REPO/templates/permen.fish" "$HOME/.config/fish/conf.d/permen.fish"
  fi
  # kitty: include the Permen colours.
  if [[ -f "$HOME/.config/kitty/kitty.conf" ]] && ! grep -q '^include permen.conf' "$HOME/.config/kitty/kitty.conf"; then
    backup_copy .config/kitty/kitty.conf
    ((DRY)) || printf '\ninclude permen.conf\n' >>"$HOME/.config/kitty/kitty.conf"
  elif have kitty && [[ ! -f "$HOME/.config/kitty/kitty.conf" ]]; then
    ((DRY)) || printf 'include permen.conf\n' >"$HOME/.config/kitty/kitty.conf"
  fi
  # Notch autostart (XDG autostart needs an absolute path).
  run mkdir -p "$HOME/.config/autostart"
  if ((!DRY)); then
    cat >"$HOME/.config/autostart/z4u10-host-notch.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Notch
Comment=Music, lyrics, shelf and focus timer
Exec="$HOME/.local/bin/z4u10-host-notch" --autostart
Terminal=false
X-GNOME-Autostart-enabled=true
EOF
  fi
  run mkdir -p "$HOME/Pictures/Screenshots" "$HOME/Pictures/Recordings"
  have fc-cache && run fc-cache -f "$HOME/.local/share/fonts"
  if [[ ! -f "$HOME/.face" ]]; then
    say "Tip: save a square photo as ~/.face to show it on the lock screen."
  fi
}

setup_services() {
  have systemctl || { warn "systemd not found; start 'qs -c permen' yourself."; return; }
  run systemctl --user daemon-reload
  run systemctl --user enable permen-shell.service permen-sleep-lock.service permen-nightlight.service
  ok "services enabled (they start with niri)"
  if systemctl --user is-enabled dms.service >/dev/null 2>&1; then
    warn "DankMaterialShell is enabled too; Permen replaces it while running (Conflicts=dms.service)."
  fi
  if ((START)); then
    if [[ ":${XDG_CURRENT_DESKTOP:-}:" == *:niri:* ]]; then
      run systemctl --user restart permen-shell.service permen-sleep-lock.service permen-nightlight.service
      run setsid -f "$HOME/.local/bin/z4u10-host-notch" --autostart
      ok "Permen started"
    else
      warn "--start ignored: this is not a niri session."
    fi
  fi
}

# ---------------------------------------------------------------- greeter --
install_greeter() {
  say "Login screen (greetd + dms-greeter)"
  if ! have dms-greeter; then
    case "$DISTRO" in
      fedora) ROOT_REASON="installing dms-greeter" root dnf -y install greetd dms-greeter ;;
      arch) warn "Install greetd and the DankMaterialShell greeter first (see https://danklinux.com), then re-run with --greeter." ;;
    esac
  fi
  if ! have dms-greeter && ((!DRY)); then
    warn "dms-greeter is not available on $DISTRO_NAME; skipping the login screen."
    return
  fi
  local dest=/usr/local/share/permen-login cfg=/etc/greetd/config.toml
  ROOT_REASON="installing the login screen" root mkdir -p "$dest"
  root rsync -a --delete --exclude tests "$HOME/.config/quickshell/permen-login/" "$dest/"
  root chmod -R a+rX "$dest"
  # Profile picture for the greeter (it cannot read home folders).
  if [[ -f "$HOME/.face" ]]; then
    root install -Dm644 "$HOME/.face" "/var/lib/AccountsService/icons/$USER"
  fi
  if [[ -f "$cfg" ]]; then root cp -a "$cfg" "$cfg.permen-backup-$STAMP"; fi
  if ((DRY)); then printf '   [dry-run] point the dms-greeter command in %s at --shell-dir %s\n' "$cfg" "$dest"; return; fi
  if [[ -f "$cfg" ]] && grep -q '^command *= *".*dms-greeter' "$cfg"; then
    # Keep the existing dms-greeter flags; only set where the UI lives.
    if grep -q -- '--shell-dir' "$cfg"; then
      root sed -i -E "s|--shell-dir +[^ \"]+|--shell-dir $dest|" "$cfg"
    else
      root sed -i -E "s|^(command *= *\".*dms-greeter[^\"]*)\"|\\1 --shell-dir $dest\"|" "$cfg"
    fi
  else
    printf '[terminal]\nvt = 1\n\n[default_session]\ncommand = "dms-greeter --command niri --shell-dir %s"\nuser = "greeter"\n' "$dest" \
      | $SUDO tee "$cfg"
  fi
  root systemctl enable greetd.service
  ok "login screen installed; it shows after the next reboot (previous config: $cfg.permen-backup-$STAMP)"
}

# ---------------------------------------------------------------- main -----
main() {
  detect_distro
  printf '\n%sPermen rice%s — %s\n\n' "$c_ok" "$c_off" "$DISTRO_NAME"
  ((DRY)) && say "Dry run: nothing will be changed."
  if [[ "$DISTRO" == unknown ]]; then
    ((PACKAGES)) && warn "Unsupported distro; installing configs only."
    PACKAGES=0
  fi
  echo "This will:"
  ((PACKAGES)) && echo "  - install packages (niri, quickshell, ghostty, fuzzel, ...) with sudo"
  echo "  - copy Permen configs into ~/.config and ~/.local (old files go to $BACKUP)"
  ((SERVICES)) && echo "  - enable the permen-shell, sleep-lock and night-light user services"
  ((GREETER)) && echo "  - install the Permen login screen into /usr/local/share and /etc/greetd (sudo)"
  echo
  confirm "Continue?" || die "cancelled."

  MISSING_CORE=0
  STEPS=$((4 + PACKAGES * 2 + ICONS + SERVICES + GREETER))
  if ((PACKAGES)); then
    step "Package repositories"; prepare_repos
    step "Packages"; install_packages
  fi
  have rsync || die "rsync is required (install it and re-run)."
  if ((ICONS)); then step "Icon theme"; install_icons; fi
  step "Copying configs"; install_files
  step "Adapting to this system"; adapt_to_system
  step "niri config"; setup_niri
  step "Shell, terminal, autostart and fonts"; setup_shell_bits
  if ((SERVICES)); then step "User services"; setup_services; fi
  if ((GREETER)); then step "Login screen"; install_greeter; fi

  echo
  if ((MISSING_CORE)); then
    warn "Configs are in place, but niri/Quickshell are still missing (see above)."
  fi
  ok "Done. Log out and choose the niri session to use Permen."
  echo "   Keys: Mod+Space launcher · Mod+T terminal · Mod+Alt+L lock · Mod+Shift+/ all shortcuts"
  ((BACKED_UP)) && echo "   Backup of replaced files: $BACKUP"
  return 0
}

main
