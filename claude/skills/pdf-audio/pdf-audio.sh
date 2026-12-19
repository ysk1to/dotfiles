#!/bin/bash
# 文字の入った PDF を、章の印つきの音声の本（.m4b）にする。iPhone のブックで聞ける。
# 使い方: pdf-audio.sh [オプション] <PDF>
#   -o パス     出力する .m4b（既定: PDF と同じ場所の <PDF の名前>.m4b）
#   -w パス     作業ディレクトリ（既定: PDF と同じ場所の <PDF の名前>.audio）
#   -d 辞書     読みの辞書（「表記<TAB>読み」）。何度でも指定でき、指定すると既定の辞書（スキルの dict.tsv）は使わない。
#               作業ディレクトリに dict.tsv があれば、最後に足して使う（本ごとの辞書）
#   -c 番号     その章だけを音声にして、音声のパスを出して終わる（試聴用。.m4b は作らない）
#   -l 段       章に分けるしおりの段（既定: 2。節まで章の印にして、ブックで細かく飛べるようにする）
#   -x 正規表現 飛ばすしおりの見出し（既定: 表紙・目次。空にすると飛ばさない）
#   -v 声       say の声（既定: Kyoko）
#   -r 速さ     say の速さ（1分あたりの語数。既定: say の既定）
#   -t 書名     書名（既定: PDF の Title、なければファイル名）
#   -a 著者     著者（既定: PDF の Author）
#   -f          途中の結果を使わず、初めから作り直す
# 途中の結果（text.txt・clean.txt・chapters/・read/・audio/）は作業ディレクトリに残す。
# 音声は、読み上げる文字（read/NNN.txt）が前の回と同じ章だけ作り直さない。辞書を足したら、もう一度実行すれば変わった章だけ作り直す。
# 終了コード: 0 完了 / 1 失敗 / 2 使い方の誤り / 3 文字が取れない PDF

dir=$(cd "$(dirname "$0")" && pwd)
text() { perl "$dir/pdf-audio-text.pl" "$@"; }

usage() {
  sed -n '2,/^# 終了コード/p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

out="" work="" chapter="" level=2 skip="^(表紙|目次|Contents|Table of Contents)$" voice="Kyoko" rate="" title="" author="" force=0
dicts=()
while getopts "o:w:d:c:l:x:v:r:t:a:fh" opt; do
  case "$opt" in
    o) out="$OPTARG" ;;
    w) work="$OPTARG" ;;
    d) dicts+=("$OPTARG") ;;
    c) chapter="$OPTARG" ;;
    l) level="$OPTARG" ;;
    x) skip="$OPTARG" ;;
    v) voice="$OPTARG" ;;
    r) rate="$OPTARG" ;;
    t) title="$OPTARG" ;;
    a) author="$OPTARG" ;;
    f) force=1 ;;
    *) usage ;;
  esac
done
shift $((OPTIND - 1))
[ $# -eq 1 ] || usage
pdf="$1"
[ -f "$pdf" ] || { echo "PDF がありません: $pdf" >&2; exit 1; }
[[ "$level" =~ ^[1-9][0-9]*$ ]] || { echo "-l には1以上の数を指定してください" >&2; exit 2; }
[ -z "$chapter" ] || [[ "$chapter" =~ ^[1-9][0-9]*$ ]] || { echo "-c には1以上の数を指定してください" >&2; exit 2; }

need() {
  command -v "$1" >/dev/null || { echo "$1 がありません（$2）" >&2; exit 1; }
}
need pdftotext "brew install poppler"

base="${pdf%.*}"
work="${work:-$base.audio}"
out="${out:-$base.m4b}"
mkdir -p "$work" || exit 1
[ ${#dicts[@]} -gt 0 ] || dicts=("$dir/dict.tsv")
[ -f "$work/dict.tsv" ] && dicts+=("$work/dict.tsv")

# 作り直すか: -f のとき、ファイルがないとき、PDF のほうが新しいとき
stale() {
  [ "$force" -eq 1 ] || [ ! -s "$1" ] || [ "$pdf" -nt "$1" ]
}

# 1. 文字を取り出す
if stale "$work/text.txt"; then
  pdftotext -enc UTF-8 "$pdf" "$work/text.txt" || { echo "pdftotext に失敗しました" >&2; exit 1; }
fi
if ! text has-text < "$work/text.txt"; then
  echo "PDF から文字が取れません（画像だけの PDF のようです）。OCR にはまだ対応していません" >&2
  exit 3
fi

need ffmpeg "brew install ffmpeg"
need ffprobe "brew install ffmpeg"
need say "macOS の標準のコマンド"
need swift "Xcode の Command Line Tools"

info() {
  command -v pdfinfo >/dev/null || return
  pdfinfo -enc UTF-8 "$pdf" 2>/dev/null | sed -n "s/^$1: *//p"
}
[ -n "$title" ] || title=$(info Title)
[ -n "$title" ] || title=$(basename "$base")
[ -n "$author" ] || author=$(info Author)

# 2. しおり
# しおりのない PDF では空のファイルになるので、stale は使わない
if [ "$force" -eq 1 ] || [ ! -f "$work/outline.tsv" ] || [ "$pdf" -nt "$work/outline.tsv" ]; then
  swift "$dir/outline.swift" "$pdf" > "$work/outline.tsv" || { echo "しおりを読めませんでした" >&2; exit 1; }
fi

# 3. 整形と章分け（速いので毎回やり直す）
text clean < "$work/text.txt" > "$work/clean.txt" || exit 1
text split "$work/outline.tsv" "$work/chapters" "$level" "$title" "$skip" < "$work/clean.txt" > "$work/chapters.tsv" || exit 1

# 4. 章ごとに、題と本文をつなぎ、読みの辞書で置き換える
rm -rf "$work/read"
mkdir -p "$work/read" "$work/audio"
while IFS=$'\t' read -r n _; do
  {
    head -n 1 "$work/chapters/$n.txt" | sed 's/$/。/'
    tail -n +2 "$work/chapters/$n.txt" | text join
  } | text dict "${dicts[@]}" > "$work/read/$n.txt" || exit 1
done < "$work/chapters.tsv"

# 音声化はここだけで行う（エンジンを差し替えるときはこの関数を変える）。<読む文字のファイル> <出力の .m4a>
synthesize() {
  local args=(-v "$voice" -f "$1" -o "$2" --data-format=aac)
  [ -z "$rate" ] || args+=(-r "$rate")
  say "${args[@]}"
}

# 5. 章ごとの音声。読む文字が前の回と同じなら作り直さない
make_audio() {
  local n=$1 tmp
  if [ "$force" -eq 0 ] && [ -s "$work/audio/$n.m4a" ] && cmp -s "$work/read/$n.txt" "$work/audio/$n.txt"; then
    return 0
  fi
  echo "音声にしています: $n $(head -n 1 "$work/read/$n.txt")" >&2
  tmp="$work/audio/.tmp-$n.m4a"
  rm -f "$tmp"
  synthesize "$work/read/$n.txt" "$tmp" || { rm -f "$tmp"; echo "say に失敗しました: $n" >&2; return 1; }
  mv "$tmp" "$work/audio/$n.m4a" && cp "$work/read/$n.txt" "$work/audio/$n.txt"
}

if [ -n "$chapter" ]; then
  n=$(printf '%03d' "$chapter")
  [ -f "$work/read/$n.txt" ] || { echo "章 $chapter はありません（$(wc -l < "$work/chapters.tsv" | tr -d ' ') 章）" >&2; exit 1; }
  make_audio "$n" || exit 1
  echo "$work/audio/$n.m4a"
  exit 0
fi

: > "$work/durations.tsv"
: > "$work/concat.txt"
while IFS=$'\t' read -r n t; do
  make_audio "$n" < /dev/null || exit 1
  ms=$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$work/audio/$n.m4a" < /dev/null | awk '{printf "%d", $1 * 1000}')
  printf '%s\t%s\n' "$t" "$ms" >> "$work/durations.tsv"
  printf "file 'audio/%s.m4a'\n" "$n" >> "$work/concat.txt"
done < "$work/chapters.tsv"

# 6. 1冊1ファイルの .m4b にまとめ、章の印と書名のタグを付ける
text ffmeta "$title" "$author" < "$work/durations.tsv" > "$work/metadata.txt" || exit 1
tmp_out="$work/.tmp-book.m4b"
if ! ffmpeg -v error -y -f concat -safe 0 -i "$work/concat.txt" -i "$work/metadata.txt" \
  -map 0:a -map_metadata 1 -map_chapters 1 -c copy -f ipod "$tmp_out" < /dev/null; then
  rm -f "$tmp_out"
  echo "ffmpeg に失敗しました" >&2
  exit 1
fi
mv "$tmp_out" "$out" || exit 1
echo "完了: ${out}（$(wc -l < "$work/chapters.tsv" | tr -d ' ') 章）"
