#!/usr/bin/env bash
# Python setup, after install.sh. Safe to re-run; needs no sudo.
#   ~/dotfiles/install-python.sh
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$DOTFILES/lib.sh"

# 1. uv (Python versions, venvs, packages)
info "Installing uv"
brew bundle --file=- <<'BREWFILE'
brew "uv"
BREWFILE

# 2. A Python for uv to use (projects can pin others with .python-version)
info "Installing the latest Python"
uv python install

# 3. Global ruff config (Neovim's ruff picks it up when a project has none)
link .config/ruff

info "Done. Open a new terminal. New project: uv init; run things with: uv run"
