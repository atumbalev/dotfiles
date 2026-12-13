# Shared by the install scripts: source "$DOTFILES/lib.sh" after setting DOTFILES.
BACKUP="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }

# Symlink ~/$1 to the repo's copy (an existing file is moved to $BACKUP, never deleted)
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

# Homebrew on PATH (install.sh installs it)
eval "$(/opt/homebrew/bin/brew shellenv 2>/dev/null || /usr/local/bin/brew shellenv 2>/dev/null)" || true
