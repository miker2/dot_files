# Shared interactive zsh configuration.
# Sourced via stub from ~/.zshrc so machine-local overrides stay in ~/.zshrc.

# If not running interactively, do nothing
[[ -o interactive ]] || return

source "${DOTFILES_DIR:-${HOME}/.dotfiles}/shell/common.sh"

# History options
HISTSIZE=100000
SAVEHIST=200000
setopt SHARE_HISTORY
setopt HIST_IGNORE_DUPS
setopt HIST_IGNORE_SPACE

# Prefix history search with Up/Down arrows (matches bash behavior)
autoload -Uz up-line-or-beginning-search down-line-or-beginning-search
zle -N up-line-or-beginning-search
zle -N down-line-or-beginning-search
bindkey '^[[A' up-line-or-beginning-search
bindkey '^[[B' down-line-or-beginning-search
[[ -n "${terminfo[kcuu1]:-}" ]] && bindkey "${terminfo[kcuu1]}" up-line-or-beginning-search
[[ -n "${terminfo[kcud1]:-}" ]] && bindkey "${terminfo[kcud1]}" down-line-or-beginning-search

# Completions (including Homebrew zsh-completions on macOS)
if command -v brew >/dev/null 2>&1; then
    _brew_completions="$(brew --prefix)/share/zsh-completions"
    if [[ -d "${_brew_completions}" ]]; then
        FPATH="${_brew_completions}:${FPATH}"
    fi
    unset _brew_completions
fi
autoload -Uz compinit
compinit

# --- Prompt setup ---
# DOTFILES_PROMPT controls prompt selection:
#   auto   (default): use oh-my-posh if installed, otherwise pure native 2-line prompt
#   omp             : use oh-my-posh (falls back to native if missing)
#   native          : always use pure native 2-line prompt
#   none            : skip dotfiles prompt setup (keep machine-local prompt)
_dotfiles_prompt_mode="${DOTFILES_PROMPT:-auto}"
_dotfiles_omp_cfg="${DOTFILES_DIR}/oh-my-posh-config.omp.json"

if [[ "${_dotfiles_prompt_mode}" == "none" ]]; then
    :
elif [[ "${_dotfiles_prompt_mode}" != "native" ]] \
    && command -v oh-my-posh >/dev/null 2>&1 \
    && [[ -f "${_dotfiles_omp_cfg}" ]]; then
    eval "$(oh-my-posh init zsh --config "${_dotfiles_omp_cfg}")"
else
    setopt promptsubst
    autoload -Uz vcs_info add-zsh-hook
    zstyle ':vcs_info:*' enable git
    zstyle ':vcs_info:git*' check-for-changes true
    zstyle ':vcs_info:git*' unstagedstr '*'
    zstyle ':vcs_info:git*' stagedstr '+'
    zstyle ':vcs_info:git*' formats ' %F{red}(%b%u%c)%f'
    zstyle ':vcs_info:git*' actionformats ' %F{red}(%b|%a%u%c)%f'

    _dotfiles_zsh_precmd() {
        vcs_info
        local py_env
        py_env="$(_dotfiles_py_env)"
        print
        print -rP $'\U256D\U2574'"%F{cyan}${py_env}%f%F{green}%n@%m%f %F{blue}%0~%f${vcs_info_msg_0_}"
        PROMPT=$'\U2570\U2574'"%(?.%F{green}√%f.%F{red}✗%?%f) %F{blue}%# >%f "
    }

    add-zsh-hook precmd _dotfiles_zsh_precmd
fi
unset _dotfiles_prompt_mode _dotfiles_omp_cfg
