#!/bin/bash
# bin/claude-signature-guard のテスト。実行: tests/claude-signature-guard.test.sh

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

# Bash のコマンド（$1）を PreToolUse の入力にして hook に渡し、終了コードを返す。標準エラーは $tmp_root/stderr に残す
run() {
  jq -n --arg command "$1" '{session_id: "s1", hook_event_name: "PreToolUse", tool_name: "Bash", tool_input: {command: $command}}' |
    "$bin/claude-signature-guard" 2> "$tmp_root/stderr"
  echo $?
}

# コミットのメッセージの行の頭に Co-Authored-By があれば止める
assert_eq "git commit -m の Co-Authored-By で止める" "2" \
  "$(run "$(printf 'git commit -m "🤖 [fix] 直す\n\nCo-Authored-By: Claude <noreply@anthropic.com>"')")"
assert_eq "止めた理由に署名行を出す" "yes" "$(grep -q 'Co-Authored-By' "$tmp_root/stderr" && echo yes || echo no)"
# shellcheck disable=SC2016 # コマンドの文字列そのものを渡すので、展開しない
assert_eq "ヒアドキュメントのメッセージの Co-Authored-By で止める" "2" \
  "$(run "$(printf 'git commit -m "$(cat <<EOF\n🤖 [fix] 直す\n\n  co-authored-by: Claude <noreply@anthropic.com>\nEOF\n)"')")"

# -F で渡したメッセージのファイルも見る
printf '🤖 [fix] 直す\n\nCo-Authored-By: Claude <noreply@anthropic.com>\n' > "$tmp_root/msg.txt"
assert_eq "git commit -F のファイルの Co-Authored-By で止める" "2" "$(run "git commit -F $tmp_root/msg.txt")"
assert_eq "git commit --file= のファイルの Co-Authored-By で止める" "2" "$(run "cd /tmp && git commit -q --file=$tmp_root/msg.txt")"

# PR の本文の行の頭に Generated with Claude Code があれば止める
assert_eq "gh pr create --body の署名で止める" "2" \
  "$(run "$(printf 'gh pr create --title t --body "## 概要\n直す\n\n🤖 Generated with [Claude Code](https://claude.com/claude-code)"')")"
printf '## 概要\n直す\n\n🤖 Generated with [Claude Code](https://claude.com/claude-code)\n' > "$tmp_root/body.md"
assert_eq "gh pr create --body-file のファイルの署名で止める" "2" "$(run "gh pr create --title t --body-file $tmp_root/body.md")"
assert_eq "gh pr edit -F のファイルの署名で止める" "2" "$(run "gh pr edit 3 -F $tmp_root/body.md")"

# 署名のないもの、文の中で触れるだけのもの、ほかのコマンドは止めない
assert_eq "署名のないコミットは止めない" "0" "$(run 'git commit -m "🤖 [fix] 直す"')"
# shellcheck disable=SC2016 # コマンドの文字列そのものを渡すので、展開しない
assert_eq "文の中で Co-Authored-By に触れるだけのコミットは止めない" "0" \
  "$(run 'git commit -m "🤖 [add] `Co-Authored-By:` の行を止める hook を足す"')"
# shellcheck disable=SC2016 # コマンドの文字列そのものを渡すので、展開しない
printf '## 概要\n`Generated with Claude Code` の行を止める。\n' > "$tmp_root/mention.md"
assert_eq "文の中で署名に触れるだけの PR は止めない" "0" "$(run "gh pr create --title t --body-file $tmp_root/mention.md")"
assert_eq "コミットでも PR でもないコマンドは止めない" "0" \
  "$(run "$(printf 'cat > note.txt <<EOF\nCo-Authored-By: Claude <noreply@anthropic.com>\nEOF')")"
assert_eq "ない -F のファイルでは止めない" "0" "$(run "git commit -F $tmp_root/missing.txt")"
assert_eq "止めないときは何も出さない" "" "$(cat "$tmp_root/stderr")"

if [ "$failures" -gt 0 ]; then
  echo "$failures failure(s)"
  exit 1
fi
echo "all passed"
