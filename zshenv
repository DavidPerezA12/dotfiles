# Non-login shells, such as `ssh host 'cmd'`, skip zprofile and would miss
# Homebrew (/opt/homebrew on Apple Silicon, /usr/local on Intel) and
# ~/.local/bin. Login shells get the full PATH from zprofile and zshrc.
if [[ ! -o login ]]; then
  for _dir in /usr/local/sbin /usr/local/bin /opt/homebrew/sbin /opt/homebrew/bin "$HOME/.local/bin"; do
    [[ -d $_dir ]] && path=("$_dir" $path)
  done
  unset _dir
  typeset -U path PATH
fi

# Vite+ (https://viteplus.dev), only where it's installed. In zshenv so that
# scripts and `ssh host cmd` find `vp` too, not only interactive shells.
[[ -r "$HOME/.config/vite-plus/env" ]] && . "$HOME/.config/vite-plus/env"
