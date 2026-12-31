#!/bin/bash

set -euo pipefail

# Bootstrap script for setting up a new or existing machine using https://github.com/miker2/dot_files.

REPO_URL="${DOTFILES_REPO_URL:-https://github.com/miker2/dot_files.git}"
BRANCH="${DOTFILES_BRANCH:-main}"
DEST="${HOME}/.dotfiles"

bootstrap_usage() {
    cat <<'EOF'
Usage: bootstrap.sh [OPTIONS]

Bootstrap options:
  --branch <name>   Git branch to clone/checkout (default: main)
  -h, --help        Show this help message

Forwarded setup options:
  --dotfiles-only   Skip OS package/tool installs; only configure git and dotfile stubs
  --with-conda      Also install Miniforge3 (uv is installed by default)
  --skip-docker     Skip Docker installation on Linux
  --skip-omp        Skip Oh My Posh prompt binary installation (use pure native prompt)
EOF
}

install_brew_bootstrap() {
    if command -v brew >/dev/null 2>&1; then
        echo "Homebrew already installed."
        return 0
    fi
    if [[ -x /opt/homebrew/bin/brew ]]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
        return 0
    elif [[ -x /usr/local/bin/brew ]]; then
        eval "$(/usr/local/bin/brew shellenv)"
        return 0
    fi

    echo "Installing Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

    if [[ -x /opt/homebrew/bin/brew ]]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [[ -x /usr/local/bin/brew ]]; then
        eval "$(/usr/local/bin/brew shellenv)"
    fi
}

_bootstrap_main() {
    local -a forward_args=()
    local dotfiles_only=false

    while [[ $# -gt 0 ]]; do
        case "${1}" in
            --branch)
                if [[ $# -lt 2 ]]; then
                    echo "Error: --branch requires a branch name." >&2
                    exit 1
                fi
                BRANCH="${2}"
                shift 2
                ;;
            -h|--help)
                bootstrap_usage
                exit 0
                ;;
            --dotfiles-only)
                dotfiles_only=true
                forward_args+=("${1}")
                shift
                ;;
            *)
                forward_args+=("${1}")
                shift
                ;;
        esac
    done

    local os_type arch_type setup_file
    os_type="$(uname -s)"
    arch_type="$(uname -m)"

    case "${os_type}" in
        Linux)
            setup_file="linux_setup.sh"
            if ! command -v git >/dev/null 2>&1; then
                sudo apt-get update
                sudo apt-get install -y git curl
            fi
            ;;
        Darwin)
            setup_file="mac_setup.sh"
            if [[ "${dotfiles_only}" != "true" ]]; then
                install_brew_bootstrap
            fi
            # /usr/bin/git always exists on macOS but fails until the Command Line Tools are installed
            if ! git --version >/dev/null 2>&1; then
                echo "git is not available. Run 'xcode-select --install', then re-run this script." >&2
                exit 1
            fi
            ;;
        *)
            echo "Unsupported OS type: ${os_type}" >&2
            exit 1
            ;;
    esac

    echo "OS_TYPE=${os_type} ARCH_TYPE=${arch_type} BRANCH=${BRANCH}"

    if [[ -d "${DEST}/.git" ]]; then
        echo "Updating existing repository in ${DEST}..."
        git -C "${DEST}" fetch origin
        git -C "${DEST}" checkout "${BRANCH}"
        git -C "${DEST}" pull --ff-only origin "${BRANCH}"
    else
        if [[ -d "${HOME}/dot_files/.git" ]]; then
            echo "Note: legacy clone found at ${HOME}/dot_files; standard location is ${DEST}."
        fi
        echo "Cloning ${REPO_URL} (branch: ${BRANCH}) into ${DEST}..."
        git clone --branch "${BRANCH}" --recurse-submodules "${REPO_URL}" "${DEST}"
    fi

    if [[ ! -f "${DEST}/setup/${setup_file}" ]]; then
        echo "Setup script not found: ${DEST}/setup/${setup_file}" >&2
        exit 1
    fi

    echo "Running ${DEST}/setup/${setup_file}..."
    if [[ ${#forward_args[@]} -gt 0 ]]; then
        bash "${DEST}/setup/${setup_file}" "${forward_args[@]}"
    else
        bash "${DEST}/setup/${setup_file}"
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    _bootstrap_main "$@"
fi
