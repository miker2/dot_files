# shellcheck shell=bash
# Shared bash login profile.

# bash skips ~/.profile when ~/.bash_profile exists, so load it here.
unset _dotfiles_bashrc_loaded
if [ -f "${HOME}/.profile" ]; then
    # shellcheck disable=SC1091
    . "${HOME}/.profile"
fi

# Ensure login shells (e.g. macOS Terminal) load ~/.bashrc, unless ~/.profile already did (Ubuntu).
if [ -z "${_dotfiles_bashrc_loaded:-}" ] && [ -f "${HOME}/.bashrc" ]; then
    # shellcheck disable=SC1091
    . "${HOME}/.bashrc"
fi
unset _dotfiles_bashrc_loaded
