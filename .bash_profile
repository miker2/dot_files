# shellcheck shell=bash
# Shared bash login profile.
# Ensures login bash shells (e.g. macOS Terminal) load ~/.bashrc.

if [ -n "${BASH_VERSION:-}" ] && [ -f "${HOME}/.bashrc" ]; then
    # shellcheck disable=SC1091
    . "${HOME}/.bashrc"
fi
