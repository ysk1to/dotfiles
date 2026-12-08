# export LANG=en_US.UTF-8

# PATH の重複を自動で取り除く（tmux の入れ子シェルなどで二重に追加されるため）
typeset -U path PATH

# Set PATH, MANPATH, etc., for Homebrew.
eval "$(/opt/homebrew/bin/brew shellenv)"

# anyenv
eval "$(anyenv init -)"

# java
export PATH="/opt/homebrew/opt/openjdk/bin:$PATH"

# golang
export PATH="$GOENV_ROOT/shims:$PATH"

# local bin
export PATH="$HOME/bin:$PATH"

# 自動開発（非公開の別リポジトリ ~/claude-auto-dev）のスクリプト。~/bin に残る古い同名のスクリプトより先に見つかるよう、前に足す
[ -d "$HOME/claude-auto-dev/bin" ] && export PATH="$HOME/claude-auto-dev/bin:$PATH"

[ -f ~/.zprofile.local  ] && . ~/.zprofile.local
