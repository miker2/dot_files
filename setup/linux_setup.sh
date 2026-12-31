#!/bin/bash

set -euo pipefail

# Linux setup script supporting Ubuntu/Debian on x86_64 and aarch64 (including NVIDIA Jetson).

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=setup/common_setup.sh
source "${HERE}/common_setup.sh"

read_package_list() {
    local file="${1}"
    grep -Ev '^[[:space:]]*(#|$)' "${file}"
}

# Filter requested apt packages against apt-cache so older Ubuntu/JetPack repos don't abort setup.
apt_install_available() {
    local -a requested=("$@")
    local -a available=()
    local -a missing=()
    local pkg

    for pkg in "${requested[@]}"; do
        if apt-cache show "${pkg}" >/dev/null 2>&1; then
            available+=("${pkg}")
        else
            missing+=("${pkg}")
        fi
    done

    if [[ ${#missing[@]} -gt 0 ]]; then
        color_print "${_C_YELLOW}" "Skipping unavailable apt packages on ${DISTRO_ID:-linux} ${DISTRO_VERSION_ID:-}: ${missing[*]}"
    fi

    if [[ ${#available[@]} -gt 0 ]]; then
        sudo apt-get install -y "${available[@]}"
    fi
}

install_essential_tools() {
    color_print "${_C_CYAN}" "Installing essential Linux tools..."

    local -a pkgs=()
    local pkg
    while IFS='' read -r pkg; do
        [[ -n "${pkg}" ]] && pkgs+=("${pkg}")
    done < <(read_package_list "${HERE}/dependencies/common.txt")

    while IFS='' read -r pkg; do
        [[ -n "${pkg}" ]] && pkgs+=("${pkg}")
    done < <(read_package_list "${HERE}/dependencies/tools_Linux.txt")

    if [[ "${IS_JETSON}" == "true" ]]; then
        color_print "${_C_YELLOW}" "Jetson detected: use tegrastats or jetson-stats (jtop) for GPU monitoring."
    elif command -v nvidia-smi >/dev/null 2>&1; then
        pkgs+=("nvtop")
    fi

    apt_install_available "${pkgs[@]}"
}

install_dev_tools() {
    color_print "${_C_CYAN}" "Installing Linux build/dev tools..."

    local -a pkgs=()
    local pkg
    while IFS='' read -r pkg; do
        [[ -n "${pkg}" ]] && pkgs+=("${pkg}")
    done < <(read_package_list "${HERE}/dependencies/build_Linux.txt")

    apt_install_available "${pkgs[@]}"
}

ensure_docker_group() {
    if getent group docker >/dev/null 2>&1; then
        if ! id -nG "${USER}" | grep -qw docker; then
            color_print "${_C_CYAN}" "Adding ${USER} to docker group (re-login required to take effect)..."
            sudo usermod -aG docker "${USER}"
        fi
    fi
}

install_docker() {
    if [[ "${SKIP_DOCKER}" == "true" ]]; then
        color_print "${_C_CYAN}" "--skip-docker set: skipping Docker installation."
        return 0
    fi

    if [[ "${IS_JETSON}" == "true" ]]; then
        color_print "${_C_YELLOW}" "Jetson detected: preserving JetPack's preinstalled Docker & NVIDIA container runtime."
        ensure_docker_group
        return 0
    fi

    if command -v docker >/dev/null 2>&1; then
        color_print "${_C_CYAN}" "Docker already installed. Skipping."
        ensure_docker_group
        return 0
    fi

    local docker_distro="${DISTRO_ID}"
    case "${docker_distro}" in
        ubuntu|debian) ;;
        pop|linuxmint)
            docker_distro="ubuntu"
            ;;
        *)
            color_print "${_C_YELLOW}" "Unsupported distro '${DISTRO_ID}' for automated Docker repo setup. Skipping Docker."
            return 0
            ;;
    esac

    if [[ -z "${DISTRO_CODENAME}" ]]; then
        color_print "${_C_YELLOW}" "Could not determine distro codename; skipping Docker repo setup."
        return 0
    fi

    color_print "${_C_CYAN}" "Installing Docker Engine for ${docker_distro} (${DISTRO_CODENAME}, ${ARCH_TYPE})..."

    sudo apt-get install -y ca-certificates curl gnupg

    local repo_release_url="https://download.docker.com/linux/${docker_distro}/dists/${DISTRO_CODENAME}/Release"
    if ! curl -fsSI "${repo_release_url}" >/dev/null 2>&1; then
        color_print "${_C_YELLOW}" "Docker apt repo does not yet publish packages for '${DISTRO_CODENAME}'; falling back to distro docker.io."
        apt_install_available docker.io docker-compose-v2
        ensure_docker_group
        return 0
    fi

    sudo install -m 0755 -d /etc/apt/keyrings
    sudo curl -fsSL "https://download.docker.com/linux/${docker_distro}/gpg" -o /etc/apt/keyrings/docker.asc
    sudo chmod a+r /etc/apt/keyrings/docker.asc

    local dpkg_arch
    dpkg_arch="$(dpkg --print-architecture)"
    echo "deb [arch=${dpkg_arch} signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/${docker_distro} ${DISTRO_CODENAME} stable" \
        | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null

    sudo apt-get update
    sudo apt-get install -y \
        docker-ce \
        docker-ce-cli \
        containerd.io \
        docker-buildx-plugin \
        docker-compose-plugin

    ensure_docker_group
}

main() {
    parse_setup_args "$@"
    detect_platform

    if [[ "${OS_TYPE}" != "Linux" ]]; then
        color_print "${_C_RED}" "linux_setup.sh can only be run on Linux (detected ${OS_TYPE})."
        exit 1
    fi

    if [[ ${EUID} -eq 0 ]]; then
        color_print "${_C_BOLD}${_C_ITALIC}${_C_RED}" "This script should not be run as root! Run as your regular user (sudo will be used when needed)."
        exit 1
    fi

    if [[ "${DOTFILES_ONLY}" != "true" ]]; then
        if ! command -v apt-get >/dev/null 2>&1; then
            color_print "${_C_YELLOW}" "apt-get not found; skipping apt package installs."
        else
            sudo apt-get update
            install_essential_tools
            install_dev_tools
            install_docker
        fi
        install_python_tools
        install_oh_my_posh
    else
        color_print "${_C_CYAN}" "--dotfiles-only set: skipping apt, Docker, Python, and Oh My Posh installs."
    fi

    install_dotfiles
    setup_git

    color_print "${_C_GREEN}" "Linux setup complete!"
}

main "$@"
