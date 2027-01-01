#!/bin/bash

# Check that the native bash and zsh prompts show the same text as Oh My Posh, apart from git details:
# Oh My Posh counts each kind of change, where the native prompts only mark the branch with "*".
# Usage: bash tests/prompt_parity.sh   (needs oh-my-posh on PATH; set TEST_BASH to choose the bash)

# Single-quoted ${...} is code for the shell under test
# shellcheck disable=SC2016

set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TEST_BASH="${TEST_BASH:-/bin/bash}"
TEST_LOCALE=C.UTF-8
[[ "$(uname -s)" == "Darwin" ]] && TEST_LOCALE=en_US.UTF-8
FAILURES=0

command -v oh-my-posh >/dev/null 2>&1 || { echo "oh-my-posh not found" >&2; exit 1; }

# Resolved, because macOS's temporary directory is behind a symlink
WORK="$(cd "$(mktemp -d)" && pwd -P)"
trap 'rm -rf "${WORK}"' EXIT
ln -s "${REPO}" "${WORK}/.dotfiles"
mkdir -p "${WORK}/myproj/.venv"
printf 'home = /usr/bin\nversion = 3.12.0\n' > "${WORK}/myproj/.venv/pyvenv.cfg"

ENV=(env -i "HOME=${WORK}" "USER=$(id -un)" "PATH=${PATH}" TERM=xterm-256color "LC_ALL=${TEST_LOCALE}" DOTFILES_PROMPT=native DOTFILES_ICONS=0)

# Drop titles, colors, zero-width markers, blank lines and trailing spaces
plain() {
    local esc=$'\033' bel=$'\007'
    tr -d '\001\002\r' | sed -e "s/${esc}\][^${bel}]*${bel}//g" -e "s/${esc}\[[0-9;]*[a-zA-Z]//g" -e 's/[[:space:]]*$//' -e '/^$/d'
}

# Reduce Oh My Posh's git details to the native form: "(main ↑1 +1 ?2)" becomes "(main*)"
simplify_git() {
    sed -E -e 's/\((detached at |.* into )/(/' -e 's/ (↑|↓)[0-9]+//g' -e 's/( [?+~x-][0-9]+)+\)/*)/'
}

compare() {
    local name="${1}" code="${2}" omp bash_out zsh_out
    shift 2
    omp="$("${ENV[@]}" "$@" oh-my-posh print primary --shell plain --status "${code}" \
        --config "${REPO}/oh-my-posh-config.omp.json" 2>/dev/null | plain | simplify_git)"
    # Printing PS1 through a real interactive bash also works on bash 3.2, which lacks ${PS1@P}
    bash_out="$(printf '. ~/.dotfiles/.bash.custom\nPS2=; echo ==; (exit %s)\n' "${code}" \
        | "${ENV[@]}" "$@" "${TEST_BASH}" --norc --noprofile -i 2>&1 | plain \
        | sed -n '/^==$/,$p' | grep -A1 '^╭╴' | tail -2 | sed 's/\(^╰╴([0-9]*) >\).*/\1/')"
    zsh_out="$("${ENV[@]}" "$@" zsh -f -ic "source ~/.dotfiles/.zsh.custom
        _dotfiles_zsh_precmd; (exit ${code}); print -rP -- \"\${PROMPT}\"" </dev/null 2>/dev/null | plain)"

    if [[ -n "${omp}" && "${bash_out}" == "${omp}" && "${zsh_out}" == "${omp}" ]]; then
        echo "ok    ${name}: ${omp//$'\n'/ | }"
    else
        echo "FAIL  ${name}"
        printf '%s\n' "--- oh-my-posh" "${omp}" "--- bash" "${bash_out}" "--- zsh" "${zsh_out}"
        FAILURES=$((FAILURES + 1))
    fi
}

g() { git -c user.name=t -c user.email=t@example.com -c init.defaultBranch=main "$@"; }

cd "${WORK}" || exit 1
compare "outside a repo" 0
compare "failed command" 130
compare "python env" 0 VIRTUAL_ENV="${WORK}/myproj/.venv"

g init -q --bare origin.git
g init -q demo && cd demo || exit 1
g checkout -q -b main 2>/dev/null
compare "no commits yet" 0
for f in a b c d e; do echo "line ${f}" > "${f}"; done
g add . && g commit -qm one && g remote add origin ../origin.git && g push -qu origin main 2>/dev/null
compare "clean" 0

g commit -q --allow-empty -m two
compare "ahead" 0
g push -q 2>/dev/null && g reset -q --hard HEAD~1
compare "behind" 0
g commit -q --allow-empty -m three
compare "ahead and behind" 0

echo x >> a && g stash -q
compare "stash" 0
g stash drop -q

echo x >> a; g add a; echo y >> a
echo new > added; g add added
g rm -q b; rm c
g mv d renamed
echo u1 > u1; echo u2 > u2
compare "every kind of change" 1
g reset -q --hard && g clean -qfd

g checkout -q -b other && echo other > a && g commit -qam other
g checkout -q main && echo main > a && g commit -qam main
g merge other >/dev/null 2>&1
compare "merge conflict" 1
g merge --abort

mkdir -p sub/dir && cd sub/dir || exit 1
compare "subdirectory" 0
cd "${WORK}/demo" && g checkout -q -b 'feat/100%done'
compare "percent in branch" 0
g checkout -q --detach
compare "detached HEAD" 0

# Oh My Posh shows Nerd Font icons by default (python U+E73C, git U+F1D3)
icons="$("${ENV[@]}" DOTFILES_ICONS= VIRTUAL_ENV="${WORK}/myproj/.venv" oh-my-posh print primary --shell plain \
    --config "${REPO}/oh-my-posh-config.omp.json" 2>/dev/null | plain)"
if [[ "${icons}" == *"($(printf '\356\234\274') myproj)"* && "${icons}" == *"($(printf '\357\207\223') "* ]]; then
    echo "ok    icons are on by default"
else
    echo "FAIL  icons are on by default: ${icons}"
    FAILURES=$((FAILURES + 1))
fi

echo
echo "${FAILURES} failure(s)"
[[ "${FAILURES}" -eq 0 ]]
