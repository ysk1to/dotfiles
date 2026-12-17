#!/bin/bash
# PR の自動レビュー（.github/workflows/pr-review.yml）と設定（.github/pr-review.conf）のテスト。実行: tests/pr-review-workflow.test.sh
# マージの判定・マージ・結果のコメントは、claude-auto-dev の main から取得する共通の段（.github/pr-review/decide.sh）にある（#280）。
# 共通の段の中身のテストは claude-auto-dev の tests/pr-review/ にあるので、ここではこのリポジトリの側の取り込み方だけを確かめる。
# 版2 の雛形（#286）: プロンプトは共通の段の prompt.sh が組み立て、このリポジトリに固有のこと（<repository>）は .github/pr-review.md に書く。

cd "$(dirname "$0")/.." || exit 1
failures=0
wf=.github/workflows/pr-review.yml
conf=.github/pr-review.conf
md=.github/pr-review.md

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

# test ジョブの時間切れはステップに付ける。ジョブの時間切れは、ランナーが付くのを待つ時間も数えるため。
# ジョブにはランナーを待つ上限（60分）だけを残す（claude-auto-dev の雛形と同じ形。claude-auto-dev #321）
test_job=$(sed -n '/^  test:/,/^  review:/p' "$wf")
assert_eq "test ジョブの上限はランナーを待つ時間の 60分" 1 "$(grep -c '^    timeout-minutes: 60$' <<< "$test_job")"
assert_eq "test ジョブに 15分の時間切れを付けない" 0 "$(grep -c '^    timeout-minutes: 15$' <<< "$test_job")"
assert_eq "checkout に 5分の時間切れを付ける" 1 "$(grep -A1 'uses: actions/checkout' <<< "$test_job" | grep -c 'timeout-minutes: 5$')"
assert_eq "「Lint とテスト」のステップに 15分の時間切れを付ける" 1 "$(sed -n '/name: Lint とテスト/,/run:/p' <<< "$test_job" | grep -c 'timeout-minutes: 15$')"
assert_eq "YAML から Issue を閉じない" 0 "$(grep -c 'gh issue close' "$wf")"
assert_eq "YAML から Issue を作らない" 0 "$(grep -c 'gh issue create' "$wf")"
assert_eq "YAML からワークフローを起動しない" 0 "$(grep -c 'gh workflow run' "$wf")"
assert_eq "コメントは受け皿の1か所だけ" 1 "$(grep -c 'gh pr comment' "$wf")"
assert_eq "テストの結果の文言を直に書かない" 0 "$(grep -c 'Lint かテストが通りませんでした' "$wf")"
assert_eq "古くなる記述の文言を直に書かない" 0 "$(grep -c '古くなる記述を確かめられませんでした' "$wf")"

# 共通の枠（claude-auto-dev の .github/pr-review/template.yml と同じにする所）がそろっている
for name in prev fetch prompt review fallback decide; do
  assert_eq "共通の枠 $name の始まりと終わりが1つずつある" "1 1" \
    "$(grep -c "# >>> pr-review 共通: $name\$" "$wf") $(grep -c "# <<< pr-review 共通: $name\$" "$wf")"
done
# decide.sh にまとまって雛形からなくなった枠
for name in reasons followups-filter followups test-env; do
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
  "$(printf '%s\n' "$step" | grep -cF 'CHECKS_REACHED: ${{ needs.test.outputs.checks_reached }}')"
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

# 版2: 共通の段の呼び出しの約束の版と、プロンプトの組み立て（#286）
assert_eq "ワークフローの版は 2" 'PR_REVIEW_API: "2"' "$(grep -oE 'PR_REVIEW_API: "[0-9]+"' "$wf")"
# shellcheck disable=SC2016
assert_eq "取得は、共通の段が対応する版の一覧（APIS）で版を確かめる" 1 \
  "$(grep -cF 'grep -qxF -- "$PR_REVIEW_API" "$dir/.github/pr-review/APIS"' "$wf")"
# shellcheck disable=SC2016
assert_eq "プロンプトは、取得した prompt.sh で組み立てる" 1 "$(grep -cF 'bash "$PR_REVIEW_DIR/prompt.sh"' "$wf")"
assert_eq "プロンプトを YAML に直に書かない（コメントを除く）" 0 "$(grep -vE '^ *#' "$wf" | grep -cE '<repository>|<procedure>|--json-schema|--allowedTools')"

# リポジトリに固有のこと（.github/pr-review.md。プロンプトの <repository>）
assert_eq "このリポジトリに固有のことを .github/pr-review.md に書く" yes "$([ -s "$md" ] && echo yes || echo no)"
assert_eq ".github/pr-review.md に、雛形の書き込み欄（変える:）を残さない" 0 "$(grep -c '変える:' "$md" 2>/dev/null)"
assert_eq ".github/pr-review.md の見出しは、雛形（claude-auto-dev の template.md）と同じ" \
  "$(printf '%s\n' '## リポジトリの説明' '## 合わせて読むもの' '## 見ること' '## 自動でマージしないファイル')" "$(grep '^## ' "$md" 2>/dev/null)"
assert_eq ".github/pr-review.md に、「使えるコマンド」の節（reviewer スキルの写し）を置かない" 0 "$(grep -c '使えるコマンド' "$md" 2>/dev/null)"
assert_eq ".github/pr-review.md は、公開リポジトリだと書く" 1 "$(grep -c '公開リポジトリ' "$md" 2>/dev/null)"
for p in '`.github/`' '`claude/`' '`.claude/`'; do
  assert_eq ".github/pr-review.md の自動でマージしないファイルに $p がある（conf の PROTECTED_RE と同じ）" 1 \
    "$(sed -n '/^## 自動でマージしないファイル/,$p' "$md" 2>/dev/null | grep -cF -- "$p")"
done
# プロンプトの「自動でマージしないファイル」
assert_eq ".github/pr-review.md に、FOLLOWUP_EXTRA_RE で足したものも書くとある" 1 "$(grep -c 'FOLLOWUP_EXTRA_RE で足したもの' "$md" 2>/dev/null)"

# conf: レビューの材料に書く Lint とテスト（版2 の prompt.sh が読む）。Dependabot の PR はないので ALLOWED_BOTS は空
assert_eq "conf の CHECKS_DESC は、test ジョブの Lint とテスト" \
  'macOS（macos-latest）で `make lint`（shellcheck と JSON の構文チェック）と `tests/*.test.sh`' "$(sed -n 's/^CHECKS_DESC=//p' "$conf")"
assert_eq "conf の ALLOWED_BOTS は空か、書かない" "" "$(sed -n 's/^ALLOWED_BOTS=//p' "$conf")"

[ "$failures" -eq 0 ] || { echo "$failures 件失敗"; exit 1; }
echo "すべて通りました"
