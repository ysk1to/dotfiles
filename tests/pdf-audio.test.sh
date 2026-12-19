#!/bin/bash
# claude/skills/pdf-audio のテスト。実行: tests/pdf-audio.test.sh
# 文字の処理（pdf-audio-text.pl）は小さな入力で確かめる。
# pdf-audio.sh は、pdftotext・say・ffmpeg を PATH の先頭に置いた偽物に差し替えて、止まり方だけを確かめる。
# 本物の PDF・say・ffmpeg を通す試しは手元で行う（SKILL.md の手順）

cd "$(dirname "$0")/.." || exit 1
skill="$PWD/claude/skills/pdf-audio"
failures=0

tmp_root=$(mktemp -d)
trap 'rm -rf "$tmp_root"' EXIT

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

text() {
  perl "$skill/pdf-audio-text.pl" "$@"
}

# ページの区切り（pdftotext が出す改ページ）
FF=$'\f'

# -- 文字の有無（has-text） ---------------------------------------------------
has_text() {
  if printf '%s' "$1" | text has-text; then echo yes; else echo no; fi
}
assert_eq "本文があれば文字ありとする" yes \
  "$(has_text "これは技術書の本文です。ここに説明が続きます。${FF}次のページにも本文があります。説明が続きます。${FF}")"
assert_eq "改ページと空白だけなら文字なしとする" no "$(has_text "${FF} ${FF}
${FF}")"
assert_eq "ページあたりの文字がごく少なければ文字なしとする" no "$(has_text "a${FF}b${FF}c${FF}d${FF}")"

# -- 整形（clean）: ページ番号と柱 ---------------------------------------------
assert_eq "数字だけの行（ページ番号）を除く" "本文です。
続きです。" "$(printf '本文です。\n12\n%s続きです。\n- 13 -\n%s' "$FF" "$FF" | text clean | tr -d '\f')"

pages=""
for n in 3 4 5 6; do
  pages+="第1章 はじめに ${n}
ページ${n}の本文です。
${FF}"
done
assert_eq "3ページ以上の先頭に繰り返す行（柱）を、ページ番号が違っても除く" "ページ3の本文です。
ページ4の本文です。
ページ5の本文です。
ページ6の本文です。" "$(printf '%s' "$pages" | text clean | tr -d '\f')"
assert_eq "1ページにしか出ない先頭の行は残す" "第2章 設計
本文です。" "$(printf '第2章 設計\n本文です。\n%s' "$FF" | text clean | tr -d '\f')"
pages=""
for n in 1 2 3 4; do
  pages+="本文${n}のいち。
本文${n}のに。
本文${n}のさん。
本文${n}のよん。
思考のリファクタリング
本文${n}のご。
本文${n}のろく。
本文${n}のなな。
${FF}"
done
assert_eq "ページの末尾から5行以内にある柱も除く" 0 "$(printf '%s' "$pages" | text clean | grep -c 'リファクタリング')"
longline="この本では、プログラムを書くときの考え方について、具体的な例を交えながら順を追って説明していきます。"
assert_eq "長い行（41文字以上）は、繰り返しても柱としない" 4 \
  "$(printf '%s\n%s%s\n%s%s\n%s%s\n%s' "$longline" "$FF" "$longline" "$FF" "$longline" "$FF" "$longline" "$FF" | text clean | grep -c 'この本では')"
assert_eq "ページの区切りは残す" 3 "$(printf 'あいうえお。\n%sかきくけこ。\n%sさしすせそ。\n%s' "$FF" "$FF" "$FF" | text clean | tr -cd '\f' | wc -c | tr -d ' ')"

# -- 整形（clean）: コード ---------------------------------------------------
assert_eq "続くコードの行を1つの「コードは省略」にする" "次のように書きます。
（コードは省略）
これで動きます。" "$(printf '次のように書きます。\nfunc main() {\n  fmt.Println("hi")\n}\nこれで動きます。\n' | text clean)"
assert_eq "コードの中のコメントの行と空行もまとめて省く" "例です。
（コードは省略）
以上です。" "$(printf '例です。\nx = load()\n\n# 設定を読む\ny = parse(x)\n以上です。\n' | text clean)"
assert_eq "記号のない英語の行はコードとしない" "Hello World
本文です。" "$(printf 'Hello World\n本文です。\n' | text clean)"
assert_eq "コマンドの行（\$ で始まる）はコードとする" "実行します。
（コードは省略）
結果です。" "$(printf '実行します。\n$ make install\n結果です。\n' | text clean)"

# -- 整形（clean）: 図表の中の文字 ---------------------------------------------
assert_eq "短い行が4行以上続くもの（図の中の文字）を除く" "図のようになります。
この図では流れを示しています。" \
  "$(printf '図のようになります。\nクライアント\nサーバー\nDB\nキャッシュ\nこの図では流れを示しています。\n' | text clean)"
assert_eq "空行をはさんで続く短い行（表の中の文字）も除く" "表のとおりです。
このように違います。" \
  "$(printf '表のとおりです。\n学力テスト\n\n仕事\n人数\n\n1人\n複数人\nこのように違います。\n' | text clean)"
assert_eq "箇条書きの短い行は残す" "使える言語は次のとおりです。
・Go
・Rust
・Python
・Ruby" "$(printf '使える言語は次のとおりです。\n・Go\n・Rust\n・Python\n・Ruby\n' | text clean)"
assert_eq "短い行が3行までなら残す" "見出し
小見出し
短い行
本文です。" "$(printf '見出し\n小見出し\n短い行\n本文です。\n' | text clean)"

# -- 行をつなぐ（join） -------------------------------------------------------
long1="これは長い行で、本の中では途中で折り返されているので、次の行"
long2="につながっています。ここで文が終わります。"
assert_eq "行の途中の改行をつなぐ" "${long1}${long2}" "$(printf '%s\n%s\n' "$long1" "$long2" | text join)"
assert_eq "文の終わり（。）で終わる行のあとは改行を残す" "${long2}
${long2}" "$(printf '%s\n%s\n' "$long2" "$long2" | text join)"
assert_eq "英字どうしのつなぎ目には空白を入れる" "このライブラリはとても便利で、多くの場面で使われていて、たとえば Hello World を出力して、標準の出力に書き込みますので、その結果を確かめます。" \
  "$(printf 'このライブラリはとても便利で、多くの場面で使われていて、たとえば Hello\nWorld を出力して、標準の出力に書き込みますので、その結果を確かめます。\n' | text join)"
assert_eq "ほかより短い行（見出し）のあとは区切り、句点を足す" "第2章 設計の考え方。
${long1}${long2}" "$(printf '第2章 設計の考え方\n%s\n%s\n' "$long1" "$long2" | text join)"
assert_eq "段落の途中の短い行（取り出しで切れた行）は、見出しとせずにつなぐ" "${long1}というようなものです。" \
  "$(printf '%s\nというよう\nなものです。\n' "$long1" | text join)"
assert_eq "かぎかっこで始まる短い行は、見出しとせずにつなぐ" "${long2}
「どんな仕様にするべきか」
${long1}${long2}" "$(printf '%s\n「ど\nんな仕様にするべきか」\n%s\n%s\n' "$long2" "$long1" "$long2" | text join)"
assert_eq "「コードは省略」は前後とつながない" "${long2}
（コードは省略）
${long2}" "$(printf '%s\n（コードは省略）\n%s\n' "$long2" "$long2" | text join)"
assert_eq "改ページはつなぎ目として扱う" "${long1}${long2}" "$(printf '%s\n%s%s\n' "$long1" "$FF" "$long2" | text join)"

# -- 読みの辞書（dict） -------------------------------------------------------
dict="$tmp_root/dict.tsv"
printf '# コメントの行\n\nGit\tギット\nGitHub\tギットハブ\nAPI\tエーピーアイ\n' > "$dict"
assert_eq "辞書の表記を読みに置き換え、長い表記を先に当てる" "ギットハブとギットのエーピーアイ" \
  "$(printf 'GitHubとGitのAPI\n' | text dict "$dict")"
dict2="$tmp_root/dict2.tsv"
printf 'API\tアピ\n' > "$dict2"
assert_eq "あとの辞書の同じ表記が勝つ" "アピ" "$(printf 'API\n' | text dict "$dict" "$dict2")"
assert_eq "辞書がなくても文字はそのまま出す" "そのまま" "$(printf 'そのまま\n' | text dict)"

# -- 章分け（split） ----------------------------------------------------------
clean="$tmp_root/clean.txt"
printf '表紙\n%s目次\n%s1章の本文。\n%s1章の続き。\n%s2章の本文。\n%s' "$FF" "$FF" "$FF" "$FF" "$FF" > "$clean"
outline="$tmp_root/outline.tsv"
printf '3\t1\t第1章 はじめに\n3\t2\t1.1 節\n4\t2\t1.2 節\n5\t1\t第2章 設計\n' > "$outline"
out="$tmp_root/chapters"
listing=$(text split "$outline" "$out" 1 "書名" < "$clean")
assert_eq "しおりの1段目で章を分け、前の部分は前付けにする" "001	前付け
002	第1章 はじめに
003	第2章 設計" "$listing"
assert_eq "章のファイルの1行目は題、あとは本文" "第1章 はじめに
1章の本文。
${FF}1章の続き。" "$(cat "$out/002.txt")"
assert_eq "前付けには、はじめのしおりより前のページが入る" "前付け
表紙
${FF}目次" "$(cat "$out/001.txt")"
outh="$tmp_root/chapters-heading"
printf '3\t1\t第1章 はじめに\n' > "$tmp_root/outline-heading.tsv"
printf '表紙\n%s目次\n%s第1章  はじめに\n1章の本文。\n%s' "$FF" "$FF" "$FF" > "$tmp_root/clean-heading.txt"
text split "$tmp_root/outline-heading.tsv" "$outh" 1 "書名" < "$tmp_root/clean-heading.txt" >/dev/null
assert_eq "章のはじめの行が題と同じなら、2度読まないよう除く" "第1章 はじめに
1章の本文。" "$(cat "$outh/002.txt")"
outm="$tmp_root/chapters-midpage"
printf '3\t1\t第1章\n4\t1\t第2章\n' > "$tmp_root/outline-midpage.tsv"
printf '表紙\n%s目次\n%s第1章\n1章の本文。\n%s1章の終わり。\n第2章\n2章の本文。\n%s2章の続き。\n%s' "$FF" "$FF" "$FF" "$FF" "$FF" > "$tmp_root/clean-midpage.txt"
text split "$tmp_root/outline-midpage.tsv" "$outm" 1 "書名" < "$tmp_root/clean-midpage.txt" >/dev/null
assert_eq "ページの途中で始まる章は、題の行より前を前の章に入れる（前の章）" "第1章
1章の本文。
${FF}1章の終わり。" "$(cat "$outm/002.txt")"
assert_eq "ページの途中で始まる章は、題の行より前を前の章に入れる（その章）" "第2章
2章の本文。
${FF}2章の続き。" "$(cat "$outm/003.txt")"
out2="$tmp_root/chapters2"
assert_eq "段を深くすると節でも分ける（同じページの節は章にまとめる）" 4 "$(text split "$outline" "$out2" 2 "書名" < "$clean" | wc -l | tr -d ' ')"
out3="$tmp_root/chapters3"
assert_eq "しおりがなければ1章として書名を題にする" "001	書名" "$(text split /dev/null "$out3" 1 "書名" < "$clean")"
out4="$tmp_root/chapters4"
printf '1\t1\t表紙\n1\t1\tはじめに\n3\t1\t本文\n' > "$outline"
assert_eq "同じページのしおりは、はじめのものだけを使う" "001	表紙
002	本文" "$(text split "$outline" "$out4" 1 "書名" < "$clean")"
out6="$tmp_root/chapters6"
printf '1\t1\t表紙\n2\t1\t目次\n3\t1\t第1章\n5\t1\t第2章\n' > "$outline"
assert_eq "飛ばす見出し（正規表現）に当たる章は作らない" "001	第1章
002	第2章" "$(text split "$outline" "$out6" 1 "書名" '^(表紙|目次)$' < "$clean")"
assert_eq "飛ばした章のページは、ほかの章に入れない" "第1章
1章の本文。
${FF}1章の続き。" "$(cat "$out6/001.txt")"
out7="$tmp_root/chapters7"
assert_eq "飛ばす見出しが空なら、すべての章を作る" 4 "$(text split "$outline" "$out7" 1 "書名" '' < "$clean" | wc -l | tr -d ' ')"
out5="$tmp_root/chapters5"
mkdir -p "$out5"
echo old > "$out5/009.txt"
text split /dev/null "$out5" 1 "書名" < "$clean" >/dev/null
assert_eq "前の回の章のファイルは消す" no "$([ -e "$out5/009.txt" ] && echo yes || echo no)"

# -- 章の印（ffmeta） ---------------------------------------------------------
assert_eq "章の長さ（ミリ秒）から、章の印と書名のタグを作る" ";FFMETADATA1
title=本の\\=題
album=本の\\=題
artist=著者
genre=Audiobook
[CHAPTER]
TIMEBASE=1/1000
START=0
END=1500
title=第1章
[CHAPTER]
TIMEBASE=1/1000
START=1500
END=4000
title=第2章\;設計" "$(printf '第1章\t1500\n第2章;設計\t2500\n' | text ffmeta '本の=題' '著者')"
assert_eq "記号（= ; # \\）を逃がす" 'title=a\=b\;c\#d\\e' "$(printf 'x\t1\n' | text ffmeta 'a=b;c#d\e' '' | sed -n 2p)"

# -- pdf-audio.sh の止まり方 ---------------------------------------------------
fakebin="$tmp_root/fakebin"
mkdir -p "$fakebin"
cat > "$fakebin/pdftotext" <<'EOF'
#!/bin/bash
# 最後の引数（出力先）に、改ページだけを書く（文字のない PDF）
out="${*: -1}"
printf '\f\f\f' > "$out"
EOF
cat > "$fakebin/pdfinfo" <<'EOF'
#!/bin/bash
printf 'Pages:          3\n'
EOF
chmod +x "$fakebin/pdftotext" "$fakebin/pdfinfo"
pdf="$tmp_root/book.pdf"
: > "$pdf"

"$skill/pdf-audio.sh" >/dev/null 2>&1
assert_eq "PDF を渡さなければ使い方を出して 2 で終わる" 2 "$?"
"$skill/pdf-audio.sh" "$tmp_root/none.pdf" >/dev/null 2>&1
assert_eq "PDF がなければ 1 で終わる" 1 "$?"
msg=$(PATH="$fakebin:$PATH" "$skill/pdf-audio.sh" -w "$tmp_root/work" "$pdf" 2>&1 >/dev/null)
code=$?
assert_eq "文字のない PDF なら 3 で止まる" 3 "$code"
assert_eq "文字のない PDF ならその旨を出す" yes "$(printf '%s' "$msg" | grep -q '文字が取れません' && echo yes || echo no)"

if [ "$failures" -ne 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
