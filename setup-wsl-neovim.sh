#!/usr/bin/env bash
# Install the personal Neovim setup on native Ubuntu/Debian or WSL.
# Run as your normal Linux user: bash setup-wsl-neovim.sh [--no-sync]
set -Eeuo pipefail
sync=1
config_only=0
for arg in "$@"; do
  case "$arg" in
    --no-sync) sync=0 ;;
    --config-only) config_only=1; sync=0 ;;
    -h|--help) cat <<'HELP'
Usage: bash setup-wsl-neovim.sh [--no-sync | --config-only]
  --no-sync      Install tools and write config; download plugins on first launch.
  --config-only  Only write config (requires compatible tools already installed).
Existing conflicting configuration files are backed up before replacement.
The script does not install language servers or change your default shell.
HELP
      exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done
if (( EUID == 0 )); then echo 'Run as your regular Linux user, not sudo.' >&2; exit 1; fi
if [[ -n ${NVIM_APPNAME:-} && ${NVIM_APPNAME} != nvim ]]; then
  echo 'Unset NVIM_APPNAME before installing the standard nvim configuration.' >&2; exit 1
fi
version=0.12.4
cli_version=0.27.2
config="${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
backup="${XDG_STATE_HOME:-$HOME/.local/state}/wsl-neovim-backups/$(date +%Y%m%d-%H%M%S)-$$"
bin="$HOME/.local/bin"
opt="$HOME/.local/opt"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
trap 'echo "Installation stopped at line $LINENO. Existing config backups, if any: $backup" >&2' ERR
export PATH="$bin:$PATH"

if (( ! config_only )); then
  command -v apt-get >/dev/null || { echo 'Ubuntu/Debian (apt-get) required.' >&2; exit 1; }
  case "$(uname -m)" in
    x86_64) arch=x86_64; tsarch=x64; tshash=b4233ecc4f0e648d6d8ccc4bac96c00c712ca1a5eb1e0ca7197d29b750bffa6d ;;
    aarch64|arm64) arch=arm64; tsarch=arm64; tshash=4598875d129dfef384b3d78da329b766f151c2f827404fb5f3363a135935d0d3 ;;
    *) echo 'Supported architectures: x86_64 and arm64.' >&2; exit 1 ;;
  esac
  sudo apt-get update
  sudo apt-get -o DPkg::Lock::Timeout=600 install -y git curl ca-certificates tar gzip unzip build-essential ripgrep fd-find python3 python3-venv
  if ! grep -qi microsoft /proc/sys/kernel/osrelease; then
    sudo apt-get -o DPkg::Lock::Timeout=600 install -y xclip wl-clipboard
  fi
  mkdir -p "$bin" "$opt"
  nvimdir="$opt/nvim-$version-$arch"
  tsdir="$opt/tree-sitter-$cli_version-$tsarch"
  # Avoid replacing unrelated executables or symlinks (e.g. another manager).
  check_link() {
    local target=$1 link=$2
    if [[ -e $link || -L $link ]]; then
      if [[ ! -L $link || $(readlink "$link") != "$target" ]]; then
        echo "Refusing to replace $link; move it aside or use --config-only." >&2; exit 1
      fi
    fi
  }
  check_link "$nvimdir/bin/nvim" "$bin/nvim"
  check_link "$tsdir/tree-sitter" "$bin/tree-sitter"
  if [[ ! -x $nvimdir/bin/nvim ]]; then
    [[ ! -e $nvimdir && ! -L $nvimdir ]] || { echo "Incomplete installation at $nvimdir; move it aside." >&2; exit 1; }
    curl -fL --retry 3 "https://github.com/neovim/neovim/releases/download/v$version/nvim-linux-$arch.tar.gz" -o "$tmp/nvim.tar.gz"
    tar -xzf "$tmp/nvim.tar.gz" -C "$tmp"
    "$tmp/nvim-linux-$arch/bin/nvim" --version >/dev/null
    mv "$tmp/nvim-linux-$arch" "$nvimdir"
  fi
  if [[ ! -x $tsdir/tree-sitter ]]; then
    [[ ! -e $tsdir && ! -L $tsdir ]] || { echo "Incomplete installation at $tsdir; move it aside." >&2; exit 1; }
    curl -fL --retry 3 "https://github.com/tree-sitter/tree-sitter/releases/download/v$cli_version/tree-sitter-cli-linux-$tsarch.zip" -o "$tmp/tree-sitter.zip"
    printf '%s  %s\n' "$tshash" "$tmp/tree-sitter.zip" | sha256sum -c -
    unzip -q "$tmp/tree-sitter.zip" -d "$tmp/ts"
    ts_exe=$(find "$tmp/ts" -type f -name tree-sitter -print -quit)
    [[ -n $ts_exe ]] || { echo 'Tree-sitter executable not found in archive.' >&2; exit 1; }
    mkdir -p "$tsdir"
    install -m 755 "$ts_exe" "$tsdir/tree-sitter"
  fi
  [[ -L $bin/nvim ]] || ln -s "$nvimdir/bin/nvim" "$bin/nvim"
  [[ -L $bin/tree-sitter ]] || ln -s "$tsdir/tree-sitter" "$bin/tree-sitter"
  "$bin/nvim" --version | sed -n '1p'
  "$bin/tree-sitter" --version
  # Ubuntu names fd 'fdfind'; Telescope supports it, but expose fd if not present.
  if ! command -v fd >/dev/null && [[ ! -e $bin/fd && ! -L $bin/fd ]]; then
    ln -s "$(command -v fdfind)" "$bin/fd"
  fi
fi

mkdir -p "$tmp/config/lua/config" "$tmp/config/lua/plugins"
cat > "$tmp/config/init.lua" <<'LUA'
-- Neovim entry point. Set the leader before loading plugins.
vim.g.mapleader = " "
vim.g.maplocalleader = " "
-- WSL: make user-installed executables available even in a non-login shell.
vim.env.PATH = vim.fn.expand("~/.local/bin") .. ":" .. vim.env.PATH
require("config.options")
require("config.keymaps")
require("config.lazy")
LUA
cat > "$tmp/config/lua/config/options.lua" <<'LUA'
local opt = vim.opt
-- Line numbers
opt.number = true
opt.relativenumber = true
-- Indentation
opt.tabstop = 4
opt.shiftwidth = 4
opt.expandtab = true
opt.smartindent = true
opt.autoindent = true
-- Search
opt.ignorecase = true
opt.smartcase = true
opt.hlsearch = true
opt.incsearch = true
-- Appearance
opt.termguicolors = true
opt.signcolumn = "yes"
opt.cursorline = true
opt.wrap = false
opt.scrolloff = 8
opt.colorcolumn = "80"
-- Editing
opt.mouse = "a"
-- WSL addition: native Windows clipboard, when Windows interop is available.
if vim.fn.has("wsl") == 1 and vim.fn.executable("clip.exe") == 1
    and vim.fn.executable("powershell.exe") == 1 then
    local paste = {"powershell.exe", "-NoLogo", "-NoProfile", "-NonInteractive", "-Command",
        '[Console]::Out.Write((Get-Clipboard -Raw).ToString().Replace("`r", ""))'}
    vim.g.clipboard = {
        name = "WSL Windows clipboard",
        copy = { ["+"] = {"clip.exe"}, ["*"] = {"clip.exe"} },
        paste = { ["+"] = paste, ["*"] = paste },
        cache_enabled = 0,
    }
end
opt.clipboard = "unnamedplus"
opt.undofile = true
opt.swapfile = false
opt.updatetime = 250
opt.timeoutlen = 400
-- Splits
opt.splitright = true
opt.splitbelow = true
-- Completion
opt.completeopt = "menuone,noselect"
opt.showmode = false
LUA
cat > "$tmp/config/lua/config/keymaps.lua" <<'LUA'
local map = vim.keymap.set
map("n", "<leader>nh", ":nohlsearch<CR>", { desc = "Clear search highlight" })
-- Window navigation (also overridden by vim-tmux-navigator when inside tmux).
map("n", "<C-h>", "<C-w>h", { desc = "Move to left split" })
map("n", "<C-j>", "<C-w>j", { desc = "Move to lower split" })
map("n", "<C-k>", "<C-w>k", { desc = "Move to upper split" })
map("n", "<C-l>", "<C-w>l", { desc = "Move to right split" })
map("n", "<leader>sv", "<C-w>v", { desc = "Split window vertically" })
map("n", "<leader>sh", "<C-w>s", { desc = "Split window horizontally" })
map("n", "<leader>sx", ":close<CR>", { desc = "Close current split" })
-- Buffers
map("n", "<S-l>", ":bnext<CR>", { desc = "Next buffer" })
map("n", "<S-h>", ":bprevious<CR>", { desc = "Previous buffer" })
map("n", "<leader>bd", ":bdelete<CR>", { desc = "Delete (close) buffer" })
-- Move selections and keep them selected after indenting.
map("v", "J", ":m '>+1<CR>gv=gv", { desc = "Move selection down" })
map("v", "K", ":m '<-2<CR>gv=gv", { desc = "Move selection up" })
map("v", "<", "<gv", { desc = "Indent left and reselect" })
map("v", ">", ">gv", { desc = "Indent right and reselect" })
map("n", "<leader>w", ":write<CR>", { desc = "Save file" })
map("n", "<leader>q", ":quit<CR>", { desc = "Quit window" })
map("i", "jk", "<Esc>", { desc = "Exit insert mode" })
LUA
cat > "$tmp/config/lua/config/lazy.lua" <<'LUA'
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
    local output = vim.fn.system({ "git", "clone", "--filter=blob:none",
        "https://github.com/folke/lazy.nvim.git", "--branch=stable", lazypath })
    if vim.v.shell_error ~= 0 then error("lazy.nvim clone failed: " .. output) end
end
vim.opt.rtp:prepend(lazypath)
require("lazy").setup({ { import = "plugins" } }, {
    checker = { enabled = true, notify = false },
    change_detection = { notify = false },
})
LUA
cat > "$tmp/config/lua/plugins/init.lua" <<'LUA'
return {
    -- 1. Colorscheme
    {
        "folke/tokyonight.nvim", lazy = false, priority = 1000,
        config = function()
            require("tokyonight").setup({ style = "night" })
            vim.cmd.colorscheme("tokyonight")
        end,
    },
    -- 2. Keybinding hints
    { "folke/which-key.nvim", event = "VeryLazy", opts = {} },
    -- 3. Fuzzy finder
    {
        "nvim-telescope/telescope.nvim", branch = "0.1.x",
        dependencies = {
            "nvim-lua/plenary.nvim", "nvim-tree/nvim-web-devicons",
            { "nvim-telescope/telescope-fzf-native.nvim", build = "make" },
        },
        config = function()
            local telescope = require("telescope")
            telescope.setup({})
            pcall(telescope.load_extension, "fzf")
            local b = require("telescope.builtin")
            local map = vim.keymap.set
            map("n", "<leader>ff", b.find_files, { desc = "Find files" })
            map("n", "<leader>fg", b.live_grep, { desc = "Grep in project" })
            map("n", "<leader>fb", b.buffers, { desc = "Find open buffers" })
            map("n", "<leader>fh", b.help_tags, { desc = "Search help docs" })
            map("n", "<leader>fr", b.oldfiles, { desc = "Recent files" })
        end,
    },
    -- 4. File explorer
    {
        "nvim-tree/nvim-tree.lua", dependencies = { "nvim-tree/nvim-web-devicons" },
        config = function()
            require("nvim-tree").setup({})
            vim.keymap.set("n", "<leader>e", ":NvimTreeToggle<CR>", { desc = "Toggle file explorer" })
        end,
    },
    -- 5. Statusline
    { "nvim-lualine/lualine.nvim", dependencies = { "nvim-tree/nvim-web-devicons" },
        opts = { options = { theme = "tokyonight" } } },
    -- 6. Treesitter: the screenshot used the legacy master API.
    -- This implementation uses the current main API for Nvim 0.12 instead.
    {
        "nvim-treesitter/nvim-treesitter", branch = "main", lazy = false, build = ":TSUpdate",
        config = function()
            local ts = require("nvim-treesitter")
            ts.setup({})
            -- Automatically install supported parsers on opening a new filetype.
            -- Re-enable highlighting in the buffer after asynchronous install.
            local installing = {}
            local function attach(buf, lang)
                if not vim.api.nvim_buf_is_valid(buf) or not vim.api.nvim_buf_is_loaded(buf) then return end
                if vim.treesitter.language.get_lang(vim.bo[buf].filetype) ~= lang then return end
                local ok = pcall(vim.treesitter.start, buf, lang)
                if ok then
                    local qok, query = pcall(vim.treesitter.query.get, lang, "indents")
                    if qok and query then
                        vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
                    end
                end
            end
            vim.api.nvim_create_autocmd("FileType", {
                group = vim.api.nvim_create_augroup("PhotoTreesitter", { clear = true }),
                callback = function(ev)
                    local lang = vim.treesitter.language.get_lang(ev.match)
                    if not lang then return end
                    local loaded_ok, loaded = pcall(vim.treesitter.language.add, lang)
                    if loaded_ok and loaded then
                        attach(ev.buf, lang)
                        return
                    end
                    if not vim.tbl_contains(ts.get_available(), lang) then return end
                    if installing[lang] then table.insert(installing[lang], ev.buf); return end
                    installing[lang] = { ev.buf }
                    vim.schedule(function()
                        local ok, err = pcall(function() ts.install({ lang }):wait(300000) end)
                        local buffers = installing[lang] or {}
                        installing[lang] = nil
                        if not ok then vim.notify(tostring(err), vim.log.levels.WARN); return end
                        for _, buf in ipairs(buffers) do attach(buf, lang) end
                    end)
                end,
            })
        end,
    },
    -- 7. Git signs, inline blame and hunk actions
    {
        "lewis6991/gitsigns.nvim", event = "VeryLazy",
        opts = {
            current_line_blame = true,
            current_line_blame_opts = { virt_text = true, virt_text_pos = "eol", delay = 300, ignore_whitespace = false },
            current_line_blame_formatter = " <author>, <author_time:%R> · <summary>",
            on_attach = function(bufnr)
                local gs = require("gitsigns")
                local function map(mode, lhs, rhs, desc)
                    vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
                end
                map("n", "]c", function() gs.nav_hunk("next") end, "Next git hunk")
                map("n", "[c", function() gs.nav_hunk("prev") end, "Previous git hunk")
                map("n", "<leader>hp", gs.preview_hunk, "Preview hunk diff")
                map("n", "<leader>hs", gs.stage_hunk, "Stage/unstage hunk")
                map("n", "<leader>hr", gs.reset_hunk, "Reset hunk")
                map("n", "<leader>hd", gs.diffthis, "Diff this file")
                map("n", "<leader>hb", function() gs.blame_line({ full = true }) end, "Blame current line")
                map("n", "<leader>hB", gs.blame, "Blame whole file")
                map("n", "<leader>tb", gs.toggle_current_line_blame, "Toggle inline blame")
            end,
        },
    },
    -- 7b. Diffview: file and repository history
    {
        "sindrets/diffview.nvim", dependencies = { "nvim-lua/plenary.nvim" },
        cmd = { "DiffviewOpen", "DiffviewClose", "DiffviewFileHistory", "DiffviewToggleFiles" },
        keys = {
            { "<leader>gd", "<cmd>DiffviewOpen<CR>", desc = "Git: review working changes" },
            { "<leader>gh", "<cmd>DiffviewFileHistory %<CR>", desc = "Git: history of this file" },
            { "<leader>gH", "<cmd>DiffviewFileHistory<CR>", desc = "Git: repository history" },
            { "<leader>gq", "<cmd>DiffviewClose<CR>", desc = "Git: close diffview" },
        }, opts = {},
    },
    -- 8. Automatically close brackets and quotes
    { "windwp/nvim-autopairs", event = "InsertEnter", opts = {} },
    -- 9. Comments (gcc/gc)
    { "numToStr/Comment.nvim", event = "VeryLazy", opts = {} },
    -- 10. LSP: Mason installs servers only when requested.
    {
        "neovim/nvim-lspconfig",
        dependencies = {
            { "mason-org/mason.nvim", opts = {} },
            "mason-org/mason-lspconfig.nvim", "hrsh7th/cmp-nvim-lsp",
        },
        config = function()
            -- Register mappings before Mason enables installed servers.
            vim.api.nvim_create_autocmd("LspAttach", {
                group = vim.api.nvim_create_augroup("PhotoLspMappings", { clear = true }),
                callback = function(event)
                    local o = { buffer = event.buf }
                    local map = vim.keymap.set
                    map("n", "gd", vim.lsp.buf.definition, vim.tbl_extend("force", o, { desc = "Go to definition" }))
                    map("n", "K", vim.lsp.buf.hover, vim.tbl_extend("force", o, { desc = "Hover docs" }))
                    map("n", "<leader>rn", vim.lsp.buf.rename, vim.tbl_extend("force", o, { desc = "Rename symbol" }))
                    map("n", "<leader>ca", vim.lsp.buf.code_action, vim.tbl_extend("force", o, { desc = "Code action" }))
                    map("n", "<leader>fd", vim.diagnostic.open_float, vim.tbl_extend("force", o, { desc = "Show diagnostic" }))
                end,
            })
            -- Advertise completion support to servers before they attach.
            vim.lsp.config("*", { capabilities = require("cmp_nvim_lsp").default_capabilities() })
            require("mason-lspconfig").setup({ ensure_installed = {}, automatic_enable = true })
        end,
    },
    -- 11. Completion popup
    {
        "hrsh7th/nvim-cmp", event = "InsertEnter",
        dependencies = { "hrsh7th/cmp-nvim-lsp", "hrsh7th/cmp-buffer", "hrsh7th/cmp-path", "L3MON4D3/LuaSnip", "saadparwaiz1/cmp_luasnip" },
        config = function()
            local cmp = require("cmp")
            local luasnip = require("luasnip")
            cmp.setup({
                snippet = { expand = function(args) luasnip.lsp_expand(args.body) end },
                mapping = cmp.mapping.preset.insert({
                    ["<C-Space>"] = cmp.mapping.complete(),
                    ["<CR>"] = cmp.mapping.confirm({ select = true }),
                    ["<Tab>"] = cmp.mapping.select_next_item(),
                    ["<S-Tab>"] = cmp.mapping.select_prev_item(),
                }),
                sources = cmp.config.sources({
                    { name = "nvim_lsp" }, { name = "luasnip" }, { name = "buffer" }, { name = "path" },
                }),
            })
        end,
    },
    -- WSL addition: make Ctrl+h/j/k/l cross Neovim/tmux boundaries.
    { "christoomey/vim-tmux-navigator", lazy = false, enabled = function() return vim.env.TMUX ~= nil end },
}
LUA

cat > "$tmp/config/lua/plugins/markview.lua" <<'LUA'
return {
    "OXY2DEV/markview.nvim",
    lazy = false,
    priority = 49,
    dependencies = { "nvim-tree/nvim-web-devicons" },
    opts = { preview = { icon_provider = "devicons" } },
    keys = {
        { "<leader>mp", "<cmd>Markview Toggle<CR>", desc = "Toggle Markdown preview" },
        { "<leader>ms", "<cmd>Markview splitToggle<CR>", desc = "Markdown split preview" },
        { "<leader>mh", "<cmd>Markview HybridToggle<CR>", desc = "Toggle Markdown hybrid mode" },
    },
}
LUA
cat > "$tmp/config/lua/plugins/markdown-preview.lua" <<'LUA'
return {
    "sammaji/markdown-preview.nvim",
    cmd = { "MarkdownPreview", "MarkdownPreviewStop", "MarkdownPreviewToggle" },
    ft = { "markdown" },
    opts = { theme = "dark", auto_close = false },
    keys = {
        { "<leader>mb", "<cmd>MarkdownPreviewToggle<CR>", ft = "markdown", desc = "Markdown browser preview" },
    },
}
LUA

# Keep unrelated files and lazy-lock.json. Back up each changed config file.
# Avoid modifying a symlinked configuration tree or files.
for dir in "$config" "$config/lua" "$config/lua/config" "$config/lua/plugins"; do
  if [[ -L $dir || ( -e $dir && ! -d $dir ) ]]; then
    echo "Refusing to write through non-directory or symlink: $dir" >&2; exit 1
  fi
done
files=(init.lua lua/config/options.lua lua/config/keymaps.lua lua/config/lazy.lua lua/plugins/init.lua lua/plugins/markview.lua lua/plugins/markdown-preview.lua)
for rel in "${files[@]}"; do
  dest="$config/$rel"
  if [[ -L $dest || ( -e $dest && ! -f $dest ) ]]; then
    echo "Refusing to overwrite symlink or non-regular file: $dest" >&2; exit 1
  fi
done
for rel in "${files[@]}"; do
  dest="$config/$rel"
  if [[ -f $dest ]] && cmp -s "$tmp/config/$rel" "$dest"; then continue; fi
  if [[ -f $dest ]]; then
    mkdir -p "$backup/$(dirname "$rel")"
    chmod 700 "$backup"
    cp -p "$dest" "$backup/$rel"
  fi
  mkdir -p "$(dirname "$dest")"
  install -m 600 "$tmp/config/$rel" "$dest"
done
# A previous modular config may include additional plugin specs; don't delete them.
if [[ -n $(find "$config/lua/plugins" -type f -name '*.lua' ! -path "$config/lua/plugins/init.lua" ! -path "$config/lua/plugins/markview.lua" ! -path "$config/lua/plugins/markdown-preview.lua" -print -quit) ]]; then
  echo 'NOTE: Other plugin specs remain under lua/plugins and will also be loaded.' >&2
fi
if [[ -d $backup ]]; then echo "Backups: $backup"; fi
if (( sync )); then
  # Lazy install is blocking with !; retain existing lockfile, don't force updates.
  if [[ -f $config/lazy-lock.json ]] && grep -Eq '"nvim-treesitter"[[:space:]]*:[[:space:]]*\{[^}]*"branch"[[:space:]]*:[[:space:]]*"master"' "$config/lazy-lock.json"; then
    echo "Existing Treesitter lock uses master; run :Lazy update nvim-treesitter to migrate to main, then rerun this installer." >&2
    exit 1
  fi
  # Install the required parser languages explicitly, and verify they load.
  nvim --headless '+Lazy! install' +qa
  nvim --headless '+lua local ok, err = pcall(function() require("nvim-treesitter").install({"lua", "vim", "vimdoc", "bash", "python", "json", "markdown", "markdown_inline", "html", "latex", "yaml"}):wait(300000); for _, lang in ipairs({"lua", "vim", "vimdoc", "bash", "python", "json", "markdown", "markdown_inline", "html", "latex", "yaml"}) do assert(vim.treesitter.language.add(lang), "Missing parser: " .. lang) end end); if not ok then io.stderr:write(tostring(err) .. "\n"); vim.cmd("cquit") end' +qa
fi
printf '\nNeovim configuration: %s\n' "$config"
echo 'Ensure ~/.local/bin precedes other Neovim installs in PATH:'
echo '  export PATH="$HOME/.local/bin:$PATH"'
echo '  nvim --version'
echo '  nvim'
echo 'Inside Neovim: :Lazy, :checkhealth, :Mason (install language servers as needed).'
