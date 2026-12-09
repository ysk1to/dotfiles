#!/bin/bash
# .github/scripts/pr-review-merge-blockers.sh のテスト。実行: tests/pr-review-merge-blockers.test.sh
# PR の自動レビューの「マージするか決める」で、守るべきファイルとラベルを確かめる段を、偽の gh で動かす。
# 変更されたファイルの一覧やラベルが取れないときに、マージを止める理由が出ることを確かめる（#267）。

cd "$(dirname "$0")/.." || exit 1
failures=0
script="$PWD/.github/scripts/pr-review-merge-blockers.sh"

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

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

# 偽の gh。呼ばれた引数を calls に1行ずつ残す。
# ファイルの一覧（gh api .../files）は、FILES_FAIL 回まで失敗してから FILES を返す（FILES_FAIL=always は毎回失敗）。
# ラベル（gh pr view --json labels）は、LABELS_FAIL=1 なら失敗し、そうでなければ LABELS を返す
cat > "$tmp/bin/gh" <<'EOF'
#!/bin/bash
echo "$*" >> "$FAKE_DIR/calls"
case "$1 $2" in
  "api "*/files)
    n=$(($(cat "$FAKE_DIR/files_count" 2>/dev/null || echo 0) + 1))
    echo "$n" > "$FAKE_DIR/files_count"
    if [ "$FILES_FAIL" = always ] || [ "$n" -le "${FILES_FAIL:-0}" ]; then
      echo "could not find pull request diff: HTTP 504: 504 Gateway Timeout" >&2
      exit 1
    fi
    printf '%s' "$FILES"
    ;;
  "pr view")
    if [ "${LABELS_FAIL:-0}" = 1 ]; then
      echo "HTTP 502: Bad Gateway" >&2
      exit 1
    fi
    printf '%s' "$LABELS"
    ;;
  *) echo "unexpected: $*" >&2; exit 1 ;;
esac
EOF
chmod +x "$tmp/bin/gh"

# 偽の gh で1回動かす。出力（マージを止める理由。1行1件）を out に、終了コードを rc に残す
run() {
  rm -f "$tmp/calls" "$tmp/files_count"
  env PATH="$tmp/bin:$PATH" FAKE_DIR="$tmp" GITHUB_REPOSITORY=owner/repo PR_REVIEW_RETRY_WAIT=0 "$@" \
    bash "$script" 12 > "$tmp/out" 2> "$tmp/err"
  rc=$?
}
files_calls() { cat "$tmp/calls" 2>/dev/null | grep -c "^api .*/files"; }

run FILES=$'README.md\nbin/claude-team\n' LABELS=$'auto-dev\n'
assert_eq "守るべきファイルもラベルもなければ、理由を出さない" "" "$(cat "$tmp/out")"
assert_eq "守るべきファイルもラベルもなければ、0 で終わる" 0 "$rc"
assert_eq "ファイルの一覧は、差分の本文を使わない API（pulls/<番号>/files）で取る" 1 "$(grep -c '^api repos/owner/repo/pulls/12/files .*--paginate' "$tmp/calls")"

run FILES=$'README.md\nclaude/skills/yomiyasu/SKILL.md\n.github/workflows/pr-review.yml\n' LABELS=''
assert_eq "守るべきファイルがあれば、そのファイルを理由に出す" \
  "自動レビューや Claude Code の設定にかかわるファイルを変更しています: claude/skills/yomiyasu/SKILL.md .github/workflows/pr-review.yml" "$(cat "$tmp/out")"

run FILES=$'claude/CLAUDE.md\n.claude/engineer.md\ndocs/claude/memo.md\nbin/claude-team\nvscode/.github/x\n' LABELS=''
assert_eq "claude/・.claude/・.github/ はルートのものだけを守る" \
  "自動レビューや Claude Code の設定にかかわるファイルを変更しています: claude/CLAUDE.md .claude/engineer.md" "$(cat "$tmp/out")"

run FILES_FAIL=always FILES='' LABELS=''
assert_eq "ファイルの一覧が取れなければ、マージを止める理由を出す" \
  "変更されたファイルの一覧を取得できませんでした" "$(cat "$tmp/out")"
assert_eq "ファイルの一覧が取れなくても、理由を出せたら 0 で終わる" 0 "$rc"
assert_eq "ファイルの一覧は、取れるまで3回までくり返す" 3 "$(files_calls)"

run FILES_FAIL=2 FILES=$'claude/settings.json\n' LABELS=''
assert_eq "一時的な失敗のあとに取れたら、取れた一覧で判定する" \
  "自動レビューや Claude Code の設定にかかわるファイルを変更しています: claude/settings.json" "$(cat "$tmp/out")"
assert_eq "取れたら、そこでくり返しをやめる" 3 "$(files_calls)"

run FILES=$'README.md\n' LABELS=$'auto-dev\nno-auto-merge\n'
# shellcheck disable=SC2016 # バッククォートは、理由の文面そのもの
assert_eq "no-auto-merge のラベルがあれば、理由に出す" '`no-auto-merge` ラベルが付いています' "$(cat "$tmp/out")"

run FILES=$'README.md\n' LABELS=$'no-auto-merge-later\n'
assert_eq "ラベルの名前は完全に一致するものだけを数える" "" "$(cat "$tmp/out")"

run FILES=$'README.md\n' LABELS_FAIL=1
assert_eq "ラベルが取れなければ、マージを止める理由を出す" "ラベルを取得できませんでした" "$(cat "$tmp/out")"

run FILES_FAIL=always FILES='' LABELS_FAIL=1
assert_eq "どちらも取れなければ、両方の理由を出す" \
  $'変更されたファイルの一覧を取得できませんでした\nラベルを取得できませんでした' "$(cat "$tmp/out")"

rm -f "$tmp/calls"
if env PATH="$tmp/bin:$PATH" FAKE_DIR="$tmp" bash "$script" > "$tmp/out" 2>&1; then no_pr=0; else no_pr=1; fi
assert_eq "PR の番号がなければ、失敗で終わる" 1 "$no_pr"

# ワークフローがこのスクリプトを使い、gh pr diff の結果で判定する書き方が残っていないこと
wf=.github/workflows/pr-review.yml
# shellcheck disable=SC2016 # $PR は、ワークフローの中の文字列そのものを探す
assert_eq "ワークフローの「マージするか決める」は、このスクリプトを呼ぶ" 1 "$(grep -c 'bash .github/scripts/pr-review-merge-blockers.sh "$PR"' "$wf")"
# shellcheck disable=SC2016
assert_eq "ワークフローは、gh pr diff でファイルの一覧を取らない" 0 "$(grep -c 'gh pr diff "\$PR" --name-only' "$wf")"

[ "$failures" -eq 0 ] || { echo "$failures 件失敗"; exit 1; }
echo "すべて通りました"
