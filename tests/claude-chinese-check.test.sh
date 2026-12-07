#!/bin/bash
# bin/claude-chinese-check のテスト。実行: tests/claude-chinese-check.test.sh

cd "$(dirname "$0")/.." || exit 1
bin="$PWD/bin"
failures=0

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

# 標準入力に $1 を渡して、出力と終了コードを out・code に入れる
check() {
  out=$(printf '%s\n' "$1" | "$bin/claude-chinese-check")
  code=$?
}

check 'テストを動かしたが、エラーは出なかった看不到い。'
assert_eq "中国語の語（看不到）が混ざった行は、終了コード 1 で知らせる" "1" "$code"
assert_eq "中国語の語が混ざった行を、そのまま出す" "テストを動かしたが、エラーは出なかった看不到い。" "$out"

check $'## 概要\n一覧を足す。\n这个函数は使わない。\n## 変更点\n- 表を足した'
assert_eq "簡体字にしかない字（这）が混ざった行は、終了コード 1 で知らせる" "1" "$code"
assert_eq "混ざった行だけを出す" "这个函数は使わない。" "$out"

check $'他们は\n设定を変えた\n没有\n可以です\n但是'
assert_eq "簡体字の字と中国語の語を、行ごとに見つける" "5" "$(printf '%s\n' "$out" | grep -c .)"

check ''
assert_eq "空の入力では知らせない" "0" "$code"

# 日本語の文章で誤検知しない。日本語でも使う字（対・時・個・説・没・為・会・来・写・数・据・所以・需要 など）と、
# 簡体字と形の近い字を多く含む文で確かめる
long_japanese='対応する時間を個別に設定し、説明書の内容を実際に確認した。没頭して開発を進め、可能な限り所要時間を短縮する。
為替の変動に備えて、会計の数字を来月まで据え置く。写真の解像度が需要を満たすかを、関係者と問題として議論した。
過去の経験から、発見した課題の解決を優先し、実現の可否を該当の部署に問い合わせる。応答が遅い理由を調べ、還元の方法を検討した。
この所以は、進行中の譲渡の手続きにある。個々の対象について、時系列で記録を残し、説明できるようにする。
自動開発ワークフローの Engineer が、Issue の範囲を守ってテストを先に書き、判断が要るところでは止める。'
check "$long_japanese"
assert_eq "漢字の多い日本語の長い文では知らせない" "0" "$code"
assert_eq "漢字の多い日本語の長い文では何も出さない" "" "$out"

# README とスキルの文（このリポジトリの日本語の長い文）でも誤検知しない
out=$(cat README.md claude/CLAUDE.md claude/skills/*/*.md | "$bin/claude-chinese-check")
code=$?
assert_eq "README とスキルの日本語の文では知らせない" "0" "$code"
assert_eq "README とスキルの日本語の文では何も出さない" "" "$out"

# ファイルを引数で渡しても読む
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf '%s\n' '日本語の文' '我们は直した' > "$tmp/body.md"
out=$("$bin/claude-chinese-check" "$tmp/body.md")
assert_eq "引数のファイルも確かめる" "我们は直した" "$out"

# ロケールによらず同じに判定する（launchd から起動すると LANG がないことがある）
out=$(printf '%s\n' '看不到' | env -u LANG -u LC_ALL -u LC_CTYPE "$bin/claude-chinese-check")
assert_eq "ロケールがなくても見つける" "看不到" "$out"

[ "$failures" -eq 0 ] || exit 1
