# dot_files

Cross-platform dotfiles and machine setup automation for:
- **macOS** (Apple Silicon & Intel)
- **Linux `x86_64`** (Ubuntu / Debian)
- **Linux `aarch64`**, including **NVIDIA Jetson** (JetPack / L4T)

## Quick Start

```bash
curl -fsSL -o /tmp/bootstrap.sh https://raw.githubusercontent.com/miker2/dot_files/refs/heads/update-setup/bootstrap.sh
bash /tmp/bootstrap.sh
```

The repository is cloned to `~/.dotfiles` on all machines.

### Setup Flags

Pass any of these flags to `bootstrap.sh`, `setup/mac_setup.sh`, or `setup/linux_setup.sh`:

| Flag | Description |
| :--- | :--- |
| `--dotfiles-only` | Skip OS packages, Docker, and Python installs; only configure git and dotfile stubs |
| `--with-conda` | Also install Miniforge3 (`uv` is installed by default) |
| `--skip-docker` | Skip Docker installation on Linux |
| `--branch <name>` | (`bootstrap.sh` only) Branch to clone/checkout (default: `update-setup`) |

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

- `~/.bashrc` → sources `~/.dotfiles/.bashrc`
- `~/.bash_profile` → sources `~/.dotfiles/.bash_profile`
- `~/.zshrc` → sources `~/.dotfiles/.zshrc`
- `~/.gitconfig` → prepends `[include] path = ~/.dotfiles/.gitconfig`
- `~/.tmux.conf` → prepends `source-file ~/.dotfiles/.tmux.conf`

This keeps machine-specific settings (work vs. personal git `[user]`/credential helpers, `conda init`, `nvm`, `lmstudio`, local aliases) inside your local home files so `~/.dotfiles` stays clean and easy to sync via `git pull`.

## Shell & Prompt

Both **bash** (default on Linux) and **zsh** (default on macOS) are supported with a shared [shell/common.sh](shell/common.sh) and matching 2-line prompts:

- **Default:** Pure native 2-line `╭╴` / `╰╴` prompt (no extra binaries required) showing active `uv`/venv and conda environments, `user@host`, path, git branch + dirty state (`*` unstaged, `+` staged), and exit status (`√` / `✗<code>`).
- **Oh My Posh:** If `oh-my-posh` is installed, it automatically initializes with `~/.dotfiles/oh-my-posh-config.omp.json`. Override per machine by setting `export DOTFILES_PROMPT=native` (or `omp` / `auto`) in `~/.bashrc` or `~/.zshrc` before the dotfiles block.

## NVIDIA Jetson Notes

Jetson devices are automatically detected via `/etc/nv_tegra_release`, `/sys/module/tegra_fuse`, or `/proc/device-tree/compatible`:
- JetPack's preinstalled Docker and NVIDIA container runtime are preserved (upstream `docker-ce` is skipped).
- Unavailable apt packages on older JetPack Ubuntu releases are skipped gracefully instead of aborting setup.
- PyPI `torch` installs are skipped (use NVIDIA JetPack wheels or containers for CUDA support).
