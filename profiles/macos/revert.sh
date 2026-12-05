#!/usr/bin/env bash
# revert.sh — restore the desktop to the state saved before the macOS profile
# was applied (see restore/state.env and the backed-up config files).
#
# Ordering matters: plasmashell rewrites its config on exit, so we must STOP it
# *before* restoring the panel layout, then start it again — otherwise it saves
# the current (macOS) layout back over the restored file and leaves phantom panels.
#
#   ./revert.sh                     restore the Plasma config in ~/.config
#   ./revert.sh --where             print what it would restore, and where to
#   ./revert.sh --check             report whether there is a restore point and
#                                   whether it came from this root
#   ./revert.sh --config-root DIR   restore into DIR instead
#
# Config root: ~/.config, declared, and it MUST match apply.sh exactly — the
# files under restore/ were captured from that root, so restoring them anywhere
# else puts Plasma's config in a tree Plasma does not read and leaves the macOS
# look in place. Not resolved from the session, on purpose: see the header of
# apply.sh and JAN-83. Resolved against the PASSWD home rather than spelled
# "~/.config", because `~` is $HOME and an agent run points $HOME at a /tmp
# sandbox — restoring there is the failure above with no error message.
#
# apply.sh records the root it snapshotted into restore/state.env, and this
# refuses to restore a snapshot into a different one. Pass --config-root here
# only if you passed it to apply.sh.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
R="$HERE/restore"
die() { printf '\033[1;31mxx\033[0m %s\n' "$*" >&2; exit 1; }

# The list apply.sh copied into restore/. The two must stay identical.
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
    -h|--help) sed -n '2,12p' "$(readlink -f "${BASH_SOURCE[0]}")"; exit 0 ;;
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
# Same reason as apply.sh: plasma-apply-* and friends resolve through
# QStandardPaths, so point the environment at the root once rather than
# per-call. A no-op in Jan's Plasma session.
export XDG_CONFIG_HOME="$CONFIG_ROOT"

if [[ "$WHERE" == 1 ]]; then
  echo "macos revert would restore:"
  profile_root_report
  echo
  printf '  %-14s %s\n' 'from' "$R"
  for f in "${PLASMA_FILES[@]}"; do
    [[ -f "$R/$f" ]] && printf '  %-14s %s\n' 'into' "$CONFIG_ROOT/$f"
  done
  exit 0
fi

# Also --check's answer when there is nothing to check: no state.env means
# apply.sh never ran from this clone, so there is no snapshot and no root to
# compare against.
[[ -f "$R/state.env" ]] || die "no restore point in $R — apply.sh has not run here"
# shellcheck source=/dev/null
source "$R/state.env"

# state.env gained SNAPSHOT_CONFIG_ROOT when the root stopped being spelled
# "~/.config" (JAN-83). A snapshot taken before that has no record of its root;
# it can only have come from the default one, which is what this resolves to
# unless --config-root says otherwise, so an absent value is not an error.
SNAPSHOT_ROOT="${SNAPSHOT_CONFIG_ROOT:-}"
root_mismatch() { [[ -n "$SNAPSHOT_ROOT" && "$SNAPSHOT_ROOT" != "$CONFIG_ROOT" ]]; }

if [[ "$CHECK" == 1 ]]; then
  echo "macos revert --check"
  profile_root_report
  echo
  printf '  %-14s %s\n' 'restore point' "$R"
  printf '  %-14s %s\n' 'captured from' "${SNAPSHOT_ROOT:-(not recorded — pre-JAN-83 snapshot)}"
  printf '  %-14s %s\n' 'global theme'  "${LOOKANDFEEL:-unset}"
  echo
  BAD=()
  root_mismatch && BAD+=("restore/ was captured from $SNAPSHOT_ROOT, but this would restore into $CONFIG_ROOT")
  # apply.sh only snapshots the files that existed when it ran, so "not in
  # restore/" is only a problem when the live root has the file now: that one
  # was created by the restyle and nothing will put it back.
  for f in "${PLASMA_FILES[@]}"; do
    [[ -f "$R/$f" || ! -f "$CONFIG_ROOT/$f" ]] \
      || BAD+=("restore/$f was not captured but $CONFIG_ROOT/$f exists — it will stay as the restyle left it")
  done
  if [[ ${#BAD[@]} -eq 0 ]]; then
    echo ":: this restore point can be put back into $CONFIG_ROOT"
    exit 0
  fi
  for b in "${BAD[@]}"; do printf '\033[1;33m!!\033[0m %s\n' "$b"; done
  exit 1
fi

# Restoring a snapshot into a root it did not come from is the one way this
# script can leave the desktop worse than it found it: Plasma's config lands in
# a tree Plasma does not read, and the macOS look stays. Refuse, loudly.
if root_mismatch; then
  die "restore/ was captured from $SNAPSHOT_ROOT but this would restore into $CONFIG_ROOT.
   That would put Plasma's config in a tree Plasma does not read and leave the
   macOS look in place. Re-run with --config-root $SNAPSHOT_ROOT."
fi

echo ":: Re-applying Global Theme: $LOOKANDFEEL"
plasma-apply-lookandfeel -a "$LOOKANDFEEL" 2>/dev/null || true
[[ -n "${COLORSCHEME:-}" ]] && plasma-apply-colorscheme "$COLORSCHEME" 2>/dev/null || true
[[ -n "${CURSOR:-}" ]] && plasma-apply-cursortheme "$CURSOR" 2>/dev/null || true

echo ":: Stopping Plasma shell (so it can't overwrite the restored layout)"
kquitapp6 plasmashell 2>/dev/null || killall plasmashell 2>/dev/null || true
for _ in $(seq 1 40); do pgrep -x plasmashell >/dev/null || break; sleep 0.25; done

echo ":: Restoring config files"
for f in "${PLASMA_FILES[@]}"; do
  [[ -f "$R/$f" ]] && cp -a "$R/$f" "$CONFIG_ROOT/$f" && echo "  <- $f"
done

echo ":: Starting Plasma shell"
(setsid plasmashell >/dev/null 2>&1 &)
qdbus6 org.kde.KWin /KWin reconfigure 2>/dev/null || true

echo ":: Reverted to $LOOKANDFEEL. A logout/login makes it fully clean."
