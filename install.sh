#!/usr/bin/env bash
# Bootstrap a Mac from this repo. Safe to re-run.
#   git clone https://github.com/atumbalev/dotfiles.git ~/dotfiles && ~/dotfiles/install.sh
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }

# 1. Xcode command line tools (git, compilers for treesitter parsers)
if ! xcode-select -p >/dev/null 2>&1; then
  info "Installing Xcode command line tools (finish the dialog, then re-run this script)"
  xcode-select --install
  exit 1
fi

# Ask for the password once up front and keep sudo alive until the script exits,
# so the Homebrew installer and .pkg casks (dotnet-sdk) don't prompt mid-run.
info "Requesting administrator access (asked once, kept alive until done)"
sudo -v
while true; do sudo -n true; sleep 50; kill -0 "$$" || exit; done 2>/dev/null &
SUDO_KEEPALIVE_PID=$!
trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null' EXIT

# 2. Homebrew (NONINTERACTIVE skips the "Press RETURN" prompt; sudo is already cached)
if ! command -v brew >/dev/null 2>&1; then
  info "Installing Homebrew"
  NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi
eval "$(/opt/homebrew/bin/brew shellenv 2>/dev/null || /usr/local/bin/brew shellenv)"

# 3. Packages, zsh plugins, apps
info "Installing Brewfile packages"
# One failed app shouldn't stop the rest. --adopt: take over apps installed by hand.
HOMEBREW_CASK_OPTS="--adopt" brew bundle --file "$DOTFILES/Brewfile" ||
  info "Some packages failed to install (see above); continuing"

# 4. Oh My Zsh (only the framework + git plugin; theme and plugins come from Homebrew)
if [[ ! -d "$HOME/.oh-my-zsh" ]]; then
  info "Installing Oh My Zsh"
  RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
fi

# 5. Symlinks (existing files are moved to $BACKUP, never deleted)
link() {
  local src="$DOTFILES/$1" dst="$HOME/$1"
  if [[ -L "$dst" && "$(readlink "$dst")" == "$src" ]]; then
    return
  fi
  if [[ -e "$dst" || -L "$dst" ]]; then
    mkdir -p "$BACKUP/$(dirname "$1")"
    mv "$dst" "$BACKUP/$1"
    info "Backed up ~/$1 to $BACKUP/$1"
  fi
  mkdir -p "$(dirname "$dst")"
  ln -s "$src" "$dst"
  info "Linked ~/$1"
}

link .zprofile
link .zshrc
link .p10k.zsh
link .config/nvim
link .config/ruff
link .config/tmux
link .config/herdr
link .config/mise

# 6. Runtimes from .config/mise/config.toml (ruby, ...)
info "Installing mise runtimes"
mise install

# 7. Command-line tools from gem and npm
info "Installing gems and npm packages"
mise exec -- gem install --conservative solargraph solargraph-rails  # completion in .rb files
npm install -g @herb-tools/formatter neon                            # .erb formatter, Neon CLI

# 8. Neovim plugins (LazyVim installs LSPs/parsers on first open of each filetype)
info "Syncing Neovim plugins"
nvim --headless "+Lazy! sync" +qa

# 9. iTerm profile (font, colors, keys); the default one on a Mac where iTerm hasn't been set up
ITERM="$HOME/Library/Application Support/iTerm2/DynamicProfiles"
if ! defaults read com.googlecode.iterm2 "New Bookmarks" >/dev/null 2>&1; then
  info "Adding the iTerm profile"
  mkdir -p "$ITERM"
  cp "$DOTFILES/iterm2/profile.json" "$ITERM/dotfiles.json"
  defaults write com.googlecode.iterm2 "Default Bookmark Guid" -string "dotfiles-nasko"
fi

# 10. Git
git config --global push.autoSetupRemote true
if ! git config --global user.email >/dev/null; then
  info "Set your git identity:"
  echo '  git config --global user.name "Your Name"'
  echo '  git config --global user.email you@example.com'
fi
gh auth status >/dev/null 2>&1 || info "Sign in to GitHub: gh auth login"

info "Done. Open a new terminal (or run: exec zsh)."
