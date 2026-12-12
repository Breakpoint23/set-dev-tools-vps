# set-dev-tools-vps

Portable dotfiles and one-command installer to replicate your local **tmux + Neovim** setup on any Linux VPS.

## What's Included

- **Neovim** (`config/nvim/`): Kickstart.nvim setup with:
  - `oil.nvim` (`-` to open parent directory, hidden files visible)
  - `tokyonight-night` with transparent background
  - `telescope.nvim`, `blink.cmp`, `nvim-treesitter`, `mason.nvim`, `conform.nvim` (`stylua`, `isort`/`black`), `gitsigns`, `neo-tree`, `nvim-dap`, `nvim-lint`, `nvim-autopairs`, `indent-blankline`, `mini.nvim`, `which-key`
  - Pinned plugin versions via `lazy-lock.json`
- **Tmux** (`config/tmux/tmux.conf`):
  - `set -g mouse on` (matching your local config)
  - 24-bit truecolor (`tmux-256color` + `Tc` overrides) so transparent TokyoNight blends cleanly into your local Alacritty window
  - Low `escape-time`, `focus-events`, 10,000-line scrollback, and OSC 52 clipboard passthrough over SSH
- **Starship** (`config/starship/starship.toml`, optional via `--with-starship`)
- **Alacritty** (`config/alacritty/alacritty.toml`, optional via `--with-alacritty`, desktop Linux only)

## Quick Start on a VPS

```bash
git clone <your-repo-url> ~/set-dev-tools-vps
cd ~/set-dev-tools-vps
./install.sh
source ~/.bashrc
```

Want your local Starship prompt on the VPS too?

```bash
./install.sh --with-starship
```

### Installer Options

| Flag | Description |
| --- | --- |
| `--skip-packages` | Skip OS package installation (`apt`/`dnf`/`yum`/`pacman`/`apk`/`zypper`) |
| `--skip-nvim-install` | Skip downloading the latest stable Neovim binary |
| `--force-nvim` | Reinstall the latest stable Neovim even if `>= 0.11` is installed |
| `--skip-plugins` | Skip headless `:Lazy! restore` plugin installation |
| `--with-starship` | Also install Starship and link `starship.toml` |
| `--with-alacritty` | Also link `alacritty.toml` (desktop/GUI Linux only) |
| `--copy` | Copy config files instead of symlinking them |

By default, configs are **symlinked** (existing files are backed up with a `.bak.<timestamp>` suffix), so running `git pull` in this repo updates your VPS configs automatically.

> **Why `install.sh` downloads Neovim directly:** Distro repositories (like Ubuntu/Debian `apt`) often ship Neovim 0.6–0.9, while this config requires Neovim `>= 0.11` (e.g., `vim.hl.on_yank()`). The script installs the official stable Linux tarball (`x86_64` or `arm64`) into `~/.local/nvim`.

## Can You Run Alacritty on a VPS?

**No — and you don't need to.**

Alacritty is a **GPU-accelerated (OpenGL) GUI terminal emulator**, so it runs on your **local machine** where your display and GPU live. A typical headless VPS has no display server or GPU.

When you SSH into your VPS **from your local Alacritty**, Alacritty is already rendering your remote session locally — so you automatically keep:
- Catppuccin Mocha colors, 0.90 opacity, blur, and padding
- JetBrainsMono font
- `Ctrl+Shift+C/V/K/N` keybindings
- `TERM=xterm-256color` (already configured in your local `alacritty.toml`, which avoids missing-terminfo errors on remote servers)

Because `config/tmux/tmux.conf` enables truecolor and OSC 52 clipboard passthrough, and Neovim uses a transparent background, `tmux` + `nvim` over SSH will look and feel just like local.

Your `config/alacritty/alacritty.toml` is still stored in this repo so you can reuse it on another desktop Linux machine with `./install.sh --with-alacritty`.
