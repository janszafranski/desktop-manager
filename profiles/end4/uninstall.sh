#!/usr/bin/env bash
# uninstall.sh — remove the "illogical-impulse" (end-4) session added by
# install.sh. Removes the login session entry, the launch wrapper, and the
# isolated config tree (~/.config-ii, backed up first). Does NOT remove shared
# packages, and never touches your default ~/.config (Caelestia / KDE).
#
#   ./uninstall.sh                     remove the profile from ~/.config-ii
#   ./uninstall.sh --where             print what it would remove, and from where
#   ./uninstall.sh --config-root DIR   remove the profile installed in DIR
#
# Config root: ~/.config-ii, declared, mirroring install.sh — see the header
# there and JAN-83. It is the declared relative path resolved against the PASSWD
# home, not "$HOME/.config-ii": under an agent run $HOME is a /tmp sandbox, and
# an uninstaller that resolved there would report success having removed
# nothing. The systemd unit directory is the one destination resolved from the
# live system instead of declared.
#
# Whatever root install.sh was given, give this the same one, or it will tidy up
# a tree that is not the one holding the profile. `--where` on both prints it.
set -euo pipefail

log()  { printf '\033[1;36m::\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31mxx\033[0m %s\n' "$*" >&2; exit 1; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

WHERE=0
PROFILE_CONFIG_ROOT_ARG=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --where) WHERE=1 ;;
    --config-root) shift; [[ $# -gt 0 ]] || die "--config-root needs a path"
                   PROFILE_CONFIG_ROOT_ARG="$1" ;;
    --config-root=*) PROFILE_CONFIG_ROOT_ARG="${1#*=}" ;;
    -h|--help) sed -n '2,10p' "$(readlink -f "${BASH_SOURCE[0]}")"; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

for helper in xdg-session-paths.sh profile-root.sh; do
  for candidate in "$SCRIPT_DIR/../../scripts/$helper" "$SCRIPT_DIR/$helper"; do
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
profile_root_resolve end4 .config-ii

II_CONFIG="$PROFILE_CONFIG_HOME"
WRAPPER="$XDGS_BIN_DIR/start-hypr-ii"
SESSION="/usr/share/wayland-sessions/hyprland-ii.desktop"
UNIT="$XDGS_SYSTEMD_USER_DIR/openclaw-ai-bridge.service"

if [[ "$WHERE" == 1 ]]; then
  echo "end4 uninstall would remove:"
  profile_root_report
  echo
  printf '  %-14s %s\n' 'end-4 config' "$II_CONFIG (moved aside, not deleted)"
  printf '  %-14s %s\n' 'wrapper'      "$WRAPPER"
  printf '  %-14s %s\n' 'session'      "$SESSION"
  printf '  %-14s %s\n' 'bridge unit'  "$UNIT"
  printf '  %-14s %s\n' 'commands'     "$XDGS_BIN_DIR/{openclaw-ai-bridge.js,openclaw-dashboard.sh}"
  exit 0
fi

log "Stopping and removing the OpenClaw AI flyout bridge…"
systemctl --user disable --now openclaw-ai-bridge.service 2>/dev/null || true
# Same directory install.sh wrote it to: the user manager's own UnitPath, which
# is ~/.config/systemd/user regardless of the session's XDG_CONFIG_HOME.
rm -f "$UNIT"
rm -f "$XDGS_BIN_DIR/openclaw-ai-bridge.js"
rm -f "$XDGS_BIN_DIR/openclaw-dashboard.sh"
systemctl --user daemon-reload 2>/dev/null || true
# The "OpenClaw (me)" model entry lives in ~/.config-ii/illogical-impulse/config.json,
# which is moved aside below with the rest of the isolated tree.

log "Removing the login session entry (sudo)…"
sudo rm -f "$SESSION"

log "Removing the launch wrapper…"
rm -f "$WRAPPER"

if [[ -d "$II_CONFIG" ]]; then
  bak="$II_CONFIG.removed-$(date +%Y%m%d-%H%M%S)"
  mv "$II_CONFIG" "$bak"
  warn "moved $II_CONFIG -> $bak (delete it yourself when you're sure)"
fi

log "Done. The illogical-impulse session no longer appears at login."
echo
echo "Shared packages were left installed. To remove end-4-specific extras (optional):"
echo "  yay -Rns illogical-impulse-bibata-modern-classic-bin  # cursor, if installed"
echo "  # cava / pavucontrol-qt / playerctl are generally useful — leave them."
echo "Your default session (Caelestia / KDE) is untouched."
