#!/usr/bin/env bash
# install.sh — add an "illogical-impulse" (end-4 dots) Hyprland + Quickshell
# session next to your existing desktop, selectable at the SDDM login screen.
#
#   ./install.sh                     install into ~/.config-ii (the end-4 root)
#   ./install.sh --where             print every destination, and what resolved it
#   ./install.sh --check             report whether the profile is installed at
#                                    that root, and whether anything was left in
#                                    a root nothing reads
#   ./install.sh --config-root DIR   install the profile into DIR instead
#
# KEY IDEA: end-4's shell is ALSO a Quickshell rice, so it would collide with
# Caelestia (which owns ~/.config/hypr and ~/.config/quickshell). To keep BOTH,
# this installs end-4 into an ISOLATED config tree at ~/.config-ii via
# XDG_CONFIG_HOME, and gives it its own login session that points there. Your
# default ~/.config (Caelestia / KDE) is never touched.
#
# Non-destructive: ADDS packages, ~/.config-ii, a wrapper, and a session entry.
# Run as your normal user (NOT root); it prompts for sudo when needed.
#
# WHICH CONFIG ROOT DOES THIS PROFILE TARGET?  (JAN-83)
# -----------------------------------------------------
# ~/.config-ii, and it is deliberately NOT resolved from the running session.
#
# This is one of the few installers we own where the JAN-78 rule — "resolve the
# config root from the session that will read it" — is the WRONG rule. A session
# profile does not install an app into your session; it installs a whole session.
# The target root is therefore a property of the end-4 profile, not of whichever
# session happens to be running when you type ./install.sh. Resolve it from the
# session here and this script would install end-4 straight over the profile you
# are currently in. ~/.config-ii exists *because* this script created it.
#
# "Fixed" is not the same as "$HOME/.config-ii", though, which is how it used to
# be spelled. An agent run exports HOME into a /tmp sandbox that is deleted when
# the run ends, so that spelling installed a complete, correct end-4 profile
# into /tmp and exited 0. The root is now the declared relative path resolved
# against the PASSWD home (see ../../scripts/profile-root.sh), overridable with
# --config-root when you really do mean somewhere else. Jan chose this on
# 2026-12-05; ~/.config-ii did not move.
#
# The one destination that must still be resolved from the live system rather
# than declared is the systemd --user unit directory. See section 7, and read
# the comment there before changing it.
set -euo pipefail

log()  { printf '\033[1;36m::\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31mxx\033[0m %s\n' "$*" >&2; exit 1; }

[[ ${EUID:-$(id -u)} -eq 0 ]] && die "Run as your normal user, not root (uses sudo when needed)."

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"  # this profile dir (asset source)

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
    -h|--help) sed -n '2,12p' "$(readlink -f "${BASH_SOURCE[0]}")"; exit 0 ;;
    *) die "unknown option: $1" ;;
  esac
  shift
done

# Two resolvers, two different jobs. xdg-session-paths.sh answers "where does
# the LIVE system keep this?" (the passwd home, the systemd unit path);
# profile-root.sh answers "which root does THIS PROFILE target?". Both live at
# the top of desktop-manager in-repo, and next to the profile when the profile
# is shipped on its own.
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

II_CONFIG="$PROFILE_CONFIG_HOME"              # isolated XDG_CONFIG_HOME for end-4
REPO_DIR="$PROFILE_HOME/src/dots-hyprland"    # where end-4's source is cloned
WRAPPER="$XDGS_BIN_DIR/start-hypr-ii"
SESSION="/usr/share/wayland-sessions/hyprland-ii.desktop"
# end-4's wrapper sets XDG_CONFIG_HOME but not XDG_STATE_HOME, so the session's
# quickshell state stays in the default state root. That is a property of the
# profile too, not of the shell running this script.
STATE_HOME="$PROFILE_HOME/.local/state"
UNIT="$XDGS_SYSTEMD_USER_DIR/openclaw-ai-bridge.service"

if [[ "$WHERE" == 1 ]]; then
  echo "end4 profile destinations:"
  profile_root_report
  echo
  xdg_session_paths_report
  echo
  printf '  %-14s %s\n' 'end-4 config' "$II_CONFIG"
  printf '  %-14s %s\n' 'source'       "$REPO_DIR"
  printf '  %-14s %s\n' 'wrapper'      "$WRAPPER"
  printf '  %-14s %s\n' 'session'      "$SESSION"
  printf '  %-14s %s\n' 'bridge unit'  "$UNIT"
  printf '  %-14s %s\n' 'qs state'     "$STATE_HOME/quickshell/states.json"
  exit 0
fi

# --check: is this profile installed at the root it targets, and is anything of
# it stranded in a root nothing reads? There is no reference-build --check here
# (the shape the app installers use) because the install is end-4's own
# interactive `./setup install` plus pacman and sudo — running it to compare
# against would reinstall the profile, which is not what a check does.
if [[ "$CHECK" == 1 ]]; then
  BAD=()
  [[ -f "$II_CONFIG/hypr/hyprland.lua" ]] \
    || BAD+=("$II_CONFIG/hypr/hyprland.lua is missing — the end-4 session has no config to boot")
  [[ -x "$WRAPPER" ]] || BAD+=("$WRAPPER is missing — the session entry has nothing to exec")
  # The wrapper is what actually points the session at the root, so it, not
  # this script's variable, is the authority on where end-4 will look. Ask it
  # for its own answer rather than grepping for a literal: older wrappers wrote
  # `XDG_CONFIG_HOME="$HOME/.config-ii"`, which is a different string and the
  # same directory — the display manager runs the wrapper as the user, so $HOME
  # is the passwd home there.
  if [[ -f "$WRAPPER" ]]; then
    wrapper_root="$(HOME="$PROFILE_HOME" bash -c "
      $(grep -E '^(export )?XDG_CONFIG_HOME=' "$WRAPPER")
      printf %s \"\$XDG_CONFIG_HOME\"" 2>/dev/null || true)"
    [[ "$wrapper_root" == "$II_CONFIG" ]] \
      || BAD+=("$WRAPPER points the session at ${wrapper_root:-nothing}, not $II_CONFIG — re-run ./install.sh")
  fi
  [[ -f "$SESSION" ]] || BAD+=("$SESSION is missing — the session will not appear at login")
  if [[ -e "$UNIT" ]]; then
    xdg_session_systemctl_user is-enabled openclaw-ai-bridge.service >/dev/null 2>&1 \
      || BAD+=("$UNIT is installed but not enabled")
  fi
  # Config of ours sitting in another root is orphaned: the session will never
  # read it, and the user's own edits may be in it.
  while IFS= read -r root; do
    [[ -e "$root/quickshell/ii" || -e "$root/illogical-impulse" ]] \
      && BAD+=("$root holds end-4 config, but this profile reads $II_CONFIG")
  done < <(profile_root_other_roots)

  echo "end4 --check"
  profile_root_report
  printf '  %-14s %s\n' 'units' "$XDGS_SYSTEMD_USER_DIR ($XDGS_SYSTEMD_USER_DIR_SOURCE)"
  echo
  if [[ ${#BAD[@]} -eq 0 ]]; then
    log "installed at $II_CONFIG, nothing stranded elsewhere"
    exit 0
  fi
  for b in "${BAD[@]}"; do warn "$b"; done
  exit 1
fi

# Installing a session you are not in is normal here, but say so: nothing you
# just installed will appear until you log into it.
if profile_root_is_other_session; then
  log "Installing the end-4 profile into $II_CONFIG (your running session reads $XDGS_CONFIG_HOME)."
fi

# --- 0. prerequisites --------------------------------------------------------
AUR=""
command -v yay  >/dev/null 2>&1 && AUR=yay
[[ -z $AUR ]] && command -v paru >/dev/null 2>&1 && AUR=paru
[[ -z $AUR ]] && die "Need an AUR helper (yay or paru)."
command -v git >/dev/null 2>&1 || die "git is required."
log "AUR helper: $AUR"

# --- 1. CachyOS audio fix (do this BEFORE end-4's installer) ------------------
# end-4's bundled 'illogical-impulse-audio' meta-package pulls STOCK pipewire,
# which DOWNGRADES CachyOS's own pipewire rebuild (…-1.1) and breaks packages
# pinned to it (gst-plugin-pipewire, pipewire-alsa). The pipewire stack is
# already present on CachyOS; only these three tools are actually missing.
# Install them natively first, then tell end-4's installer to IGNORE ('i') the
# audio step when it errors — the real deps are already satisfied.
if grep -qiE '^ID=cachyos' /etc/os-release 2>/dev/null; then
  log "CachyOS detected — pre-installing native audio tools (avoids pipewire downgrade)…"
  sudo pacman -S --needed --noconfirm cava pavucontrol-qt playerctl || \
    warn "Could not pre-install audio tools; if end-4's audio step fails, press 'i' to ignore."
fi

# --- 1b. Material Symbols font conflict (Caelestia coexistence) ---------------
# Caelestia installs the STABLE 'ttf-material-symbols-variable'; end-4 wants the
# '-git' variant. They conflict (same files), but the -git pkg Provides the
# stable name, so caelestia-shell's dependency stays satisfied after the swap.
# Do the replace up front so end-4's font batch doesn't abort on the conflict.
if pacman -Q ttf-material-symbols-variable >/dev/null 2>&1 && \
   ! pacman -Q ttf-material-symbols-variable-git >/dev/null 2>&1; then
  log "Replacing stable Material Symbols font with the -git variant end-4 needs…"
  "$AUR" -S --noconfirm --ask=4 ttf-material-symbols-variable-git || \
    warn "Font swap failed; when end-4's font step conflicts, remove the stable pkg then press 'r'."
fi

# --- 2. fetch end-4 source ---------------------------------------------------
if [[ -d "$REPO_DIR/.git" ]]; then
  log "Refreshing existing clone at $REPO_DIR…"
  git -C "$REPO_DIR" stash --include-untracked >/dev/null 2>&1 || true
  git -C "$REPO_DIR" pull --ff-only || warn "pull failed; using existing checkout."
else
  log "Cloning end-4/dots-hyprland → $REPO_DIR…"
  mkdir -p "$(dirname "$REPO_DIR")"
  git clone --depth 1 https://github.com/end-4/dots-hyprland "$REPO_DIR"
fi

# --- 3. run end-4's installer into the ISOLATED tree -------------------------
# This is INTERACTIVE by design (prints every command, prompts per step).
#   * On the pipewire/audio step: press 'i' (ignore) — see step 1.
#   * If it offers to set a default session / touch SDDM: DECLINE — we add our
#     own session entry below.
warn "end-4's installer is interactive. Reminders:"
warn "  • ANY step failing with 'installing libpipewire (…-1) breaks dependency'"
warn "    is the CachyOS stock-vs-.1 skew — the real deps are already present."
warn "    Install any genuinely-missing pkgs from that batch in another terminal"
warn "    (WITHOUT libpipewire/pipewire), then press 'i' (ignore). Never let it"
warn "    downgrade pipewire. Seen in: the audio meta AND the qt6 batch."
warn "  • 'set default session?'-> decline (we handle the session)"
log "Launching end-4 setup with XDG_CONFIG_HOME=$II_CONFIG …"
( cd "$REPO_DIR" && XDG_CONFIG_HOME="$II_CONFIG" ./setup install )

# --- 4. isolation wrapper ----------------------------------------------------
log "Installing session wrapper → $WRAPPER"
mkdir -p "$(dirname "$WRAPPER")"
cat > "$WRAPPER" <<EOF
#!/bin/sh
# Launch end-4 (illogical-impulse) with an isolated config tree so it never
# collides with the default (Caelestia / KDE) setup in ~/.config.
export XDG_CONFIG_HOME="$II_CONFIG"
export XDG_CURRENT_DESKTOP="Hyprland"
# end-4 ships a Lua config (hyprland.lua), NOT hyprland.conf — point Hyprland at
# it explicitly, otherwise it boots a default empty config.
exec Hyprland -c "$II_CONFIG/hypr/hyprland.lua"
EOF
chmod +x "$WRAPPER"

# --- 5. login session entry --------------------------------------------------
log "Adding SDDM session entry → $SESSION (sudo)"
tmp="$(mktemp)"
cat > "$tmp" <<EOF
[Desktop Entry]
Name=Hyprland (illogical-impulse)
Comment=end-4 dots, isolated config tree $II_CONFIG
Exec=$WRAPPER
Type=Application
DesktopNames=Hyprland
EOF
sudo install -Dm644 "$tmp" "$SESSION"
rm -f "$tmp"

# --- 6. web Control UI launcher + keybind (SUPER+SHIFT+O) ---------------------
# NOTE: end-4 binds native SUPER+O to "toggle left sidebar" — and with step 8's
# bridge that sidebar IS the OpenClaw agent, so SUPER+O is already your primary
# OpenClaw interface. Do NOT reuse SUPER+O here (it double-fires: sidebar + this).
# Bind the full web Control UI to SUPER+SHIFT+O instead.
#
# IMPORTANT: the bare URL http://127.0.0.1:18789/ can't authenticate — the auth
# token lives in the URL fragment (/#<token>). Opening it raw gives "Could not
# connect". The shipped launcher runs `openclaw dashboard --no-open` (which puts
# the tokenized URL on the clipboard), opens it in Floorp, then restores the
# clipboard. That's why we bind a script, not a raw browser command.
DASH_SRC="$SCRIPT_DIR/openclaw-dashboard.sh"
DASH_DST="$XDGS_BIN_DIR/openclaw-dashboard.sh"
if [[ -f "$DASH_SRC" ]]; then
  install -Dm755 "$DASH_SRC" "$DASH_DST"
  log "Installed web Control UI launcher → $DASH_DST"
fi
# end-4 uses a LUA config; binds are hl.bind(...) calls. Its "custom" override
# folder is gated on a HARDCODED ~/.config/hypr path in hyprland.lua, so in this
# relocated ~/.config-ii tree those overrides don't load. Append to the base
# hyprland/keybinds.lua (loaded unconditionally) instead. NOTE: that file is
# end-4-tracked, so re-running the installer may overwrite this bind.
KB="$II_CONFIG/hypr/hyprland/keybinds.lua"
if [[ -f "$KB" ]] && ! grep -q 'OpenClaw web UI' "$KB"; then
  printf '\n-- added by desktop-manager: launch OpenClaw web Control UI (tokenized). SUPER+O opens the flyout = the agent.\nhl.bind("SUPER + SHIFT + O", hl.dsp.exec_cmd("%s"), { description = "Launch OpenClaw web UI" })\n' \
    "$DASH_DST" >> "$KB"
  log "Added SUPER+SHIFT+O bind → $KB"
fi
# App finder on SUPER+Space. end-4's native SUPER-tap opens the overview+search;
# this binds a plain fuzzel app launcher (dmenu-style) for a quick finder.
if [[ -f "$KB" ]] && ! grep -q 'app finder' "$KB"; then
  printf '\n-- added by desktop-manager: app finder (fuzzel) on SUPER+Space\nhl.bind("SUPER + Space", hl.dsp.exec_cmd("pkill fuzzel || fuzzel"), { description = "App finder" })\n' >> "$KB"
  log "Added SUPER+Space app-finder bind → $KB"
fi

# --- 6b. float + center the Desktop Manager window ---------------------------
# The GTK app (window class "system-replica") tiles by default under end-4;
# float and center it. Rules go in the base rules.lua (custom/ doesn't load in
# the relocated tree); end-4-tracked, so reverts on reinstall.
RULES="$II_CONFIG/hypr/hyprland/rules.lua"
if [[ -f "$RULES" ]] && ! grep -q 'system-replica' "$RULES"; then
  printf '\n-- added by desktop-manager: float + center the Desktop Manager app\nhl.window_rule({match = {class = "^(system-replica)$"}, float = true})\nhl.window_rule({match = {class = "^(system-replica)$"}, center = true})\n' >> "$RULES"
  log "Added float+center window rule → $RULES"
fi

# --- 6c. fast-open window "shudder" spring -----------------------------------
# Replace end-4's windowsIn open animation (emphasizedDecel bezier, popin 80%) with a
# fast spring that overshoots and oscillates on settle = a sudden bouncy/shuddering stop.
# A bezier can only overshoot once; a spring wobbles. Appended AFTER the base defs so the
# later hl.animation for windowsIn wins. Base file is end-4-tracked → reverts on reinstall.
# NB: a spring leaf still needs a `speed` field or Hyprland silently drops the line.
GEN="$II_CONFIG/hypr/hyprland/general.lua"
if [[ -f "$GEN" ]] && ! grep -q 'desktop-manager: shudder' "$GEN"; then
  printf '\n-- added by desktop-manager: shudder spring on window open\nhl.curve("shudder", { type = "spring", mass = 0.8, stiffness = 1100, dampening = 13 })\nhl.animation({ leaf = "windowsIn", enabled = true, speed = 4, spring = "shudder", style = "popin 70%" })\n' >> "$GEN"
  log "Added window-open shudder spring → $GEN"
fi

# --- 7. OpenClaw AI flyout bridge -------------------------------------------
# end-4's left-edge AI flyout speaks raw OpenAI/Gemini HTTP; it can't reach the
# OpenClaw agent directly. This bridge exposes a loopback OpenAI-compatible
# endpoint that forwards to `openclaw agent`, so the flyout becomes the actual
# OpenClaw agent (memory + persona), not a raw model. Skipped if openclaw/node
# aren't present.
BRIDGE_SRC="$SCRIPT_DIR/openclaw-ai-bridge.js"
BRIDGE_DST="$XDGS_BIN_DIR/openclaw-ai-bridge.js"
# DO NOT "fix" this to $II_CONFIG or $XDG_CONFIG_HOME. systemd --user unit files
# are the one destination here that does NOT follow the session's config root.
# pam_systemd starts the user manager at login, BEFORE any session sets
# XDG_CONFIG_HOME, so its unit search path is frozen at ~/.config/systemd/user
# even inside the end-4 session. The session later pushes its environment into
# the manager, so the *services* it spawns do see XDG_CONFIG_HOME=.config-ii —
# but the unit itself has to be where the manager reads. Measured here:
#
#   systemctl --user show -p UnitPath --value  ->  …/home/jan/.config/systemd/user…
#   systemctl --user show-environment          ->  XDG_CONFIG_HOME=/home/jan/.config-ii
#   ls /home/jan/.config-ii/systemd            ->  No such file or directory
#
# link2ctl honoured $XDG_CONFIG_HOME for its unit and dropped it into a
# directory systemd never enumerates (JAN-78). So: ask the manager (its own
# UnitPath), don't hardcode and don't guess. $UNIT is set from
# $XDGS_SYSTEMD_USER_DIR at the top of this script, with the rest of the
# destinations; `./install.sh --where` prints it and what resolved it.
if command -v openclaw >/dev/null 2>&1 && command -v node >/dev/null 2>&1 && [[ -f "$BRIDGE_SRC" ]]; then
  log "Installing OpenClaw AI flyout bridge…"
  install -Dm755 "$BRIDGE_SRC" "$BRIDGE_DST"

  mkdir -p "$(dirname "$UNIT")"
  cat > "$UNIT" <<EOF
[Unit]
Description=OpenClaw AI bridge (OpenAI-compatible endpoint for end4 AI flyout)
After=default.target

[Service]
Type=simple
ExecStart=/usr/bin/node %h/.local/bin/openclaw-ai-bridge.js
Restart=on-failure
RestartSec=3
Environment=OPENCLAW_BRIDGE_PORT=8787
Environment=OPENCLAW_BRIDGE_TIMEOUT=600

[Install]
WantedBy=default.target
EOF
  systemctl --user daemon-reload 2>/dev/null || true
  systemctl --user enable --now openclaw-ai-bridge.service 2>/dev/null || \
    warn "Could not start the bridge service (no systemd --user session?). It'll start on next login."

  # Register the "OpenClaw (me)" model in end-4's config and make it default.
  # Idempotent: config hot-reloads (watchChanges), so no shell restart needed.
  CFG="$II_CONFIG/illogical-impulse/config.json"
  STATE="$STATE_HOME/quickshell/states.json"
  if command -v python3 >/dev/null 2>&1 && [[ -f "$CFG" ]]; then
    CFG="$CFG" STATE="$STATE" python3 - <<'PY' || warn "Could not register OpenClaw model; add it via the flyout settings."
import json, os
cfg_path = os.environ["CFG"]
cfg = json.load(open(cfg_path))
models = cfg.setdefault("ai", {}).setdefault("extraModels", [])
models = [m for m in models if m.get("model") != "openclaw"]  # idempotent
models.append({
    "api_format": "openai",
    "description": "The actual OpenClaw agent — memory, persona, workspace — via local bridge (systemd: openclaw-ai-bridge).",
    "endpoint": "http://127.0.0.1:8787/v1/chat/completions",
    "icon": "spark-symbolic",
    "key_id": "openclaw",
    "model": "openclaw",
    "name": "OpenClaw (me)",
    "requires_key": False,
})
cfg["ai"]["extraModels"] = models
json.dump(cfg, open(cfg_path, "w"), indent=2)

state_path = os.environ["STATE"]
try:
    st = json.load(open(state_path))
except Exception:
    st = {}
st.setdefault("ai", {})["model"] = "openclaw"
os.makedirs(os.path.dirname(state_path), exist_ok=True)
json.dump(st, open(state_path, "w"), indent=2)
print("registered OpenClaw model + set as default")
PY
    log "OpenClaw flyout ready — select 'OpenClaw (me)' in the flyout (CTRL+SUPER+R to reload)."
  fi
  warn "Bridge is loopback-only (127.0.0.1:8787). Anything local that can POST to it can trigger agent turns."
else
  warn "openclaw or node not found — skipping AI flyout bridge."
fi

# --- 9. Flyout: boot open + stay pinned on focus loss ------------------------
# end-4's left sidebar (the OpenClaw flyout) can pin via Ctrl+P, but the state
# isn't persisted AND a pinned sidebar still auto-hides on focus loss (only
# *detach* is exempted from the focus-grab dismissal). Patch it to boot
# open+pinned and stay put when you click into another window.
# These are end-4-tracked QML files, so re-running end-4's installer reverts them.
QSDIR="$II_CONFIG/quickshell/ii"
if command -v python3 >/dev/null 2>&1 && [[ -f "$QSDIR/modules/ii/sidebarLeft/SidebarLeft.qml" ]]; then
  log "Patching flyout to boot open + stay pinned…"
  QSDIR="$QSDIR" python3 - <<'PY' || warn "Flyout pin patch skipped (end-4 layout may have changed); pin manually with Ctrl+P."
import os
qsdir = os.environ["QSDIR"]
sl = os.path.join(qsdir, "modules/ii/sidebarLeft/SidebarLeft.qml")
gs = os.path.join(qsdir, "GlobalStates.qml")

OLD_BLOCK = '''            onVisibleChanged: {
                if (visible) {
                    GlobalFocusGrab.addDismissable(panelWindow);
                } else {
                    GlobalFocusGrab.removeDismissable(panelWindow);
                }
            }
            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    panelWindow.hide();
                }
            }'''

NEW_BLOCK = '''            onVisibleChanged: {
                if (visible && !root.pin) {
                    GlobalFocusGrab.addDismissable(panelWindow);
                } else {
                    GlobalFocusGrab.removeDismissable(panelWindow);
                }
            }
            // Re-evaluate focus-grab membership when pin toggles (Ctrl+P)
            Connections {
                target: root
                function onPinChanged() {
                    if (panelWindow.visible && !root.pin) GlobalFocusGrab.addDismissable(panelWindow);
                    else GlobalFocusGrab.removeDismissable(panelWindow);
                }
            }
            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    if (!root.pin) panelWindow.hide(); // pinned flyout stays open when focus leaves
                }
            }'''

def patch(path, subs):
    s = open(path).read()
    changed = False
    for old, new, mark in subs:
        if mark in s:
            continue  # already patched
        if old in s:
            s = s.replace(old, new, 1); changed = True
        else:
            print("WARN: pattern not found in %s (%s)" % (os.path.basename(path), mark))
    if changed:
        open(path, "w").write(s)

patch(sl, [
    ("property bool pin: false",
     "property bool pin: true // default pinned (desktop-manager: keep flyout docked)",
     "property bool pin: true"),
    (OLD_BLOCK, NEW_BLOCK, "function onPinChanged()"),
])
patch(gs, [
    ("property bool sidebarLeftOpen: false",
     "property bool sidebarLeftOpen: true // desktop-manager: open flyout on startup (paired with pinned SidebarLeft)",
     "sidebarLeftOpen: true"),
])
print("flyout pin patch applied")
PY
  log "Flyout boots open + pinned (Ctrl+P toggles pin, Esc hides for the session)."
fi

log "Done. Log out and pick 'Hyprland (illogical-impulse)' at the login screen."
log "Your default session (Caelestia / KDE) is unchanged."
