#!/bin/bash
# bin/claude-empty-body-guard のテスト。実行: tests/claude-empty-body-guard.test.sh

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

# Bash のコマンド（$1）と cwd（$2）を PreToolUse の入力にして hook に渡し、終了コードを返す。標準エラーは $tmp_root/stderr に残す
run() {
  jq -n --arg command "$1" --arg cwd "${2:-$tmp_root}" \
    '{session_id: "s1", hook_event_name: "PreToolUse", tool_name: "Bash", cwd: $cwd, tool_input: {command: $command}}' |
    "$bin/claude-empty-body-guard" 2> "$tmp_root/stderr"
  echo $?
}

: > "$tmp_root/empty.md"
printf '  \n\t\n' > "$tmp_root/blank.md"
printf '## 何をするか\n直す\n' > "$tmp_root/body.md"

# 本文のファイルが空・空白だけ・無いときは止める
assert_eq "gh issue edit --body-file の空のファイルで止める" "2" "$(run "gh issue edit 3 --body-file $tmp_root/empty.md")"
assert_eq "止めた理由にファイルの名前を出す" "yes" "$(grep -q 'empty.md' "$tmp_root/stderr" && echo yes || echo no)"
assert_eq "gh issue edit -F の空白だけのファイルで止める" "2" "$(run "gh issue edit 3 -R o/r -F $tmp_root/blank.md")"
assert_eq "gh pr edit --body-file= の空のファイルで止める" "2" "$(run "gh pr edit 3 --body-file=$tmp_root/empty.md")"
assert_eq "gh pr edit の無いファイルで止める" "2" "$(run "gh pr edit 3 --body-file \"$tmp_root/missing.md\"")"
assert_eq "相対パスは cwd から読む" "2" "$(run "gh issue edit 3 --body-file empty.md" "$tmp_root")"
assert_eq "ほかのコマンドのあとの gh issue edit も見る" "2" \
  "$(run "gh issue view 3 --json body -q .body > /dev/null && gh issue edit 3 -F $tmp_root/empty.md")"

# --body に空の文字列を渡したときは止める
assert_eq "gh issue edit --body '' で止める" "2" "$(run "gh issue edit 3 --body ''")"
assert_eq "gh pr edit -b \"\" で止める" "2" "$(run 'gh pr edit 3 -b ""')"
assert_eq "gh issue edit --body= '' で止める" "2" "$(run "gh issue edit 3 --body=''")"

# 止めないもの
assert_eq "中身のあるファイルは止めない" "0" "$(run "gh issue edit 3 --body-file $tmp_root/body.md")"
assert_eq "中身のある --body は止めない" "0" "$(run "gh pr edit 3 --body '## 概要'")"
assert_eq "標準入力（--body-file -）は止めない" "0" "$(run "gh issue edit 3 --body-file - < /dev/null")"
assert_eq "本文を変えない edit は止めない" "0" "$(run "gh issue edit 3 --add-label in-progress")"
assert_eq "gh issue create は止めない" "0" "$(run "gh issue create --title t --body-file $tmp_root/empty.md")"
assert_eq "gh pr create は止めない" "0" "$(run "gh pr create --title t --body ''")"
assert_eq "ほかのコマンドの -F は見ない" "0" \
  "$(run "git commit -F $tmp_root/empty.md && gh issue edit 3 --add-label x")"
# shellcheck disable=SC2016 # コマンドの文字列そのものを渡すので、展開しない
assert_eq "変数のパスは判定できないので止めない" "0" "$(run 'gh issue edit 3 --body-file "$body"')"
assert_eq "同じコマンドで先に書くファイルは止めない" "0" \
  "$(run "$(printf 'cat >| %s/new.md <<EOF\n本文\nEOF\ngh issue edit 3 --body-file %s/new.md' "$tmp_root" "$tmp_root")")"
assert_eq "止めないときは何も出さない" "" "$(cat "$tmp_root/stderr")"

if [ "$failures" -gt 0 ]; then
  echo "$failures failure(s)"
  exit 1
fi
echo "all passed"
