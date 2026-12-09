#!/bin/bash
# PR の自動レビュー（.github/workflows/pr-review.yml）の「マージするか決める」で、
# 変更されたファイルとラベルから、マージを止める理由を出す。実行: pr-review-merge-blockers.sh <PR の番号>
# 理由は1行1件で標準出力に出す。何も出なければ、ここでは止める理由がない。
# 一覧やラベルが取れないときは、取れないこと自体を理由にする（取れないまま「なし」と判定してマージしない。#267）。
# テスト: tests/pr-review-merge-blockers.test.sh（偽の gh で動かす）

pr=$1
[ -n "$pr" ] || { echo "使い方: $0 <PR の番号>" >&2; exit 1; }
repo=${GITHUB_REPOSITORY:-"{owner}/{repo}"}
tries=3
wait=${PR_REVIEW_RETRY_WAIT:-5}

# ワークフローと Claude Code の設定（claude/ の CLAUDE.md・権限・hooks・スキルと、このリポジトリでの Claude への指示の .claude/）は、
# 自動レビューや Claude の動きそのものにかかわるので、人が見てからマージする。
# ワークフローの followups の判定も、同じ対象にしている
protected_re='^(\.github/|\.claude/|claude/)'

# 一時的な失敗（HTTP 504 など）に備えて、成功するまで数回くり返す。成功した出力を返す
retry() {
  local i out
  for ((i = 1; i <= tries; i++)); do
    if out=$("$@"); then
      printf '%s\n' "$out"
      return 0
    fi
    [ "$i" -eq "$tries" ] || sleep "$wait"
  done
  return 1
}

# 差分の本文は要らないので、ファイルの一覧だけを返す API を使う（gh pr diff は大きな差分で失敗しやすい）
if files=$(retry gh api "repos/$repo/pulls/$pr/files" --paginate --jq '.[].filename'); then
  protected=$(printf '%s\n' "$files" | grep -E "$protected_re" | tr '\n' ' ' | sed 's/ $//')
  [ -z "$protected" ] || echo "自動レビューや Claude Code の設定にかかわるファイルを変更しています: $protected"
else
  echo "変更されたファイルの一覧を取得できませんでした"
fi

if labels=$(retry gh pr view "$pr" --json labels -q '.labels[].name'); then
  if printf '%s\n' "$labels" | grep -qx 'no-auto-merge'; then
    echo "\`no-auto-merge\` ラベルが付いています"
  fi
else
  echo "ラベルを取得できませんでした"
fi
exit 0
