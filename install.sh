#!/usr/bin/env bash

# ============================================================
# Dotfiles installer for macOS
# Author: David Perez
# ============================================================

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Dotfiles directory. Use the checked-out repository, no matter where the
# script is launched from.
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP_DIR="$HOME/.dotfiles-backups/$(date +%Y%m%d_%H%M%S)"
RUN_BREW="${RUN_BREW:-1}"
RUN_LAZY_SYNC="${RUN_LAZY_SYNC:-1}"
RUN_ITERM2="${RUN_ITERM2:-1}"
export HOMEBREW_NO_ENV_HINTS="${HOMEBREW_NO_ENV_HINTS:-1}"
VERIFY_ONLY=0
LINKS_ONLY=0

# Helper functions
print_success() { echo -e "${GREEN}✓ $1${NC}"; }
print_error() { echo -e "${RED}✗ $1${NC}"; }
print_info() { echo -e "${BLUE}ℹ $1${NC}"; }
print_warning() { echo -e "${YELLOW}⚠ $1${NC}"; }

usage() {
    cat << EOF
Usage: ./install.sh [--verify | --links-only] [--no-brew] [--no-nvim-sync] [--no-iterm2]

Options:
  --verify        Check expected symlinks and config syntax without installing.
  --links-only    Link config and SSH include only; no downloads or app settings.
  --no-brew       Skip Homebrew bundle install.
  --no-nvim-sync  Skip lazy.nvim plugin sync.
  --no-iterm2     Skip iTerm2 preferences configuration and verification.
EOF
}

while [ "$#" -gt 0 ]; do
    case "$1" in
        --verify)
            VERIFY_ONLY=1
            shift
            ;;
        --links-only)
            LINKS_ONLY=1
            shift
            ;;
        --no-brew)
            RUN_BREW=0
            shift
            ;;
        --no-nvim-sync)
            RUN_LAZY_SYNC=0
            shift
            ;;
        --no-iterm2)
            RUN_ITERM2=0
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            print_error "Unknown option: $1"
            usage
            exit 1
            ;;
    esac
done

if [ "$VERIFY_ONLY" = "1" ] && [ "$LINKS_ONLY" = "1" ]; then
    print_error "--verify and --links-only cannot be combined"
    exit 1
fi

SSH_INCLUDE="Include \"$DOTFILES_DIR/config/ssh/config\""

ssh_include_present() {
    # Accept the original unquoted line only when its path has no whitespace.
    grep -qxF "$SSH_INCLUDE" "$HOME/.ssh/config" 2>/dev/null ||
        { [[ "$DOTFILES_DIR" != *[[:space:]]* ]] &&
          grep -qxF "Include $DOTFILES_DIR/config/ssh/config" "$HOME/.ssh/config" 2>/dev/null; }
}

link_dotfile() {
    local source_path="$1"
    local target_path="$2"

    mkdir -p "$(dirname "$target_path")"

    if [ -L "$target_path" ]; then
        local current_target
        current_target="$(readlink "$target_path")"
        if [ "$current_target" = "$source_path" ]; then
            print_success "Already linked: $target_path"
            return
        fi
        mkdir -p "$BACKUP_DIR"
        mv "$target_path" "$BACKUP_DIR/$(basename "$target_path").symlink"
        print_warning "Backed up old symlink: $target_path"
    elif [ -e "$target_path" ]; then
        mkdir -p "$BACKUP_DIR"
        mv "$target_path" "$BACKUP_DIR/$(basename "$target_path")"
        print_warning "Backed up existing path: $target_path"
    fi

    ln -s "$source_path" "$target_path"
    print_success "Linked: $target_path -> $source_path"
}

preserve_git_local_config() {
    local existing_config="$HOME/.gitconfig"
    local local_config="$HOME/.gitconfig.local"
    local user_name=""
    local user_email=""
    local signing_key=""

    if [ -e "$local_config" ] || [ ! -f "$existing_config" ] || [ -L "$existing_config" ] || ! command -v git &> /dev/null; then
        return
    fi

    user_name="$(git config --file "$existing_config" --get user.name 2>/dev/null || true)"
    user_email="$(git config --file "$existing_config" --get user.email 2>/dev/null || true)"
    signing_key="$(git config --file "$existing_config" --get user.signingkey 2>/dev/null || true)"

    if [ -z "$user_name" ] && [ -z "$user_email" ] && [ -z "$signing_key" ]; then
        return
    fi

    echo "# Machine-local Git settings. This file is intentionally not tracked." > "$local_config"
    if [ -n "$user_name" ]; then git config --file "$local_config" user.name "$user_name"; fi
    if [ -n "$user_email" ]; then git config --file "$local_config" user.email "$user_email"; fi
    if [ -n "$signing_key" ]; then git config --file "$local_config" user.signingkey "$signing_key"; fi

    print_success "Preserved Git identity in: $local_config"
}

# Homebrew only loads formulae from third-party taps once they're trusted.
trust_tap_formulae() {
    local brewfile="$1"
    local -a formulae=()
    local formula

    while IFS= read -r formula; do
        formulae+=("$formula")
    done < <(grep -Eo '^brew "[^"/]+/[^"/]+/[^"]+"' "$brewfile" | cut -d'"' -f2)

    if [ "${#formulae[@]}" -gt 0 ]; then
        brew trust --formula "${formulae[@]}"
    fi
}

# ~/.ssh/config stays a local file, since it can hold hosts only one machine
# needs. The shared hosts come from the repo through an Include at the top.
setup_ssh_config() {
    local ssh_config="$HOME/.ssh/config"

    mkdir -p "$HOME/.ssh"
    chmod 700 "$HOME/.ssh"

    if ssh_include_present; then
        print_success "Already included: $DOTFILES_DIR/config/ssh/config"
        return
    fi

    if [ -f "$ssh_config" ]; then
        mkdir -p "$BACKUP_DIR"
        cp "$ssh_config" "$BACKUP_DIR/ssh_config"
        { echo "$SSH_INCLUDE"; echo ""; cat "$BACKUP_DIR/ssh_config"; } > "$ssh_config"
    else
        echo "$SSH_INCLUDE" > "$ssh_config"
    fi
    chmod 600 "$ssh_config"
    print_success "Included shared SSH hosts in: $ssh_config"
}

verify_ssh_config() {
    if ! ssh_include_present; then
        print_error "$HOME/.ssh/config does not include $DOTFILES_DIR/config/ssh/config"
        return 1
    fi

    if ! ssh -G -F "$HOME/.ssh/config" macmini >/dev/null 2>&1; then
        print_error "Invalid SSH configuration (checked without connecting)"
        return 1
    fi

    print_success "Verified: ~/.ssh/config includes the shared hosts"

    # Only a warning: the mini itself doesn't need the alias.
    if [ ! -f "$HOME/.ssh/config.local" ]; then
        print_warning "ssh macmini needs ~/.ssh/config.local; copy it from config/ssh/config.local.example"
    fi
}

verify_link() {
    local source_path="$1"
    local target_path="$2"

    if [ ! -L "$target_path" ]; then
        print_error "Missing symlink: $target_path"
        return 1
    fi

    local current_target
    current_target="$(readlink "$target_path")"
    if [ "$current_target" != "$source_path" ]; then
        print_error "Wrong symlink: $target_path -> $current_target"
        return 1
    fi

    print_success "Verified: $target_path -> $source_path"
}

verify_iterm2() {
    local expected_folder="$DOTFILES_DIR/config/iterm2"
    local current_folder
    local load_from_custom_folder

    current_folder="$(defaults read com.googlecode.iterm2 PrefsCustomFolder 2>/dev/null || true)"
    load_from_custom_folder="$(defaults read com.googlecode.iterm2 LoadPrefsFromCustomFolder 2>/dev/null || true)"

    if [ "$current_folder" != "$expected_folder" ]; then
        print_error "Wrong iTerm2 custom folder: ${current_folder:-unset}"
        return 1
    fi

    if [ "$load_from_custom_folder" != "1" ]; then
        print_error "iTerm2 is not loading prefs from custom folder"
        return 1
    fi

    print_success "Verified: iTerm2 prefs -> $expected_folder"
}

verify_nvim_config() {
    if ! command -v nvim &> /dev/null; then
        print_warning "Neovim is not installed; skipping Neovim validation"
        return 0
    fi

    # Do not load init.lua: it can bootstrap lazy.nvim and install plugins.
    DOTFILES_NVIM_CONFIG="$DOTFILES_DIR/config/nvim" nvim --headless -u NONE \
        "+lua assert(vim.uv.fs_realpath(vim.fn.stdpath('config')) == vim.env.DOTFILES_NVIM_CONFIG)" +qa
}

link_configuration() {
    link_dotfile "$DOTFILES_DIR/zshrc" "$HOME/.zshrc"
    link_dotfile "$DOTFILES_DIR/zprofile" "$HOME/.zprofile"
    link_dotfile "$DOTFILES_DIR/zshenv" "$HOME/.zshenv"
    link_dotfile "$DOTFILES_DIR/p10k.zsh" "$HOME/.p10k.zsh"
    link_dotfile "$DOTFILES_DIR/config/nvim" "$HOME/.config/nvim"
    preserve_git_local_config
    link_dotfile "$DOTFILES_DIR/.gitconfig" "$HOME/.gitconfig"
    link_dotfile "$DOTFILES_DIR/.gitignore_global" "$HOME/.gitignore_global"
    setup_ssh_config
}

# Banner
echo -e "${BLUE}"
cat << "EOF"
 ██████╗  ██████╗ ████████╗███████╗██╗██╗     ███████╗███████╗
 ██╔══██╗██╔═══██╗╚══██╔══╝██╔════╝██║██║     ██╔════╝██╔════╝
 ██║  ██║██║   ██║   ██║   █████╗  ██║██║     █████╗  ███████╗
 ██║  ██║██║   ██║   ██║   ██╔══╝  ██║██║     ██╔══╝  ╚════██║
 ██████╔╝╚██████╔╝   ██║   ██║     ██║███████╗███████╗███████║
 ╚═════╝  ╚═════╝    ╚═╝   ╚═╝     ╚═╝╚══════╝╚══════╝╚══════╝
                       Mac setup
EOF
echo -e "${NC}"

# Verify macOS
if [[ "$OSTYPE" != "darwin"* ]]; then
    print_error "This script only works on macOS"
    exit 1
fi

if [ "$VERIFY_ONLY" = "1" ]; then
    print_info "Verifying dotfiles without installing..."
    verify_link "$DOTFILES_DIR/zshrc" "$HOME/.zshrc"
    verify_link "$DOTFILES_DIR/zprofile" "$HOME/.zprofile"
    verify_link "$DOTFILES_DIR/zshenv" "$HOME/.zshenv"
    verify_link "$DOTFILES_DIR/p10k.zsh" "$HOME/.p10k.zsh"
    verify_link "$DOTFILES_DIR/config/nvim" "$HOME/.config/nvim"
    verify_link "$DOTFILES_DIR/.gitconfig" "$HOME/.gitconfig"
    verify_link "$DOTFILES_DIR/.gitignore_global" "$HOME/.gitignore_global"
    verify_ssh_config
    if [ "$RUN_ITERM2" = "1" ]; then
        verify_iterm2
    else
        print_warning "Skipping iTerm2 verification because RUN_ITERM2=0"
    fi
    zsh -n "$DOTFILES_DIR/zshrc"
    zsh -n "$DOTFILES_DIR/zprofile"
    zsh -n "$DOTFILES_DIR/zshenv"
    zsh -n "$DOTFILES_DIR/p10k.zsh"
    python3 "$DOTFILES_DIR/scripts/verify-zsh-prompt.py"
    verify_nvim_config
    print_success "Verification completed"
    exit 0
fi

if [ "$LINKS_ONLY" = "1" ]; then
    print_info "Linking config without installing tools or changing app settings..."
    link_configuration
    verify_ssh_config
    print_success "Config linked. Run make verify after the selected tools are available."
    exit 0
fi

print_info "Starting dotfiles installation..."
echo ""

# 1. Install Homebrew
if ! command -v brew &> /dev/null; then
    print_info "Installing Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    print_success "Homebrew installed"
else
    print_success "Homebrew is already installed"
fi

if [[ -x /opt/homebrew/bin/brew ]]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
elif [[ -x /usr/local/bin/brew ]]; then
    eval "$(/usr/local/bin/brew shellenv)"
fi
echo ""

# 2. Install Homebrew packages
if [ "$RUN_BREW" = "1" ]; then
    print_info "Installing packages from Brewfile..."
    trust_tap_formulae "$DOTFILES_DIR/Brewfile"
    brew bundle --file "$DOTFILES_DIR/Brewfile"
    print_success "Homebrew bundle completed"
else
    print_warning "Skipping Homebrew bundle because RUN_BREW=0"
fi
echo ""

# 3. Install Oh My Zsh
if [ ! -d "$HOME/.oh-my-zsh" ]; then
    print_info "Installing Oh My Zsh..."
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended
    print_success "Oh My Zsh installed"
else
    print_success "Oh My Zsh is already installed"
fi
echo ""

# 4. Install Powerlevel10k
if [ ! -d "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/themes/powerlevel10k" ]; then
    print_info "Installing Powerlevel10k..."
    git clone --depth=1 https://github.com/romkatv/powerlevel10k.git \
        "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/themes/powerlevel10k"
    print_success "Powerlevel10k installed"
else
    print_success "Powerlevel10k is already installed"
fi
echo ""

# 5. Install NVM (Node Version Manager)
if [ ! -d "$HOME/.nvm" ]; then
    print_info "Installing NVM..."
    curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.8/install.sh | bash
    print_success "NVM installed"
else
    print_success "NVM is already installed"
fi
echo ""

# 6. Install Claude Code and Bun with their own installers
if ! command -v claude &> /dev/null && [ ! -x "$HOME/.local/bin/claude" ]; then
    print_info "Installing Claude Code..."
    curl -fsSL https://claude.ai/install.sh | bash
    print_success "Claude Code installed"
else
    print_success "Claude Code is already installed"
fi

if [ ! -x "$HOME/.bun/bin/bun" ]; then
    print_info "Installing Bun..."
    curl -fsSL https://bun.sh/install | bash
    print_success "Bun installed"
else
    print_success "Bun is already installed"
fi
echo ""

# 7. Install Zsh plugins
print_info "Installing Zsh plugins..."

# zsh-autosuggestions
if [ ! -d "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/zsh-autosuggestions" ]; then
    git clone https://github.com/zsh-users/zsh-autosuggestions \
        "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/zsh-autosuggestions"
    print_success "zsh-autosuggestions installed"
else
    print_success "zsh-autosuggestions is already installed"
fi

# zsh-syntax-highlighting
if [ ! -d "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/zsh-syntax-highlighting" ]; then
    git clone https://github.com/zsh-users/zsh-syntax-highlighting.git \
        "${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}/plugins/zsh-syntax-highlighting"
    print_success "zsh-syntax-highlighting installed"
else
    print_success "zsh-syntax-highlighting is already installed"
fi
echo ""

# 8. Create symlinks
print_info "Creating symlinks..."

link_configuration

echo ""

# 9. Verify symlinks
print_info "Verifying symlinks..."
verify_link "$DOTFILES_DIR/zshrc" "$HOME/.zshrc"
verify_link "$DOTFILES_DIR/zprofile" "$HOME/.zprofile"
verify_link "$DOTFILES_DIR/zshenv" "$HOME/.zshenv"
verify_link "$DOTFILES_DIR/p10k.zsh" "$HOME/.p10k.zsh"
verify_link "$DOTFILES_DIR/config/nvim" "$HOME/.config/nvim"
verify_link "$DOTFILES_DIR/.gitconfig" "$HOME/.gitconfig"
verify_link "$DOTFILES_DIR/.gitignore_global" "$HOME/.gitignore_global"
verify_ssh_config
echo ""

# 10. Configure iTerm2 (optional)
if [ "$RUN_ITERM2" = "1" ] && [ -d "$DOTFILES_DIR/config/iterm2" ]; then
    print_info "Configuring iTerm2..."
    defaults write com.googlecode.iterm2 PrefsCustomFolder -string "$DOTFILES_DIR/config/iterm2"
    defaults write com.googlecode.iterm2 LoadPrefsFromCustomFolder -bool true
    print_success "iTerm2 configured"
    echo ""
elif [ "$RUN_ITERM2" != "1" ]; then
    print_warning "Skipping iTerm2 configuration because RUN_ITERM2=0"
    echo ""
fi

# 11. Sync Neovim plugins (optional)
if [ "$RUN_LAZY_SYNC" = "1" ] && command -v nvim &> /dev/null; then
    print_info "Syncing Neovim plugins..."
    nvim --headless "+Lazy! sync" +qa
    print_success "Neovim plugins synced"
elif [ "$RUN_LAZY_SYNC" != "1" ]; then
    print_warning "Skipping Lazy sync because RUN_LAZY_SYNC=0"
else
    print_warning "Neovim is not installed; skipping Lazy sync"
fi
echo ""

# 12. Final validation
print_info "Validating configuration..."
zsh -n "$DOTFILES_DIR/zshrc"
verify_nvim_config
print_success "Validation completed"
echo ""

# 13. Finish
echo -e "${GREEN}"
cat << "EOF"
✓ Installation completed!
EOF
echo -e "${NC}"

print_info "Next steps:"
echo ""
echo "  1. Restart your terminal or run: source ~/.zshrc"
echo "  2. Restart iTerm2 so it loads its preferences from the repo"
echo "  3. Finish the manual steps in docs/MACOS_SETUP.md"
echo "  4. Always edit the repo: $DOTFILES_DIR"
echo ""
