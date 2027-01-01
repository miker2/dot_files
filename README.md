# dot_files

Cross-platform dotfiles and machine setup automation for:
- **macOS** (Apple Silicon & Intel)
- **Linux `x86_64`** (Ubuntu / Debian)
- **Linux `aarch64`**, including **NVIDIA Jetson** (JetPack / L4T)

## Quick Start

```bash
curl -fsSL -o /tmp/bootstrap.sh https://raw.githubusercontent.com/miker2/dot_files/refs/heads/main/bootstrap.sh
bash /tmp/bootstrap.sh
```

The repository is cloned to `~/.dotfiles` on all machines.

### Setup Flags

Pass any of these flags to `bootstrap.sh`, `setup/mac_setup.sh`, or `setup/linux_setup.sh`:

| Flag | Description |
| :--- | :--- |
| `--dotfiles-only` | Skip OS packages, Docker, Python, and Oh My Posh installs; only configure git and dotfile stubs |
| `--with-conda` | Also install Miniforge3 (`uv` is installed by default) |
| `--skip-docker` | Skip Docker installation on Linux |
| `--skip-omp` | Skip Oh My Posh installation (use pure native 2-line prompt) |
| `--branch <name>` | (`bootstrap.sh` only) Branch to clone/checkout (default: `main`) |

Examples:

```bash
# Dotfiles stubs only (fast config sync on an already-configured or work machine)
bash ~/.dotfiles/setup/mac_setup.sh --dotfiles-only
bash ~/.dotfiles/setup/linux_setup.sh --dotfiles-only

# Full setup including optional Miniforge3
bash /tmp/bootstrap.sh --with-conda
```

## How Sync & Local Overrides Work

Setup uses **idempotent source/include stubs** (`# >>> dotfiles >>>` ... `# <<< dotfiles <<<`) in your home directory files rather than overwriting them:

- `~/.bashrc` → minimal stub sourcing `~/.dotfiles/.bash.custom` (which also sources optional machine-local `~/.bash.custom` so distro `~/.bashrc` stays clean)
- `~/.bash_profile` → sources `~/.dotfiles/.bash_profile` (which loads `~/.profile` and `~/.bashrc`)
- `~/.zshrc` → minimal stub sourcing `~/.dotfiles/.zsh.custom` (which also sources optional machine-local `~/.zsh.custom` so `~/.zshrc` stays clean)
- `~/.gitconfig` → prepends `[include] path = ~/.dotfiles/.gitconfig`
- `~/.tmux.conf` → prepends `source-file ~/.dotfiles/.tmux.conf`
- `~/.inputrc` → prepends `$include ~/.dotfiles/.inputrc` (Up/Down history search in programs that use readline, such as `gdb` and `sqlite3`)
- `~/.config/ghostty/config` → prepends `config-file = ~/.dotfiles/ghostty.conf` (only where Ghostty is installed)
- `~/.emacs` (or your existing Emacs init file) → prepends `(load "~/.dotfiles/.emacs")`

This keeps machine-specific settings (work vs. personal git `[user]`/credential helpers, optional `~/.bash.custom` / `~/.zsh.custom`, `conda init`, `nvm`, `lmstudio`, local aliases) out of the repo so `~/.dotfiles` stays clean and easy to sync via `git pull`.

## Shell & Prompt

Both **bash** (default on Linux) and **zsh** (default on macOS) are supported with a shared [shell/common.sh](shell/common.sh) and matching 2-line `╭╴` / `╰╴` prompts:

- **Oh My Posh (default on full setup):** Full setup installs `oh-my-posh` (via Homebrew on macOS and `ohmyposh.dev/install.sh` into `~/.local/bin` on Linux `x86_64`/`aarch64`) and initializes it with `~/.dotfiles/oh-my-posh-config.omp.json`.
- **Icons:** the Oh My Posh prompt shows git and Python icons, which need a Nerd Font on the computer you're typing at (not on machines you SSH into). Full setup installs RobotoMono Nerd Font, except on 32-bit and Jetson devices. Ghostty uses it automatically; in other terminal apps, select it in the settings. If you see boxes instead of icons, set `export DOTFILES_ICONS=0` before the `# >>> dotfiles >>>` block. The native prompt never uses icons.
- **Ghostty:** full setup installs it on macOS and on Linux machines with a desktop, never on Jetson devices. To use another font, set `font-family` in `~/.config/ghostty/config`.
- **Pure native fallback:** If `oh-my-posh` is not installed (or `--skip-omp` is used), both bash and zsh automatically fall back to a matching zero-dependency native 2-line prompt showing active `uv`/venv and conda environments, `user@host`, path, git branch and clean/dirty state, and exit status. CI checks that it matches Oh My Posh apart from the git details.
- **Git state:** the branch is green when clean and magenta when there are changes. The native prompt marks changes with `*`; Oh My Posh shows details: `(main ↑1 ~2 ?1)` means 1 commit ahead (`↓` is behind), then staged changes in green and unstaged in red, where `+` is added, `~` modified, `-` deleted, `?` untracked and `x` conflicted. It also turns magenta when there are stashes.
- **Per-machine override:** Set `export DOTFILES_PROMPT=auto|omp|native|none` in `~/.bashrc` or `~/.zshrc` before the `# >>> dotfiles >>>` block (`none` skips dotfiles prompt setup completely).

## Python Scratchpad

With `uv` installed, these work from any directory with no setup. The first run downloads the packages; later runs use `uv`'s cache.

- `ipy` → IPython
- `jlab` → JupyterLab

Both include `numpy`, `pandas`, `plotly`, `polars`, `scikit-learn` and `scipy`. They don't see a project's own packages; for that, use `uv run --with ipython ipython` inside the project. To add a package for one session: `uvx --with <package> --with numpy ipython`.

### Migrating a Machine off Oh My Zsh / Powerlevel10k

1. Install Oh My Posh (`brew install oh-my-posh` on macOS) and run `bash ~/.dotfiles/setup/mac_setup.sh --dotfiles-only`.
2. Remove the `p10k-instant-prompt`, `oh-my-zsh.sh`, `powerlevel10k.zsh-theme`, and `~/.p10k.zsh` lines from local `~/.zshrc` (keep machine-specific blocks like `conda`, `nvm`, work exports).

## NVIDIA Jetson Notes

Jetson devices are automatically detected via `/etc/nv_tegra_release`, `/sys/module/tegra_fuse`, or `/proc/device-tree/compatible`:
- JetPack's preinstalled Docker and NVIDIA container runtime are preserved (upstream `docker-ce` is skipped).
- Unavailable apt packages on older JetPack Ubuntu releases are skipped gracefully instead of aborting setup.
- PyPI `torch` installs are skipped (use NVIDIA JetPack wheels or containers for CUDA support).
