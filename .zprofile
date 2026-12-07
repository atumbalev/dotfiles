# Homebrew on PATH (the .zshrc needs it)
eval "$(/opt/homebrew/bin/brew shellenv 2>/dev/null || /usr/local/bin/brew shellenv)"

# Docker Desktop CLI
export PATH="$PATH:$HOME/.docker/bin"
