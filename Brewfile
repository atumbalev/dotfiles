# Install everything with: brew bundle --file ~/dotfiles/Brewfile

# Shell
brew "powerlevel10k"
brew "zsh-autosuggestions"
brew "zsh-syntax-highlighting"

# Editor + the tools LazyVim leans on
brew "neovim"
brew "ripgrep"
brew "fd"
brew "lazygit"

# CLI
brew "gh"
brew "jq"
brew "tmux"
brew "herdr"
brew "kubernetes-cli"
brew "md2pdf"

# AI
brew "ollama"
cask "claude-code"

# Font for iTerm (MesloLGS NF has the icons powerlevel10k and neovim use)
cask "font-meslo-for-powerlevel10k"

# Apps. They install into /Applications, which needs an admin account;
# on a managed Mac without one, get them from Self Service instead.
if system("id -Gn | grep -qw admin")
  cask "iterm2"
  cask "claude"
  cask "docker-desktop"  # docker engine, CLI, compose
  cask "dbeaver-community"
  cask "rectangle"
  cask "visual-studio-code"
  cask "skim"
  cask "iina"
  cask "transmission"
end
