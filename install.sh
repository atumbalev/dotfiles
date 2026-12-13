#!/usr/bin/env bash
# Bootstrap a Mac from this repo. Safe to re-run.
#   git clone https://github.com/atumbalev/dotfiles.git ~/dotfiles && ~/dotfiles/install.sh
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DOTFILES/lib.sh"

# 1. Xcode command line tools (git, compilers for treesitter parsers)
if ! xcode-select -p >/dev/null 2>&1; then
  info "Installing Xcode command line tools (finish the dialog, then re-run this script)"
  xcode-select --install
  exit 1
fi

# 2. Homebrew (needs an admin; on a managed Mac get it from Self Service first)
if ! command -v brew >/dev/null 2>&1 && [[ ! -x /opt/homebrew/bin/brew ]]; then
  info "Installing Homebrew"
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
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
link .zprofile
link .zshrc
link .p10k.zsh
link .config/nvim
link .config/tmux
link .config/herdr

# 6. Neovim plugins (LazyVim installs LSPs/parsers on first open of each filetype)
info "Syncing Neovim plugins"
nvim --headless "+Lazy! sync" +qa

# 7. iTerm profile (font, colors, keys); made the default only where iTerm hasn't been set up
ITERM="$HOME/Library/Application Support/iTerm2/DynamicProfiles"
mkdir -p "$ITERM"
cp "$DOTFILES/iterm2/profile.json" "$ITERM/dotfiles.json"
if ! defaults read com.googlecode.iterm2 "New Bookmarks" >/dev/null 2>&1; then
  info "Making the dotfiles iTerm profile the default"
  defaults write com.googlecode.iterm2 "Default Bookmark Guid" -string "dotfiles-nasko"
fi

# 8. Git
git config --global push.autoSetupRemote true
if ! git config --global user.email >/dev/null; then
  info "Set your git identity:"
  echo '  git config --global user.name "Your Name"'
  echo '  git config --global user.email you@example.com'
fi
gh auth status >/dev/null 2>&1 || info "Sign in to GitHub: gh auth login"

info "Done. Open a new terminal (or run: exec zsh)."
