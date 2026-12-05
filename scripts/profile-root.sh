# shellcheck shell=bash
# profile-root.sh — which config root does a SESSION PROFILE target?  (JAN-83)
PROFILE_ROOT_VERSION=1
#
# Why this file exists
# --------------------
# Everywhere else we install, the rule from JAN-78 holds: resolve the config
# root from the SESSION that will read it (see xdg-session-paths.sh). The three
# session profiles — profiles/{caelestia,end4,macos} — are the exception. They
# do not install an app into your session; they install, switch or revert a
# whole session. The target root is therefore a property of the PROFILE, not of
# whichever session happens to be running when you type ./install.sh:
#
#     end4       ~/.config-ii   (that tree exists because end4/install.sh made it)
#     caelestia  ~/.config      (Caelestia owns the default root)
#     macos      ~/.config      (a Plasma restyle; restore/ was captured there)
#
# Resolve those from the session and end4/install.sh would install end-4 over
# the profile you are currently in, and macos/revert.sh would restore its
# backup into a tree Plasma does not read.
#
# But "fixed" is NOT the same as "$HOME/.config-ii", which is how all three
# were spelled before this file. An agent run exports HOME *and*
# XDG_CONFIG_HOME into a /tmp sandbox that is deleted when the run ends:
#
#     HOME=/tmp/paperclip-ai-…/          XDG_CONFIG_HOME=/tmp/…/config
#
# So an agent running profiles/caelestia/install.sh wrote a complete, correct
# Caelestia profile into /tmp/…/.config/hypr and exited 0. Jan lost a whole
# repo this way — the PAGEdesigner rebuild had been living under an agent's
# temporary $HOME and went with it. Hardcoding the root protects these scripts
# only when a human runs them.
#
# A profile's root is therefore: the declared relative path, resolved against
# the PASSWD home, never $HOME. Installing a profile you are not in is a
# deliberate act, so it is also overridable, explicitly and loudly:
#
#     --config-root <path>        (highest precedence)
#     PROFILE_CONFIG_HOME=<path>  (same thing, for callers that are not a CLI)
#     <passwd home>/<declared>    (the default — the roots above)
#
# Usage, after sourcing xdg-session-paths.sh and calling
# xdg_session_paths_resolve (this file needs $XDGS_HOME):
#
#     profile_root_resolve caelestia .config
#     echo "$PROFILE_HOME"          # /home/jan           (never the sandbox)
#     echo "$PROFILE_CONFIG_HOME"   # /home/jan/.config
#     profile_root_report           # the root and where it came from

# Snapshotted at source time, because PROFILE_CONFIG_HOME is also the variable
# profile_root_resolve SETS: reading the environment lazily would make a second
# call treat the first call's answer as an override from the caller.
_PROFILE_CONFIG_HOME_ENV="${PROFILE_CONFIG_HOME:-}"

# Resolve this profile's config root. Sets PROFILE_HOME, PROFILE_CONFIG_HOME,
# PROFILE_NAME and PROFILE_CONFIG_HOME_SOURCE.
profile_root_resolve() { # profile_root_resolve <profile name> <declared root, relative to home>
    PROFILE_NAME="$1"
    local declared="$2"

    # $XDGS_HOME is the passwd home. xdg-session-paths.sh falls back to $HOME
    # only when passwd has no usable entry, which on a real machine does not
    # happen — but if it did, every root below would be a sandbox again, so say
    # so rather than installing into /tmp and reporting success.
    if [ -z "${XDGS_HOME:-}" ]; then
        printf 'profile_root_resolve: call xdg_session_paths_resolve first\n' >&2
        return 1
    fi
    PROFILE_HOME="$XDGS_HOME"

    # An override is trusted as given: --check points it at a throwaway tree on
    # purpose, and installing a profile into a mounted disk is a real thing to
    # want. It must be absolute, because a relative root resolved against the
    # caller's cwd is the same class of surprise this file exists to remove.
    local value="${PROFILE_CONFIG_ROOT_ARG:-$_PROFILE_CONFIG_HOME_ENV}"
    if [ -n "$value" ]; then
        case "$value" in
            /*) ;;
            *) printf '%s: --config-root must be an absolute path, got "%s"\n' \
                   "$PROFILE_NAME" "$value" >&2; return 1 ;;
        esac
        PROFILE_CONFIG_HOME="$value"
        if [ -n "${PROFILE_CONFIG_ROOT_ARG:-}" ]; then
            PROFILE_CONFIG_HOME_SOURCE="--config-root"
        else
            PROFILE_CONFIG_HOME_SOURCE="\$PROFILE_CONFIG_HOME"
        fi
        return 0
    fi

    PROFILE_CONFIG_HOME="$PROFILE_HOME/$declared"
    PROFILE_CONFIG_HOME_SOURCE="the $PROFILE_NAME profile's own root, under the passwd home"
}

profile_root_report() {
    printf '  %-14s %s\n' 'profile'     "$PROFILE_NAME"
    printf '  %-14s %s\n' 'config root' "$PROFILE_CONFIG_HOME"
    printf '  %-14s   %s\n' ''          "from: $PROFILE_CONFIG_HOME_SOURCE"
}

# True when the config root this profile targets is NOT the one the running
# session reads. Entirely normal — it is how you install a session you are not
# in — but worth saying out loud before a long install, because the thing you
# just installed will not appear until you log into it.
profile_root_is_other_session() {
    [ -n "${XDGS_CONFIG_HOME:-}" ] && [ "$PROFILE_CONFIG_HOME" != "$XDGS_CONFIG_HOME" ]
}

# Every other ~/.config* root on this machine, so --check can report config
# this profile left behind somewhere it is no longer read from.
profile_root_other_roots() {
    local candidate
    for candidate in "$PROFILE_HOME"/.config*; do
        [ -d "$candidate" ] || continue
        [ "$candidate" = "$PROFILE_CONFIG_HOME" ] && continue
        printf '%s\n' "$candidate"
    done
}
