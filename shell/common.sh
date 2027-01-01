# shellcheck shell=sh
# Shared shell configuration for both bash and zsh.
# Sourced by ~/.dotfiles/.bash.custom and ~/.dotfiles/.zsh.custom.

export DOTFILES_DIR="${DOTFILES_DIR:-${HOME}/.dotfiles}"
export EDITOR="${EDITOR:-vim}"
export VISUAL="${VISUAL:-${EDITOR}}"

# Prevent Python venv activate scripts from mutating the 2-line prompt
export VIRTUAL_ENV_DISABLE_PROMPT=1

# Fall back to an installed UTF-8 locale if SSH forwarded one this host lacks (e.g. en_US.UTF-8 on Raspbian)
_dotfiles_fix_locale() {
    command -v locale >/dev/null 2>&1 || return 0
    if [ -n "$(locale 2>&1 >/dev/null)" ]; then
        _avail="$(locale -a 2>/dev/null)"
        for _cand in C.UTF-8 C.utf8 en_US.UTF-8 en_US.utf8 en_GB.UTF-8 en_GB.utf8; do
            case "
${_avail}
" in
                *"
${_cand}
"*)
                    export LANG="${_cand}"
                    unset LC_ALL LC_CTYPE LC_COLLATE LC_MESSAGES LC_NUMERIC LC_TIME LC_MONETARY
                    break
                    ;;
            esac
        done
        unset _avail _cand
    fi
}
_dotfiles_fix_locale
unset -f _dotfiles_fix_locale

_dotfiles_path_prepend() {
    if [ -d "$1" ]; then
        case ":${PATH}:" in
            *":$1:"*) ;;
            *) export PATH="$1:${PATH}" ;;
        esac
    fi
}

# Homebrew environment on macOS (Apple Silicon and Intel)
if ! command -v brew >/dev/null 2>&1; then
    if [ -x /opt/homebrew/bin/brew ]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [ -x /usr/local/bin/brew ]; then
        eval "$(/usr/local/bin/brew shellenv)"
    fi
fi

# Standard user bin paths (uv, cargo, local tools)
_dotfiles_path_prepend "${HOME}/bin"
_dotfiles_path_prepend "${HOME}/.local/bin"

if [ -f "${HOME}/.local/bin/env" ]; then
    # shellcheck disable=SC1091
    . "${HOME}/.local/bin/env"
fi

if [ -f "${HOME}/.cargo/env" ]; then
    # shellcheck disable=SC1091
    . "${HOME}/.cargo/env"
fi

# Color support for ls / grep across macOS and Linux
case "$(uname -s)" in
    Darwin)
        export CLICOLOR=1
        export LSCOLORS="GxBxCxDxexegedabagaced"
        ;;
    Linux)
        if command -v dircolors >/dev/null 2>&1; then
            if [ -r "${HOME}/.dircolors" ]; then
                eval "$(dircolors -b "${HOME}/.dircolors")"
            else
                eval "$(dircolors -b)"
            fi
        fi
        alias ls='ls --color=auto'
        alias grep='grep --color=auto'
        alias fgrep='fgrep --color=auto'
        alias egrep='egrep --color=auto'
        ;;
esac

# Shared aliases
if [ -f "${DOTFILES_DIR}/.bash_aliases" ]; then
    # shellcheck disable=SC1091
    . "${DOTFILES_DIR}/.bash_aliases"
fi

# Format active Python virtual env (uv/venv) and/or conda env for native prompts
_dotfiles_py_env() {
    _env_str=""
    if [ -n "${VIRTUAL_ENV:-}" ]; then
        _venv_base=$(basename "${VIRTUAL_ENV}")
        if [ "${_venv_base}" = ".venv" ] || [ "${_venv_base}" = "venv" ]; then
            _venv_name=$(basename "$(dirname "${VIRTUAL_ENV}")")
        else
            _venv_name="${_venv_base}"
        fi
        _env_str="(${_venv_name}) "
        unset _venv_base _venv_name
    fi
    if [ -n "${CONDA_DEFAULT_ENV:-}" ]; then
        if [ -z "${_env_str}" ] || [ "${CONDA_DEFAULT_ENV}" != "base" ]; then
            _env_str="${_env_str}(${CONDA_DEFAULT_ENV}) "
        fi
    fi
    printf '%s' "${_env_str}"
    unset _env_str
}

# Read git state for the native prompts: sets _dotfiles_git_branch (empty outside a repo) and
# _dotfiles_git_dirty ("*" if anything is staged, modified or untracked).
_dotfiles_git_read() {
    _dotfiles_git_dirty=""
    _dotfiles_git_branch="$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null)"
    if [ -n "${_dotfiles_git_branch}" ] && [ -n "$(git --no-optional-locks status --porcelain 2>/dev/null)" ]; then
        _dotfiles_git_dirty="*"
    fi
}
