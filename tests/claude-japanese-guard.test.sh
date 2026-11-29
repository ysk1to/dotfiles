#!/bin/bash
# bin/claude-japanese-guard のテスト。実行: tests/claude-japanese-guard.test.sh

cd "$(dirname "$0")/.." || exit 1
bin="$PWD/bin"
failures=0

tmp_root=$(mktemp -d)
trap 'rm -rf "$tmp_root"' EXIT
transcript="$tmp_root/session.jsonl"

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

# 本人のプロンプトのあとに、ツールを1回呼んで、引数の文を順に応答の本文として返した会話ログを書く
write_transcript() {
  {
    jq -cn '{type: "user", message: {role: "user", content: "前のプロンプト"}}'
    jq -cn '{type: "assistant", message: {content: [{type: "text", text: "This is an old English reply from the previous turn, which must not be checked again by the hook."}]}}'
    jq -cn '{type: "user", message: {role: "user", content: "進めてください"}}'
    jq -cn '{type: "assistant", message: {content: [{type: "tool_use", id: "t1", name: "Bash", input: {command: "ls"}}]}}'
    jq -cn '{type: "user", message: {role: "user", content: [{type: "tool_result", tool_use_id: "t1", content: "a b c"}]}}'
    for text in "$@"; do
      jq -cn --arg text "$text" '{type: "assistant", message: {content: [{type: "text", text: $text}]}}'
    done
  } > "$transcript"
}

# $1 は stop_hook_active（省けば false）
run() {
  jq -n --arg transcript "$transcript" --argjson active "${1:-false}" \
    '{session_id: "s1", transcript_path: $transcript, hook_event_name: "Stop", stop_hook_active: $active}' |
    "$bin/claude-japanese-guard"
}

english="I opened PR #289 to switch to the keibai-archive approach, and its automated review is running. I'll report the result when it comes back."
japanese="PR #289 を作りました。今、自動レビューが動いていて、結果が出たらお知らせします。"

# 英語の応答なら、止めて日本語で書き直すよう伝える
write_transcript "$english"
out=$(run)
assert_eq "英語の応答で止める" "block" "$(echo "$out" | jq -r '.decision')"
assert_eq "日本語で書き直すよう伝える" "yes" "$(echo "$out" | jq -r '.reason' | grep -q '日本語' && echo yes || echo no)"

# 日本語の応答なら何も出さない
write_transcript "$japanese"
assert_eq "日本語の応答では止めない" "" "$(run)"

# コードの囲み・インラインのコード・URL は数えない
write_transcript "$(printf '%s\n```go\nfunc main() { fmt.Println("hello world, this is a long English line of code") }\n```\n`internal/store/load.go` の `LoadBlobs` を直しました: https://github.com/ysk1to/dotfiles/pull/123/files' "直したところ:")"
assert_eq "コードと URL の多い日本語の応答では止めない" "" "$(run)"

# 英字の少ない短い応答は止めない
write_transcript "OK, done."
assert_eq "短い応答では止めない" "" "$(run)"

# 前のターンの英語の応答は見ない（このターンに日本語で答えていれば止めない）
write_transcript "$japanese"
assert_eq "前のターンの応答は見ない" "" "$(run)"

# ターンの途中の本文も見る（最後が日本語でも、途中に長い英語があれば止める）
write_transcript "$english" "$japanese"
assert_eq "ターンの途中の英語でも止める" "block" "$(run | jq -r '.decision')"

# 止めたあとの書き直し（stop_hook_active）では、もう止めない
write_transcript "$english"
assert_eq "書き直しのあとは止めない" "" "$(run true)"

# 入力に last_assistant_message があれば、それを見る
write_transcript "$japanese"
out=$(jq -n --arg transcript "$transcript" --arg msg "$english" \
  '{transcript_path: $transcript, hook_event_name: "Stop", stop_hook_active: false, last_assistant_message: $msg}' |
  "$bin/claude-japanese-guard")
assert_eq "last_assistant_message の英語で止める" "block" "$(echo "$out" | jq -r '.decision')"

# 会話ログがなければ何もしない
assert_eq "会話ログがなければ何も出さない" "" "$(echo '{"stop_hook_active": false}' | "$bin/claude-japanese-guard")"

[ "$failures" -eq 0 ] || { echo "$failures 件失敗"; exit 1; }
echo "すべて成功"
