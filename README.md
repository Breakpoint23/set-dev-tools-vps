# set-dev-tools-vps

Portable dotfiles and one-command installer to replicate your local **tmux + Neovim** setup on any Linux VPS, with Python/TypeScript/Go/Docker LSPs, Docker Engine, and readable inline Markdown rendering.

## What's Included

- **Neovim** (`config/nvim/`): Kickstart.nvim setup with:
  - **LSPs (auto-installed via Mason):** `pyright` (Python), `ts_ls` (TypeScript/JavaScript), `gopls` (Go), `dockerls` & `docker_compose_language_service` (Docker), `lua_ls` (Lua)
  - **Inline Markdown Rendering:** `render-markdown.nvim` renders headings, tables, code blocks, bullets, and checkboxes cleanly right inside Neovim (works over SSH/tmux with zero browser needed; toggle with `<Space>tm`), plus word-wrapping and guarded `markdownlint` so `.md` files never error if `markdownlint` isn't installed
  - **Treesitter parsers:** `python`, `typescript`, `tsx`, `javascript`, `go`, `gomod`, `dockerfile`, `yaml`, `json`, `markdown`, `markdown_inline`, `bash`, `lua`, `c`, `html`, `diff`
  - **File navigation & UI:** `oil.nvim` (`-` to open parent dir), `neo-tree`, `telescope.nvim`, `tokyonight-night` with transparent background, `blink.cmp`, `conform.nvim`, `gitsigns`, `nvim-dap`, `nvim-autopairs`, `indent-blankline`, `mini.nvim`, `which-key`
- **VPS Toolchains & Docker** (installed by `install.sh`):
  - Latest stable **Neovim** (`>= 0.11`)
  - **Node.js 22 LTS** + `npm` (required by Mason for `pyright`, `ts_ls`, and Docker LSPs)
  - **Go** (required for `gopls` and `delve`)
  - **Python 3** (`python3`, `pip`, `venv`)
  - **Docker Engine + Docker Compose plugin** (enables service and adds your user to the `docker` group)
- **Tmux** (`config/tmux/tmux.conf`):
  - `set -g mouse on` (matching your local config)
  - 24-bit truecolor (`tmux-256color` + `Tc` overrides) so transparent TokyoNight blends cleanly into your local Alacritty window
  - Low `escape-time`, `focus-events`, 10,000-line scrollback, and OSC 52 clipboard passthrough over SSH
- **Starship** (`config/starship/starship.toml`, optional via `--with-starship`)
- **Alacritty** (`config/alacritty/alacritty.toml`, optional via `--with-alacritty`, desktop Linux only)

## Quick Start on a VPS

```bash
git clone git@github.com:Breakpoint23/set-dev-tools-vps.git ~/set-dev-tools-vps
# Or over HTTPS:
# git clone https://github.com/Breakpoint23/set-dev-tools-vps.git ~/set-dev-tools-vps

cd ~/set-dev-tools-vps
./install.sh
source ~/.bashrc
newgrp docker   # or log out and back in so docker works without sudo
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
| `--skip-toolchains` | Skip installing Node.js (`>= 18`) and Go |
| `--skip-docker` | Skip installing Docker Engine + Compose plugin |
| `--skip-plugins` | Skip headless `:Lazy! restore` / `:Lazy! install` |
| `--with-starship` | Also install Starship and link `starship.toml` |
| `--with-alacritty` | Also link `alacritty.toml` (desktop/GUI Linux only) |
| `--copy` | Copy config files instead of symlinking them |

By default, configs are **symlinked** (existing files are backed up with a `.bak.<timestamp>` suffix), so running `git pull` in this repo updates your VPS configs automatically.

## Markdown Preview

Opening any `.md` file automatically enables:
- Inline rendered headings, rounded tables, bordered code blocks, bullets, and checkboxes via `render-markdown.nvim`
- Clean word wrapping (`wrap` + `linebreak`) and `conceallevel = 2`
- Automatic raw-syntax reveal on the current line / in Insert mode so editing stays natural
- Press `<Space>tm` anytime to toggle rendered preview on/off

## Can You Run Alacritty on a VPS?

**No — and you don't need to.**

Alacritty is a **GPU-accelerated (OpenGL) GUI terminal emulator**, so it runs on your **local machine** where your display and GPU live. A typical headless VPS has no display server or GPU.

When you SSH into your VPS **from your local Alacritty**, Alacritty is already rendering your remote session locally — so you automatically keep your Catppuccin Mocha colors, 0.90 opacity, blur, JetBrainsMono font, and `Ctrl+Shift` keybindings. Because `config/tmux/tmux.conf` enables truecolor and OSC 52 clipboard passthrough, and Neovim uses a transparent background, `tmux` + `nvim` over SSH will look and feel just like local.

Your `config/alacritty/alacritty.toml` is still stored in this repo so you can reuse it on another desktop Linux machine with `./install.sh --with-alacritty`.
