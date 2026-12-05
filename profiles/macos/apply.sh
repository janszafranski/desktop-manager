#!/usr/bin/env bash
# apply.sh — transform the KDE Plasma desktop into a macOS (WhiteSur) look.
# Idempotent; installs WhiteSur at user level (no sudo) if it's missing.
# Undo with revert.sh (which uses the restore point captured on first apply).
#
#   ./apply.sh                     restyle the Plasma config in ~/.config
#   ./apply.sh --where             print every destination, and what resolved it
#   ./apply.sh --check             report whether the look is applied and whether
#                                  revert.sh has a restore point to put back
#   ./apply.sh --config-root DIR   restyle the Plasma config in DIR instead
#
# WHICH CONFIG ROOT DOES THIS PROFILE TARGET?  (JAN-83)
# -----------------------------------------------------
# ~/.config, fixed, and deliberately NOT resolved from the running session.
# This is a KDE Plasma restyle: every file it touches (kdeglobals, kwinrc,
# kcminputrc, plasma-org.kde.plasma.desktop-appletsrc, plasmashellrc) is read by
# Plasma from the default root, and the kreadconfig6/kwriteconfig6 calls below
# are pointed at it. If this script read the session's XDG_CONFIG_HOME
# while running from, say, the end-4 session, it would snapshot a restore point
# out of ~/.config-ii — which holds none of those files — and then revert.sh
# would have nothing to put back.
#
# A session profile's target root is a property of the profile, not of whichever
# session happens to be running when you type ./apply.sh. That is why the JAN-78
# rule ("resolve from the session") is the wrong rule here, and why this note
# exists: the next person to "fix" it would silently break revert.sh.
#
# "Fixed" is not the same as "~/.config", though, which is how it used to be
# spelled. `~` is $HOME, and an agent run exports HOME into a /tmp sandbox that
# is deleted when the run ends — so that spelling snapshotted a restore point
# out of an empty /tmp tree and wrote the restyle back into it. The root is now
# the declared relative path resolved against the PASSWD home (see
# ../../scripts/profile-root.sh), overridable with --config-root. Jan chose this
# on 2026-12-05; ~/.config did not move.
#
# This script has no systemd destination.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LNF=com.github.vinceliuice.WhiteSur
die() { printf '\033[1;31mxx\033[0m %s\n' "$*" >&2; exit 1; }

# The Plasma config files this profile swaps in and out. apply.sh copies them to
# restore/, revert.sh copies them back; the two lists must stay identical.
PLASMA_FILES=(kdeglobals kwinrc kcminputrc plasma-org.kde.plasma.desktop-appletsrc plasmashellrc)

CHECK=0
WHERE=0
PROFILE_CONFIG_ROOT_ARG=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --check) CHECK=1 ;;
    --where) WHERE=1 ;;
    --config-root) shift; [[ $# -gt 0 ]] || die "--config-root needs a path"
                   PROFILE_CONFIG_ROOT_ARG="$1" ;;
    --config-root=*) PROFILE_CONFIG_ROOT_ARG="${1#*=}" ;;
    -h|--help) sed -n '2,11p' "$(readlink -f "${BASH_SOURCE[0]}")"; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

for helper in xdg-session-paths.sh profile-root.sh; do
  for candidate in "$HERE/../../scripts/$helper" "$HERE/$helper"; do
    if [[ -r "$candidate" ]]; then
      # shellcheck source=/dev/null
      . "$candidate"
      break
    fi
  done
done
command -v xdg_session_paths_resolve >/dev/null 2>&1 \
  || die "xdg-session-paths.sh not found next to this script"
command -v profile_root_resolve >/dev/null 2>&1 \
  || die "profile-root.sh not found next to this script"
xdg_session_paths_resolve
profile_root_resolve macos .config

CONFIG_ROOT="$PROFILE_CONFIG_HOME"
# Everything that restyles Plasma below goes through KDE's own tools —
# kreadconfig6, kwriteconfig6, plasma-apply-*, and plasmashell itself — and they
# resolve "kdeglobals" through QStandardPaths, i.e. $XDG_CONFIG_HOME. Passing
# this root to each call individually would be both noisier and incomplete
# (plasma-apply-lookandfeel takes no file argument at all), so point the whole
# script's environment at the root instead, once, here. In Jan's Plasma session
# this is a no-op; in an agent shell it corrects XDG_CONFIG_HOME from the /tmp
# sandbox back to the root Plasma actually reads.
export XDG_CONFIG_HOME="$CONFIG_ROOT"
# Wallpapers are data, not config, and the Plasma session leaves XDG_DATA_HOME
# at its default — but it is still not "$HOME/.local/share" for the same reason
# the config root is not "$HOME/.config".
WALLPAPER_DIR="$PROFILE_HOME/.local/share/wallpapers"

if [[ "$WHERE" == 1 ]]; then
  echo "macos profile destinations:"
  profile_root_report
  echo
  xdg_session_paths_report
  echo
  for f in "${PLASMA_FILES[@]}"; do
    printf '  %-14s %s\n' 'plasma' "$CONFIG_ROOT/$f"
  done
  printf '  %-14s %s\n' 'restore point' "$HERE/restore"
  printf '  %-14s %s\n' 'wallpaper'     "$WALLPAPER_DIR/Monterey-Light.jpg"
  exit 0
fi

# --check: is the look applied, and can revert.sh actually undo it? The second
# half is the one that bites — a restore point captured from a different root
# restores into a tree Plasma does not read, and the macOS look stays.
if [[ "$CHECK" == 1 ]]; then
  BAD=()
  [[ -f "$CONFIG_ROOT/kdeglobals" ]] \
    || BAD+=("$CONFIG_ROOT/kdeglobals does not exist — this is not a root Plasma keeps its config in")
  lnf="$(kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage 2>/dev/null)"
  if [[ "$lnf" == "$LNF" ]]; then
    echo ":: the macOS (WhiteSur) look is applied in $CONFIG_ROOT"
  else
    echo ":: the macOS look is NOT applied in $CONFIG_ROOT (global theme: ${lnf:-unset})"
  fi
  if [[ -f "$HERE/restore/state.env" ]]; then
    for f in "${PLASMA_FILES[@]}"; do
      [[ -f "$HERE/restore/$f" || ! -f "$CONFIG_ROOT/$f" ]] \
        || BAD+=("restore/$f is missing but $CONFIG_ROOT/$f exists — revert.sh would leave it restyled")
    done
  elif [[ "$lnf" == "$LNF" ]]; then
    BAD+=("the look is applied but there is no restore point in $HERE/restore — revert.sh has nothing to put back")
  fi

  echo
  profile_root_report
  echo
  if [[ ${#BAD[@]} -eq 0 ]]; then
    echo ":: revert.sh can undo this from $HERE/restore"
    exit 0
  fi
  for b in "${BAD[@]}"; do printf '\033[1;33m!!\033[0m %s\n' "$b"; done
  exit 1
fi

if profile_root_is_other_session; then
  echo ":: restyling the Plasma config in $CONFIG_ROOT (your running session reads $XDGS_CONFIG_HOME)"
fi

# 0. capture a restore point once, so revert.sh can undo this on any machine
if [[ ! -f "$HERE/restore/state.env" ]]; then
  echo ":: saving restore point"
  mkdir -p "$HERE/restore"
  for f in "${PLASMA_FILES[@]}"; do
    [[ -f "$CONFIG_ROOT/$f" ]] && cp -a "$CONFIG_ROOT/$f" "$HERE/restore/$f"
  done
  # Record the root the snapshot came from, so revert.sh can refuse to restore
  # it into a different one. Deliberately not named CONFIG_ROOT: revert.sh
  # sources this file and has a variable of that name already.
  cat > "$HERE/restore/state.env" <<EOF
SNAPSHOT_CONFIG_ROOT=$CONFIG_ROOT
LOOKANDFEEL=$(kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage)
ICONS=$(kreadconfig6 --file kdeglobals --group Icons --key Theme)
CURSOR=$(kreadconfig6 --file kcminputrc --group Mouse --key cursorTheme)
COLORSCHEME=$(kreadconfig6 --file kdeglobals --group General --key ColorScheme)
EOF
fi

# 1. ensure WhiteSur themes are installed (user-level clone + installers)
if ! kpackagetool6 --list --type Plasma/LookAndFeel 2>/dev/null | grep -q "$LNF"; then
  echo ":: installing WhiteSur themes (user-level, no sudo)"
  tmp="$(mktemp -d)"
  git clone --depth 1 https://github.com/vinceliuice/WhiteSur-kde.git        "$tmp/kde"
  git clone --depth 1 https://github.com/vinceliuice/WhiteSur-icon-theme.git "$tmp/icons"
  git clone --depth 1 https://github.com/vinceliuice/WhiteSur-cursors.git    "$tmp/cursors"
  ( cd "$tmp/kde"     && ./install.sh )
  ( cd "$tmp/cursors" && ./install.sh )
  ( cd "$tmp/icons"   && ./install.sh -t default )
  rm -rf "$tmp"
fi

# 1b. ensure the Punchi Dock plasmoid (bundled in this profile) is installed
PLASMOID="$(ls "$HERE"/*.plasmoid 2>/dev/null | head -1)"
if [[ -n "$PLASMOID" ]]; then
  echo ":: installing Punchi Dock plasmoid"
  kpackagetool6 --type Plasma/Applet --install "$PLASMOID" 2>/dev/null \
    || kpackagetool6 --type Plasma/Applet --upgrade "$PLASMOID" 2>/dev/null || true
fi

# 2. apply global theme + supporting pieces
echo ":: applying macOS (WhiteSur) global theme"
plasma-apply-lookandfeel -a "$LNF" --resetLayout
plasma-apply-colorscheme WhiteSur       2>/dev/null || true
plasma-apply-cursortheme WhiteSur-cursors 2>/dev/null || true
kwriteconfig6 --file kdeglobals --group Icons --key Theme WhiteSur
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.kwin.aurorae
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme __aurorae__svg__WhiteSur
[[ -x /usr/lib/plasma-changeicons ]] && /usr/lib/plasma-changeicons WhiteSur 2>/dev/null || true

# 3. restart the shell so layout + decoration take effect
echo ":: restarting Plasma shell"
qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true
kquitapp6 plasmashell 2>/dev/null || killall plasmashell 2>/dev/null || true
(setsid plasmashell >/dev/null 2>&1 &)

# 4. wait for the shell's scripting API, then set wallpaper + add the dock
for _ in $(seq 1 30); do
  qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "true" >/dev/null 2>&1 && break
  sleep 0.5
done

# calm macOS Monterey Light wallpaper (the WhiteSur default is oversaturated)
if [[ -f "$HERE/wallpaper.jpg" ]]; then
  echo ":: setting Monterey Light wallpaper"
  mkdir -p "$WALLPAPER_DIR"
  cp -f "$HERE/wallpaper.jpg" "$WALLPAPER_DIR/Monterey-Light.jpg"
  plasma-apply-wallpaperimage "$WALLPAPER_DIR/Monterey-Light.jpg" 2>/dev/null || true
fi

echo ":: adding dock"
DOCK_ID="$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$(cat "$HERE/add-dock.js")" 2>/dev/null | tr -d '[:space:]')"

# 5. make the dock translucent (panelOpacity=2) so it matches the rest of the
# desktop; this key only takes effect from the config file, so write it to the
# dock's containment and restart the shell once more to render it.
if [[ "$DOCK_ID" =~ ^[0-9]+$ ]]; then
  echo ":: making dock translucent"
  kwriteconfig6 --file plasma-org.kde.plasma.desktop-appletsrc \
    --group Containments --group "$DOCK_ID" --group General --key panelOpacity 2
  kquitapp6 plasmashell 2>/dev/null || killall plasmashell 2>/dev/null || true
  (setsid plasmashell >/dev/null 2>&1 &)
fi

echo ":: macOS look applied. Undo with: $HERE/revert.sh"
