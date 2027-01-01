#!/bin/bash

# Terminal colors, left empty when stdout is not a color-capable terminal.

_C_RED=''
_C_GREEN=''
_C_YELLOW=''
_C_CYAN=''
_C_RESET=''

if [[ -t 1 && -n "${TERM:-}" && "${TERM}" != "dumb" ]]; then
    _C_RED=$'\e[31m'
    _C_GREEN=$'\e[32m'
    _C_YELLOW=$'\e[33m'
    _C_CYAN=$'\e[36m'
    _C_RESET=$'\e[0m'
fi

color_print() {
    local color="${1}"
    shift
    printf '%s%s%s\n' "${color}" "$*" "${_C_RESET}"
}
