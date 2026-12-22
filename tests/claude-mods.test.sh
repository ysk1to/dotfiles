#!/bin/bash
# claude/mods/ の MOD のテスト。実行: tests/claude-mods.test.sh
# 各 MOD を claude plugin validate と claude plugin test で確かめる。
# どちらも Claude Code が要るので、入っていない環境（GitHub Actions など）では飛ばす

cd "$(dirname "$0")/.." || exit 1

if ! command -v claude > /dev/null; then
  echo "skip claude がないので、MOD のテストを飛ばす"
  exit 0
fi

failures=0
for mod in claude/mods/*/; do
  for action in validate test; do
    if out=$(claude plugin "$action" "$mod" 2>&1); then
      echo "ok   $mod $action"
    else
      echo "FAIL $mod $action"
      echo "$out"
      failures=$((failures + 1))
    fi
  done
done

if [ "$failures" -ne 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
