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
# 同じページから始まる節: しおりの題と同じ行（空白を除いて）がページの中にあれば、そこで分ける
outs="$tmp_root/chapters-samepage"
printf '3\t2\t1-1. はじめの節\n3\t2\t1-2. つぎの節\n5\t2\t1-3. 3つめの節\n' > "$tmp_root/outline-samepage.tsv"
printf '表紙\n%s目次\n%s1-1. はじめの節\n1-1の本文。\n1-2.  つぎの節\n1-2の本文。\n%s1-2の続き。\n%s1-3. 3つめの節\n1-3の本文。\n%s' "$FF" "$FF" "$FF" "$FF" "$FF" > "$tmp_root/clean-samepage.txt"
assert_eq "同じページから始まる節は、題の行で別々の章に分ける（一覧）" "001	前付け
002	1-1. はじめの節
003	1-2. つぎの節
004	1-3. 3つめの節" "$(text split "$tmp_root/outline-samepage.tsv" "$outs" 2 "書名" < "$tmp_root/clean-samepage.txt")"
assert_eq "同じページから始まる節は、題の行で別々の章に分ける（前の節）" "1-1. はじめの節
1-1の本文。" "$(cat "$outs/002.txt")"
assert_eq "同じページから始まる節は、題の行で別々の章に分ける（あとの節）" "1-2. つぎの節
1-2の本文。
${FF}1-2の続き。" "$(cat "$outs/003.txt")"
outsn="$tmp_root/chapters-samepage-nohead"
printf '表紙\n%s目次\n%s1-1. はじめの節\n1-1の本文。\n1-2の本文。\n%s1-2の続き。\n%s1-3. 3つめの節\n1-3の本文。\n%s' "$FF" "$FF" "$FF" "$FF" "$FF" > "$tmp_root/clean-samepage-nohead.txt"
assert_eq "同じページの2つめの節の題の行が本文になければ、前の節にまとめる（一覧）" "001	前付け
002	1-1. はじめの節
003	1-3. 3つめの節" "$(text split "$tmp_root/outline-samepage.tsv" "$outsn" 2 "書名" < "$tmp_root/clean-samepage-nohead.txt")"
assert_eq "同じページの2つめの節の題の行が本文になければ、前の節にまとめる（本文）" "1-1. はじめの節
1-1の本文。
1-2の本文。
${FF}1-2の続き。" "$(cat "$outsn/002.txt")"
outsf="$tmp_root/chapters-samepage-firstnohead"
printf '表紙\n%s目次\n%s1-1の本文。\n1-2. つぎの節\n1-2の本文。\n%s1-2の続き。\n%s1-3. 3つめの節\n1-3の本文。\n%s' "$FF" "$FF" "$FF" "$FF" "$FF" > "$tmp_root/clean-samepage-firstnohead.txt"
text split "$tmp_root/outline-samepage.tsv" "$outsf" 2 "書名" < "$tmp_root/clean-samepage-firstnohead.txt" >/dev/null
assert_eq "同じページのはじめの節の題の行がなくても、あとの節の題の行で分ける（前の節）" "1-1. はじめの節
1-1の本文。" "$(cat "$outsf/002.txt")"
assert_eq "同じページのはじめの節の題の行がなくても、あとの節の題の行で分ける（あとの節）" "1-2. つぎの節
1-2の本文。
${FF}1-2の続き。" "$(cat "$outsf/003.txt")"
outso="$tmp_root/chapters-samepage-order"
printf '表紙\n%s目次\n%s1-2. つぎの節\n1-1. はじめの節\n1-1の本文。\n%s1-1の続き。\n%s1-3. 3つめの節\n%s' "$FF" "$FF" "$FF" "$FF" "$FF" > "$tmp_root/clean-samepage-order.txt"
assert_eq "同じページのあとの節の題の行は、前の節の始まりより後ろだけで探す" "001	前付け
002	1-1. はじめの節
003	1-3. 3つめの節" "$(text split "$tmp_root/outline-samepage.tsv" "$outso" 2 "書名" < "$tmp_root/clean-samepage-order.txt")"
# 見出しが複数行に分かれた節: 「補講」と「2-5. …」の間に空行があっても、つないで題と比べる
outml="$tmp_root/chapters-multiline"
printf '3\t2\t2-4. 前の節\n4\t2\t補講 2-5. あとの節\n' > "$tmp_root/outline-multiline.tsv"
printf '表紙\n%s目次\n%s2-4. 前の節\n2-4の本文。\n%s2-4の終わり。\n\n補講\n\n2-5. あとの節\n\n2-5の本文。\n%s' "$FF" "$FF" "$FF" "$FF" > "$tmp_root/clean-multiline.txt"
text split "$tmp_root/outline-multiline.tsv" "$outml" 2 "書名" < "$tmp_root/clean-multiline.txt" >/dev/null
assert_eq "見出しが複数行に分かれた節は、その見出しから始める（前の節）" "2-4. 前の節
2-4の本文。
${FF}2-4の終わり。" "$(cat "$outml/002.txt")"
assert_eq "見出しが複数行に分かれた節は、その見出しから始め、見出しの行を本文から除く（あとの節）" "補講 2-5. あとの節

2-5の本文。" "$(cat "$outml/003.txt")"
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

# -- 対話の台本（script） -------------------------------------------------------
assert_eq "台本の話し手と発言をそのまま出し、空行と # の行と行末の空白を除く" "A	こんにちは。
B	よろしく。" "$(printf '# 1.1 節\nA\tこんにちは。  \r\n\nB\tよろしく。\n' | text script)"
assert_eq "台本の発言だけに辞書を当てる" "A	ギットの話です。" \
  "$(printf 'A\tGitの話です。\n' | text script "$skill/dict.tsv")"
msg=$(printf 'A\tはい。\nC\tだれ？\n' | text script 2>&1 >/dev/null)
code=$?
assert_eq "話し手が A・B 以外なら 1 で止まる" 1 "$code"
assert_eq "話し手の誤りは行の番号を出す" yes "$(printf '%s' "$msg" | grep -q '2行目' && echo yes || echo no)"
printf 'A\t\n' | text script >/dev/null 2>&1
assert_eq "発言が空の行なら 1 で止まる" 1 "$?"
long_sentence=$(printf '%.0sあ' $(seq 101))
msg=$(printf 'A\tはい。\nB\t短い文です。%s。\n' "$long_sentence" | text script 2>&1 >/dev/null)
code=$?
assert_eq "句点まで数えて100字を超える文がある台本は 1 で止まる" 1 "$code"
assert_eq "長すぎる文は行の番号を出す" yes "$(printf '%s' "$msg" | grep -q '2行目' && echo yes || echo no)"
ok_sentence=$(printf '%.0sあ' $(seq 99))
assert_eq "句点まで数えて100字の文なら通す" 1 "$(printf 'A\t%s。%s。\n' "$ok_sentence" "$ok_sentence" | text script | wc -l | tr -d ' ')"
assert_eq "発言のない台本は何も出さない（その節を飛ばす）" "" "$(printf '# 飛ばす\n\n' | text script)"

# -- 音声化のリクエスト（tts-requests） -----------------------------------------
req="$tmp_root/req"
assert_eq "発言ごとにリクエストを書き、件数を出す" 2 \
  "$(printf 'A\t今日は「設計」の話。\nB\tはい。\n' | text tts-requests "$req" ja-JP-Chirp3-HD-Charon ja-JP-Chirp3-HD-Kore)"
json_get() {
  perl -MJSON::PP -e 'local $/; open my $f, "<", $ARGV[0] or exit 1; my $v = JSON::PP->new->utf8->decode(<$f>); $v = ref $v eq "ARRAY" ? $v->[$_] : $v->{$_} for split /\./, $ARGV[1]; binmode STDOUT, ":encoding(UTF-8)"; print $v' "$1" "$2"
}
assert_eq "A の発言は A の声で頼む" "ja-JP-Chirp3-HD-Charon" "$(json_get "$req/0001.json" voice.name)"
assert_eq "B の発言は B の声で頼む" "ja-JP-Chirp3-HD-Kore" "$(json_get "$req/0002.json" voice.name)"
assert_eq "言語は声の名前の頭から取る" "ja-JP" "$(json_get "$req/0001.json" voice.languageCode)"
assert_eq "発言の文字をそのまま入れる" "今日は「設計」の話。" "$(json_get "$req/0001.json" input.text)"
assert_eq "音声は LINEAR16 で頼む" "LINEAR16" "$(json_get "$req/0001.json" audioConfig.audioEncoding)"
assert_eq "音声は 24000Hz で頼む" "24000" "$(json_get "$req/0001.json" audioConfig.sampleRateHertz)"

# -- 音声化の応答（tts-audio） ---------------------------------------------------
printf '{"audioContent": "%s"}' "$(printf 'RIFFabc' | base64)" > "$tmp_root/resp.json"
text tts-audio "$tmp_root/out.wav" < "$tmp_root/resp.json"
assert_eq "応答の音声を base64 から戻して書く" "RIFFabc" "$(cat "$tmp_root/out.wav")"
printf '{"error": {"code": 403, "message": "API が無効です"}}' > "$tmp_root/resp-err.json"
msg=$(text tts-audio "$tmp_root/out2.wav" < "$tmp_root/resp-err.json" 2>&1)
code=$?
assert_eq "応答に音声がなければ 1 で止まる" 1 "$code"
assert_eq "応答に音声がなければ誤りの文面を出す" yes "$(printf '%s' "$msg" | grep -q 'API が無効です' && echo yes || echo no)"
assert_eq "応答に音声がなければファイルを作らない" no "$([ -e "$tmp_root/out2.wav" ] && echo yes || echo no)"

# -- 発言のつなぎ（concat-list） -------------------------------------------------
assert_eq "発言の間に無音をはさんだ ffmpeg の一覧を出す" "file '0001.wav'
file 'gap.wav'
file '0002.wav'
file 'gap.wav'
file '0003.wav'" "$(text concat-list 3 gap.wav)"
assert_eq "発言が1つなら無音をはさまない" "file '0001.wav'" "$(text concat-list 1 gap.wav)"

# -- 台本の1文の長さの検査を外す（script --no-sentence-check） -------------------
assert_eq "--no-sentence-check なら100字を超える文も通す（Gemini は長い文を断らない）" 2 \
  "$(printf 'A\tはい。\nB\t%s。\n' "$long_sentence" | text script --no-sentence-check | wc -l | tr -d ' ')"
assert_eq "--no-sentence-check でも辞書を当てる" "A	ギットの話です。" \
  "$(printf 'A\tGitの話です。\n' | text script --no-sentence-check "$skill/dict.tsv")"

# -- Gemini の2人の会話のリクエスト（gemini-requests） ----------------------------
greq="$tmp_root/greq"
printf '技術書を紹介するポッドキャスト。\n楽しそうに話す。\n' > "$tmp_root/prompt.txt"
assert_eq "短い台本は1つのリクエストにまとめ、件数を出す" 1 \
  "$(printf 'A\t今日は「設計」の話。\nB\tへえ、[laughs] 楽しみ。\n' | text gemini-requests "$greq" gemini-x-tts Charon Kore "$tmp_root/prompt.txt")"
assert_eq "A の発言は Host として送る" "Host" "$(json_get "$greq/0001.json" input.multiSpeakerMarkup.turns.0.speaker)"
assert_eq "B の発言は Guest として送る" "Guest" "$(json_get "$greq/0001.json" input.multiSpeakerMarkup.turns.1.speaker)"
assert_eq "発言の文字をそのまま入れる（[laughs] も残す）" "へえ、[laughs] 楽しみ。" "$(json_get "$greq/0001.json" input.multiSpeakerMarkup.turns.1.text)"
assert_eq "話し方の指示を prompt に入れる" "技術書を紹介するポッドキャスト。
楽しそうに話す。" "$(json_get "$greq/0001.json" input.prompt)"
assert_eq "モデルを modelName で渡す" "gemini-x-tts" "$(json_get "$greq/0001.json" voice.modelName)"
assert_eq "言語は ja-JP" "ja-JP" "$(json_get "$greq/0001.json" voice.languageCode)"
assert_eq "Host の声は A の声" "Host=Charon" \
  "$(printf '%s=%s' "$(json_get "$greq/0001.json" voice.multiSpeakerVoiceConfig.speakerVoiceConfigs.0.speakerAlias)" "$(json_get "$greq/0001.json" voice.multiSpeakerVoiceConfig.speakerVoiceConfigs.0.speakerId)")"
assert_eq "Guest の声は B の声" "Guest=Kore" \
  "$(printf '%s=%s' "$(json_get "$greq/0001.json" voice.multiSpeakerVoiceConfig.speakerVoiceConfigs.1.speakerAlias)" "$(json_get "$greq/0001.json" voice.multiSpeakerVoiceConfig.speakerVoiceConfigs.1.speakerId)")"
assert_eq "Gemini の音声も LINEAR16 の 24000Hz で頼む" "LINEAR16 24000" \
  "$(json_get "$greq/0001.json" audioConfig.audioEncoding) $(json_get "$greq/0001.json" audioConfig.sampleRateHertz)"
# 1発言は 300字（900 バイト）。4発言で 3600 バイトちょうど、5発言目からは次のリクエストにする
utt=$(printf '%.0sあ' $(seq 300))
greq2="$tmp_root/greq2"
assert_eq "発言の文字が合わせて3600バイトを超えないよう、発言の切れ目で分ける" 3 \
  "$(for i in 1 2 3 4 5 6 7 8 9; do printf 'A\t%s\n' "$utt"; done | text gemini-requests "$greq2" m Charon Kore "$tmp_root/prompt.txt")"
turns_of() {
  perl -MJSON::PP -e 'local $/; open my $f, "<", $ARGV[0] or exit 1; print scalar @{ JSON::PP->new->utf8->decode(<$f>)->{input}{multiSpeakerMarkup}{turns} }' "$1"
}
assert_eq "分けたリクエストの発言の数は 4・4・1" "4 4 1" \
  "$(echo "$(turns_of "$greq2/0001.json") $(turns_of "$greq2/0002.json") $(turns_of "$greq2/0003.json")")"
big=$(printf '%.0sあ' $(seq 1201))
msg=$(printf 'A\tはい。\nB\t%s\n' "$big" | text gemini-requests "$tmp_root/greq3" m Charon Kore "$tmp_root/prompt.txt" 2>&1 >/dev/null)
code=$?
assert_eq "1発言で3600バイトを超えるなら 1 で止まる" 1 "$code"
assert_eq "長すぎる発言は何番目かを出す" yes "$(printf '%s' "$msg" | grep -q '2番目の発言' && echo yes || echo no)"
printf '%.0sあ' $(seq 1334) > "$tmp_root/prompt-big.txt"
printf 'A\tはい。\n' | text gemini-requests "$tmp_root/greq4" m Charon Kore "$tmp_root/prompt-big.txt" >/dev/null 2>&1
assert_eq "話し方の指示が4000バイトを超えるなら 1 で止まる" 1 "$?"
printf 'A\t落ち着いて説明する。\nB\t興味を持って聞く。\n' > "$tmp_root/style.tsv"
printf 'A\tはい。\n' | text gemini-requests "$tmp_root/greq5" m Charon Kore "$tmp_root/style.tsv" >/dev/null
assert_eq "話し手ごとの指示（A<TAB>…・B<TAB>…）は、Host と Guest の指示として prompt に入れる" "Host（解説役）: 落ち着いて説明する。
Guest（聞き手役）: 興味を持って聞く。" "$(json_get "$tmp_root/greq5/0001.json" input.prompt)"

# -- Agent Platform の generateContent のリクエスト（generate-requests） ----------------
# Gemini 3.8 の音声モデルは generateContent で頼む。話し方の指示は発言ごとの speechMetadata.style
areq="$tmp_root/areq"
assert_eq "generateContent でも短い台本は1つのリクエストにまとめ、件数を出す" 1 \
  "$(printf 'A\t今日は「設計」の話です。\nB\tよろしくお願いします。\n' | text generate-requests "$areq" Charon Kore "$tmp_root/style.tsv")"
assert_eq "発言を parts の text に入れる" "今日は「設計」の話です。" "$(json_get "$areq/0001.json" contents.0.parts.0.text)"
assert_eq "A の発言の話し手は Host" "Host" "$(json_get "$areq/0001.json" contents.0.parts.0.speechMetadata.speaker)"
assert_eq "B の発言の話し手は Guest" "Guest" "$(json_get "$areq/0001.json" contents.0.parts.1.speechMetadata.speaker)"
assert_eq "A の発言には A の話し方の指示を style に入れる" "落ち着いて説明する。" "$(json_get "$areq/0001.json" contents.0.parts.0.speechMetadata.style)"
assert_eq "B の発言には B の話し方の指示を style に入れる" "興味を持って聞く。" "$(json_get "$areq/0001.json" contents.0.parts.1.speechMetadata.style)"
assert_eq "contents の role は user" "user" "$(json_get "$areq/0001.json" contents.0.role)"
assert_eq "音声で返すよう頼む" "AUDIO" "$(json_get "$areq/0001.json" generationConfig.responseModalities.0)"
assert_eq "Host の声は A の声（generateContent）" "Host=Charon" \
  "$(printf '%s=%s' "$(json_get "$areq/0001.json" generationConfig.speechConfig.multiSpeakerVoiceConfig.speakerVoiceConfigs.0.speaker)" "$(json_get "$areq/0001.json" generationConfig.speechConfig.multiSpeakerVoiceConfig.speakerVoiceConfigs.0.voiceConfig.voice)")"
assert_eq "Guest の声は B の声（generateContent）" "Guest=Kore" \
  "$(printf '%s=%s' "$(json_get "$areq/0001.json" generationConfig.speechConfig.multiSpeakerVoiceConfig.speakerVoiceConfigs.1.speaker)" "$(json_get "$areq/0001.json" generationConfig.speechConfig.multiSpeakerVoiceConfig.speakerVoiceConfigs.1.voiceConfig.voice)")"
assert_eq "temperature などの生成の値は送らない" no \
  "$(grep -q 'temperature\|topP\|topK' "$areq/0001.json" && echo yes || echo no)"
printf '技術書を解説する対話。\n落ち着いて話す。\n' > "$tmp_root/plain-style.txt"
printf 'A\tはい。\nB\tええ。\n' | text generate-requests "$tmp_root/areq2" Charon Kore "$tmp_root/plain-style.txt" >/dev/null
assert_eq "話し手ごとの指示がなければ、ファイル全体を両方の style に使う" "技術書を解説する対話。 落ち着いて話す。|技術書を解説する対話。 落ち着いて話す。" \
  "$(json_get "$tmp_root/areq2/0001.json" contents.0.parts.0.speechMetadata.style)|$(json_get "$tmp_root/areq2/0001.json" contents.0.parts.1.speechMetadata.style)"
assert_eq "generateContent でも発言の文字が合わせて3600バイトを超えないよう分ける" 3 \
  "$(for i in 1 2 3 4 5 6 7 8 9; do printf 'A\t%s\n' "$utt"; done | text generate-requests "$tmp_root/areq3" Charon Kore "$tmp_root/style.tsv")"
printf 'A\tはい。\nB\t%s\n' "$big" | text generate-requests "$tmp_root/areq4" Charon Kore "$tmp_root/style.tsv" >/dev/null 2>&1
assert_eq "generateContent でも1発言で3600バイトを超えるなら 1 で止まる" 1 "$?"

# -- generateContent の応答（generate-audio） --------------------------------------
# 16bit・モノラル・24000Hz の WAV を作る。<PCM の文字>
mkwav() {
  perl -e 'my $d = $ARGV[0]; print "RIFF", pack("V", 36 + length $d), "WAVEfmt ", pack("VvvVVvv", 16, 1, 1, 24000, 48000, 2, 16), "data", pack("V", length $d), $d' "$1"
}
w1=$(mkwav abcd | base64)
w2=$(mkwav efgh | base64)
printf '{"candidates":[{"content":{"role":"model","parts":[{"inlineData":{"mimeType":"audio/wav","data":"%s"}}]}}],"usageMetadata":{"promptTokenCount":25,"candidatesTokenCount":133,"candidatesTokensDetails":[{"modality":"AUDIO","tokenCount":113},{"modality":"TEXT","tokenCount":20}]}}' "$w1" > "$tmp_root/gen1.json"
text generate-audio "$tmp_root/gen1.wav" < "$tmp_root/gen1.json"
assert_eq "応答の音声（inlineData）を戻して書く" "$(mkwav abcd | base64)" "$(base64 < "$tmp_root/gen1.wav" 2>/dev/null)"
assert_eq "使用量（入力・出力・うち音声のトークン）を .usage に書く" "25	133	113" "$(cat "$tmp_root/gen1.usage" 2>/dev/null)"
printf '{"candidates":[{"content":{"parts":[{"inlineData":{"mimeType":"audio/wav","data":"%s"}},{"inlineData":{"mimeType":"audio/wav","data":"%s"}}]}}]}' "$w1" "$w2" > "$tmp_root/gen2.json"
text generate-audio "$tmp_root/gen2.wav" < "$tmp_root/gen2.json"
assert_eq "音声が複数の parts に分かれていれば、1つの WAV につなぐ" "$(mkwav abcdefgh | base64)" "$(base64 < "$tmp_root/gen2.wav" 2>/dev/null)"
printf '{"error":{"code":403,"message":"課金が無効です"}}' > "$tmp_root/gen3.json"
msg=$(text generate-audio "$tmp_root/gen3.wav" < "$tmp_root/gen3.json" 2>&1)
code=$?
assert_eq "generateContent の応答に音声がなければ 1 で止まる" 1 "$code"
assert_eq "generateContent の誤りの文面を出す" yes "$(printf '%s' "$msg" | grep -q '課金が無効です' && echo yes || echo no)"
printf '{"candidates":[{"finishReason":"OTHER","content":{"parts":[{"text":"x"}]}}]}' > "$tmp_root/gen4.json"
msg=$(text generate-audio "$tmp_root/gen4.wav" < "$tmp_root/gen4.json" 2>&1)
assert_eq "音声のない応答は止まった理由（finishReason）を出す" yes "$(printf '%s' "$msg" | grep -q 'OTHER' && echo yes || echo no)"

# -- 発言の字数（chars） ----------------------------------------------------------
assert_eq "台本の発言の字数を合わせて出す（話し手と行の数は数えない）" 10 "$(printf 'A\tはい、どうも。\nB\tへえ。\n' | text chars)"

# -- 取り出す範囲（crop） --------------------------------------------------------
# pdftotext -bbox-layout の出力の形を作る。行は「xMin yMin xMax yMax 文字」。空の行でページを区切る
bbox() {
  printf '<html><body><doc>\n'
  local first=1
  while IFS= read -r l; do
    if [ -z "$l" ]; then
      printf '</page>\n'
      first=1
      continue
    fi
    if [ "$first" -eq 1 ]; then
      printf '<page width="420.0" height="595.3">\n'
      first=0
    fi
    set -- $l
    printf '<line xMin="%s" yMin="%s" xMax="%s" yMax="%s"><word xMin="%s" yMin="%s" xMax="%s" yMax="%s">%s</word></line>\n' \
      "$1" "$2" "$3" "$4" "$1" "$2" "$3" "$4" "$5"
  done
  [ "$first" -eq 1 ] || printf '</page>\n'
  printf '</doc></body></html>\n'
}
# 本文は x が 49〜389。奇数ページの右の外に、章の見出しの柱（Chapter・1・思考のリファクタリング）がある。
# 柱の隣の本文の行は、pdftotext が柱と一緒にページの終わりに回してしまう。引数を渡すと、1ページ目の終わりの行の右端をそこまで延ばす
side_pages() {
  local n last
  for n in 1 2 3 4 5 6; do
    printf '49.6 43.7 258.4 52.9 本文の%sページ目のはじめの行です。\n' "$n"
    printf '58.3 59.6 379.8 68.8 本文の%sページ目の段落です。\n' "$n"
    last=189.0
    [ "$n" -ne 1 ] || last="${1:-189.0}"
    printf '49.6 91.5 %s 100.7 本文の%sページ目の終わりの行です。\n' "$last" "$n"
    if [ $((n % 2)) -eq 1 ]; then
      printf '397.7 42.5 406.9 51.7 Chapter\n'
      printf '398.1 68.3 405.5 77.5 1\n'
      printf '401.8 92.5 408.5 180.0 思考のリファクタリング\n'
    fi
    printf '\n'
  done
}
assert_eq "ページの横に柱があれば、柱を除いて取り出す範囲を出す" "-x 0 -y 0 -W 397 -H 596" "$(side_pages | bbox | text crop)"
assert_eq "柱が横になければ、範囲を出さない" "" \
  "$(for n in 1 2 3; do printf '49.6 30.0 120.0 40.0 第1章\n49.6 50.0 380.0 60.0 本文の%s行目です。\n\n' "$n"; done | bbox | text crop)"
assert_eq "範囲の端が本文の行にかかるなら、範囲を出さない" "" "$(side_pages 399.0 | bbox | text crop)"
left_pages() {
  for n in 1 2 3; do
    printf '10.0 42.5 19.0 51.7 Chapter\n'
    printf '30.0 43.7 380.0 52.9 本文の%sページ目です。\n\n' "$n"
  done
}
assert_eq "ページの左に柱があれば、左を除く" "-x 20 -y 0 -W 400 -H 596" "$(left_pages | bbox | text crop)"
assert_eq "位置の情報がなければ、範囲を出さない" "" "$(printf 'abc\f' | text crop)"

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

# 位置の情報（-bbox-layout）には柱のあるページを、文字には引数を書く偽物
cropbin="$tmp_root/cropbin"
mkdir -p "$cropbin"
side_pages | bbox > "$tmp_root/side-bbox.html"
cat > "$cropbin/pdftotext" <<EOF
#!/bin/bash
out="\${*: -1}"
case " \$* " in
  *" -bbox-layout "*) cp "$tmp_root/side-bbox.html" "\$out" ;;
  *) printf '%s\n' "\$*" > "\$out" ;;
esac
EOF
cat > "$cropbin/swift" <<'EOF'
#!/bin/bash
:
EOF
chmod +x "$cropbin"/*
cwork="$tmp_root/crop-work"
PATH="$cropbin:$fakebin:$PATH" "$skill/pdf-audio.sh" -n -w "$cwork" "$pdf" >/dev/null 2>&1
assert_eq "ページの横に柱があれば、柱を除いた範囲の文字を取り出す" yes \
  "$(grep -q -- '-x 0 -y 0 -W 397 -H 596' "$cwork/text.txt" 2>/dev/null && echo yes || echo no)"
printf 'old\n' > "$cwork/text.txt"
rm -f "$cwork/crop.txt"
PATH="$cropbin:$fakebin:$PATH" "$skill/pdf-audio.sh" -n -w "$cwork" "$pdf" >/dev/null 2>&1
assert_eq "範囲を決める前の回の文字は、取り出し直す" yes \
  "$(grep -q -- '-W 397' "$cwork/text.txt" 2>/dev/null && echo yes || echo no)"

# -- pdf-audio.sh の対話の形 ----------------------------------------------------
# pdftotext・swift・gcloud・curl・ffmpeg・ffprobe を偽物に差し替える。偽物の呼ばれ方は $log に残す
dlgbin="$tmp_root/dlgbin"
log="$tmp_root/log"
mkdir -p "$dlgbin" "$log"
cat > "$dlgbin/pdftotext" <<'EOF'
#!/bin/bash
out="${*: -1}"
printf '1.1 はじめの節\nはじめの節の本文です。ここに説明が続きます。\n\f1.2 つぎの節\nつぎの節の本文です。ここにも説明が続きます。\n\f' > "$out"
EOF
cat > "$dlgbin/pdfinfo" <<'EOF'
#!/bin/bash
printf 'Title:          本の題\nAuthor:         著者\n'
EOF
cat > "$dlgbin/swift" <<'EOF'
#!/bin/bash
printf '1\t2\t1.1 はじめの節\n2\t2\t1.2 つぎの節\n'
EOF
cat > "$dlgbin/gcloud" <<'EOF'
#!/bin/bash
[ "$*" = "auth print-access-token" ] || exit 1
echo TOKEN123
EOF
# -o の先に応答を書き、-w の代わりに状態の番号を出す。FAKE_CURL_STATUS で失敗させる
cat > "$dlgbin/curl" <<'EOF'
#!/bin/bash
out="" data="" url="${*: -1}"
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift ;;
    -H) echo "$2" >> "$FAKE_LOG/headers" ; shift ;;
    --data-binary) data="${2#@}"; shift ;;
  esac
  shift
done
n="$FAKE_LOG/req.$$"
cp "$data" "$n"
echo "$url" >> "$FAKE_LOG/urls"
if [ "${FAKE_CURL_STATUS:-200}" = 200 ] && [[ "$url" == *:generateContent ]]; then
  printf '{"candidates":[{"content":{"parts":[{"inlineData":{"mimeType":"audio/wav","data":"%s"}}]}}],"usageMetadata":{"promptTokenCount":10,"candidatesTokenCount":120,"candidatesTokensDetails":[{"modality":"AUDIO","tokenCount":100},{"modality":"TEXT","tokenCount":20}]}}' "$(printf 'RIFF' | base64)" > "$out"
elif [ "${FAKE_CURL_STATUS:-200}" = 200 ]; then
  printf '{"audioContent": "%s"}' "$(printf 'RIFF' | base64)" > "$out"
elif [ "$FAKE_CURL_STATUS" = 400 ]; then
  printf '{"error": {"code": 400, "message": "This request contains sentences that are too long."}}' > "$out"
else
  printf '{"error": {"code": 403, "message": "課金が無効です"}}' > "$out"
fi
printf '%s' "${FAKE_CURL_STATUS:-200}"
EOF
cat > "$dlgbin/ffmpeg" <<'EOF'
#!/bin/bash
echo "$*" >> "$FAKE_LOG/ffmpeg"
echo audio > "${*: -1}"
EOF
cat > "$dlgbin/ffprobe" <<'EOF'
#!/bin/bash
echo 1.5
EOF
chmod +x "$dlgbin"/*
export FAKE_LOG="$log"
dpdf="$tmp_root/dlg/book.pdf"
dwork="$tmp_root/dlg/book.audio"
mkdir -p "$tmp_root/dlg"
: > "$dpdf"
dlg() {
  PATH="$dlgbin:$PATH" "$skill/pdf-audio.sh" -w "$dwork" "$@" "$dpdf"
}
curl_calls() {
  find "$log" -name 'req.*' | wc -l | tr -d ' '
}
reset_log() {
  rm -rf "$log" && mkdir -p "$log"
}

assert_eq "-n なら章分けまでして chapters.tsv のパスを出す" "$dwork/chapters.tsv" "$(dlg -n 2>/dev/null)"
assert_eq "-n なら節ごとの本文を書く" yes "$([ -s "$dwork/chapters/002.txt" ] && echo yes || echo no)"
assert_eq "-n なら音声を作らない" no "$([ -e "$dwork/audio" ] && echo yes || echo no)"

msg=$(PDF_AUDIO_PROJECT="" dlg -m dialogue 2>&1 >/dev/null)
code=$?
assert_eq "対話の形で課金先のプロジェクトがなければ 2 で止まる" 2 "$code"
assert_eq "課金先のプロジェクトがなければその旨を出す" yes "$(printf '%s' "$msg" | grep -q 'PDF_AUDIO_PROJECT' && echo yes || echo no)"
dlg -m x >/dev/null 2>&1
assert_eq "-m に知らない形を渡せば 2 で止まる" 2 "$?"

msg=$(dlg -m dialogue -p proj 2>&1 >/dev/null)
code=$?
assert_eq "台本のない節があれば 4 で止まる" 4 "$code"
assert_eq "台本のない節の台本のパスを出す" yes "$(printf '%s' "$msg" | grep -q "dialogue/002.tsv" && echo yes || echo no)"

mkdir -p "$dwork/dialogue"
printf 'A\tはじめの節です。\nB\tはい。\n' > "$dwork/dialogue/001.tsv"
printf 'A\tつぎの節です。\n' > "$dwork/dialogue/002.tsv"
reset_log
out=$(dlg -m dialogue -e chirp -p proj 2>/dev/null)
code=$?
assert_eq "台本がそろえば対話の音声の本を作って 0 で終わる" 0 "$code"
assert_eq "対話の音声の本は <PDF の名前>.dialogue.m4b にする" yes "$([ -s "$tmp_root/dlg/book.dialogue.m4b" ] && echo yes || echo no)"
assert_eq "発言ごとに音声化を頼む" 3 "$(curl_calls)"
assert_eq "gcloud の認証のトークンを付ける" yes "$(grep -qx 'Authorization: Bearer TOKEN123' "$log/headers" && echo yes || echo no)"
assert_eq "課金先のプロジェクトを x-goog-user-project で渡す" yes "$(grep -qx 'x-goog-user-project: proj' "$log/headers" && echo yes || echo no)"
assert_eq "既定の声は A が Charon、B が Kore" "ja-JP-Chirp3-HD-Charon ja-JP-Chirp3-HD-Kore" \
  "$(cat "$log"/req.* | grep -o 'ja-JP-Chirp3-HD-[A-Za-z]*' | sort -u | tr '\n' ' ' | sed 's/ $//')"
meta="$dwork/dialogue-audio/metadata.txt"
assert_eq "節ごとに章の印を付ける" "title=1.1 はじめの節
title=1.2 つぎの節" "$(grep '^title=1' "$meta")"
assert_eq "書名に対話の形と付ける" "title=本の題（対話）" "$(sed -n 2p "$meta")"

reset_log
PDF_AUDIO_PROJECT=proj dlg -m dialogue -e chirp >/dev/null 2>&1
assert_eq "課金先は環境変数 PDF_AUDIO_PROJECT でも渡せる" 0 "$?"
assert_eq "台本が前の回と同じ節は作り直さない" 0 "$(curl_calls)"

printf 'A\tつぎの節を直しました。\n' > "$dwork/dialogue/002.tsv"
reset_log
dlg -m dialogue -e chirp -p proj >/dev/null 2>&1
assert_eq "台本を直した節だけ作り直す" 1 "$(curl_calls)"

reset_log
dlg -m dialogue -e chirp -p proj -B ja-JP-Chirp3-HD-Aoede >/dev/null 2>&1
assert_eq "声を変えたら作り直す" 3 "$(curl_calls)"
assert_eq "-B で聞き手役の声を変えられる" yes "$(grep -q 'ja-JP-Chirp3-HD-Aoede' "$log"/req.* && echo yes || echo no)"

printf '# この節は飛ばす\n' > "$dwork/dialogue/002.tsv"
done_msg=$(dlg -m dialogue -e chirp -p proj -B ja-JP-Chirp3-HD-Aoede 2>/dev/null)
assert_eq "完了の文面の章の数に、飛ばした節を数えない" yes "$(printf '%s' "$done_msg" | grep -q '（1 章）' && echo yes || echo no)"
assert_eq "発言のない台本の節は章にしない" "title=1.1 はじめの節" "$(grep '^title=1' "$meta")"

assert_eq "-c なら対話のその節だけを作って音声のパスを出す" "$dwork/dialogue-audio/001.m4a" "$(dlg -m dialogue -e chirp -p proj -c 1 2>/dev/null)"

printf 'A\t失敗させる節です。\n' > "$dwork/dialogue/001.tsv"
msg=$(FAKE_CURL_STATUS=403 dlg -m dialogue -e chirp -p proj -c 1 2>&1 >/dev/null)
code=$?
assert_eq "音声化に失敗したら 1 で止まる" 1 "$code"
assert_eq "音声化に失敗したら応答の誤りを出す" yes "$(printf '%s' "$msg" | grep -q '課金が無効です' && echo yes || echo no)"
msg=$(FAKE_CURL_STATUS=400 dlg -m dialogue -e chirp -p proj -c 1 2>&1 >/dev/null)
assert_eq "文が長すぎて断られたら、何番目の発言かと直し方を出す" yes \
  "$(printf '%s' "$msg" | grep -q '1番目の発言.*「。」で短く分けて' && echo yes || echo no)"
reset_log
dlg -m dialogue -e chirp -p proj -c 1 >/dev/null 2>&1
assert_eq "音声化に失敗した節は、次の回に作り直す" 1 "$(curl_calls)"

# -- 対話の形の Gemini の音声（既定のエンジン。Agent Platform の generateContent） --------
apdf="$tmp_root/agem/book.pdf"
awork="$tmp_root/agem/book.audio"
mkdir -p "$awork/dialogue"
: > "$apdf"
adlg() {
  PATH="$dlgbin:$PATH" "$skill/pdf-audio.sh" -w "$awork" -m dialogue -p proj "$@" "$apdf"
}
printf 'A\tはじめの節です。%s。\nB\tなるほど。\n' "$(printf '%.0sい' $(seq 120))" > "$awork/dialogue/001.tsv"
printf 'A\tつぎの節です。\n' > "$awork/dialogue/002.tsv"
reset_log
msg=$(adlg 2>&1 >/dev/null)
assert_eq "既定のエンジンは Gemini（generateContent）で、100字を超える文の台本も通す" 0 "$?"
assert_eq "generateContent は節の発言をまとめて1回で頼む" 2 "$(curl_calls)"
assert_eq "既定のモデルは gemini-3.8-flash-lite-tts で、Agent Platform の generateContent に頼む" \
  "https://aiplatform.googleapis.com/v1/projects/proj/locations/global/publishers/google/models/gemini-3.8-flash-lite-tts:generateContent" \
  "$(sort -u "$log/urls")"
assert_eq "generateContent の既定の声は A が Charon、B が Kore" yes \
  "$(grep -q '"speaker":"Host","voiceConfig":{"voice":"Charon"}' "$log"/req.* && grep -q '"speaker":"Guest","voiceConfig":{"voice":"Kore"}' "$log"/req.* && echo yes || echo no)"
assert_eq "既定の話し方の指示（スキルの dialogue-prompt.txt）の A の行を、A の発言の style に入れる" \
  "$(sed -n 's/^A\t//p' "$skill/dialogue-prompt.txt")" \
  "$(for f in "$log"/req.*; do json_get "$f" contents.0.parts.0.speechMetadata.style; echo; done | sort -u)"
assert_eq "generateContent のトークンの使用量を出す" yes \
  "$(printf '%s' "$msg" | grep -q 'トークン: 入力 20、出力 240（うち音声 200）' && echo yes || echo no)"
reset_log
adlg >/dev/null 2>&1
assert_eq "generateContent でも台本が前の回と同じ節は作り直さない" 0 "$(curl_calls)"
reset_log
adlg -M gemini-3.8-flash-tts -c 2 >/dev/null 2>&1
assert_eq "-M のモデルを URL に入れる" "https://aiplatform.googleapis.com/v1/projects/proj/locations/global/publishers/google/models/gemini-3.8-flash-tts:generateContent" "$(cat "$log/urls")"
msg=$(FAKE_CURL_STATUS=403 adlg -f -c 1 2>&1 >/dev/null)
assert_eq "generateContent で失敗したら 1 で止まる" 1 "$?"
assert_eq "generateContent で失敗したら何番目のまとまりかと応答の誤りを出す" yes \
  "$(printf '%s' "$msg" | grep -q '1番目のまとまり' && printf '%s' "$msg" | grep -q '課金が無効です' && echo yes || echo no)"

# -- 対話の形の Cloud TTS の Gemini の音声（-e cloud-gemini） ----------------------------
gpdf="$tmp_root/gem/book.pdf"
gwork="$tmp_root/gem/book.audio"
mkdir -p "$tmp_root/gem/book.audio/dialogue"
: > "$gpdf"
gdlg() {
  PATH="$dlgbin:$PATH" "$skill/pdf-audio.sh" -w "$gwork" -m dialogue -p proj -e cloud-gemini "$@" "$gpdf"
}
long_said=$(printf '%.0sい' $(seq 120))
printf 'A\tはじめの節です。%s。\nB\tへえ、[laughs] なるほど。\n' "$long_said" > "$gwork/dialogue/001.tsv"
printf 'A\tつぎの節です。\n' > "$gwork/dialogue/002.tsv"
reset_log
gdlg >/dev/null 2>&1
assert_eq "-e cloud-gemini でも100字を超える文の台本を通す" 0 "$?"
assert_eq "Gemini は節の発言をまとめて1回で頼む" 2 "$(curl_calls)"
assert_eq "-e cloud-gemini の既定のモデルは gemini-3.1-flash-tts-preview" yes \
  "$(grep -q '"modelName":"gemini-3.1-flash-tts-preview"' "$log"/req.* && echo yes || echo no)"
assert_eq "Gemini の既定の声は A が Charon、B が Kore" yes \
  "$(grep -q '"speakerAlias":"Host","speakerId":"Charon"' "$log"/req.* && grep -q '"speakerAlias":"Guest","speakerId":"Kore"' "$log"/req.* && echo yes || echo no)"
assert_eq "既定の話し方の指示（スキルの dialogue-prompt.txt）を送る" yes \
  "$(grep -q 'ポッドキャスト' "$log"/req.* && echo yes || echo no)"
gmeta="$gwork/dialogue-audio"
assert_eq "節ごとの字数と音声の秒数を usage.tsv に書く" "1.1 はじめの節	$((8 + 120 + 1 + 17))	1.5
1.2 つぎの節	7	1.5" "$(cat "$gmeta/usage.tsv")"

reset_log
gdlg >/dev/null 2>&1
assert_eq "Gemini でも台本が前の回と同じ節は作り直さない" 0 "$(curl_calls)"
reset_log
out=$(gdlg 2>&1 >/dev/null)
assert_eq "作らなかった節も含めて、1冊の使用量（字数と音声の長さ）を出す" yes \
  "$(printf '%s' "$out" | grep -q '使用量: 発言 153 字、音声 3 秒' && echo yes || echo no)"

reset_log
gdlg -M gemini-other-tts >/dev/null 2>&1
assert_eq "-M でモデルを変えると作り直す" 2 "$(curl_calls)"
assert_eq "-M のモデルで頼む" yes "$(grep -q '"modelName":"gemini-other-tts"' "$log"/req.* && echo yes || echo no)"

printf '落ち着いた講義のように話す。\n' > "$gwork/dialogue-prompt.txt"
reset_log
gdlg -M gemini-other-tts >/dev/null 2>&1
assert_eq "作業ディレクトリの dialogue-prompt.txt を変えると作り直す" 2 "$(curl_calls)"
assert_eq "作業ディレクトリの dialogue-prompt.txt があれば、その指示を送る" yes \
  "$(grep -q '落ち着いた講義' "$log"/req.* && echo yes || echo no)"
printf '早口で話す。\n' > "$tmp_root/gem/p.txt"
reset_log
gdlg -M gemini-other-tts -P "$tmp_root/gem/p.txt" >/dev/null 2>&1
assert_eq "-P の指示のファイルを使う" yes "$(grep -q '早口で話す' "$log"/req.* && echo yes || echo no)"
gdlg -P "$tmp_root/gem/none.txt" >/dev/null 2>&1
assert_eq "-P のファイルがなければ 2 で止まる" 2 "$?"

reset_log
gdlg -e chirp -c 2 >/dev/null 2>&1
assert_eq "-e chirp なら1発言ずつ頼む" 1 "$(curl_calls)"
assert_eq "-e chirp の既定の声は Chirp 3 HD の Charon と Kore" yes \
  "$(grep -q 'ja-JP-Chirp3-HD-Kore\|ja-JP-Chirp3-HD-Charon' "$log"/req.* && echo yes || echo no)"
gdlg -e chirp -c 1 >/dev/null 2>&1
assert_eq "-e chirp なら100字を超える文の台本は 1 で止まる" 1 "$?"
gdlg -e x >/dev/null 2>&1
assert_eq "-e に知らないエンジンを渡せば 2 で止まる" 2 "$?"

msg=$(FAKE_CURL_STATUS=403 gdlg -f -c 1 2>&1 >/dev/null)
assert_eq "Gemini で失敗したら何番目のまとまりかを出す" yes \
  "$(printf '%s' "$msg" | grep -q '1番目のまとまり' && echo yes || echo no)"


if [ "$failures" -ne 0 ]; then
  echo "$failures failed"
  exit 1
fi
echo "all passed"
