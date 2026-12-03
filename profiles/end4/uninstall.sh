#!/usr/bin/env bash
# uninstall.sh — remove the "illogical-impulse" (end-4) session added by
# install.sh. Removes the login session entry, the launch wrapper, and the
# isolated config tree (~/.config-ii, backed up first). Does NOT remove shared
# packages, and never touches your default ~/.config (Caelestia / KDE).
#
# Config root: ~/.config-ii, fixed, mirroring install.sh — see the header there
# and JAN-83. The systemd unit is the exception and is resolved, not assumed.
set -euo pipefail

log()  { printf '\033[1;36m::\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31mxx\033[0m %s\n' "$*" >&2; exit 1; }

II_CONFIG="$HOME/.config-ii"
WRAPPER="$HOME/.local/bin/start-hypr-ii"
SESSION="/usr/share/wayland-sessions/hyprland-ii.desktop"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

for candidate in "$SCRIPT_DIR/../../scripts/xdg-session-paths.sh" "$SCRIPT_DIR/xdg-session-paths.sh"; do
  if [[ -r "$candidate" ]]; then
    # shellcheck source=../../scripts/xdg-session-paths.sh
    . "$candidate"
    break
  fi
done
command -v xdg_session_paths_resolve >/dev/null 2>&1 \
  || die "xdg-session-paths.sh not found next to this script"
xdg_session_paths_resolve

log "Stopping and removing the OpenClaw AI flyout bridge…"
systemctl --user disable --now openclaw-ai-bridge.service 2>/dev/null || true
# Same directory install.sh wrote it to: the user manager's own UnitPath, which
# is ~/.config/systemd/user regardless of the session's XDG_CONFIG_HOME.
rm -f "$XDGS_SYSTEMD_USER_DIR/openclaw-ai-bridge.service"
rm -f "$HOME/.local/bin/openclaw-ai-bridge.js"
rm -f "$HOME/.local/bin/openclaw-dashboard.sh"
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
