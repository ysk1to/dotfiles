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


# shellcheck disable=SC2016 # ワークフローの中の文字列そのものを探す
assert_eq "「マージするか決める」は、取得した merge-blockers.sh を呼ぶ" 1 "$(grep -cF 'bash "$PR_REVIEW_DIR/merge-blockers.sh" "$PR"' "$wf")"
assert_eq "このリポジトリの古い判定のスクリプトを呼ばない" 0 "$(grep -c '\.github/scripts/' "$wf")"
assert_eq "古い判定のスクリプトは消してある" no "$([ -e .github/scripts/pr-review-merge-blockers.sh ] && echo yes || echo no)"

# 共通の枠（claude-auto-dev の .github/pr-review/template.yml と同じにする所）がそろっている
for name in prev fetch fallback reasons test-env followups-filter followups; do
  assert_eq "共通の枠 $name の始まりと終わりが1つずつある" "1 1" \
    "$(grep -c "# >>> pr-review 共通: $name\$" "$wf") $(grep -c "# <<< pr-review 共通: $name\$" "$wf")"
done
assert_eq "共通の段の版をコメントに書く" 1 "$(grep -c '共通の段: ' "$wf")"

# テストの結果などの理由は、取得した reasons.sh が出す（#273）。文言を直に書かない
# shellcheck disable=SC2016 # ワークフローの中の文字列そのものを探す
assert_eq "「マージするか決める」は、取得した reasons.sh を呼ぶ" 1 "$(grep -cF 'bash "$PR_REVIEW_DIR/reasons.sh"' "$wf")"
assert_eq "テストの結果の文言を直に書かない" 0 "$(grep -c 'Lint かテストが通りませんでした' "$wf")"
for key in CHECKS_REACHED UNTESTED UI SHOTS RUN_URL; do
  assert_eq "「マージするか決める」の env に $key を渡す" 1 "$(grep -cE "^          $key: " "$wf")"
done
# shellcheck disable=SC2016
assert_eq "env の CHECKS_REACHED は test ジョブの checks_reached" 1 \
  "$(grep -cF 'CHECKS_REACHED: ${{ needs.test.outputs.checks_reached }}' "$wf")"
# このリポジトリは、テストしないファイルや画面を出さないので空にする
for key in UNTESTED UI SHOTS; do
  assert_eq "env の $key は空" 1 "$(grep -cE "^          $key: \"\"\$" "$wf")"
done

# test ジョブは、道具の準備のあと、Lint の直前で reached=true を出し、checks_reached として渡す
# shellcheck disable=SC2016
assert_eq "test ジョブの outputs に checks_reached がある" 1 \
  "$(grep -cF 'checks_reached: ${{ steps.test.outputs.reached }}' "$wf")"
line_of() { grep -nF -- "$1" "$wf" | head -1 | cut -d: -f1; }
# shellcheck disable=SC2016
reached=$(line_of 'echo "reached=true" >> "$GITHUB_OUTPUT"')
brew=$(line_of 'brew install shellcheck')
lint=$(line_of "echo '\$ make lint'")
assert_eq "reached=true は道具の準備のあと、Lint の直前にある" yes \
  "$([ -n "$reached" ] && [ -n "$brew" ] && [ -n "$lint" ] && [ "$brew" -lt "$reached" ] && [ "$reached" -lt "$lint" ] && echo yes || echo no)"

# 古くなる記述（followups）の受け付けと Issue は、取得した followups.sh が行う（#275）。判定の正規表現と Issue の作成を直に書かない
# shellcheck disable=SC2016 # ワークフローの中の文字列そのものを探す
assert_eq "受け付けは、取得した followups.sh filter を呼ぶ" 1 "$(grep -cF 'bash "$PR_REVIEW_DIR/followups.sh" filter' "$wf")"
# shellcheck disable=SC2016
assert_eq "Issue は、取得した followups.sh issues で作る" 1 "$(grep -cF 'bash "$PR_REVIEW_DIR/followups.sh" issues' "$wf")"
assert_eq "受け付けの判定（jq の test）を直に書かない" 0 "$(grep -cF 'select(.file | test(' "$wf")"
assert_eq "Issue を直に作らない" 0 "$(grep -c 'gh issue create' "$wf")"
assert_eq "受け付けに失敗したら、理由にして止める" 1 "$(grep -c '古くなる記述を確かめられませんでした' "$wf")"
filter=$(line_of 'followups.sh" filter')
merge=$(line_of 'gh pr merge "$PR"')
issues=$(line_of 'followups.sh" issues')
assert_eq "受け付けはマージより前、Issue はマージより後" yes \
  "$([ -n "$filter" ] && [ -n "$merge" ] && [ -n "$issues" ] && [ "$filter" -lt "$merge" ] && [ "$merge" -lt "$issues" ] && echo yes || echo no)"
assert_eq "プロンプトに、FOLLOWUP_EXTRA_RE で足したものも書くとある" 1 "$(grep -c 'FOLLOWUP_EXTRA_RE で足したもの' "$wf")"

[ "$failures" -eq 0 ] || { echo "$failures 件失敗"; exit 1; }
echo "すべて通りました"
