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
#     other two)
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
echo "== the declared roots have not moved =="
if grep -q '^II_CONFIG="\$HOME/\.config-ii"' "$PROFILES/end4/install.sh"; then
  pass "end4/install.sh targets ~/.config-ii"
else
  fail "end4/install.sh no longer sets II_CONFIG to ~/.config-ii"
fi
if grep -q '^II_CONFIG="\$HOME/\.config-ii"' "$PROFILES/end4/uninstall.sh"; then
  pass "end4/uninstall.sh targets the same root as install.sh"
else
  fail "end4/uninstall.sh root disagrees with install.sh"
fi
if grep -q '^HYPR="\$HOME/\.config/hypr"' "$PROFILES/caelestia/install.sh"; then
  pass "caelestia/install.sh targets ~/.config"
else
  fail "caelestia/install.sh no longer targets ~/.config"
fi
# The Caelestia Lua we generate hardcodes the helper-script paths as literals;
# they must name the same root HYPR does or the config points at nothing.
if grep -q '~/\.config/hypr/scripts/' "$PROFILES/caelestia/install.sh"; then
  pass "caelestia generated Lua still points at ~/.config/hypr/scripts"
else
  fail "caelestia generated Lua helper paths no longer match HYPR"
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
trap 'rm -rf "$TMP"' EXIT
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
