#!/bin/bash

# Platform-agnostic setup helpers shared by mac_setup.sh and linux_setup.sh.

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ ! -d "${REPO_ROOT}" ]]; then
    echo "Repository root not found at ${REPO_ROOT}." >&2
    exit 1
fi

# shellcheck source=setup/colors.sh
source "${REPO_ROOT}/setup/colors.sh"

# Default CLI option flags (populated by parse_setup_args)
WITH_CONDA="${WITH_CONDA:-false}"
DOTFILES_ONLY="${DOTFILES_ONLY:-false}"
SKIP_DOCKER="${SKIP_DOCKER:-false}"
SKIP_OMP="${SKIP_OMP:-false}"

# Platform variables (populated by detect_platform)
OS_TYPE=""
ARCH_TYPE=""
IS_JETSON=false
DISTRO_ID=""
DISTRO_VERSION_ID=""
DISTRO_CODENAME=""

setup_usage() {
    cat <<'EOF'
Usage: <setup_script> [OPTIONS]

Options:
  --dotfiles-only   Skip OS package and tool installs; only configure git and dotfile stubs
  --with-conda      Also install Miniforge3 (skipped by default; uv is installed by default)
  --skip-docker     Skip Docker installation on Linux
  --skip-omp        Skip Oh My Posh prompt binary installation (use pure native prompt)
  -h, --help        Show this help message
EOF
}

parse_setup_args() {
    while [[ $# -gt 0 ]]; do
        case "${1}" in
            --with-conda)
                WITH_CONDA=true
                shift
                ;;
            --dotfiles-only)
                DOTFILES_ONLY=true
                shift
                ;;
            --skip-docker)
                SKIP_DOCKER=true
                shift
                ;;
            --skip-omp)
                SKIP_OMP=true
                shift
                ;;
            -h|--help)
                setup_usage
                exit 0
                ;;
            *)
                color_print "${_C_RED}" "Unknown option: ${1}"
                setup_usage
                exit 1
                ;;
        esac
    done
}

detect_platform() {
    OS_TYPE="$(uname -s)"
    ARCH_TYPE="$(uname -m)"
    IS_JETSON=false
    DISTRO_ID=""
    DISTRO_VERSION_ID=""
    DISTRO_CODENAME=""

    if [[ "${OS_TYPE}" == "Linux" ]]; then
        if [[ -r /etc/os-release ]]; then
            # Read fields in a subshell so /etc/os-release doesn't clobber globals
            DISTRO_ID="$(bash -c '. /etc/os-release && printf "%s" "${ID:-}"')"
            DISTRO_VERSION_ID="$(bash -c '. /etc/os-release && printf "%s" "${VERSION_ID:-}"')"
            DISTRO_CODENAME="$(bash -c '. /etc/os-release && printf "%s" "${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"')"
        fi

        if [[ -f /etc/nv_tegra_release ]] || [[ -d /sys/module/tegra_fuse ]]; then
            IS_JETSON=true
        elif [[ -r /proc/device-tree/compatible ]] && tr '\0' '\n' < /proc/device-tree/compatible 2>/dev/null | grep -qiE 'nvidia,(tegra|jetson)'; then
            IS_JETSON=true
        fi
    fi

    color_print "${_C_CYAN}" "Platform detected: OS=${OS_TYPE}, ARCH=${ARCH_TYPE}${DISTRO_ID:+, DISTRO=${DISTRO_ID} ${DISTRO_VERSION_ID} (${DISTRO_CODENAME})}, JETSON=${IS_JETSON}"
}

install_brew() {
    if command -v brew >/dev/null 2>&1; then
        color_print "${_C_CYAN}" "Homebrew already installed. Skipping."
        return 0
    fi

    if [[ -x /opt/homebrew/bin/brew ]]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
        return 0
    elif [[ -x /usr/local/bin/brew ]]; then
        eval "$(/usr/local/bin/brew shellenv)"
        return 0
    fi

    color_print "${_C_CYAN}" "Installing Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

    if [[ -x /opt/homebrew/bin/brew ]]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [[ -x /usr/local/bin/brew ]]; then
        eval "$(/usr/local/bin/brew shellenv)"
    fi
}

setup_git() {
    if ! command -v git >/dev/null 2>&1; then
        color_print "${_C_YELLOW}" "git not found; skipping git configuration."
        return 0
    fi

    color_print "${_C_CYAN}" "Checking git configuration..."

    local git_name git_email
    git_name="$(git config --global --includes user.name || true)"
    if [[ -z "${git_name}" ]]; then
        if [[ -t 0 ]]; then
            read -r -p "Enter your git user.name: " git_name
            [[ -n "${git_name}" ]] && git config --global user.name "${git_name}"
        else
            color_print "${_C_YELLOW}" "git user.name is not set (non-interactive shell; set it in ~/.gitconfig)."
        fi
    else
        echo "  git user.name: ${git_name}"
    fi

    git_email="$(git config --global --includes user.email || true)"
    if [[ -z "${git_email}" ]]; then
        if [[ -t 0 ]]; then
            read -r -p "Enter your git user.email: " git_email
            [[ -n "${git_email}" ]] && git config --global user.email "${git_email}"
        else
            color_print "${_C_YELLOW}" "git user.email is not set (non-interactive shell; set it in ~/.gitconfig)."
        fi
    else
        echo "  git user.email: ${git_email}"
    fi

    if [[ -z "$(git config --global --includes core.editor || true)" ]]; then
        git config --global core.editor "vim"
    fi

    if [[ -z "$(git config --global --includes init.defaultBranch || true)" ]]; then
        git config --global init.defaultBranch "dev"
    fi
}

install_python_tools() {
    color_print "${_C_CYAN}" "Setting up Python tooling (uv)..."

    if ! command -v uv >/dev/null 2>&1; then
        if [[ -x "${HOME}/.local/bin/uv" ]]; then
            export PATH="${HOME}/.local/bin:${PATH}"
        elif [[ "${ARCH_TYPE}" == armv6* || "${ARCH_TYPE}" == i386 || "${ARCH_TYPE}" == i686 ]]; then
            color_print "${_C_YELLOW}" "Skipping uv on unsupported architecture '${ARCH_TYPE}' (use system python3)."
        else
            color_print "${_C_CYAN}" "Installing uv..."
            if curl -LsSf https://astral.sh/uv/install.sh | sh; then
                export PATH="${HOME}/.local/bin:${PATH}"
            else
                color_print "${_C_YELLOW}" "Warning: uv installation failed; continuing without uv."
            fi
        fi
    else
        echo "  uv already installed: $(uv --version)"
    fi

    if command -v uv >/dev/null 2>&1; then
        local tool uv_tools
        uv_tools="$(uv tool list 2>/dev/null || true)"
        for tool in ruff pre-commit; do
            if printf '%s\n' "${uv_tools}" | grep -qE "^${tool}[[:space:]]"; then
                color_print "${_C_CYAN}" "Upgrading uv tool: ${tool}"
                uv tool upgrade "${tool}" || color_print "${_C_YELLOW}" "Warning: failed to upgrade ${tool} via uv."
            elif command -v "${tool}" >/dev/null 2>&1; then
                echo "  ${tool} already installed at $(command -v "${tool}"). Skipping (use 'uv tool install --force ${tool}' to manage via uv)."
            else
                color_print "${_C_CYAN}" "Installing uv tool: ${tool}"
                uv tool install "${tool}" || color_print "${_C_YELLOW}" "Warning: failed to install ${tool} via uv."
            fi
        done
    else
        echo "  uv not available; skipping uv tool installs."
    fi

    if [[ "${IS_JETSON}" == "true" ]]; then
        color_print "${_C_YELLOW}" "Jetson detected: skipping any PyPI torch installs (PyPI wheels lack Jetson CUDA; use NVIDIA JetPack wheels/containers)."
    fi

    if [[ "${WITH_CONDA}" == "true" ]]; then
        if command -v conda >/dev/null 2>&1 || [[ -d "${HOME}/miniforge3" ]] || [[ -d "${HOME}/miniconda3" ]] || [[ -d /opt/miniconda3 ]]; then
            color_print "${_C_CYAN}" "conda/miniforge already installed. Skipping."
        elif [[ "${ARCH_TYPE}" != "x86_64" && "${ARCH_TYPE}" != "aarch64" && "${ARCH_TYPE}" != "arm64" ]]; then
            color_print "${_C_YELLOW}" "Miniforge3 does not publish installers for '${ARCH_TYPE}'; skipping."
        else
            color_print "${_C_CYAN}" "Installing Miniforge3 (--with-conda requested)..."
            local miniforge_installer="/tmp/miniforge.sh"
            curl -fsSL -o "${miniforge_installer}" \
                "https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-${OS_TYPE}-${ARCH_TYPE}.sh"
            bash "${miniforge_installer}" -b -u -p "${HOME}/miniforge3"
            rm -f "${miniforge_installer}"
        fi
    else
        echo "  Skipping Miniforge/conda (pass --with-conda to install)."
    fi
}

install_oh_my_posh() {
    if [[ "${SKIP_OMP}" == "true" ]]; then
        color_print "${_C_CYAN}" "--skip-omp set: skipping Oh My Posh (pure native prompt will be used)."
        return 0
    fi

    if command -v oh-my-posh >/dev/null 2>&1 || [[ -x "${HOME}/.local/bin/oh-my-posh" ]]; then
        color_print "${_C_CYAN}" "Oh My Posh already installed. Skipping."
        return 0
    fi

    color_print "${_C_CYAN}" "Installing Oh My Posh..."
    case "${OS_TYPE}" in
        Darwin)
            if command -v brew >/dev/null 2>&1; then
                brew install oh-my-posh || color_print "${_C_YELLOW}" "Warning: failed to install oh-my-posh via brew (will fall back to native prompt)."
            else
                color_print "${_C_YELLOW}" "Homebrew not found; skipping oh-my-posh (will fall back to native prompt)."
            fi
            ;;
        Linux)
            mkdir -p "${HOME}/.local/bin"
            if command -v curl >/dev/null 2>&1 && command -v unzip >/dev/null 2>&1; then
                local omp_bin="${HOME}/.local/bin/oh-my-posh"
                local attempt installed=false
                for attempt in 1 2; do
                    if curl -fsSL https://ohmyposh.dev/install.sh | bash -s -- -d "${HOME}/.local/bin" \
                        && [[ -x "${omp_bin}" ]] \
                        && "${omp_bin}" version >/dev/null 2>&1; then
                        installed=true
                        break
                    fi
                    rm -f "${omp_bin}"
                    if [[ "${attempt}" -lt 2 ]]; then
                        color_print "${_C_YELLOW}" "Oh My Posh install attempt ${attempt} failed; retrying..."
                        sleep 2
                    fi
                done
                if [[ "${installed}" != "true" ]]; then
                    color_print "${_C_YELLOW}" "Warning: failed to install a working oh-my-posh binary on '${ARCH_TYPE}' (will fall back to native prompt)."
                fi
            else
                color_print "${_C_YELLOW}" "curl/unzip required for oh-my-posh installer; skipping (will fall back to native prompt)."
            fi
            ;;
        *)
            color_print "${_C_YELLOW}" "Unsupported OS '${OS_TYPE}' for oh-my-posh installer; skipping."
            ;;
    esac
}

# Idempotently insert or replace a marker-delimited managed block in a target file.
# Usage: ensure_managed_block <file> <start_marker> <end_marker> <content> [append|prepend]
ensure_managed_block() {
    local target_file="${1}"
    local start_marker="${2}"
    local end_marker="${3}"
    local block_content="${4}"
    local position="${5:-append}"

    mkdir -p "$(dirname "${target_file}")"
    [[ -f "${target_file}" ]] || : > "${target_file}"

    # Only rewrite a well-formed file: no markers, or exactly one start followed by one end.
    # Anything else (a missing, repeated or reversed marker) could make us drop local content.
    local markers
    markers="$(grep -Fx -e "${start_marker}" -e "${end_marker}" "${target_file}" || true)"
    if [[ -n "${markers}" && "${markers}" != "${start_marker}"$'\n'"${end_marker}" ]]; then
        color_print "${_C_RED}" "  Skipped: ${target_file} has damaged dotfiles markers; fix or remove them and re-run."
        return 0
    fi

    local tmp_file
    tmp_file="$(mktemp)"

    if [[ -n "${markers}" ]]; then
        local in_block=0
        local line
        while IFS= read -r line || [[ -n "${line}" ]]; do
            if [[ "${line}" == "${start_marker}" ]]; then
                printf '%s\n%s\n%s\n' "${start_marker}" "${block_content}" "${end_marker}" >> "${tmp_file}"
                in_block=1
            elif [[ "${line}" == "${end_marker}" ]]; then
                in_block=0
            elif [[ "${in_block}" -eq 0 ]]; then
                printf '%s\n' "${line}" >> "${tmp_file}"
            fi
        done < "${target_file}"
    elif [[ "${position}" == "prepend" ]]; then
        printf '%s\n%s\n%s\n' "${start_marker}" "${block_content}" "${end_marker}" >> "${tmp_file}"
        if [[ -s "${target_file}" ]]; then
            printf '\n' >> "${tmp_file}"
            cat "${target_file}" >> "${tmp_file}"
        fi
    else
        if [[ -s "${target_file}" ]]; then
            cat "${target_file}" >> "${tmp_file}"
            # Ensure blank line separation before the appended block
            if [[ "$(tail -c 1 "${target_file}" | wc -l)" -eq 0 ]]; then
                printf '\n' >> "${tmp_file}"
            fi
            printf '\n' >> "${tmp_file}"
        fi
        printf '%s\n%s\n%s\n' "${start_marker}" "${block_content}" "${end_marker}" >> "${tmp_file}"
    fi

    if cmp -s "${target_file}" "${tmp_file}"; then
        echo "  Unchanged: ${target_file}"
    else
        cat "${tmp_file}" > "${target_file}"
        color_print "${_C_GREEN}" "  Updated: ${target_file}"
    fi

    rm -f "${tmp_file}"
}

# Remove legacy un-marked source-file lines from ~/.tmux.conf before installing the managed stub.
_migrate_legacy_tmux_conf() {
    local tmux_conf="${HOME}/.tmux.conf"
    [[ -f "${tmux_conf}" ]] || return 0

    if grep -qE '^[[:space:]]*source-file[[:space:]]+(~/dot_files/|~/repos/computer_setup/)\.tmux\.conf[[:space:]]*$' "${tmux_conf}"; then
        local tmp_file
        tmp_file="$(mktemp)"
        grep -vE '^[[:space:]]*source-file[[:space:]]+(~/dot_files/|~/repos/computer_setup/)\.tmux\.conf[[:space:]]*$' "${tmux_conf}" > "${tmp_file}" || true
        cat "${tmp_file}" > "${tmux_conf}"
        rm -f "${tmp_file}"
        color_print "${_C_YELLOW}" "  Migrated legacy source-file path in ${tmux_conf}"
    fi
}

install_dotfiles() {
    local dotfiles_dir="${HOME}/.dotfiles"
    # The shared configs refer to each other via ~/.dotfiles, so it must exist
    if [[ ! -d "${dotfiles_dir}" ]]; then
        color_print "${_C_YELLOW}" "${dotfiles_dir} not found; linking it to ${REPO_ROOT}."
        ln -s "${REPO_ROOT}" "${dotfiles_dir}"
    fi

    color_print "${_C_CYAN}" "Installing source/include stubs pointing to ${dotfiles_dir}..."

    local start_marker="# >>> dotfiles >>>"
    local end_marker="# <<< dotfiles <<<"

    # ~/.bashrc (minimal stub sourcing ~/.dotfiles/.bash.custom so distro ~/.bashrc stays clean)
    ensure_managed_block "${HOME}/.bashrc" "${start_marker}" "${end_marker}" \
        "if [ -f \"\${HOME}/.dotfiles/.bash.custom\" ]; then
    . \"\${HOME}/.dotfiles/.bash.custom\"
fi" "append"

    # ~/.bash_profile (ensure login bash shells load ~/.bashrc)
    ensure_managed_block "${HOME}/.bash_profile" "${start_marker}" "${end_marker}" \
        "if [ -f \"\${HOME}/.dotfiles/.bash_profile\" ]; then
    . \"\${HOME}/.dotfiles/.bash_profile\"
fi" "append"

    # ~/.zshrc (minimal stub sourcing ~/.dotfiles/.zsh.custom so ~/.zshrc stays clean)
    ensure_managed_block "${HOME}/.zshrc" "${start_marker}" "${end_marker}" \
        "if [ -f \"\${HOME}/.dotfiles/.zsh.custom\" ]; then
    source \"\${HOME}/.dotfiles/.zsh.custom\"
fi" "append"

    # ~/.gitconfig (prepend so machine-local [user], [credential], [diff] below override shared defaults)
    ensure_managed_block "${HOME}/.gitconfig" "${start_marker}" "${end_marker}" \
        "[include]
	path = ~/.dotfiles/.gitconfig" "prepend"

    # ~/.tmux.conf (prepend so machine-local tmux overrides below take precedence)
    _migrate_legacy_tmux_conf
    ensure_managed_block "${HOME}/.tmux.conf" "${start_marker}" "${end_marker}" \
        "source-file ~/.dotfiles/.tmux.conf" "prepend"

    # Emacs reads only the first init file it finds, so add to an existing one rather than shadow it
    local emacs_init="${HOME}/.emacs"
    local candidate
    for candidate in "${HOME}/.emacs" "${HOME}/.emacs.el" "${HOME}/.emacs.d/init.el" "${HOME}/.config/emacs/init.el"; do
        if [[ -f "${candidate}" ]]; then
            emacs_init="${candidate}"
            break
        fi
    done
    ensure_managed_block "${emacs_init}" ";; ${start_marker}" ";; ${end_marker}" \
        '(load "~/.dotfiles/.emacs")' "prepend"
}
