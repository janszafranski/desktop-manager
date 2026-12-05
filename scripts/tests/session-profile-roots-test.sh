#!/usr/bin/env bash
# Locks down the config-root decision for the three SESSION-PROFILE installers
# (profiles/{caelestia,end4,macos}) — JAN-83.
#
# These three are the exception to the JAN-78 rule. Everywhere else, an
# installer resolves its config root from the session that will read it. A
# session profile installs a whole session, so its target root is a property of
# the profile and is fixed:
#
#     end4       ~/.config-ii     (this installer is what created that tree)
#     caelestia  ~/.config        (Caelestia owns the default root)
#     macos      ~/.config        (a Plasma restyle; restore/ was captured there)
#
# Declared, though, is not the same as "$HOME/.config-ii", which is how all
# three used to be spelled. An agent run points HOME at a /tmp sandbox that is
# deleted when the run ends, so that spelling installed a complete, correct
# profile into /tmp and exited 0. Jan chose option 1 on 2026-12-05: resolve each
# declared root against the PASSWD home, and let --config-root say otherwise.
# The roots above did not move.
#
# The one destination that is NOT fixed is the systemd --user unit directory.
# pam_systemd starts the user manager at login, before any session sets
# XDG_CONFIG_HOME, so its unit search path never moves — and it is also not
# $HOME/.config/systemd/user, because under an agent run $HOME is a /tmp
# sandbox. It has to come from the manager's own UnitPath.
#
# What this asserts:
#   * every one of the six scripts carries the JAN-83 note saying which root it
#     targets, so the next reader does not have to guess
#   * the declared roots have not moved (.config-ii for end4, .config for the
#     other two), and each is resolved against the passwd home
#   * no script resolves a destination out of $HOME or $XDG_CONFIG_HOME any more
#   * every script answers --where, and --config-root moves every destination
#     with it (checked by running --where under a simulated agent sandbox, which
#     is the only one of these flags that is safe to actually execute)
#   * no session-profile script writes a systemd unit to a path built out of
#     $HOME or $XDG_CONFIG_HOME — the regression link2ctl shipped (JAN-78)
#   * the resolver's unit directory is under the PASSWD home, and disagrees with
#     both rules it replaces when it runs in a simulated agent sandbox
#
# Nothing here runs an installer and nothing writes outside $TMPDIR. The two
# apply/revert scripts in particular restyle a live Plasma desktop, so they are
# only ever read as text.
#
#   ./scripts/tests/session-profile-roots-test.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$(dirname "$SCRIPT_DIR")")"
PROFILES="$REPO/profiles"

FAIL=0
pass() { printf '  \033[1;32mok\033[0m   %s\n' "$*"; }
fail() { printf '  \033[1;31mFAIL\033[0m %s\n' "$*"; FAIL=1; }

SCRIPTS=(
  "end4/install.sh" "end4/uninstall.sh"
  "caelestia/install.sh" "caelestia/uninstall.sh"
  "macos/apply.sh" "macos/revert.sh"
)

echo "== every session-profile script records its target root (JAN-83) =="
for s in "${SCRIPTS[@]}"; do
  f="$PROFILES/$s"
  if [[ ! -f "$f" ]]; then fail "$s: missing"; continue; fi
  # The note must be in the header comment, not buried: first 60 lines.
  if head -60 "$f" | grep -q 'JAN-83'; then
    pass "$s names JAN-83 in its header"
  else
    fail "$s has no JAN-83 root note in its first 60 lines"
  fi
done

echo
echo "== each script declares its root to profile_root_resolve =="
# The declared root lives in exactly one place per script now: the
# profile_root_resolve call. Anything else that still spells out a root is the
# old shape coming back.
declare -A DECLARED=(
  ["end4/install.sh"]="end4 .config-ii"
  ["end4/uninstall.sh"]="end4 .config-ii"
  ["caelestia/install.sh"]="caelestia .config"
  ["caelestia/uninstall.sh"]="caelestia .config"
  ["macos/apply.sh"]="macos .config"
  ["macos/revert.sh"]="macos .config"
)
for s in "${SCRIPTS[@]}"; do
  f="$PROFILES/$s"
  [[ -f "$f" ]] || continue
  want="profile_root_resolve ${DECLARED[$s]}"
  if grep -qF "$want" "$f"; then
    pass "$s declares: ${DECLARED[$s]}"
  else
    fail "$s does not call \`$want\` — its declared root moved"
  fi
done

echo
echo "== no destination is resolved out of \$HOME or \$XDG_CONFIG_HOME =="
# This is the whole point of the decision: a declared root is not safe if it is
# spelled against $HOME, because under an agent run $HOME is a /tmp sandbox.
# Comments and heredoc'd scripts that run *in the session* are exempt — the one
# in caelestia (blacken.sh) is read by Jan's own shell, where $HOME is right.
for s in "${SCRIPTS[@]}"; do
  f="$PROFILES/$s"
  [[ -f "$f" ]] || continue
  bad="$(grep -nE '^[^#]*\$\{?(HOME|XDG_CONFIG_HOME)\}?/' "$f" \
         | grep -v 'scheme="\${XDG_STATE_HOME' || true)"
  if [[ -n "$bad" ]]; then
    fail "$s builds a destination from the shell's environment:"
    printf '       %s\n' "$bad"
  else
    pass "$s resolves every destination against the passwd home"
  fi
  # `~` is $HOME with a shorter name, and it is how macos/{apply,revert}.sh
  # spelled it — so a $HOME grep alone cannot see the bug those two had. Checked
  # separately because it has to be: reverting revert.sh's restore loop to
  # `~/.config/"$f"` passes every other assertion in this file.
  tilde="$(grep -nE '^[^#]*(^|[[:space:]"'"'"'=(])~/' "$f" || true)"
  if [[ -n "$tilde" ]]; then
    fail "$s uses a ~/ path, which is \$HOME under another name:"
    printf '       %s\n' "$tilde"
  else
    pass "$s has no ~/ destinations"
  fi
done

echo
echo "== --where works, and --config-root moves every destination with it =="
# --where is the only one of the new flags that is safe to run: it resolves and
# prints, and exits before touching anything. Run it under a simulated agent
# sandbox so a script that still trusted $HOME would show it.
WTMP="$(mktemp -d "${TMPDIR:-/tmp}/session-profile-where.XXXXXX")"
trap 'rm -rf "$WTMP"' EXIT
for s in "${SCRIPTS[@]}"; do
  f="$PROFILES/$s"
  [[ -f "$f" ]] || continue
  out="$(HOME="$WTMP" XDG_CONFIG_HOME="$WTMP/config" bash "$f" --where 2>&1)" || {
    fail "$s --where failed:"; printf '       %s\n' "$out"; continue
  }
  if grep -qF "$WTMP" <<<"$out"; then
    fail "$s --where names the sandbox $WTMP — it is still trusting \$HOME"
    continue
  fi
  pass "$s --where ignores the sandbox"

  # And the override: every path --where prints must move under the new root.
  # Nothing is written; --where exits before the install starts.
  over="$(HOME="$WTMP" bash "$f" --where --config-root "$WTMP/elsewhere" 2>&1)" || {
    fail "$s --where --config-root failed:"; printf '       %s\n' "$over"; continue
  }
  if grep -qF "$WTMP/elsewhere" <<<"$over"; then
    pass "$s honours --config-root"
  else
    fail "$s --config-root did not move any destination"
  fi
done
# A relative root resolved against the caller's cwd is the surprise this whole
# decision removes, so it has to be refused rather than quietly accepted.
if out="$(bash "$PROFILES/end4/install.sh" --where --config-root relative/path 2>&1)"; then
  fail "end4/install.sh accepted a relative --config-root"
else
  pass "a relative --config-root is refused ($(head -1 <<<"$out"))"
fi

echo
echo "== no systemd unit destination is built from \$HOME or \$XDG_CONFIG_HOME =="
# This is the exact shape link2ctl shipped and had to have fixed (JAN-78).
for s in "${SCRIPTS[@]}"; do
  f="$PROFILES/$s"
  [[ -f "$f" ]] || continue
  bad="$(grep -n 'systemd/user' "$f" | grep -E '\$\{?(HOME|XDG_CONFIG_HOME|II_CONFIG)' || true)"
  if [[ -n "$bad" ]]; then
    fail "$s builds a unit path from the shell's environment:"
    printf '       %s\n' "$bad"
  else
    pass "$s has no \$HOME/\$XDG_CONFIG_HOME-derived unit path"
  fi
done
# And the two that do install the unit must use the resolver's variable.
for s in "end4/install.sh" "end4/uninstall.sh" "caelestia/install.sh"; do
  f="$PROFILES/$s"
  if grep -q 'systemd/user' <<<"$(grep 'openclaw-ai-bridge.service' "$f")" \
     || grep -q 'XDGS_SYSTEMD_USER_DIR' "$f"; then
    pass "$s resolves the unit directory"
  else
    fail "$s does not use \$XDGS_SYSTEMD_USER_DIR"
  fi
done

echo
echo "== the resolver's unit directory beats both rules it replaces =="
TMP="$(mktemp -d "${TMPDIR:-/tmp}/session-profile-roots.XXXXXX")"
trap 'rm -rf "$WTMP" "$TMP"' EXIT
mkdir -p "$TMP/config"

# Simulate an agent run: HOME *and* XDG_CONFIG_HOME both point into a sandbox
# that is deleted when the run ends. A script that trusted either one would
# install a unit there, report success, and leave nothing behind.
probe="$(
  HOME="$TMP" XDG_CONFIG_HOME="$TMP/config" bash -c '
    set -uo pipefail
    . "$1/scripts/xdg-session-paths.sh"
    xdg_session_paths_resolve
    printf "%s\n%s\n%s\n%s\n" \
      "$XDGS_HOME" \
      "$XDGS_SYSTEMD_USER_DIR" \
      "$HOME/.config/systemd/user" \
      "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
  ' _ "$REPO"
)" || { fail "resolver failed under a simulated agent sandbox"; probe=""; }

if [[ -n "$probe" ]]; then
  { read -r r_home; read -r r_units; read -r old_home_rule; read -r old_xdg_rule; } <<<"$probe"
  passwd_home="$(getent passwd "$(id -un)" | cut -d: -f6)"

  if [[ "$r_home" == "$passwd_home" ]]; then
    pass "home came from the passwd database ($r_home), not the sandbox"
  else
    fail "home was $r_home, expected the passwd home $passwd_home"
  fi

  if [[ "$r_units" == "$passwd_home/.config/systemd/user" ]]; then
    pass "unit dir is $r_units"
  else
    fail "unit dir was $r_units, expected $passwd_home/.config/systemd/user"
  fi

  # Negative controls: the suite must not be able to pass by accident. Both
  # rules this replaces have to DISAGREE here.
  if [[ "$r_units" != "$old_home_rule" ]]; then
    pass "disagrees with \$HOME/.config/systemd/user ($old_home_rule)"
  else
    fail "agrees with \$HOME/.config/systemd/user — the sandbox was not rejected"
  fi
  if [[ "$r_units" != "$old_xdg_rule" ]]; then
    pass "disagrees with \${XDG_CONFIG_HOME:-\$HOME/.config}/systemd/user ($old_xdg_rule)"
  else
    fail "agrees with the XDG_CONFIG_HOME rule — link2ctl's bug (JAN-78) is back"
  fi
fi

echo
echo "== every script still parses =="
for s in "${SCRIPTS[@]}"; do
  f="$PROFILES/$s"
  [[ -f "$f" ]] || continue
  if bash -n "$f" 2>/dev/null; then pass "$s"; else fail "$s does not parse"; fi
done

echo
if [[ "$FAIL" == 0 ]]; then
  echo "PASS — session-profile config roots are as decided in JAN-83."
else
  echo "FAIL — see above."
fi
exit "$FAIL"
