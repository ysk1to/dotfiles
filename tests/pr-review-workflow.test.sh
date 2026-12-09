#!/bin/bash
# PR の自動レビュー（.github/workflows/pr-review.yml）と設定（.github/pr-review.conf）のテスト。実行: tests/pr-review-workflow.test.sh
# マージの判定・マージ・結果のコメントは、claude-auto-dev の main から取得する共通の段（.github/pr-review/decide.sh）にある（#280）。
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


# 「マージするか決める」は、取得した decide.sh を呼ぶだけにする（#280）。マージ・コメント・Issue の処理を直に書かない
# shellcheck disable=SC2016 # ワークフローの中の文字列そのものを探す
assert_eq "「マージするか決める」は、取得した decide.sh を呼ぶ" 1 "$(grep -cF 'bash "$PR_REVIEW_DIR/decide.sh"' "$wf")"
# shellcheck disable=SC2016
assert_eq "受け皿は decide.sh があるかを見る" 1 "$(grep -cF '[ ! -f "$PR_REVIEW_DIR/decide.sh" ]' "$wf")"
assert_eq "このリポジトリの古い判定のスクリプトを呼ばない" 0 "$(grep -c '\.github/scripts/' "$wf")"
assert_eq "古い判定のスクリプトは消してある" no "$([ -e .github/scripts/pr-review-merge-blockers.sh ] && echo yes || echo no)"
for script in merge-blockers.sh reasons.sh followups.sh; do
  assert_eq "$script を直に呼ばない（decide.sh が呼ぶ）" 0 "$(grep -c "PR_REVIEW_DIR/$script" "$wf")"
done
assert_eq "YAML から gh pr merge を呼ばない" 0 "$(grep -c 'gh pr merge' "$wf")"
assert_eq "YAML から Issue を閉じない" 0 "$(grep -c 'gh issue close' "$wf")"
assert_eq "YAML から Issue を作らない" 0 "$(grep -c 'gh issue create' "$wf")"
assert_eq "YAML からワークフローを起動しない" 0 "$(grep -c 'gh workflow run' "$wf")"
assert_eq "コメントは受け皿の1か所だけ" 1 "$(grep -c 'gh pr comment' "$wf")"
assert_eq "テストの結果の文言を直に書かない" 0 "$(grep -c 'Lint かテストが通りませんでした' "$wf")"
assert_eq "古くなる記述の文言を直に書かない" 0 "$(grep -c '古くなる記述を確かめられませんでした' "$wf")"

# 共通の枠（claude-auto-dev の .github/pr-review/template.yml と同じにする所）がそろっている
for name in prev fetch fallback test-env decide; do
  assert_eq "共通の枠 $name の始まりと終わりが1つずつある" "1 1" \
    "$(grep -c "# >>> pr-review 共通: $name\$" "$wf") $(grep -c "# <<< pr-review 共通: $name\$" "$wf")"
done
# decide.sh にまとまって雛形からなくなった枠
for name in reasons followups-filter followups; do
  assert_eq "なくなった共通の枠 $name は残していない" "0 0" \
    "$(grep -c "# >>> pr-review 共通: $name\$" "$wf") $(grep -c "# <<< pr-review 共通: $name\$" "$wf")"
done

# 「マージするか決める」の run は、共通の枠 fallback と decide だけ（枠の外に処理を書かない）
step=$(awk '/^      - name: マージするか決める$/ { on = 1 } on && /^      - name: / && !/マージするか決める/ { on = 0 } on' "$wf")
run=$(printf '%s\n' "$step" | awk 'on { print } /^        run: \|$/ { on = 1 }')
outside=$(printf '%s\n' "$run" | awk '/# >>> pr-review 共通: /{ inside = 1 } !inside && NF { print } /# <<< pr-review 共通: /{ inside = 0 }')
assert_eq "「マージするか決める」の run に、枠の外の処理がない" "" "$outside"
assert_eq "「マージするか決める」の run の枠は fallback・decide の順" "fallback decide" \
  "$(printf '%s\n' "$run" | sed -n 's/^ *# >>> pr-review 共通: //p' | paste -sd' ' -)"

# decide.sh が読む env（雛形の「マージするか決める」の env）を渡す
for key in TEST CHECKS_REACHED UNTESTED UI SHOTS REVIEW RESULT AUTHOR TITLE RUN_URL PR_REVIEW_DIR PR_REVIEW_SHA PR_REVIEW_CONF_REF; do
  assert_eq "「マージするか決める」の env に $key を渡す" 1 "$(printf '%s\n' "$step" | grep -cE "^          $key: ")"
done
# PR・HEAD_SHA は review ジョブの env にある
for key in PR HEAD_SHA GH_TOKEN; do
  assert_eq "review ジョブの env に $key がある" 1 "$(grep -cE "^      $key: " "$wf")"
done
# shellcheck disable=SC2016
assert_eq "env の CHECKS_REACHED は test ジョブの checks_reached" 1 \
  "$(grep -cF 'CHECKS_REACHED: ${{ needs.test.outputs.checks_reached }}' "$wf")"
# このリポジトリは、テストしないファイルや画面を出さないので空にする
for key in UNTESTED UI SHOTS; do
  assert_eq "env の $key は空" 1 "$(grep -cE "^          $key: \"\"\$" "$wf")"
done

# dotfiles はデプロイを起動しない（conf に DEPLOY を書かない）ので、actions: write は要らない。Bot の PR のメンションの入れ替えもない
assert_eq "conf に DEPLOY を書かない" 0 "$(grep -c '^DEPLOY=' "$conf")"
assert_eq "permissions に actions: write を足さない" 0 "$(grep -c 'actions: write' "$wf")"
assert_eq "YAML に BOT_PR_MENTION を書かない" 0 "$(grep -c 'BOT_PR_MENTION' "$wf")"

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

# プロンプトの「自動でマージしないファイル」
assert_eq "プロンプトに、FOLLOWUP_EXTRA_RE で足したものも書くとある" 1 "$(grep -c 'FOLLOWUP_EXTRA_RE で足したもの' "$wf")"

[ "$failures" -eq 0 ] || { echo "$failures 件失敗"; exit 1; }
echo "すべて通りました"
