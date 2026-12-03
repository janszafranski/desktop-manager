#!/usr/bin/env bash
# uninstall.sh — remove the Caelestia session added by install.sh.
# Removes the SDDM session entry and the Hyprland config (backed up first).
# Does NOT remove packages by default — see the note at the end.
#
# Config root: ~/.config, fixed, mirroring install.sh — this profile owns the
# default root and the root is a property of the profile, not of the session
# running the script. See the header of install.sh and JAN-83. (The shared
# openclaw-ai-bridge unit is intentionally left in place for end-4, so this
# script has no systemd destination of its own.)
set -euo pipefail
log()  { printf '\033[1;36m::\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*"; }

log "Removing the 'Caelestia' login session entry (sudo)…"
sudo rm -f /usr/share/wayland-sessions/caelestia.desktop

HYPR="$HOME/.config/hypr"
if [[ -e "$HYPR/hyprland.conf" ]]; then
  bak="$HYPR/hyprland.conf.removed-$(date +%Y%m%d-%H%M%S)"
  mv "$HYPR/hyprland.conf" "$bak"; warn "moved hyprland.conf -> $bak"
fi

# Remove the standalone OpenClaw sidebar (leave the shared AI bridge alone — the
# end4 profile uses the same systemd unit).
SB="$HOME/.config/quickshell/openclaw-sidebar"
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
