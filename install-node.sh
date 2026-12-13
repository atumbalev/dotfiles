#!/usr/bin/env bash
# Node/JavaScript setup, after install.sh. Safe to re-run; needs no sudo.
#   ~/dotfiles/install-node.sh
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DOTFILES/lib.sh"

# Node (npm also lets Neovim's Mason install the TypeScript/Tailwind/JSON/YAML servers), Deno
info "Installing node and deno"
brew bundle --file=- <<'BREWFILE'
brew "node"
brew "deno"
BREWFILE

info "Done. Open a new terminal."
