#!/bin/bash
# PR の自動レビュー（.github/workflows/pr-review.yml）と設定（.github/pr-review.conf）のテスト。実行: tests/pr-review-workflow.test.sh
# マージの判定は、claude-auto-dev の main から取得する共通の段（.github/pr-review/merge-blockers.sh）にある（#270）。
# 共通の段の中身のテストは claude-auto-dev の tests/pr-review/ にあるので、ここではこのリポジトリの側の取り込み方だけを確かめる。

cd "$(dirname "$0")/.." || exit 1
failures=0
wf=.github/workflows/pr-review.yml
conf=.github/pr-review.conf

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

# conf の守るファイル。claude/ は Claude Code のグローバルな設定（CLAUDE.md・スキル・権限・hooks）
protected_re=$(sed -n 's/^PROTECTED_RE=//p' "$conf" 2>/dev/null)
assert_eq "conf の PROTECTED_RE は .github/・.claude/・claude/ を守る" '^(\.github/|\.claude/|claude/)' "$protected_re"
assert_eq "conf は KEY=値 の行だけ" 0 "$(grep -cvE '^[A-Z_]+=|^#|^$' "$conf" 2>/dev/null)"

# followups を受け付ける判定（jq の test）は、conf の PROTECTED_RE と同じにする（jq の文字列の中なので \ は2つ）
jq_re=$(printf '%s' "$protected_re" | sed 's/\\/\\\\/g')
assert_eq "followups の判定は conf の PROTECTED_RE と同じ" 1 "$(grep -cF "select(.file | test(\"$jq_re\"))" "$wf")"

# shellcheck disable=SC2016 # ワークフローの中の文字列そのものを探す
assert_eq "「マージするか決める」は、取得した merge-blockers.sh を呼ぶ" 1 "$(grep -cF 'bash "$PR_REVIEW_DIR/merge-blockers.sh" "$PR"' "$wf")"
assert_eq "このリポジトリの古い判定のスクリプトを呼ばない" 0 "$(grep -c '\.github/scripts/' "$wf")"
assert_eq "古い判定のスクリプトは消してある" no "$([ -e .github/scripts/pr-review-merge-blockers.sh ] && echo yes || echo no)"

# 共通の枠（claude-auto-dev の .github/pr-review/template.yml と同じにする所）がそろっている
for name in prev fetch fallback; do
  assert_eq "共通の枠 $name の始まりと終わりが1つずつある" "1 1" \
    "$(grep -c "# >>> pr-review 共通: $name\$" "$wf") $(grep -c "# <<< pr-review 共通: $name\$" "$wf")"
done
assert_eq "共通の段の版をコメントに書く" 1 "$(grep -c '共通の段: ' "$wf")"

[ "$failures" -eq 0 ] || { echo "$failures 件失敗"; exit 1; }
echo "すべて通りました"
