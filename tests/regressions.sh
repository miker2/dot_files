#!/bin/bash

# Regression tests for bugs that ShellCheck cannot see. Each test uses a throwaway HOME.
# Usage: bash tests/regressions.sh   (set TEST_BASH to choose the bash under test)

# Single-quoted $(...) and ${...} are literal on purpose: payloads, or code for the shell under test
# shellcheck disable=SC2016

set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_BASH="${TEST_BASH:-/bin/bash}"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
FAILURES=0

check() {
    local name="${1}"
    shift
    if "$@"; then
        echo "ok    ${name}"
    else
        echo "FAIL  ${name}"
        FAILURES=$((FAILURES + 1))
    fi
}

new_home() {
    local home="${WORK}/${1}"
    mkdir -p "${home}"
    ln -s "${REPO}" "${home}/.dotfiles"
    printf '%s' "${home}"
}

# Run a command with a clean environment and the given HOME. UTF-8 is needed by the prompts.
in_home() {
    local home="${1}"
    shift
    env -i HOME="${home}" USER=tester PATH="${STUB_PATH:-}${PATH}" TERM=dumb LC_ALL="${TEST_LOCALE}" "$@" </dev/null
}

run_setup() {
    local script=linux_setup.sh
    [[ "$(uname -s)" == "Darwin" ]] && script=mac_setup.sh
    in_home "${1}" "${TEST_BASH}" "${REPO}/setup/${script}" --dotfiles-only >/dev/null
}

TEST_LOCALE=C.UTF-8
[[ "$(uname -s)" == "Darwin" ]] && TEST_LOCALE=en_US.UTF-8

# --- Prompts must display branch and env names, never run them ---
# "pwned" is a stub command that creates a marker file if the prompt runs it.
mkdir -p "${WORK}/bin"
printf '#!/bin/sh\n: > "%s"\n' "${WORK}/PWNED" > "${WORK}/bin/pwned"
chmod +x "${WORK}/bin/pwned"

HOSTILE="${WORK}/hostile"
git init -q "${HOSTILE}"
git -C "${HOSTILE}" checkout -q -b 'x$(pwned)'
git -C "${HOSTILE}" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init

# Drop colors, so tests can match the displayed text
plain() {
    sed "s/$(printf '\033')\[[0-9;]*m//g"
}

prompt_is_safe() {
    local shell="${1}" home out
    home="$(new_home "prompt-${shell}")"
    rm -f "${WORK}/PWNED"
    if [[ "${shell}" == "zsh" ]]; then
        # promptsubst is on in many setups (e.g. oh-my-zsh), so test the worst case
        out="$(STUB_PATH="${WORK}/bin:" in_home "${home}" DOTFILES_PROMPT=native VIRTUAL_ENV='/tmp/v$(pwned)' zsh -f -ic \
            "setopt promptsubst; source ~/.dotfiles/.zsh.custom; cd '${HOSTILE}'; _dotfiles_zsh_precmd; print -rP -- \"\${PROMPT}\"" 2>&1 | plain)"
    else
        # -i with commands on stdin makes bash really print PS1
        printf '. ~/.dotfiles/.bash.custom\ncd "%s"\ntrue\n' "${HOSTILE}" > "${WORK}/input"
        out="$(env -i HOME="${home}" PATH="${WORK}/bin:${PATH}" TERM=dumb LC_ALL="${TEST_LOCALE}" DOTFILES_PROMPT=native \
            VIRTUAL_ENV='/tmp/v$(pwned)' "${TEST_BASH}" --norc --noprofile -i < "${WORK}/input" 2>&1 | plain)"
    fi
    [[ ! -e "${WORK}/PWNED" && "${out}" == *'(x$(pwned)'* && "${out}" == *'(v$(pwned))'* ]]
}
check "bash prompt does not run branch or env names" prompt_is_safe bash
check "zsh prompt does not run branch or env names" prompt_is_safe zsh

PERCENT_REPO="${WORK}/percent-branch"
git init -q "${PERCENT_REPO}"
git -C "${PERCENT_REPO}" checkout -q -b 'feat/100%done'
git -C "${PERCENT_REPO}" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init

zsh_branch_escapes_percent() {
    local home out
    home="$(new_home "prompt-percent")"
    out="$(in_home "${home}" DOTFILES_PROMPT=native zsh -f -ic \
        "source ~/.dotfiles/.zsh.custom; cd '${PERCENT_REPO}'; _dotfiles_zsh_precmd" 2>&1 | plain)"
    [[ "${out}" == *'(feat/100%done)'* ]]
}
check "zsh prompt preserves literal % in git branch names" zsh_branch_escapes_percent

bash_prompt_enables_promptvars() {
    local home out
    home="$(new_home "prompt-promptvars")"
    printf 'shopt -u promptvars\n. ~/.dotfiles/.bash.custom\ncd "%s"\ntrue\n' "${PERCENT_REPO}" > "${WORK}/pv-input"
    out="$(env -i HOME="${home}" PATH="${PATH}" TERM=dumb LC_ALL="${TEST_LOCALE}" DOTFILES_PROMPT=native \
        VIRTUAL_ENV='/tmp/demo' "${TEST_BASH}" --norc --noprofile -i < "${WORK}/pv-input" 2>&1 | plain)"
    [[ "${out}" == *'(feat/100%done)'* && "${out}" == *'(demo)'* && "${out}" != *'${_dotfiles_'* ]]
}
check "bash prompt expands variables even when promptvars was unset" bash_prompt_enables_promptvars

# --- Login shells ---
login_loads_profile() {
    local home out
    home="$(new_home login)"
    # Like Ubuntu's default ~/.profile, which loads ~/.bashrc itself
    printf 'export FROM_PROFILE=yes\n. "${HOME}/.bashrc"\n' > "${home}/.profile"
    printf 'BASHRC_LOADS=$((${BASHRC_LOADS:-0} + 1))\n' > "${home}/.bashrc"
    run_setup "${home}" || return 1
    out="$(in_home "${home}" "${TEST_BASH}" -lic 'echo "${FROM_PROFILE:-no} ${BASHRC_LOADS}"' 2>/dev/null)"
    [[ "${out}" == *"yes 1" ]] || return 1
    rm "${home}/.profile"
    out="$(in_home "${home}" "${TEST_BASH}" -lic 'echo "${BASHRC_LOADS}"' 2>/dev/null)"
    [[ "${out}" == *"1" ]]
}
check "login bash loads ~/.profile, and ~/.bashrc exactly once" login_loads_profile

# --- zsh history ---
zsh_saves_history() {
    in_home "$(new_home zsh-history)" zsh -f -ic \
        'unset HISTFILE; source ~/.dotfiles/.zsh.custom; [[ -n "${HISTFILE}" && ${HISTSIZE} -ge ${SAVEHIST} && ${SAVEHIST} -gt 0 ]]' 2>/dev/null
}
check "zsh history is saved" zsh_saves_history

# --- tmux ---
tmux_refreshes_ssh_agent() {
    local opts
    opts="$(in_home "$(new_home tmux)" tmux -L "regress-$$" -f "${REPO}/.tmux.conf" \
        start-server \; show-options -g update-environment \; kill-server)" || return 1
    [[ "${opts}" == *SSH_AUTH_SOCK* ]]
}
check "tmux refreshes SSH_AUTH_SOCK on attach" tmux_refreshes_ssh_agent

# --- git aliases ---
unstage_keeps_commit() {
    local repo="${WORK}/unstage" before
    git init -q "${repo}" && cd "${repo}" || return 1
    git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m one
    git -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m two
    echo hi > file && git add file
    before="$(git rev-parse HEAD)"
    git -c include.path="${REPO}/.gitconfig" unstage file
    [[ "$(git rev-parse HEAD)" == "${before}" && "$(git status --porcelain)" == "?? file" ]] || return 1
    git -c include.path="${REPO}/.gitconfig" uncommit
    [[ "$(git log --format=%s)" == "one" ]]
}
check "git unstage keeps the commit, git uncommit undoes it" eval '(unstage_keeps_commit)'

# --- Python scratchpad aliases ---
python_aliases_work() {
    local home shell rc out
    home="$(new_home "python-aliases")"
    mkdir -p "${WORK}/uv-stub"
    printf '#!/bin/sh\necho "uvx $*"\n' > "${WORK}/uv-stub/uvx"
    chmod +x "${WORK}/uv-stub/uvx"
    for shell in "${TEST_BASH}" zsh; do
        rc=.bash.custom
        [[ "${shell}" == "zsh" ]] && rc=.zsh.custom
        # eval, because zsh parses a whole -c string before the aliases in it exist
        out="$(STUB_PATH="${WORK}/uv-stub:" in_home "${home}" "${shell}" -ic ". ~/.dotfiles/${rc}; eval 'ipy --version; jlab --version'" 2>/dev/null)"
        [[ "${out}" == *"numpy,"*" ipython --version"* && "${out}" == *"jupyterlab"*" jupyter-lab --version"* ]] || return 1
    done
}
check "ipy and jlab run through uvx in bash and zsh" python_aliases_work

# --- Locale fallback (e.g. SSH forwarding en_US.UTF-8 onto Raspbian with only en_GB.utf8/C.utf8) ---
invalid_locale_falls_back() {
    local home out
    home="$(new_home locale-fallback)"
    if [[ -n "$(LANG=zz_ZZ.UTF-8 LC_CTYPE=zz_ZZ.UTF-8 locale 2>&1 >/dev/null)" ]]; then
        out="$(env -i HOME="${home}" USER=tester PATH="${PATH}" TERM=dumb LANG=zz_ZZ.UTF-8 LC_CTYPE=zz_ZZ.UTF-8 \
            "${TEST_BASH}" --norc --noprofile -ic '. ~/.dotfiles/.bash.custom; printf "%s|%s" "${LANG}" "$(locale 2>&1 >/dev/null)"' </dev/null 2>/dev/null)"
        [[ "${out}" == *"|"* && "${out#*|}" == "" && "${out%%|*}" != "zz_ZZ.UTF-8" ]] || return 1
    else
        # macOS BSD locale does not emit stderr on invalid LANG; test fallback with a stubbed locale
        local ldir="${WORK}/locale-stub"
        mkdir -p "${ldir}"
        cat > "${ldir}/locale" <<'EOS'
#!/bin/sh
if [ "$1" = "-a" ]; then
    printf 'C\nC.utf8\nPOSIX\nen_GB.utf8\n'
elif [ "${LANG:-}" = "zz_ZZ.UTF-8" ] || [ "${LC_CTYPE:-}" = "zz_ZZ.UTF-8" ]; then
    echo "locale: Cannot set LC_CTYPE to default locale: No such file or directory" >&2
fi
EOS
        chmod +x "${ldir}/locale"
        out="$(env -i HOME="${home}" USER=tester PATH="${ldir}:${PATH}" TERM=dumb LANG=zz_ZZ.UTF-8 LC_CTYPE=zz_ZZ.UTF-8 \
            "${TEST_BASH}" --norc --noprofile -ic '. ~/.dotfiles/.bash.custom; printf "%s|%s" "${LANG}" "${LC_CTYPE:-}"' </dev/null 2>/dev/null)"
        [[ "${out}" == "C.utf8|" ]] || return 1
    fi
}
check "shell falls back to an installed UTF-8 locale when forwarded locale is invalid" invalid_locale_falls_back

ensure_utf8_locale_generates_en_us() {
    local ldir="${WORK}/locale-gen-stub" lgen="${WORK}/locale.gen"
    mkdir -p "${ldir}"
    printf '# en_US.UTF-8 UTF-8\nen_GB.UTF-8 UTF-8\n' > "${lgen}"
    printf '#!/bin/sh\nprintf "C\\nC.utf8\\nen_GB.utf8\\n"\n' > "${ldir}/locale"
    printf '#!/bin/sh\necho "ran" > "%s/locale-gen.ran"\n' "${WORK}" > "${ldir}/locale-gen"
    printf '#!/bin/sh\nexec "$@"\n' > "${ldir}/sudo"
    chmod +x "${ldir}"/*
    STUB_PATH="${ldir}:" in_home "$(new_home locale-gen)" LOCALE_GEN_FILE="${lgen}" "${TEST_BASH}" -euo pipefail -c "
        source '${REPO}/setup/common_setup.sh'
        eval \"\$(sed -n '/^ensure_utf8_locale()/,/^}/p' '${REPO}/setup/linux_setup.sh')\"
        ensure_utf8_locale
    " >/dev/null || return 1
    grep -Fxq 'en_US.UTF-8 UTF-8' "${lgen}" && [[ -f "${WORK}/locale-gen.ran" ]]
}
if [[ "$(uname -s)" == "Linux" ]]; then
    check "linux_setup ensure_utf8_locale enables en_US.UTF-8 when missing" ensure_utf8_locale_generates_en_us
else
    echo "skip  linux_setup ensure_utf8_locale enables en_US.UTF-8 when missing (Linux only)"
fi

# --- Stubs ---
works_without_dotfiles_dir() {
    local home="${WORK}/no-dotfiles"
    mkdir -p "${home}"
    run_setup "${home}" && in_home "${home}" "${TEST_BASH}" -ic 'alias ll' >/dev/null 2>&1
}
check "setup works from a clone outside ~/.dotfiles" works_without_dotfiles_dir

dangling_dotfiles_symlink_repaired() {
    local home="${WORK}/dangling-dotfiles"
    mkdir -p "${home}"
    ln -s "${WORK}/does-not-exist" "${home}/.dotfiles"
    run_setup "${home}" && [[ -d "${home}/.dotfiles" ]] && in_home "${home}" "${TEST_BASH}" -ic 'alias ll' >/dev/null 2>&1
}
check "setup repairs a dangling ~/.dotfiles symlink" dangling_dotfiles_symlink_repaired

ensure_stub_edge_cases() {
    local home
    home="$(new_home stub-edges)"
    # 1. Substring path (.emacs.d/foo.el) must not prevent adding the .emacs stub
    printf '(load "~/.dotfiles/.emacs.d/foo.el")\n' > "${home}/.emacs"
    # 2. Commented-out loader inside an `if [ -f ... ]` must not prevent adding the stub
    printf 'if [ -f "${HOME}/.dotfiles/.bash.custom" ]; then\n  # . "${HOME}/.dotfiles/.bash.custom"\nfi\nexport NO_NL=1' > "${home}/.bashrc"
    run_setup "${home}" || return 1
    grep -Fq '(load "~/.dotfiles/.emacs")' "${home}/.emacs" || return 1
    grep -Fq '. "${HOME}/.dotfiles/.bash.custom"' "${home}/.bashrc" || return 1
    # 3. Missing trailing newline must still get a clean blank line before the appended stub
    grep -q '^export NO_NL=1$' "${home}/.bashrc" || return 1
    awk '/^export NO_NL=1$/{getline; if ($0 != "") exit 1; getline; if ($0 != "# >>> dotfiles >>>") exit 1; found=1} END{exit !found}' "${home}/.bashrc" || return 1
    # 4. ensure_stub creates missing parent directories
    in_home "${home}" "${TEST_BASH}" -euo pipefail -c \
        "source '${REPO}/setup/common_setup.sh'; ensure_stub '${home}/.config/nested/init.el' .emacs prepend ';; #' '(load \"~/.dotfiles/.emacs\")' >/dev/null" \
        && grep -Fq '(load "~/.dotfiles/.emacs")' "${home}/.config/nested/init.el"
}
check "ensure_stub handles substring paths, commented loaders, missing newlines, and nested dirs" ensure_stub_edge_cases

damaged_markers_keep_content() {
    local home
    home="$(new_home markers)"
    printf 'keep1\n# <<< dotfiles <<<\nkeep2\n# >>> dotfiles >>>\nkeep3\n' > "${home}/.zshrc"
    run_setup "${home}"
    [[ "$(grep keep "${home}/.zshrc")" == $'keep1\nkeep2\nkeep3' ]] && grep -q "source.*zsh.custom" "${home}/.zshrc"
}
check "damaged markers never lose local content" damaged_markers_keep_content

# --- macOS install paths, with every external tool stubbed out ---
STUBS="${WORK}/mac-stubs"
mkdir -p "${STUBS}"
cat > "${STUBS}/brew" <<EOS
#!/bin/sh
echo "\$*" >> "${WORK}/brew.log"
case "\$1" in
    bundle) cat >> "${WORK}/brew.log" ;;
    --prefix) echo "${WORK}/no-brew" ;;
esac
EOS
printf '#!/bin/sh\n[ "$1" = "-m" ] && echo arm64 || echo Darwin\n' > "${STUBS}/uname"
for tool in xcode-select uv oh-my-posh defaults killall curl; do
    printf '#!/bin/sh\nexit 0\n' > "${STUBS}/${tool}"
done
chmod +x "${STUBS}"/*

# Real bug was specific to bash 3.2 (/bin/bash on macOS): empty arrays are "unbound" under set -u
fresh_mac_installs_everything() {
    : > "${WORK}/brew.log"
    STUB_PATH="${STUBS}:" in_home "$(new_home fresh-mac)" "${TEST_BASH}" "${REPO}/setup/mac_setup.sh" >"${WORK}/mac.log" 2>&1 \
        || { cat "${WORK}/mac.log"; return 1; }
    grep -q visual-studio-code "${WORK}/brew.log" && grep -q 'brew "fzf"' "${WORK}/brew.log"
}
check "full setup completes on a Mac with nothing installed" fresh_mac_installs_everything

mac_ci_fails_on_brew_bundle_error() {
    local fail_stubs="${WORK}/mac-fail-stubs"
    mkdir -p "${fail_stubs}"
    cp "${STUBS}"/* "${fail_stubs}/"
    cat > "${fail_stubs}/brew" <<'EOS'
#!/bin/sh
case "$1" in
    bundle) cat >/dev/null; exit 1 ;;
    --prefix) echo "/nonexistent" ;;
esac
EOS
    chmod +x "${fail_stubs}/brew"
    # Outside CI: warns and continues (exit 0)
    STUB_PATH="${fail_stubs}:" in_home "$(new_home mac-warn)" "${TEST_BASH}" "${REPO}/setup/mac_setup.sh" >/dev/null 2>&1 || return 1
    # In CI: fails loudly (non-zero)
    ! STUB_PATH="${fail_stubs}:" in_home "$(new_home mac-ci-fail)" CI=true "${TEST_BASH}" "${REPO}/setup/mac_setup.sh" >/dev/null 2>&1
}
check "macOS setup fails on brew bundle error in CI, warns interactively" mac_ci_fails_on_brew_bundle_error

dotfiles_only_skips_brew() {
    local home="${WORK}/bootstrap"
    mkdir -p "${home}"
    git clone -q "${REPO}" "${WORK}/origin" && git -C "${WORK}/origin" checkout -q -B main || return 1
    : > "${WORK}/brew.log"
    # Without brew on PATH, bootstrap would download the Homebrew installer
    mkdir -p "${WORK}/no-brew-stubs"
    cp "${STUBS}"/* "${WORK}/no-brew-stubs/" && rm "${WORK}/no-brew-stubs/brew"
    printf '#!/bin/sh\necho curl >> "%s"\n' "${WORK}/brew.log" > "${WORK}/no-brew-stubs/curl"
    env -i HOME="${home}" USER=tester PATH="${WORK}/no-brew-stubs:/usr/bin:/bin" TERM=dumb \
        DOTFILES_REPO_URL="${WORK}/origin" "${TEST_BASH}" "${REPO}/bootstrap.sh" --dotfiles-only </dev/null >"${WORK}/bootstrap.log" 2>&1 \
        || { cat "${WORK}/bootstrap.log"; return 1; }
    [[ ! -s "${WORK}/brew.log" ]] && ! grep -q "Installing Homebrew" "${WORK}/bootstrap.log" && grep -q dotfiles "${home}/.zshrc"
}
check "bootstrap --dotfiles-only does not install Homebrew" dotfiles_only_skips_brew

# --- Nerd Font ---
font_install_follows_device() {
    local home="${WORK}/font" stubs="${WORK}/font-stubs" bits jetson calls
    mkdir -p "${home}" "${stubs}"
    printf '#!/bin/sh\necho "${TEST_BITS}"\n' > "${stubs}/getconf"
    printf '#!/bin/sh\necho curl >> "%s"\nexit 1\n' "${WORK}/font.log" > "${stubs}/curl"
    chmod +x "${stubs}"/*
    for device in "64 false 1" "32 false 0" "64 true 0"; do
        read -r bits jetson calls <<< "${device}"
        : > "${WORK}/font.log"
        STUB_PATH="${stubs}:" in_home "${home}" TEST_BITS="${bits}" "${TEST_BASH}" -euo pipefail -c \
            ". '${REPO}/setup/common_setup.sh'; IS_JETSON=${jetson}; install_nerd_font" >/dev/null || return 1
        [[ "$(grep -c curl "${WORK}/font.log")" == "${calls}" ]] || return 1
    done
}
check "Nerd Font skips 32-bit and Jetson, and a failed download is not fatal" font_install_follows_device

# --- readline ---
inputrc_applies_outside_bashrc() {
    local home out
    home="$(new_home inputrc)"
    printf 'set bell-style none\n' > "${home}/.inputrc"
    run_setup "${home}" && run_setup "${home}" || return 1
    [[ "$(grep -c 'include ~/.dotfiles/.inputrc' "${home}/.inputrc")" == 1 ]] || return 1
    # --norc: the bindings must come from ~/.inputrc alone, as in gdb and other readline programs
    out="$(in_home "${home}" "${TEST_BASH}" --norc --noprofile -ic 'bind -q history-search-backward; bind -v' 2>/dev/null)"
    [[ "${out}" == *'\e[A'* && "${out}" == *"bell-style none"* ]]
}
check "inputrc enables history search and keeps local settings" inputrc_applies_outside_bashrc

# --- Ghostty ---
GHOSTTY_STUBS="${WORK}/ghostty-stubs"
mkdir -p "${GHOSTTY_STUBS}"
printf '#!/bin/sh\necho "$*" >> "%s"\nexit 1\n' "${WORK}/ghostty.log" > "${GHOSTTY_STUBS}/sudo"
printf '#!/bin/sh\nexit 0\n' > "${GHOSTTY_STUBS}/snap"
chmod +x "${GHOSTTY_STUBS}"/*

ghostty_install_follows_device() {
    local case_ jetson desktop present expected
    # jetson, desktop, already installed -> expected command ("-" for none)
    for case_ in "false true false snap" "true true false -" "false false false -" "false true true -"; do
        read -r jetson desktop present expected <<< "${case_}"
        : > "${WORK}/ghostty.log"
        STUB_PATH="${GHOSTTY_STUBS}:" in_home "${WORK}" "${TEST_BASH}" -euo pipefail -c ". '${REPO}/setup/common_setup.sh'
            IS_JETSON=${jetson}; has_desktop() { ${desktop}; }; has_ghostty() { ${present}; }; install_ghostty" >/dev/null || return 1
        if [[ "${expected}" == "-" ]]; then
            [[ ! -s "${WORK}/ghostty.log" ]] || return 1
        else
            grep -q "^${expected} install ghostty" "${WORK}/ghostty.log" || return 1
        fi
    done
}
check "Ghostty installs only on non-Jetson desktops, and a failure is not fatal" ghostty_install_follows_device

ghostty_stub_keeps_local_config() {
    local home before
    home="$(new_home ghostty)"
    mkdir -p "${home}/.config/ghostty" "${WORK}/ghostty-bin"
    printf '#!/bin/sh\n' > "${WORK}/ghostty-bin/ghostty"
    chmod +x "${WORK}/ghostty-bin/ghostty"
    printf 'theme = mine\n' > "${home}/.config/ghostty/config"
    STUB_PATH="${WORK}/ghostty-bin:" run_setup "${home}" || return 1
    before="$(cat "${home}/.config/ghostty/config")"
    [[ "${before}" == *"config-file = ~/.dotfiles/ghostty.conf"*"theme = mine" ]] || return 1
    STUB_PATH="${WORK}/ghostty-bin:" run_setup "${home}"
    [[ "$(cat "${home}/.config/ghostty/config")" == "${before}" ]]
}
check "Ghostty stub is added once and keeps the local config" ghostty_stub_keeps_local_config

# --- Emacs ---
emacs_loads() {
    local home
    home="$(new_home emacs)"
    run_setup "${home}" || return 1
    in_home "${home}" emacs --batch -l "${home}/.emacs" --eval \
        '(unless (and (featurep (quote google-c-style)) (custom-theme-enabled-p (quote tango-dark))) (kill-emacs 1))' 2>"${WORK}/emacs.log" \
        || { cat "${WORK}/emacs.log"; return 1; }
}
if command -v emacs >/dev/null 2>&1; then
    check "emacs config loads" emacs_loads
else
    echo "skip  emacs config loads (emacs not installed)"
fi

echo
echo "${FAILURES} failure(s)"
[[ "${FAILURES}" -eq 0 ]]
