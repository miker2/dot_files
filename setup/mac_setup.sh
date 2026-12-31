#!/bin/bash

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=setup/common_setup.sh
source "${HERE}/common_setup.sh"

read_package_list() {
    local file="${1}"
    grep -Ev '^[[:space:]]*(#|$)' "${file}"
}

install_mac_packages() {
    if ! xcode-select -p >/dev/null 2>&1; then
        color_print "${_C_CYAN}" "Xcode Command Line Tools not found. Installing..."
        xcode-select --install || true
    fi

    export HOMEBREW_NO_ENV_HINTS=1
    install_brew

    local -a formulas_installed=()
    local -a casks_installed=()
    local item
    while IFS='' read -r item; do
        [[ -n "${item}" ]] && formulas_installed+=("${item}")
    done < <(brew list --formula)
    while IFS='' read -r item; do
        [[ -n "${item}" ]] && casks_installed+=("${item}")
    done < <(brew list --cask)

    local -a formulas_to_install=(
        bash
        zsh-completions
        watch
        findutils
        coreutils
        ninja
        ctags
        dos2unix
        graphviz
        wget
        gh
        shellcheck
    )
    while IFS='' read -r item; do
        [[ -n "${item}" ]] && formulas_to_install+=("${item}")
    done < <(read_package_list "${HERE}/dependencies/common.txt")

    local -a casks_to_install=(
        xquartz
        visual-studio-code
    )

    color_print "${_C_CYAN}" "Updating Homebrew packages..."
    brew upgrade || true

    local formula
    for formula in "${formulas_to_install[@]}"; do
        if [[ ! " ${formulas_installed[*]} " =~ [[:space:]]${formula}[[:space:]] ]]; then
            color_print "${_C_BOLD}${_C_RED}" " +++ Installing formula: ${formula}"
            brew install "${formula}"
        else
            echo -e "${_C_ITALIC}${_C_CYAN}${formula}${_C_RESET} already installed. Skipping..."
        fi
    done

    local cask
    for cask in "${casks_to_install[@]}"; do
        if [[ ! " ${casks_installed[*]} " =~ [[:space:]]${cask}[[:space:]] ]]; then
            color_print "${_C_BOLD}${_C_RED}" " +++ Installing cask: ${cask}"
            brew install --cask "${cask}"
        else
            echo -e "${_C_ITALIC}${_C_CYAN}${cask}${_C_RESET} already installed. Skipping..."
        fi
    done

    brew cleanup
    unset HOMEBREW_NO_ENV_HINTS

    # Copy git bash completion if available from Xcode CLT
    local brew_prefix
    brew_prefix="$(brew --prefix)"
    local git_comp_src="/Applications/Xcode.app/Contents/Developer/usr/share/git-core/git-completion.bash"
    local git_comp_dir="${brew_prefix}/etc/bash_completion.d"
    if [[ -d "${git_comp_dir}" ]] && [[ ! -f "${git_comp_dir}/git-completion.bash" ]] && [[ -f "${git_comp_src}" ]]; then
        cp "${git_comp_src}" "${git_comp_dir}/git-completion.bash"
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
