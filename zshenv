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
