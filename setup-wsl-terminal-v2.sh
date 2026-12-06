#!/usr/bin/env bash
# Ubuntu/Debian terminal installer for native Linux and WSL.
# Run as your normal Linux user: bash setup-wsl-terminal-v2.sh [--chsh]
set -Eeuo pipefail
# Show the exact failing command and line, rather than silently stopping.
trap 'rc=$?; printf "\nERROR (exit %s) at line %s: %s\n" "$rc" "$LINENO" "$BASH_COMMAND" >&2; exit "$rc"' ERR

change_shell=0
for arg in "$@"; do
    case "$arg" in
        --chsh) change_shell=1 ;;
        -h|--help)
            printf '%s\n' 'Usage: bash setup-wsl-terminal-v2.sh [--chsh]' \
                '  --chsh         Set Zsh as your default login shell.' \
                'Existing changed configuration files are backed up before replacement.'
            exit 0 ;;
        *) printf 'Unknown option: %s\n' "$arg" >&2; exit 2 ;;
    esac
done

if (( EUID == 0 )); then
    echo 'Run this as your normal Linux user, not with sudo.' >&2
    exit 1
fi
if ! command -v apt-get >/dev/null; then
    echo 'This installer requires an Ubuntu/Debian-based distribution (apt-get).' >&2
    exit 1
fi
if ! command -v sudo >/dev/null; then
    echo 'sudo is missing. Install it as root and grant your Linux user sudo access first.' >&2
    exit 1
fi
if [[ -n ${ZDOTDIR:-} && $ZDOTDIR != "$HOME" ]]; then
    echo 'Nonstandard ZDOTDIR detected; this script expects ~/.zshrc.' >&2
    exit 1
fi
if [[ -n ${ZSH:-} && $ZSH != "$HOME/.oh-my-zsh" ]] || \
   [[ -n ${ZSH_CUSTOM:-} && $ZSH_CUSTOM != "$HOME/.oh-my-zsh/custom" ]]; then
    echo 'Nonstandard Oh My Zsh directory detected; adapt the script before running.' >&2
    exit 1
fi

stamp=$(date +%Y%m%d-%H%M%S)-$$
backup_dir="$HOME/.local/state/wsl-terminal-backups/$stamp"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT

# Do not update existing Git repositories or discard local changes.
clone_once() {
    local url=$1 dest=$2
    if [[ -e $dest || -L $dest ]]; then
        if [[ ! -e $dest/.git ]]; then
            printf 'Existing path is not a Git checkout: %s\n' "$dest" >&2
            exit 1
        fi
        printf 'Already present: %s\n' "$dest"
    else
        mkdir -p "$(dirname "$dest")"
        git clone --depth 1 "$url" "$dest"
    fi
}

write_config() {
    local src=$1 dest=$2 backup
    if [[ -L $dest || ( -e $dest && ! -f $dest ) ]]; then
        printf 'Refusing to replace symlink or non-regular file: %s\n' "$dest" >&2
        exit 1
    fi
    if [[ -f $dest ]] && cmp -s "$src" "$dest"; then
        printf 'Unchanged: %s\n' "$dest"
        return
    fi
    if [[ -f $dest ]]; then
        backup="$backup_dir/${dest#"$HOME/"}"
        mkdir -p "$(dirname "$backup")"
        chmod 700 "$backup_dir"
        cp -p -- "$dest" "$backup"
        printf 'Backed up: %s\n' "$backup"
    fi
    mkdir -p "$(dirname "$dest")"
    install -m 600 "$src" "$dest"
    printf 'Installed: %s\n' "$dest"
}

printf '\n== Packages ==\n'
sudo -v
sudo apt-get update
sudo apt-get -o DPkg::Lock::Timeout=600 install -y tmux zsh git curl ca-certificates openssh-client

printf '\n== Oh My Zsh and plugins ==\n'
# Clone directly instead of running a remote installer that replaces .zshrc.
omz="$HOME/.oh-my-zsh"
custom="$omz/custom"
clone_once https://github.com/ohmyzsh/ohmyzsh.git "$omz"
clone_once https://github.com/zsh-users/zsh-autosuggestions.git "$custom/plugins/zsh-autosuggestions"
clone_once https://github.com/zsh-users/zsh-syntax-highlighting.git "$custom/plugins/zsh-syntax-highlighting"

cat > "$tmp/pygmalion-cyan.zsh-theme" <<'THEME'
# pygmalion-cyan: match tmux powerline/default/cyan
# 39 = main azure/cyan, 81 = light cyan, 75 = steel blue, 240 = grey
ZSH_THEME_GIT_PROMPT_PREFIX="%{${reset_color}%}%F{75}"
ZSH_THEME_GIT_PROMPT_SUFFIX="%{${reset_color}%} "
ZSH_THEME_GIT_PROMPT_DIRTY="%F{yellow}⚡%f"
ZSH_THEME_GIT_PROMPT_CLEAN=""

base_prompt="%{${reset_color}%}%F{39}%n%F{240}@%F{81}%m%F{240}:%F{39}%~%F{240}|%f"
post_prompt="%{${reset_color}%}%F{39}➜%f  "
# The terminal photo shows the arrow on its own line.
PROMPT="${base_prompt}\$(git_prompt_info)"$'\n'"${post_prompt}"
unset base_prompt post_prompt
THEME

cat > "$tmp/.zshrc" <<'ZSHRC'
# WSL terminal setup (Oh My Zsh)
export ZSH="$HOME/.oh-my-zsh"
ZSH_THEME="pygmalion-cyan"
# Keep syntax highlighting last in the plugin list.
plugins=(git zsh-autosuggestions zsh-syntax-highlighting)
# Do not let Oh My Zsh change the title automatically.
DISABLE_AUTO_TITLE="true"
source "$ZSH/oh-my-zsh.sh"

# Personal config
# Also expose user-installed tools such as Neovim.
export PATH="$HOME/.local/bin:$PATH"
export AUTO_TITLE_SCREENS="NO"

set-title() {
    printf '\e]0;%s\a' "$*"
}

# Use the normal SSH argument handling, and don't expose arguments in titles.
ssh() {
    local rc
    set-title ssh
    command ssh "$@"
    rc=$?
    set-title "$HOST"
    return "$rc"
}

alias e=emacs

# Optional personal overrides (not distributed by this installer).
[[ ! -r "$HOME/.zshrc.local" ]] || source "$HOME/.zshrc.local"

# Activate mise only if already installed. Never append to .zshrc from .zshrc.
if command -v mise >/dev/null 2>&1; then
    eval "$(mise activate zsh)"
    [[ ! -r "$HOME/.local/share/mise/completions.zsh" ]] || \
        source "$HOME/.local/share/mise/completions.zsh"
fi
ZSHRC

printf '\n== tmux and TPM plugins ==\n'
tpm_dir="$HOME/.tmux/plugins"
clone_once https://github.com/tmux-plugins/tpm.git "$tpm_dir/tpm"
# Preinstall the plugins directly. TPM will load/manage them on normal startup.
# No temporary tmux session, no changes to running sessions or resurrect saves.
clone_once https://github.com/christoomey/vim-tmux-navigator.git "$tpm_dir/vim-tmux-navigator"
clone_once https://github.com/jimeh/tmux-themepack.git "$tpm_dir/tmux-themepack"
clone_once https://github.com/tmux-plugins/tmux-resurrect.git "$tpm_dir/tmux-resurrect"
clone_once https://github.com/tmux-plugins/tmux-continuum.git "$tpm_dir/tmux-continuum"

cat > "$tmp/.tmux.conf" <<'TMUXCONF'
# Vi-style copy mode (v = select, y = copy, r = rectangle toggle)
set -g mode-keys vi
bind-key -T copy-mode-vi v send-keys -X begin-selection
bind-key -T copy-mode-vi y send-keys -X copy-selection
bind-key -T copy-mode-vi r send-keys -X rectangle-toggle
set -g @yank_action 'copy-pipe-no-clear'
set -g mouse on
set -g default-terminal 'screen-256color'
# Use Zsh in new tmux panes even if the WSL login shell is still Bash.
set -g default-shell /usr/bin/zsh

# Use the same TPM location even if an XDG config directory exists.
set-environment -g TMUX_PLUGIN_MANAGER_PATH "$HOME/.tmux/plugins/"
set -g @plugin 'tmux-plugins/tpm'
set -g @plugin 'christoomey/vim-tmux-navigator'
set -g @plugin 'jimeh/tmux-themepack'
set -g @plugin 'tmux-plugins/tmux-resurrect'
set -g @plugin 'tmux-plugins/tmux-continuum'

set -g @themepack 'powerline/default/cyan'
set -g @resurrect-capture-pane-contents 'on'
set -g @continuum-restore 'on'

# Keep TPM initialization at the very bottom.
run '~/.tmux/plugins/tpm/tpm'
TMUXCONF

printf '\n== Validate and install configuration ==\n'
zsh -n "$tmp/.zshrc"
zsh -n "$tmp/pygmalion-cyan.zsh-theme"
write_config "$tmp/pygmalion-cyan.zsh-theme" "$custom/themes/pygmalion-cyan.zsh-theme"
write_config "$tmp/.zshrc" "$HOME/.zshrc"
write_config "$tmp/.tmux.conf" "$HOME/.tmux.conf"

# Generate mise completions once, not on every shell startup (if mise exists).
if [[ -x "$HOME/.local/bin/mise" ]]; then
    export PATH="$HOME/.local/bin:$PATH"
fi
if command -v mise >/dev/null && [[ ! -e "$HOME/.local/share/mise/completions.zsh" ]]; then
    if mise completion zsh > "$tmp/mise-completions.zsh" && [[ -s "$tmp/mise-completions.zsh" ]]; then
        write_config "$tmp/mise-completions.zsh" "$HOME/.local/share/mise/completions.zsh"
    else
        echo 'Warning: mise completions could not be generated; continuing.' >&2
    fi
fi

if (( change_shell )); then
    zsh_path=$(command -v zsh)
    if ! grep -Fxq "$zsh_path" /etc/shells && grep -Fxq /bin/zsh /etc/shells; then
        zsh_path=/bin/zsh
    fi
    if ! grep -Fxq "$zsh_path" /etc/shells; then
        echo "Warning: Zsh path is not in /etc/shells: $zsh_path. Use exec zsh for now." >&2
    elif [[ $(getent passwd "$(id -un)" | cut -d: -f7) != "$zsh_path" ]]; then
        if ! chsh -s "$zsh_path"; then
            echo 'Warning: chsh failed, but installation is complete. Use exec zsh.' >&2
            echo "To change the login shell later: sudo chsh -s $zsh_path $(id -un)" >&2
        fi
    fi
fi

printf '\n== Done ==\n'
tmux -V
zsh --version
if [[ -d $backup_dir ]]; then
    printf 'Original config backups: %s\n' "$backup_dir"
fi
cat <<'NEXT'
Start Zsh:                  exec zsh
Start tmux:                 tmux new -s dev
Reload a running tmux:      tmux source-file ~/.tmux.conf
Install/update plugins:     Ctrl-b then I / Ctrl-b then U (capital letters)
Save first real session:    Ctrl-b then Ctrl-s
Restore saved session:      Ctrl-b then Ctrl-r
Check Zsh plugins:          zsh -ic 'echo $ZSH_THEME; typeset -f _zsh_autosuggest_start >/dev/null && echo autosuggest OK'

Use a Powerline-capable or Nerd Font in your terminal (install on Windows for WSL).
The first tmux launch may report no resurrect save yet; save your real session.
Existing tmux sessions and resurrect saves were left untouched.
If --chsh succeeded, reopen your terminal to use Zsh as the login shell.
NEXT
