#!/usr/bin/env bash
# uninstall.sh — remove the Caelestia session added by install.sh.
# Removes the SDDM session entry and the Hyprland config (backed up first).
# Does NOT remove packages by default — see the note at the end.
#
#   ./uninstall.sh                     remove the profile from ~/.config
#   ./uninstall.sh --where             print what it would remove, and from where
#   ./uninstall.sh --config-root DIR   remove the profile installed in DIR
#
# Config root: ~/.config, declared, mirroring install.sh — this profile owns the
# default root and the root is a property of the profile, not of the session
# running the script. See the header of install.sh and JAN-83. It is the declared
# relative path resolved against the PASSWD home, not "$HOME/.config": under an
# agent run $HOME is a /tmp sandbox, and an uninstaller that resolved there would
# report success having removed nothing.
#
# Whatever root install.sh was given, give this the same one, or it tidies up a
# tree that is not the one holding the profile. `--where` on both prints it.
#
# (The shared openclaw-ai-bridge unit is intentionally left in place for end-4,
# so this script has no systemd destination of its own.)
set -euo pipefail
log()  { printf '\033[1;36m::\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31mxx\033[0m %s\n' "$*" >&2; exit 1; }

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

WHERE=0
PROFILE_CONFIG_ROOT_ARG=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --where) WHERE=1 ;;
    --config-root) shift; [[ $# -gt 0 ]] || die "--config-root needs a path"
                   PROFILE_CONFIG_ROOT_ARG="$1" ;;
    --config-root=*) PROFILE_CONFIG_ROOT_ARG="${1#*=}" ;;
    -h|--help) sed -n '2,8p' "$(readlink -f "${BASH_SOURCE[0]}")"; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

for helper in xdg-session-paths.sh profile-root.sh; do
  for candidate in "$SELF_DIR/../../scripts/$helper" "$SELF_DIR/$helper"; do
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
profile_root_resolve caelestia .config

CONFIG_ROOT="$PROFILE_CONFIG_HOME"
HYPR="$CONFIG_ROOT/hypr"
# The standalone OpenClaw sidebar (the shared AI bridge is left alone below —
# the end4 profile uses the same systemd unit).
SB="$CONFIG_ROOT/quickshell/openclaw-sidebar"

if [[ "$WHERE" == 1 ]]; then
  echo "caelestia uninstall would remove:"
  profile_root_report
  echo
  printf '  %-14s %s\n' 'hyprland.conf' "$HYPR/hyprland.conf (moved aside, not deleted)"
  printf '  %-14s %s\n' 'sidebar'       "$SB"
  printf '  %-14s %s\n' 'session'       "/usr/share/wayland-sessions/caelestia.desktop"
  echo
  printf '  %-14s %s\n' 'kept'          "$XDGS_SYSTEMD_USER_DIR/openclaw-ai-bridge.service (end-4 shares it)"
  exit 0
fi

log "Removing the 'Caelestia' login session entry (sudo)…"
sudo rm -f /usr/share/wayland-sessions/caelestia.desktop

if [[ -e "$HYPR/hyprland.conf" ]]; then
  bak="$HYPR/hyprland.conf.removed-$(date +%Y%m%d-%H%M%S)"
  mv "$HYPR/hyprland.conf" "$bak"; warn "moved hyprland.conf -> $bak"
fi

if [[ -d "$SB" ]]; then
  rm -rf "$SB"; log "removed OpenClaw sidebar ($SB)"
  warn "Left the openclaw-ai-bridge systemd unit in place (end4 shares it). Disable with:"
  echo "    systemctl --user disable --now openclaw-ai-bridge.service"
fi

log "Done. The Caelestia session no longer appears at login; KDE Plasma is unaffected."
echo
echo "To also remove the packages (optional):"
echo "  yay -Rns hyprland caelestia-shell caelestia-cli xdg-desktop-portal-hyprland"
echo "(leave alacritty / qt6-wayland / polkit-kde-agent — other things may use them)"
