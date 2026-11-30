# Brewfile - terminal and development tools.
# Usage: brew bundle install

# Terminal
brew "git"
brew "gh"
brew "neovim"
brew "tmux"
brew "curl"
brew "wget"
brew "ripgrep"
brew "fd"
brew "fzf"
brew "lazygit"
brew "btop"
brew "macmon" if Hardware::CPU.arm?  # Apple Silicon only; bin/fans reads it
brew "tomanthony/brews/itermocil"
cask "iterm2"
cask "font-meslo-for-powerlevel10k"  # MesloLGS NF, the font in the iTerm2 profile

# Linters and formatters
brew "shellcheck"
brew "actionlint"
brew "swiftformat"
brew "swiftlint"

# Languages and runtimes
# Node comes from NVM (installed by install.sh), not Homebrew.
brew "uv"
brew "openjdk"
brew "openjdk@17"
brew "swi-prolog"
cask "android-commandlinetools"

# Databases and services
brew "libpq"
brew "postgresql@16", link: true  # psql and postgres on PATH
brew "supabase/tap/supabase"

# AI coding agents
# Claude Code uses its own installer (install.sh).
brew "anomalyco/tap/opencode-v2"
brew "cliproxyapi"
cask "codex"
cask "copilot-cli"

# Media
brew "ffmpeg"

# macOS
brew "mas"
