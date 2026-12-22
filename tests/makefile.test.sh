#!/bin/bash
# Makefile のリンクの対象と make check のテスト。実行: tests/makefile.test.sh
# リポジトリを一時フォルダに写し、Git 管理外の .claude/ も置いてから、HOME を一時フォルダにして make を動かす。
# 本物の ~ にはリンクを作らない（deploy は make -n で、実行せずに中身だけ見る）。
# brew と defaults は、PATH の先頭に置いた偽物に差し替える

cd "$(dirname "$0")/.." || exit 1
failures=0

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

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

# リポジトリを写す（.git は除く）。手元にだけある .claude/ も作る
repo="$tmp/repo"
mkdir "$repo"
tar --exclude ./.git --exclude ./.claude -cf - . | tar -xf - -C "$repo"
mkdir -p "$repo/.claude/worktrees" "$repo/.github"
home="$tmp/home"
mkdir "$home"

mkdir "$tmp/bin"
printf '#!/bin/bash\nexit 0\n' > "$tmp/bin/brew"
printf '#!/bin/bash\nexit 1\n' > "$tmp/bin/defaults"
chmod +x "$tmp/bin/brew" "$tmp/bin/defaults"

run_make() {
  (cd "$repo" && PATH="$tmp/bin:$PATH" LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 make -s "$@" HOME="$home" 2>&1)
}

# list と deploy の対象に .github と .claude が入らない
list=$(run_make list)
assert_eq "list に .github が入らない" "" "$(echo "$list" | grep -x '\.github/*')"
assert_eq "list に .claude が入らない" "" "$(echo "$list" | grep -x '\.claude/*')"
assert_eq "list に .zshrc は入る" ".zshrc" "$(echo "$list" | grep -x '\.zshrc')"

deploy=$(run_make -n deploy | tr ';' '\n')
assert_eq "deploy は ~/.github にリンクしない" "" "$(echo "$deploy" | grep -E " $home/\.github$")"
assert_eq "deploy は ~/.claude にリンクしない" "" "$(echo "$deploy" | grep -E " $home/\.claude$")"
assert_eq "deploy は ~/.zshrc にリンクする" "1" "$(echo "$deploy" | grep -cE " $home/\.zshrc$")"

# Claude Code の MOD（claude/mods/）は、自動で読み込まれる ~/.claude/skills/ にリンクする
deploy_claude=$(run_make -n deploy-claude | tr ';' '\n')
assert_eq "deploy-claude は MOD を ~/.claude/skills にリンクする" "1" \
  "$(echo "$deploy_claude" | grep -cE "/claude/mods/expand-paste $home/\.claude/skills/expand-paste$")"

# check は .github と .claude を確かめず、NG の行にパスを出す（UTF-8 のロケールで）
# パスが欠けると .github・.claude の行も見えなくなるので、NG の行にパスが出ることも合わせて確かめる
check=$(run_make check)
assert_eq "check は ~/.github を確かめない" "" "$(echo "$check" | grep -F "$home/.github")"
assert_eq "check は ~/.claude を確かめない" "" "$(echo "$check" | grep -E "$home/\.claude(（|$)")"
assert_eq "NG の行にパスが出る" "  NG  $home/.zshrc（make install で作り直せます）" "$(echo "$check" | grep -F "$home/.zshrc")"
assert_eq "check は MOD のリンクを確かめる" "1" "$(echo "$check" | grep -cF "$home/.claude/skills/expand-paste（")"

if [ "$failures" -ne 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
