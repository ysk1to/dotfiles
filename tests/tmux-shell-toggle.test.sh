#!/bin/bash
# bin/tmux-shell-toggle のテスト。実行: tests/tmux-shell-toggle.test.sh
# tmux は偽物に差し替え、呼ばれ方を記録する。

cd "$(dirname "$0")/.." || exit 1
bin="$PWD/bin"
failures=0

tmp_root=$(mktemp -d)
trap 'rm -rf "$tmp_root"' EXIT

assert_eq() {
  if [ "$2" = "$3" ]; then
    echo "ok   $1"
  else
    echo "FAIL $1"
    echo "  expected: $2"
    echo "  actual:   $3"
    failures=$((failures + 1))
  fi
}
has() { if grep -qF -- "$2" <<< "$1"; then echo yes; else echo no; fi; }

# FAKE_SHELL はシェルのペイン（「ID 選択中なら1」）、FAKE_WATCH は監視のペインの ID、FAKE_PATH は今のペインのパス
setup() {
  tmp=$(mktemp -d "$tmp_root/XXXXXX")
  mkdir -p "$tmp/bin"
  export FAKE_LOG="$tmp/fake.log" PATH="$tmp/bin:$PATH" FAKE_SHELL='' FAKE_WATCH='' FAKE_PATH=/work/my-app
  cat > "$tmp/bin/tmux" <<'EOF'
#!/bin/bash
echo "tmux $*" >> "$FAKE_LOG"
case "$1 $*" in
  list-panes*@scratch_shell*) [ -z "$FAKE_SHELL" ] || echo "$FAKE_SHELL" ;;
  list-panes*@auto_dev_watch*) [ -z "$FAKE_WATCH" ] || echo "$FAKE_WATCH" ;;
  display*) echo "$FAKE_PATH" ;;
  split-window*) echo %9 ;;
esac
EOF
  chmod +x "$tmp/bin/tmux"
}
log() { cat "$FAKE_LOG"; }

# ---- 開く ----
setup
FAKE_WATCH=%7 "$bin/tmux-shell-toggle"
assert_eq "監視のペインがあれば、その下に半分の高さ（50%）で開く" "yes" "$(has "$(log)" 'tmux split-window -P -F #{pane_id} -v -l 50% -t %7 -c /work/my-app')"
assert_eq "開いたペインに印を付ける" "yes" "$(has "$(log)" 'tmux set -p -t %9 @scratch_shell 1')"
assert_eq "カーソルを移すため、-d を付けずに割る" "no" "$(has "$(log)" 'split-window -d')"

setup
"$bin/tmux-shell-toggle"
assert_eq "監視のペインがなければ、右下のペインの下に開く" "yes" "$(has "$(log)" 'tmux split-window -P -F #{pane_id} -v -l 50% -t {bottom-right} -c /work/my-app')"

setup
TMUX_SHELL_HEIGHT=8 FAKE_WATCH=%7 "$bin/tmux-shell-toggle"
assert_eq "高さは TMUX_SHELL_HEIGHT で変えられる" "yes" "$(has "$(log)" '-v -l 8 -t %7')"

# ---- 移る・閉じる ----
setup
FAKE_SHELL='%5 0' FAKE_WATCH=%7 "$bin/tmux-shell-toggle"
assert_eq "シェルにカーソルがなければ、シェルに移る" "yes" "$(has "$(log)" 'tmux select-pane -t %5')"
assert_eq "移るときは閉じない" "no" "$(has "$(log)" 'kill-pane')"
assert_eq "移るときは新しく開かない" "no" "$(has "$(log)" 'split-window')"

setup
FAKE_SHELL='%5 1' "$bin/tmux-shell-toggle"
assert_eq "シェルにカーソルがあれば、前にいたペインに戻ってから閉じる" "tmux select-pane -l|tmux kill-pane -t %5" "$(grep -E 'select-pane|kill-pane' "$FAKE_LOG" | paste -sd '|' -)"
assert_eq "閉じるときは新しく開かない" "no" "$(has "$(log)" 'split-window')"

[ "$failures" -eq 0 ] || exit 1
