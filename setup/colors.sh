#!/bin/bash

# Terminal color helpers that degrade cleanly when TERM is unset, dumb, or non-interactive.

_C_RED=''
_C_GREEN=''
_C_BLUE=''
_C_CYAN=''
_C_MAGENTA=''
_C_YELLOW=''
_C_WHITE=''

_C_B_RED=''
_C_B_GREEN=''
_C_B_BLUE=''
_C_B_CYAN=''
_C_B_MAGENTA=''
_C_B_YELLOW=''
_C_B_WHITE=''

_C_DIM=''
_C_ITALIC=''
_C_UNDERLINE=''
_C_BLINK=''
_C_REVERSE=''
_C_HIDDEN=''
_C_BOLD=''
_C_STRIKETHROUGH=''
_C_OVERLINE=''
_C_DOUBLE_UNDERLINE=''
_C_FRAMED=''
_C_ENCIRCLED=''
_C_RESET=''

_colors_supported() {
    [[ -t 1 ]] && [[ -n "${TERM:-}" ]] && [[ "${TERM}" != "dumb" ]] && command -v tput >/dev/null 2>&1
}

check_capability() {
    local cap="${1}"
    _colors_supported && tput -T "${TERM}" "${cap}" >/dev/null 2>&1
}

if _colors_supported && [[ "$(tput -T "${TERM}" colors 2>/dev/null || echo 0)" -ge 8 ]]; then
    # Basic colors
    _C_RED="$(tput -T "${TERM}" setaf 1 2>/dev/null || true)"
    _C_GREEN="$(tput -T "${TERM}" setaf 2 2>/dev/null || true)"
    _C_YELLOW="$(tput -T "${TERM}" setaf 3 2>/dev/null || true)"
    _C_BLUE="$(tput -T "${TERM}" setaf 4 2>/dev/null || true)"
    _C_MAGENTA="$(tput -T "${TERM}" setaf 5 2>/dev/null || true)"
    _C_CYAN="$(tput -T "${TERM}" setaf 6 2>/dev/null || true)"
    _C_WHITE="$(tput -T "${TERM}" setaf 7 2>/dev/null || true)"

    # Bright colors (only if terminal supports >= 16 colors)
    if [[ "$(tput -T "${TERM}" colors 2>/dev/null || echo 0)" -ge 16 ]]; then
        _C_B_RED="$(tput -T "${TERM}" setaf 9 2>/dev/null || true)"
        _C_B_GREEN="$(tput -T "${TERM}" setaf 10 2>/dev/null || true)"
        _C_B_YELLOW="$(tput -T "${TERM}" setaf 11 2>/dev/null || true)"
        _C_B_BLUE="$(tput -T "${TERM}" setaf 12 2>/dev/null || true)"
        _C_B_MAGENTA="$(tput -T "${TERM}" setaf 13 2>/dev/null || true)"
        _C_B_CYAN="$(tput -T "${TERM}" setaf 14 2>/dev/null || true)"
        _C_B_WHITE="$(tput -T "${TERM}" setaf 15 2>/dev/null || true)"
    else
        _C_B_RED="${_C_RED}"
        _C_B_GREEN="${_C_GREEN}"
        _C_B_YELLOW="${_C_YELLOW}"
        _C_B_BLUE="${_C_BLUE}"
        _C_B_MAGENTA="${_C_MAGENTA}"
        _C_B_CYAN="${_C_CYAN}"
        _C_B_WHITE="${_C_WHITE}"
    fi

    # Modifiers
    check_capability dim && _C_DIM="$(tput -T "${TERM}" dim)"
    check_capability sitm && _C_ITALIC="$(tput -T "${TERM}" sitm)"
    check_capability smul && _C_UNDERLINE="$(tput -T "${TERM}" smul)"
    check_capability blink && _C_BLINK="$(tput -T "${TERM}" blink)"
    check_capability rev && _C_REVERSE="$(tput -T "${TERM}" rev)"
    check_capability invis && _C_HIDDEN="$(tput -T "${TERM}" invis)"
    check_capability bold && _C_BOLD="$(tput -T "${TERM}" bold)"
    check_capability smxx && _C_STRIKETHROUGH="$(tput -T "${TERM}" smxx)"
    check_capability smso && _C_OVERLINE="$(tput -T "${TERM}" smso)"
    check_capability smul && _C_DOUBLE_UNDERLINE="$(tput -T "${TERM}" smul)"
    check_capability smso && _C_FRAMED="$(tput -T "${TERM}" smso)"
    check_capability smso && _C_ENCIRCLED="$(tput -T "${TERM}" smso)"

    # Reset
    _C_RESET="$(tput -T "${TERM}" sgr0 2>/dev/null || true)"
fi

# Safely print colored text
color_print() {
    local color="${1}"
    shift
    printf "%b%s%b\n" "${color}" "$*" "${_C_RESET}"
}
