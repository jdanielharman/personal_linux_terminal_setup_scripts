# Personal Linux terminal setup

Reusable Bash installers for Ubuntu (including 22.04) on native Linux and Windows Subsystem for Linux (WSL). They install the personal terminal and Neovim setup, without employer-specific configuration.

## Install

Run as your regular Linux user with sudo access; do not run the scripts themselves using sudo. Git and an internet connection are required to clone this repository.

```bash
sudo apt-get -o DPkg::Lock::Timeout=600 install -y git
git clone https://github.com/jdanielharman/personal_linux_terminal_setup_scripts.git
cd personal_linux_terminal_setup_scripts
bash setup-wsl-terminal-v2.sh --chsh
bash setup-wsl-neovim.sh
exec zsh
```

Then start a session with `tmux new -s dev` and launch `nvim`. If you already have the terminal setup, run only the Neovim installer. If needed, run `export PATH="$HOME/.local/bin:$PATH"` before launching Neovim. For a future update, review changes using `git pull` before rerunning the installers.

## What's installed

- **Terminal:** Zsh, Oh My Zsh, pygmalion-cyan theme, Git integration, autosuggestions, syntax highlighting, tmux, TPM, cyan Powerline theme, vim-tmux-navigator, resurrect and continuum.
- **Editor:** Neovim 0.12.4, Tree-sitter CLI, lazy.nvim, Tokyo Night, Telescope, NvimTree, Lualine, Gitsigns, Diffview, Mason, LSP and completion, Markview and a browser-based Markdown preview.
- **Clipboard:** Windows clipboard integration when WSL interop is available; xclip and wl-clipboard packages on native Linux. Native clipboard access needs a working graphical session.

Both installers back up changed configuration files, rather than merging them. Existing unrelated Neovim files are retained. Review any previous plugin specs to avoid conflicts. Personal Zsh overrides can be stored in `~/.zshrc.local`.

## Options

```bash
bash setup-wsl-terminal-v2.sh --help
bash setup-wsl-neovim.sh --help
bash setup-wsl-neovim.sh --no-sync
bash setup-wsl-neovim.sh --config-only
```

The terminal installer changes the login shell only with `--chsh`. Neovim's `--no-sync` defers plugin installation to startup; `--config-only` assumes compatible tools are already installed.

## Markdown and mathematics

Open a Markdown file in Neovim. Space is the leader key.

| Shortcut | Action |
| --- | --- |
| Space m p | Toggle Markview |
| Space m s | Markview split preview |
| Space m h | Markview hybrid mode |
| Space m b | Open/close live browser preview |

Markview renders headings, tables, checkboxes and basic mathematical notation in the terminal. Use the browser preview for fully typeset LaTeX (fractions, matrices, and aligned equations). Prefer `\\begin{aligned} ... \\end{aligned}` inside display math delimiters (`$$`).

Use `:Lazy`, `:checkhealth markview`, and `:checkhealth mkdp` to troubleshoot. If you previously installed a different Markdown renderer or preview fork, remove its plugin spec before using the new configuration. Browser preview requires a working browser/desktop or WSL browser integration.

Language servers are not automatically installed. Open `:Mason` to select the ones you need.

## Font setup

Use [JetBrainsMono Nerd Font Mono](https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip) to display Powerline separators and editor icons. Install the font in Windows when using Windows Terminal with WSL, or on the Linux desktop when running native Ubuntu. Select it in the terminal profile.

```bash
printf '\\ue0b0 \\ue0b1 \\ue0b2 \\ue0b3\\n'
```

## APT troubleshooting

The installers wait up to 600 seconds for the dpkg frontend lock. Ubuntu automatic updates can hold it longer. Inspect the owner and activity:

```bash
sudo fuser -v /var/lib/dpkg/lock-frontend /var/lib/dpkg/lock
sudo systemctl status apt-daily-upgrade.service --no-pager
sudo tail -n 30 /var/log/unattended-upgrades/unattended-upgrades.log
```

Let active updates finish and rerun the installer. Never delete lock files or force-kill dpkg. If you previously stopped the automatic update timers, re-enable them after installation.

A Chrome `NO_PUBKEY` warning is separate from the dpkg lock. Repair the affected repository using Google's [official Linux signing key](https://www.google.com/linuxrepositories/). A line beginning with `deb` belongs in an APT sources file, not in the shell. These scripts do not modify third-party repository settings or disable security updates.

## Verification

```bash
bash -n setup-wsl-terminal-v2.sh
bash -n setup-wsl-neovim.sh
zsh --version
tmux -V
nvim --version
```

These scripts are adapted for Ubuntu/WSL. The updated versions have not been end-to-end tested on every supported distribution, and plugins are not fully pinned. Review the scripts before running them; installations fetch upstream software from GitHub.
