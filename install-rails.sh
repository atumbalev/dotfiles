#!/usr/bin/env bash
# Ruby on Rails setup, after install.sh. Safe to re-run; needs no sudo.
#   ~/dotfiles/install-rails.sh
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DOTFILES/lib.sh"

# 1. mise (runtime versions), the libraries ruby compiles against, node (for herb-format)
info "Installing mise, ruby build dependencies and node"
brew bundle --file=- <<'BREWFILE'
brew "mise"
brew "libyaml"    # psych
brew "openssl@3"
brew "node"
BREWFILE

# 2. Ruby from .config/mise/config.toml
link .config/mise
info "Installing ruby (compiles, takes a few minutes)"
mise install

# 3. Tools the Neovim Rails setup uses (.config/nvim/lua/plugins/rails.lua)
info "Installing solargraph (completion in .rb files)"
mise exec -- gem install --conservative solargraph solargraph-rails
info "Installing herb-format (.erb formatter)"
npm install -g @herb-tools/formatter

info "Done. Open a new terminal, then in an app: bundle install. Add Rails with: gem install rails"
