#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TIMESTAMP="$(date +%Y%m%d-%H%M%S)"
LOCAL_BIN="${HOME}/.local/bin"

SKIP_PACKAGES=0
SKIP_NVIM_INSTALL=0
FORCE_NVIM=0
SKIP_TOOLCHAINS=0
SKIP_DOCKER=0
SKIP_PLUGINS=0
WITH_STARSHIP=0
WITH_ALACRITTY=0
COPY_MODE=0

TMP_DIR=""
cleanup() {
  if [[ -n "${TMP_DIR}" && -d "${TMP_DIR}" ]]; then
    rm -rf "${TMP_DIR}"
  fi
}
trap cleanup EXIT

log()  { printf '\033[1;34m[setup]\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m[ok]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$*" >&2; }
err()  { printf '\033[1;31m[error]\033[0m %s\n' "$*" >&2; }

usage() {
  cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Install tmux + Neovim (Kickstart + Oil + transparent TokyoNight + Markdown preview),
LSP toolchains (Python, Node.js/TS, Go), and Docker on a Linux VPS.

Options:
  --skip-packages      Skip OS package manager installation
  --skip-nvim-install  Skip installing/upgrading the Neovim binary
  --force-nvim         Force reinstall of the latest stable Neovim binary
  --skip-toolchains    Skip installing/upgrading Node.js (>= 18) and Go toolchains
  --skip-docker        Skip installing Docker Engine + Compose plugin
  --skip-plugins       Skip headless Lazy.nvim plugin install/restore
  --with-starship      Also install Starship prompt and link starship.toml
  --with-alacritty     Also link alacritty.toml (desktop/GUI Linux only; skipped on VPS by default)
  --copy               Copy config files instead of symlinking them
  -h, --help           Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip-packages)     SKIP_PACKAGES=1 ;;
    --skip-nvim-install) SKIP_NVIM_INSTALL=1 ;;
    --force-nvim)        FORCE_NVIM=1 ;;
    --skip-toolchains)   SKIP_TOOLCHAINS=1 ;;
    --skip-docker)       SKIP_DOCKER=1 ;;
    --skip-plugins)      SKIP_PLUGINS=1 ;;
    --with-starship)     WITH_STARSHIP=1 ;;
    --with-alacritty)    WITH_ALACRITTY=1 ;;
    --copy)              COPY_MODE=1 ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      err "Unknown option: $1"
      usage
      exit 1
      ;;
  esac
  shift
done

run_privileged() {
  if [[ "$(id -u)" -eq 0 ]]; then
    "$@"
  elif command -v sudo >/dev/null 2>&1; then
    sudo "$@"
  else
    warn "Root or sudo is required to run: $*"
    return 1
  fi
}

install_packages() {
  log "Installing base packages (tmux, git, build tools, ripgrep, fd, python3)..."
  if command -v apt-get >/dev/null 2>&1; then
    run_privileged apt-get update
    run_privileged apt-get install -y \
      tmux git curl ca-certificates tar gzip unzip make gcc g++ ripgrep fd-find \
      python3 python3-pip python3-venv
  elif command -v dnf >/dev/null 2>&1; then
    run_privileged dnf install -y \
      tmux git curl ca-certificates tar gzip unzip make gcc gcc-c++ ripgrep fd-find \
      python3 python3-pip
  elif command -v yum >/dev/null 2>&1; then
    run_privileged yum install -y \
      tmux git curl ca-certificates tar gzip unzip make gcc gcc-c++ ripgrep \
      python3 python3-pip
  elif command -v pacman >/dev/null 2>&1; then
    run_privileged pacman -Sy --noconfirm --needed \
      tmux git curl ca-certificates tar gzip unzip make gcc ripgrep fd \
      python python-pip
  elif command -v apk >/dev/null 2>&1; then
    run_privileged apk add --no-cache \
      bash tmux git curl ca-certificates tar gzip unzip make gcc g++ musl-dev ripgrep fd \
      python3 py3-pip nodejs npm go neovim
  elif command -v zypper >/dev/null 2>&1; then
    run_privileged zypper --non-interactive install \
      tmux git curl ca-certificates tar gzip unzip make gcc gcc-c++ ripgrep fd \
      python3 python3-pip
  else
    warn "Unsupported package manager. Please install manually: tmux git curl tar gzip unzip make gcc ripgrep fd python3"
    return 0
  fi

  # Debian/Ubuntu installs fd as fdfind
  if ! command -v fd >/dev/null 2>&1 && command -v fdfind >/dev/null 2>&1; then
    mkdir -p "${LOCAL_BIN}"
    ln -sfn "$(command -v fdfind)" "${LOCAL_BIN}/fd"
    ok "Linked fdfind -> ${LOCAL_BIN}/fd"
  fi
}

version_ge() {
  # Returns 0 if version $1 >= $2 (major.minor)
  local current_major current_minor req_major req_minor
  IFS='.' read -r current_major current_minor _ <<< "$1"
  IFS='.' read -r req_major req_minor _ <<< "$2"
  current_major="${current_major:-0}"
  current_minor="${current_minor:-0}"
  req_major="${req_major:-0}"
  req_minor="${req_minor:-0}"
  if (( current_major > req_major )); then
    return 0
  elif (( current_major == req_major && current_minor >= req_minor )); then
    return 0
  fi
  return 1
}

get_nvim_version() {
  if ! command -v nvim >/dev/null 2>&1; then
    return 1
  fi
  nvim --version | head -n 1 | sed -E 's/^NVIM v([0-9]+\.[0-9]+(\.[0-9]+)?).*/\1/'
}

install_neovim() {
  local current_ver=""
  if current_ver="$(get_nvim_version 2>/dev/null || true)" && [[ -n "${current_ver}" ]]; then
    if [[ "${FORCE_NVIM}" -eq 0 ]] && version_ge "${current_ver}" "0.11"; then
      ok "Neovim ${current_ver} already meets requirement (>= 0.11)"
      return 0
    fi
    log "Found Neovim ${current_ver}; installing latest stable (>= 0.11 required for vim.hl.on_yank)..."
  else
    log "Neovim not found; installing latest stable release..."
  fi

  if command -v apk >/dev/null 2>&1; then
    # Official GitHub tarballs require glibc; use apk on Alpine/musl
    run_privileged apk add --no-cache neovim
    ok "Installed Neovim via apk"
    return 0
  fi

  local uname_s uname_m arch url install_dir
  uname_s="$(uname -s)"
  uname_m="$(uname -m)"
  if [[ "${uname_s}" != "Linux" ]]; then
    warn "Non-Linux OS detected (${uname_s}); please install Neovim >= 0.11 manually."
    return 0
  fi

  case "${uname_m}" in
    x86_64|amd64)  arch="x86_64" ;;
    aarch64|arm64) arch="arm64" ;;
    *)
      err "Unsupported CPU architecture for prebuilt Neovim binary: ${uname_m}"
      return 1
      ;;
  esac

  url="https://github.com/neovim/neovim/releases/latest/download/nvim-linux-${arch}.tar.gz"
  TMP_DIR="$(mktemp -d)"
  install_dir="${HOME}/.local/nvim"

  log "Downloading ${url}..."
  curl -fL --retry 3 "${url}" -o "${TMP_DIR}/nvim.tar.gz"

  rm -rf "${install_dir}"
  mkdir -p "${install_dir}" "${LOCAL_BIN}"
  tar -xzf "${TMP_DIR}/nvim.tar.gz" -C "${install_dir}" --strip-components=1
  ln -sfn "${install_dir}/bin/nvim" "${LOCAL_BIN}/nvim"

  ok "Installed Neovim $("${LOCAL_BIN}/nvim" --version | head -n 1) to ${install_dir}"
}

install_node() {
  local current_ver=""
  if command -v node >/dev/null 2>&1 && command -v npm >/dev/null 2>&1; then
    current_ver="$(node -v | sed -E 's/^v([0-9]+\.[0-9]+).*/\1/')"
    if version_ge "${current_ver}" "18.0"; then
      ok "Node.js v${current_ver} already meets requirement (>= 18) for pyright/ts_ls/docker LSPs"
      return 0
    fi
    log "Found Node.js v${current_ver}; installing Node.js 22 LTS for Mason LSPs..."
  else
    log "Node.js/npm not found; installing Node.js 22 LTS for pyright, ts_ls, and docker LSPs..."
  fi

  if command -v apk >/dev/null 2>&1; then
    run_privileged apk add --no-cache nodejs npm
    ok "Installed Node.js via apk"
    return 0
  fi

  local uname_s uname_m node_arch tarball url install_dir work_dir
  uname_s="$(uname -s)"
  uname_m="$(uname -m)"
  if [[ "${uname_s}" != "Linux" ]]; then
    warn "Non-Linux OS detected (${uname_s}); please install Node.js >= 18 manually."
    return 0
  fi

  case "${uname_m}" in
    x86_64|amd64)  node_arch="x64" ;;
    aarch64|arm64) node_arch="arm64" ;;
    *)
      warn "Unsupported CPU architecture for prebuilt Node.js binary: ${uname_m}"
      return 0
      ;;
  esac

  tarball="$(curl -fsSL https://nodejs.org/dist/latest-v22.x/SHASUMS256.txt | awk -v pat="linux-${node_arch}\\.tar\\.gz$" '$2 ~ pat { print $2; exit }')"
  if [[ -z "${tarball}" ]]; then
    warn "Could not resolve latest Node.js 22 tarball; skipping Node.js installation."
    return 0
  fi

  url="https://nodejs.org/dist/latest-v22.x/${tarball}"
  work_dir="$(mktemp -d)"
  install_dir="${HOME}/.local/node"

  log "Downloading ${url}..."
  curl -fL --retry 3 "${url}" -o "${work_dir}/node.tar.gz"

  rm -rf "${install_dir}"
  mkdir -p "${install_dir}" "${LOCAL_BIN}"
  tar -xzf "${work_dir}/node.tar.gz" -C "${install_dir}" --strip-components=1
  rm -rf "${work_dir}"

  ln -sfn "${install_dir}/bin/node" "${LOCAL_BIN}/node"
  ln -sfn "${install_dir}/bin/npm" "${LOCAL_BIN}/npm"
  ln -sfn "${install_dir}/bin/npx" "${LOCAL_BIN}/npx"

  ok "Installed Node.js $("${LOCAL_BIN}/node" -v) to ${install_dir}"
}

install_go() {
  local current_ver=""
  if command -v go >/dev/null 2>&1; then
    current_ver="$(go version | sed -E 's/^go version go([0-9]+\.[0-9]+).*/\1/')"
    if version_ge "${current_ver}" "1.22"; then
      ok "Go ${current_ver} already meets requirement (>= 1.22) for gopls/delve"
      return 0
    fi
    log "Found Go ${current_ver}; installing latest Go for gopls/delve..."
  else
    log "Go not found; installing latest Go for gopls/delve..."
  fi

  if command -v apk >/dev/null 2>&1; then
    run_privileged apk add --no-cache go
    ok "Installed Go via apk"
    return 0
  fi

  local uname_s uname_m go_arch go_ver url install_dir work_dir
  uname_s="$(uname -s)"
  uname_m="$(uname -m)"
  if [[ "${uname_s}" != "Linux" ]]; then
    warn "Non-Linux OS detected (${uname_s}); please install Go >= 1.22 manually."
    return 0
  fi

  case "${uname_m}" in
    x86_64|amd64)  go_arch="amd64" ;;
    aarch64|arm64) go_arch="arm64" ;;
    *)
      warn "Unsupported CPU architecture for prebuilt Go binary: ${uname_m}"
      return 0
      ;;
  esac

  go_ver="$(curl -fsSL 'https://go.dev/VERSION?m=text' | head -n 1 | tr -d '\r\n')"
  if [[ -z "${go_ver}" ]]; then
    warn "Could not resolve latest Go version; skipping Go installation."
    return 0
  fi

  url="https://go.dev/dl/${go_ver}.linux-${go_arch}.tar.gz"
  work_dir="$(mktemp -d)"
  install_dir="${HOME}/.local/go"

  log "Downloading ${url}..."
  curl -fL --retry 3 "${url}" -o "${work_dir}/go.tar.gz"

  rm -rf "${install_dir}"
  mkdir -p "${install_dir}" "${LOCAL_BIN}"
  tar -xzf "${work_dir}/go.tar.gz" -C "${install_dir}" --strip-components=1
  rm -rf "${work_dir}"

  ln -sfn "${install_dir}/bin/go" "${LOCAL_BIN}/go"
  ln -sfn "${install_dir}/bin/gofmt" "${LOCAL_BIN}/gofmt"

  ok "Installed $("${LOCAL_BIN}/go" version) to ${install_dir}"
}

install_docker() {
  if command -v docker >/dev/null 2>&1; then
    ok "Docker already installed: $(docker --version)"
  else
    log "Installing Docker Engine + Compose plugin..."
    if command -v pacman >/dev/null 2>&1; then
      run_privileged pacman -Sy --noconfirm --needed docker docker-compose
    elif command -v apk >/dev/null 2>&1; then
      run_privileged apk add --no-cache docker docker-cli-compose
    elif command -v zypper >/dev/null 2>&1; then
      run_privileged zypper --non-interactive install docker docker-compose
    else
      local docker_script
      docker_script="$(mktemp)"
      curl -fsSL https://get.docker.com -o "${docker_script}"
      run_privileged sh "${docker_script}"
      rm -f "${docker_script}"
    fi
    ok "Docker installed: $(docker --version)"
  fi

  # Enable/start Docker daemon when running under systemd
  if command -v systemctl >/dev/null 2>&1 && [[ -d /run/systemd/system ]]; then
    run_privileged systemctl enable --now docker || warn "Could not enable/start docker service via systemd."
  fi

  # Allow non-root user to run docker without sudo
  if [[ "$(id -u)" -ne 0 ]] && getent group docker >/dev/null 2>&1; then
    if ! id -nG "${USER}" | grep -qw docker; then
      run_privileged usermod -aG docker "${USER}" || warn "Could not add ${USER} to docker group."
      ok "Added ${USER} to 'docker' group (run 'newgrp docker' or re-login to apply)"
    fi
  fi
}

ensure_local_bin_in_path() {
  mkdir -p "${LOCAL_BIN}"
  case ":${PATH}:" in
    *":${LOCAL_BIN}:"*) ;;
    *) export PATH="${LOCAL_BIN}:${PATH}" ;;
  esac
  case ":${PATH}:" in
    *":${HOME}/go/bin:"*) ;;
    *) export PATH="${HOME}/go/bin:${PATH}" ;;
  esac

  local path_line='export PATH="$HOME/.local/bin:$HOME/go/bin:$PATH"'
  local rc_file
  for rc_file in "${HOME}/.bashrc" "${HOME}/.zshrc"; do
    if [[ -f "${rc_file}" ]] && ! grep -Fq '.local/bin' "${rc_file}"; then
      printf '\n# Added by set-dev-tools-vps\n%s\n' "${path_line}" >> "${rc_file}"
      ok "Added ~/.local/bin and ~/go/bin to PATH in ${rc_file}"
    fi
  done
}

install_config() {
  local src="$1"
  local dest="$2"

  mkdir -p "$(dirname "${dest}")"

  if [[ "${COPY_MODE}" -eq 0 && -L "${dest}" && "$(readlink -f "${dest}")" == "$(readlink -f "${src}")" ]]; then
    ok "Already linked: ${dest} -> ${src}"
    return 0
  fi

  if [[ -e "${dest}" || -L "${dest}" ]]; then
    local backup="${dest}.bak.${TIMESTAMP}"
    mv "${dest}" "${backup}"
    warn "Backed up existing ${dest} -> ${backup}"
  fi

  if [[ "${COPY_MODE}" -eq 1 ]]; then
    cp -a "${src}" "${dest}"
    ok "Copied ${src} -> ${dest}"
  else
    ln -s "${src}" "${dest}"
    ok "Linked ${dest} -> ${src}"
  fi
}

install_starship() {
  if ! command -v starship >/dev/null 2>&1; then
    log "Installing Starship prompt to ${LOCAL_BIN}..."
    curl -fsSL https://starship.rs/install.sh | sh -s -- -y -b "${LOCAL_BIN}"
  else
    ok "Starship already installed: $(starship --version)"
  fi

  install_config "${REPO_DIR}/config/starship/starship.toml" "${HOME}/.config/starship.toml"

  if [[ -f "${HOME}/.bashrc" ]] && ! grep -Fq 'starship init bash' "${HOME}/.bashrc"; then
    printf '\n# Added by set-dev-tools-vps\neval "$(starship init bash)"\n' >> "${HOME}/.bashrc"
    ok "Enabled Starship in ~/.bashrc"
  fi
}

install_alacritty_config() {
  if [[ -z "${DISPLAY:-}" && -z "${WAYLAND_DISPLAY:-}" ]]; then
    warn "No DISPLAY/WAYLAND_DISPLAY detected. Alacritty is a GUI terminal and normally runs on your local machine, not on a headless VPS."
  fi
  install_config "${REPO_DIR}/config/alacritty/alacritty.toml" "${HOME}/.config/alacritty/alacritty.toml"
}

sync_nvim_plugins() {
  if ! command -v nvim >/dev/null 2>&1; then
    warn "nvim not found in PATH; skipping plugin sync."
    return 0
  fi

  log "Syncing Neovim plugins with Lazy.nvim (this may take a minute on first run)..."
  if nvim --headless "+Lazy! restore" "+Lazy! install" +qa; then
    ok "Neovim plugins installed and synced"
  else
    warn "Headless plugin sync exited non-zero; plugins will finish installing on first 'nvim' launch."
  fi
}

main() {
  ensure_local_bin_in_path

  if [[ "${SKIP_PACKAGES}" -eq 0 ]]; then
    install_packages
  else
    log "Skipping OS package installation (--skip-packages)"
  fi

  if [[ "${SKIP_NVIM_INSTALL}" -eq 0 ]]; then
    install_neovim
  else
    log "Skipping Neovim binary installation (--skip-nvim-install)"
  fi

  if [[ "${SKIP_TOOLCHAINS}" -eq 0 ]]; then
    install_node
    install_go
  else
    log "Skipping Node.js and Go toolchain installation (--skip-toolchains)"
  fi

  if [[ "${SKIP_DOCKER}" -eq 0 ]]; then
    install_docker
  else
    log "Skipping Docker installation (--skip-docker)"
  fi

  install_config "${REPO_DIR}/config/tmux/tmux.conf" "${HOME}/.tmux.conf"
  install_config "${REPO_DIR}/config/nvim" "${HOME}/.config/nvim"

  if [[ "${WITH_STARSHIP}" -eq 1 ]]; then
    install_starship
  fi

  if [[ "${WITH_ALACRITTY}" -eq 1 ]]; then
    install_alacritty_config
  fi

  if [[ "${SKIP_PLUGINS}" -eq 0 ]]; then
    sync_nvim_plugins
  else
    log "Skipping Lazy.nvim plugin sync (--skip-plugins)"
  fi

  printf '\n'
  ok "Setup complete!"
  printf '  - Reload your shell PATH:  source ~/.bashrc\n'
  printf '  - Apply docker group:      newgrp docker (or log out and back in)\n'
  printf '  - Start tmux:              tmux\n'
  printf '  - Start Neovim:            nvim (Mason will auto-install pyright, ts_ls, gopls, dockerls, lua_ls, stylua)\n'
  printf '  - Markdown preview:        Open any .md file (toggle inline render with <Space>tm)\n'
}

main "$@"
