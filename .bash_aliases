# shellcheck shell=sh
# Shared cross-shell aliases (bash and zsh)
alias g2="grep -rinI --color=auto"
alias ll="ls -alhF"
alias la="ls -A"
alias l="ls -CF"

# Ubuntu/Debian installs bat as batcat
if command -v batcat >/dev/null 2>&1 && ! command -v bat >/dev/null 2>&1; then
    alias bat="batcat"
fi
