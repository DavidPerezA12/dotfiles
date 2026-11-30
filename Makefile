SHELL := /usr/bin/env bash
export HOMEBREW_NO_ENV_HINTS := 1

.PHONY: help install quick verify lint test brew-check brew-check-mini apps-check macos cmux nvim-sync nvim-health

help:
	@printf '%s\n' 'Targets:'
	@printf '  %-12s %s\n' 'install' 'Run the full installer'
	@printf '  %-12s %s\n' 'quick' 'Relink config only; no downloads or app settings'
	@printf '  %-12s %s\n' 'verify' 'Lint, Brewfile, and the installer checks (links, SSH, iTerm2, prompt, Neovim)'
	@printf '  %-12s %s\n' 'lint' 'shellcheck and shell syntax'
	@printf '  %-12s %s\n' 'brew-check-mini' 'Check the reference mini Homebrew inventory without installing'
	@printf '  %-12s %s\n' 'test' 'Test installer modes in a temporary home, without downloads'
	@printf '  %-12s %s\n' 'brew-check' 'Check that everything in Brewfile is installed'
	@printf '  %-12s %s\n' 'apps-check' 'List the apps in Brewfile.apps that are missing (never fails)'
	@printf '  %-12s %s\n' 'macos' 'Apply my macOS settings'
	@printf '  %-12s %s\n' 'cmux' 'Include cmux appearance config and link fans; then reload cmux'
	@printf '  %-12s %s\n' 'nvim-sync' 'Update Neovim plugins'
	@printf '  %-12s %s\n' 'nvim-health' 'Open Neovim health check to read it'

install:
	./install.sh

quick:
	./install.sh --links-only

# install.sh --verify already checks the symlinks, the SSH include, iTerm2,
# zsh syntax, the prompt and the Neovim config path.
verify: lint brew-check
	./install.sh --verify

lint:
	shellcheck install.sh scripts/macos-defaults.sh
	bash -n install.sh
	zsh -n zshrc
	zsh -n zprofile
	zsh -n p10k.zsh
	zsh -n bin/fans

test:
	python3 tests/test_installer.py

brew-check:
	brew bundle check --no-upgrade --file ./Brewfile

brew-check-mini:
	brew bundle check --no-upgrade --file ./Brewfile.mini

# Apps are optional and AlDente is laptop-only, so this only reports.
apps-check:
	-brew bundle check --no-upgrade --verbose --file ./Brewfile.apps

macos:
	./scripts/macos-defaults.sh

cmux:
	@set -eu; \
	config="$$HOME/Library/Application Support/com.cmuxterm.app/config.ghostty"; \
	include='config-file = $(CURDIR)/config/cmux/appearance.ghostty'; \
	mkdir -p "$$(dirname "$$config")"; \
	if ! grep -Fqx "$$include" "$$config" 2>/dev/null; then \
		if [ -f "$$config" ]; then cp "$$config" "$$config.$$(date +%Y%m%d-%H%M%S).bak"; fi; \
		printf '\n%s\n' "$$include" >> "$$config"; \
	fi; \
	fans="$$HOME/.local/bin/fans"; \
	mkdir -p "$$HOME/.local/bin"; \
	if [ -e "$$fans" ] && [ ! -L "$$fans" ]; then cp "$$fans" "$$fans.$$(date +%Y%m%d-%H%M%S).bak"; fi; \
	ln -sfn "$(CURDIR)/bin/fans" "$$fans"

nvim-sync:
	nvim --headless "+Lazy! sync" +qa

# Interactive on purpose: checkhealth always exits 0, so it's for reading, not
# for verify.
nvim-health:
	nvim +checkhealth
