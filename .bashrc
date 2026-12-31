# shellcheck shell=bash
# Shared interactive bash configuration.
# Sourced via stub from ~/.bashrc so machine-local overrides stay in ~/.bashrc.

# If not running interactively, do nothing
case $- in
    *i*) ;;
    *) return ;;
esac

# shellcheck source=shell/common.sh
. "${DOTFILES_DIR:-${HOME}/.dotfiles}/shell/common.sh"

# History & terminal window options
HISTCONTROL=ignoreboth
HISTSIZE=100000
HISTFILESIZE=200000
shopt -s histappend
shopt -s checkwinsize

# Prefix history search with Up/Down arrows
bind '"\e[A": history-search-backward'
bind '"\e[B": history-search-forward'

# Programmable bash completion (Linux and macOS Homebrew)
if ! shopt -oq posix; then
    if [ -f /usr/share/bash-completion/bash_completion ]; then
        # shellcheck disable=SC1091
        . /usr/share/bash-completion/bash_completion
    elif [ -f /etc/bash_completion ]; then
        # shellcheck disable=SC1091
        . /etc/bash_completion
    elif command -v brew >/dev/null 2>&1; then
        _brew_prefix="$(brew --prefix)"
        if [ -r "${_brew_prefix}/etc/profile.d/bash_completion.sh" ]; then
            # shellcheck disable=SC1091
            . "${_brew_prefix}/etc/profile.d/bash_completion.sh"
        elif [ -r "${_brew_prefix}/etc/bash_completion" ]; then
            # shellcheck disable=SC1091
            . "${_brew_prefix}/etc/bash_completion"
        fi
        unset _brew_prefix
    fi
fi

# --- Prompt setup ---
# DOTFILES_PROMPT controls prompt selection:
#   auto   (default): use oh-my-posh if installed, otherwise pure native 2-line prompt
#   omp             : use oh-my-posh (falls back to native if missing)
#   native          : always use pure native 2-line prompt
#   none            : skip dotfiles prompt setup (keep machine-local prompt)
_dotfiles_git_info() {
    local branch dirty=""
    branch="$(git symbolic-ref --short HEAD 2>/dev/null || git rev-parse --short HEAD 2>/dev/null)" || return 0
    if ! git diff --no-ext-diff --quiet 2>/dev/null; then
        dirty="*"
    fi
    if ! git diff --no-ext-diff --cached --quiet 2>/dev/null; then
        dirty="${dirty}+"
    fi
    printf ' (%s%s)' "${branch}" "${dirty}"
}

_dotfiles_bash_prompt() {
    local exit_code="$?"
    local reset='\[\e[0m\]'
    local cyan='\[\e[36m\]'
    local green='\[\e[32m\]'
    local blue='\[\e[34m\]'
    local red='\[\e[31m\]'

    local py_env git_str status_str title=""
    py_env="$(_dotfiles_py_env)"
    git_str="$(_dotfiles_git_info)"

    if [ "${exit_code}" -eq 0 ]; then
        status_str="${green}√${reset}"
    else
        status_str="${red}✗${exit_code}${reset}"
    fi

    case "${TERM:-}" in
        xterm*|rxvt*|tmux*|screen*)
            title="\[\e]0;\u@\h: \w\a\]"
            ;;
    esac

    PS1="${title}\n╭╴"
    if [ -n "${py_env}" ]; then
        PS1+="${cyan}${py_env}${reset}"
    fi
    PS1+="${green}\u@\h${reset} ${blue}\w${reset}"
    if [ -n "${git_str}" ]; then
        PS1+="${red}${git_str}${reset}"
    fi
    PS1+="\n╰╴${status_str} ${blue}\$ >${reset} "
}

_dotfiles_prompt_mode="${DOTFILES_PROMPT:-auto}"
_dotfiles_omp_cfg="${DOTFILES_DIR}/oh-my-posh-config.omp.json"

if [[ "${_dotfiles_prompt_mode}" == "none" ]]; then
    :
elif [[ "${_dotfiles_prompt_mode}" != "native" ]] \
    && command -v oh-my-posh >/dev/null 2>&1 \
    && [[ -f "${_dotfiles_omp_cfg}" ]]; then
    eval "$(oh-my-posh init bash --config "${_dotfiles_omp_cfg}")"
else
    PROMPT_COMMAND="_dotfiles_bash_prompt"
fi
unset _dotfiles_prompt_mode _dotfiles_omp_cfg
