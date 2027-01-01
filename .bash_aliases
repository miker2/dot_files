# shellcheck shell=sh
# Shared cross-shell aliases (bash and zsh)
alias g2="grep -rinI --color=auto"
alias ll="ls -alhF"
alias la="ls -A"
alias l="ls -CF"

# Ubuntu/Debian installs bat as batcat
if command -v batcat >/dev/null 2>&1 && ! command -v bat >/dev/null 2>&1; then
    alias bat="batcat"
fi

# IPython and JupyterLab with common data packages, in a throwaway uv environment (no setup needed)
if command -v uvx >/dev/null 2>&1; then
    _dotfiles_py_pkgs="numpy,pandas,plotly,polars,scikit-learn,scipy"
    # shellcheck disable=SC2139
    alias ipy="uvx --with ${_dotfiles_py_pkgs} ipython"
    # shellcheck disable=SC2139
    alias jlab="uvx --from jupyterlab --with ipywidgets,${_dotfiles_py_pkgs} jupyter-lab"
    unset _dotfiles_py_pkgs
fi
