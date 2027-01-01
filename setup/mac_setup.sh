#!/bin/bash

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=setup/common_setup.sh
source "${HERE}/common_setup.sh"

install_mac_packages() {
    if ! xcode-select -p >/dev/null 2>&1; then
        color_print "${_C_CYAN}" "Xcode Command Line Tools not found. Installing..."
        xcode-select --install || true
    fi

    install_brew

    # Installs what is missing and upgrades what is outdated, for the listed packages only
    color_print "${_C_CYAN}" "Installing Homebrew packages..."
    if ! {
        cat "${HERE}/Brewfile"
        read_package_lists "${HERE}/dependencies/common.txt" | sed 's/.*/brew "&"/'
    } | brew bundle --file=-; then
        if [[ "${CI:-}" == "true" ]]; then
            color_print "${_C_RED}" "Homebrew bundle failed in CI." >&2
            exit 1
        fi
        color_print "${_C_YELLOW}" "Warning: some Homebrew packages failed to install (see above); continuing."
    fi

    if [[ -f "${HERE}/mac_modify_system_settings.sh" ]]; then
        bash "${HERE}/mac_modify_system_settings.sh"
    fi
}

main() {
    parse_setup_args "$@"
    detect_platform

    if [[ "${OS_TYPE}" != "Darwin" ]]; then
        color_print "${_C_RED}" "mac_setup.sh can only be run on macOS (detected ${OS_TYPE})."
        exit 1
    fi

    if [[ "${DOTFILES_ONLY}" != "true" ]]; then
        install_mac_packages
        install_python_tools
        install_oh_my_posh
    else
        color_print "${_C_CYAN}" "--dotfiles-only set: skipping Homebrew, system settings, Python, and Oh My Posh installs."
    fi

    install_dotfiles
    setup_git

    color_print "${_C_GREEN}" "macOS setup complete!"
}

main "$@"
