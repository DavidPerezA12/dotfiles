# Powerlevel10k startup guard. Keep this close to the top of ~/.zshrc so prompt
# behavior is decided before Oh My Zsh or version managers can change it.
_dotfiles_has_terminal() {
  [[ -t 0 || -t 1 || -t 2 || -n "${DOTFILES_FORCE_TERMINAL:-}" ]]
}

if [[ "${_DOTFILES_ZSHRC_LOADED_PID:-}" == "$$" ]] &&
   { [[ -n "${ZSH_THEME:-}" ]] || (( $+functions[p10k] )) || ! _dotfiles_has_terminal; }; then
  return
fi
typeset -g _DOTFILES_ZSHRC_LOADED_PID="$$"

# Instant prompt stays off. It replays a cached prompt frame before zshrc
# finishes, and a stale cache makes iTerm open with a layout that then jumps.
# The cache under ~/.cache/p10k-instant-prompt-* is never sourced.
typeset -g POWERLEVEL9K_INSTANT_PROMPT=off

# Oh My Zsh. Load Powerlevel10k only when a real terminal is attached; scripts
# and editors that start zsh non-interactively get a plain, theme-less shell.
export ZSH="$HOME/.oh-my-zsh"

if [[ -o interactive ]] && _dotfiles_has_terminal; then
  ZSH_THEME="powerlevel10k/powerlevel10k"
else
  ZSH_THEME=""
fi

# Skip untracked files in the prompt's dirty check; large repos stay fast.
DISABLE_UNTRACKED_FILES_DIRTY="true"

plugins=(git zsh-autosuggestions zsh-syntax-highlighting)

if [[ -r "$ZSH/oh-my-zsh.sh" ]]; then
  source "$ZSH/oh-my-zsh.sh"
fi

# Keep PATH stable and unique. `path` is zsh's array view of PATH.
typeset -U path PATH

path_prepend() {
  [[ -d "$1" ]] && path=("$1" $path)
}

path_append() {
  [[ -d "$1" ]] && path=($path "$1")
}

path_prune_missing() {
  local -a existing_path=()
  local dir

  for dir in $path; do
    [[ -d "$dir" ]] && existing_path+=("$dir")
  done

  path=("${existing_path[@]}")
}

# Homebrew is in /opt/homebrew on Apple Silicon and /usr/local on Intel.
for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew; do
  if [[ -x $brew_bin ]] && (( ! $+commands[brew] )); then
    eval "$($brew_bin shellenv)"
    break
  fi
done
unset brew_bin
brew_prefix="${HOMEBREW_PREFIX:-/opt/homebrew}"

export BUN_INSTALL="$HOME/.bun"
export NVM_DIR="$HOME/.nvm"
path_prepend "$HOME/.local/bin"
path_prepend "$HOME/.opencode/bin"
path_prepend "$BUN_INSTALL/bin"
path_prepend "$brew_prefix/opt/curl/bin"
# `java` is the latest openjdk; without it (e.g. only openjdk@17), use that.
if [[ -d "$brew_prefix/opt/openjdk/bin" ]]; then
  path_prepend "$brew_prefix/opt/openjdk/bin"
else
  path_prepend "$brew_prefix/opt/openjdk@17/bin"
fi
path_prepend "$brew_prefix/opt/libpq/bin"
path_append "$HOME/.local/share/nvim/mason/bin"

# Android SDK, from android-commandlinetools in the Brewfile. Gradle and the
# SDK tools use JDK 17 through JAVA_HOME; `java` stays the latest openjdk.
if [[ -d "$brew_prefix/share/android-commandlinetools" ]]; then
  export ANDROID_HOME="$brew_prefix/share/android-commandlinetools"
  export ANDROID_SDK_ROOT="$ANDROID_HOME"
  [[ -d "$brew_prefix/opt/openjdk@17" ]] &&
    export JAVA_HOME="$brew_prefix/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home"
  path_append "$ANDROID_HOME/cmdline-tools/latest/bin"
  path_append "$ANDROID_HOME/platform-tools"
  path_append "$ANDROID_HOME/emulator"
fi

path_prune_missing

unfunction path_prepend path_append path_prune_missing
unset brew_prefix

if (( $+commands[nvim] )); then
  export EDITOR="nvim"
  export VISUAL="nvim"
  export GIT_EDITOR="nvim"
fi

# bun completions
[[ -s "$BUN_INSTALL/_bun" ]] && source "$BUN_INSTALL/_bun"

# nvm is useful but expensive to load on every new terminal. Load it on demand.
if [[ -s "$NVM_DIR/nvm.sh" ]]; then
  nvm() {
    unfunction nvm
    source "$NVM_DIR/nvm.sh"
    [[ -s "$NVM_DIR/bash_completion" ]] && source "$NVM_DIR/bash_completion"
    nvm "$@"
  }

  for _nvm_cmd in node npm npx corepack; do
    if ! (( $+commands[$_nvm_cmd] )); then
      eval "${_nvm_cmd}() { unfunction node npm npx corepack 2>/dev/null; source \"\$NVM_DIR/nvm.sh\"; [[ -s \"\$NVM_DIR/bash_completion\" ]] && source \"\$NVM_DIR/bash_completion\"; ${_nvm_cmd} \"\$@\"; }"
    fi
  done
  unset _nvm_cmd
fi

# To customize prompt, run `p10k configure` or edit ~/.p10k.zsh.
if [[ -o interactive ]] && _dotfiles_has_terminal && [[ -f ~/.p10k.zsh ]]; then
  source ~/.p10k.zsh
fi

unfunction _dotfiles_has_terminal

alias xcode='open -a Xcode.app'

# Claude Code without permission prompts.
alias claude-yolo='claude --dangerously-skip-permissions'

# iTerm2 shell integration. Needed for Cmd+D / Cmd+T to reuse the current
# directory (OSC 7), semantic marks and other profile features.
if [[ -o interactive && -s "$HOME/.iterm2_shell_integration.zsh" ]]; then
  source "$HOME/.iterm2_shell_integration.zsh"
fi

# Vite+ (https://viteplus.dev), only where it's installed.
[[ -r "$HOME/.config/vite-plus/env" ]] && . "$HOME/.config/vite-plus/env"

# cmux: one workspace per machine (docs/CMUX.md). Inside cmux, a terminal whose
# workspace title starts with "Mac mini" or "PC Legion" (case-insensitive, e.g.
# the "Mac Mini M1 8gb" layout) connects to that machine over SSH by itself,
# also when cmux restores the workspace on relaunch. A layout's tab can ask for
# a command there with CONECTAR in its "env" (e.g. "legion btop").
# `conectar [mini|legion [command...]]` does the same in the current terminal;
# with a command, it runs it there and then leaves a shell open (zsh on the
# mini, PowerShell on the Legion). Uses the `macmini` and `legion` SSH hosts.
# If the connection drops (ssh exits with 255), it retries every 5 s, up to
# 12 times in a row (Ctrl-C stops it). Leaving with `exit` doesn't retry.
# On the mini itself none of this connects anywhere: it has its own scripts.
_cmux_en_mini() {
  [[ "$(sysctl -n hw.model 2>/dev/null)" == Macmini* ]]
}
_cmux_titulo() {
  cmux current-workspace --json 2>/dev/null | plutil -extract workspace.title raw -o - - 2>/dev/null
}
_cmux_orden_maquina() {
  case "${1:l}" in
    "mac mini"*)  _cmux_en_mini && return 1; reply=(macmini) ;;
    "pc legion"*) reply=(legion pwsh -NoLogo) ;;
    *) return 1 ;;
  esac
}
conectar() {
  local titulo inicio rc intentos=0
  local -a orden reply
  case "${1:l}" in
    mini|macmini) titulo="Mac mini" ;;
    legion)       titulo="PC Legion" ;;
    "")           titulo="$(_cmux_titulo)" ;;
    *) echo "usage: conectar [mini|legion [command...]]" >&2; return 1 ;;
  esac
  (( $# )) && shift
  if ! _cmux_orden_maquina "$titulo"; then
    echo "conectar: '$titulo' is not another machine" >&2; return 1
  fi
  orden=("${reply[@]}")
  if (( $# )); then
    if [[ "${orden[1]}" == legion ]]; then
      orden+=(-NoExit -Command "$@")
    else
      orden+=("zsh -lc '$*; exec zsh -l'")
    fi
  fi
  while true; do
    inicio=$SECONDS
    ssh -t -o ConnectTimeout=8 -o ServerAliveInterval=15 -o ServerAliveCountMax=4 "${orden[@]}"
    rc=$?
    (( rc == 255 )) || return $rc
    (( SECONDS - inicio > 30 )) && intentos=0
    if (( ++intentos > 12 )); then
      echo "conectar: no connection to $titulo. Run conectar to try again." >&2
      return 255
    fi
    echo "conectar: lost the connection to $titulo; retry $intentos/12 in 5 s (Ctrl-C to stop)" >&2
    sleep 5
  done
}
if [[ -o interactive && -n "$CMUX_WORKSPACE_ID" && -z "$SSH_CONNECTION" && -z "$TMUX" ]] &&
   (( $+commands[cmux] )) && ! _cmux_en_mini; then
  if [[ -n "$CONECTAR" ]]; then
    conectar ${(z)CONECTAR}
  else
    _cmux_orden_maquina "$(_cmux_titulo)" && conectar
  fi
fi
(( $+commands[mini] )) || alias mini='conectar mini'
(( $+commands[legion] )) || alias legion='conectar legion'
