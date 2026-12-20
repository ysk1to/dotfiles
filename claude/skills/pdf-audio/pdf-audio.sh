#!/bin/bash
# 文字の入った PDF を、章の印つきの音声の本（.m4b）にする。iPhone のブックで聞ける。
# 形は2つ。朗読（read）は本文を say で読み上げる。対話（dialogue）は、Claude が節ごとに書いた2人の対話の台本
# （作業ディレクトリの dialogue/NNN.tsv。「話し手<TAB>発言」、話し手は A＝解説役・B＝聞き手役）を、
# Google Cloud で音声にする。既定のエンジン（gemini）は、Agent Platform の generateContent で Gemini の音声モデルに
# 2人の会話を約3,600 バイトずつまとめて作らせてつなぐ。cloud-gemini は同じことを Cloud Text-to-Speech の Gemini の
# 音声モデルで、chirp は Cloud Text-to-Speech の Chirp 3: HD で1発言ずつ作ってつなぐ。
# 使い方: pdf-audio.sh [オプション] <PDF>
#   -m 形       read（朗読。既定）か dialogue（対話）
#   -n          文字の取り出しと章分けまでして、chapters.tsv のパスを出して終わる（対話の台本を書く前に使う）
#   -o パス     出力する .m4b（既定: PDF と同じ場所の <PDF の名前>.m4b。対話は <PDF の名前>.dialogue.m4b）
#   -w パス     作業ディレクトリ（既定: PDF と同じ場所の <PDF の名前>.audio）
#   -d 辞書     読みの辞書（「表記<TAB>読み」）。何度でも指定でき、指定すると既定の辞書（スキルの dict.tsv）は使わない。
#               作業ディレクトリに dict.tsv があれば、最後に足して使う（本ごとの辞書）
#   -c 番号     その章だけを音声にして、音声のパスを出して終わる（試聴用。.m4b は作らない）
#   -l 段       章に分けるしおりの段（既定: 2。節まで章の印にして、ブックで細かく飛べるようにする）
#   -x 正規表現 飛ばすしおりの見出し（既定: 表紙・目次。空にすると飛ばさない）
#   -v 声       say の声（既定: Kyoko）
#   -r 速さ     say の速さ（1分あたりの語数。既定: say の既定）
#   -e エンジン 対話の音声化のエンジン。gemini（既定）、cloud-gemini、chirp
#   -A 声       対話の解説役（A）の声（既定: gemini と cloud-gemini は Charon、chirp は ja-JP-Chirp3-HD-Charon）
#   -B 声       対話の聞き手役（B）の声（既定: gemini と cloud-gemini は Kore、chirp は ja-JP-Chirp3-HD-Kore）
#   -M モデル   Gemini の音声モデル（既定: gemini は gemini-3.8-flash-lite-tts、cloud-gemini は gemini-3.1-flash-tts-preview）
#   -P ファイル Gemini に渡す話し方の指示。「A<TAB>指示」「B<TAB>指示」の行で話し手ごとに書く（全体の文でもよい）。
#               既定: 作業ディレクトリの dialogue-prompt.txt、なければスキルの dialogue-prompt.txt
#   -p ID       対話の音声化の課金先の Google Cloud のプロジェクト（既定: 環境変数 PDF_AUDIO_PROJECT）。
#               認証は gcloud auth print-access-token のトークンを使う
#   -j 数       対話の音声化で同時に送るリクエストの数（既定: 4）
#   -t 書名     書名（既定: PDF の Title、なければファイル名）
#   -a 著者     著者（既定: PDF の Author）
#   -f          途中の結果を使わず、初めから作り直す
# 途中の結果（layout.html・crop.txt・text.txt・clean.txt・chapters/・read/・audio/）は作業ディレクトリに残す。
# 音声は、読み上げる文字（read/NNN.txt）が前の回と同じ章だけ作り直さない。辞書を足したら、もう一度実行すれば変わった章だけ作り直す。
# 対話の音声は dialogue-audio/ に置き、台本（辞書を当てたあと）とエンジン・モデル・声・話し方の指示が前の回と同じ節は作り直さない。
# 発言のない台本の節は章にしない。節ごとの発言の字数と音声の秒数（gemini は応答のトークンの数も）を dialogue-audio/usage.tsv に書き、
# 1冊の合計を出す（費用の見積もりに使う）。
# 終了コード: 0 完了 / 1 失敗 / 2 使い方の誤り / 3 文字が取れない PDF / 4 対話の台本がない節がある

dir=$(cd "$(dirname "$0")" && pwd)
text() { perl "$dir/pdf-audio-text.pl" "$@"; }

tts_url="https://texttospeech.googleapis.com/v1/text:synthesize"
# Agent Platform の generateContent（Gemini 3.8 の音声モデルは Cloud TTS では使えず、こちらで呼ぶ）。<プロジェクト> <モデル>
generate_url() {
  printf 'https://aiplatform.googleapis.com/v1/projects/%s/locations/global/publishers/google/models/%s:generateContent' "$1" "$2"
}

# 対話の1発言（Gemini は1まとまり）を音声にする。<リクエストの .json>。同じ名前の .wav を書く。
# xargs から同時に呼ぶので、このスクリプトの隠しの使い方（__tts）にしてある。トークン・課金先・エンジン・モデルは環境変数で受け取る
tts_call() {
  local req=$1 resp="${1%.json}.res" status url="$tts_url" parse=tts-audio
  if [ "$PDF_AUDIO_ENGINE" = gemini ]; then
    url=$(generate_url "$PDF_AUDIO_PROJECT" "$PDF_AUDIO_MODEL") parse=generate-audio
  fi
  status=$(curl -sS --retry 3 -X POST \
    -H "Authorization: Bearer $PDF_AUDIO_TOKEN" \
    -H "x-goog-user-project: $PDF_AUDIO_PROJECT" \
    -H "Content-Type: application/json; charset=utf-8" \
    --data-binary "@$req" -o "$resp" -w '%{http_code}' "$url") || { echo "curl に失敗しました: $req" >&2; return 1; }
  if ! text "$parse" "${req%.json}.wav" < "$resp"; then
    local nth
    nth=$(basename "$req" .json | sed 's/^0*//')
    if [ "$PDF_AUDIO_ENGINE" != chirp ]; then
      echo "（HTTP $status: ${nth}番目のまとまり）" >&2
      return 1
    fi
    echo "（HTTP $status: ${nth}番目の発言）" >&2
    if grep -q 'too long' "$resp"; then
      echo "${nth}番目の発言の文が長すぎます。台本のその発言を「。」で短く分けてください（1文60字ほどまで。数字の多い文はもっと短く）" >&2
    fi
    return 1
  fi
}
if [ "${1:-}" = "__tts" ]; then
  tts_call "$2"
  exit
fi

usage() {
  sed -n '2,/^# 終了コード/p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

out="" work="" chapter="" level=2 skip="^(表紙|目次|Contents|Table of Contents)$" voice="Kyoko" rate="" title="" author="" force=0
mode=read prepare=0 voice_a="" voice_b="" project="${PDF_AUDIO_PROJECT:-}" jobs=4
engine=gemini model="" prompt_file=""
dicts=()
while getopts "m:no:w:d:c:l:x:v:r:e:A:B:M:P:p:j:t:a:fh" opt; do
  case "$opt" in
    m) mode="$OPTARG" ;;
    n) prepare=1 ;;
    e) engine="$OPTARG" ;;
    M) model="$OPTARG" ;;
    P) prompt_file="$OPTARG" ;;
    A) voice_a="$OPTARG" ;;
    B) voice_b="$OPTARG" ;;
    p) project="$OPTARG" ;;
    j) jobs="$OPTARG" ;;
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
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo "-j には1以上の数を指定してください" >&2; exit 2; }
case "$mode" in
  read | dialogue) ;;
  *) echo "-m には read か dialogue を指定してください" >&2; exit 2 ;;
esac
case "$engine" in
  gemini) voice_a="${voice_a:-Charon}" voice_b="${voice_b:-Kore}" model="${model:-gemini-3.8-flash-lite-tts}" ;;
  # gemini-3.1-flash-tts-preview は 2027-01-30 に止まる予定（Gemini API の廃止の一覧）
  cloud-gemini) voice_a="${voice_a:-Charon}" voice_b="${voice_b:-Kore}" model="${model:-gemini-3.1-flash-tts-preview}" ;;
  chirp) voice_a="${voice_a:-ja-JP-Chirp3-HD-Charon}" voice_b="${voice_b:-ja-JP-Chirp3-HD-Kore}" ;;
  *) echo "-e には gemini・cloud-gemini・chirp のどれかを指定してください" >&2; exit 2 ;;
esac
if [ -n "$prompt_file" ] && [ ! -f "$prompt_file" ]; then
  echo "話し方の指示のファイルがありません: $prompt_file" >&2
  exit 2
fi
if [ "$mode" = dialogue ] && [ "$prepare" -eq 0 ] && [ -z "$project" ]; then
  echo "対話の音声化の課金先の Google Cloud のプロジェクトを、-p か環境変数 PDF_AUDIO_PROJECT で渡してください" >&2
  exit 2
fi

need() {
  command -v "$1" >/dev/null || { echo "$1 がありません（$2）" >&2; exit 1; }
}
need pdftotext "brew install poppler"

base="${pdf%.*}"
work="${work:-$base.audio}"
if [ "$mode" = dialogue ]; then
  out="${out:-$base.dialogue.m4b}"
else
  out="${out:-$base.m4b}"
fi
mkdir -p "$work" || exit 1
[ ${#dicts[@]} -gt 0 ] || dicts=("$dir/dict.tsv")
[ -f "$work/dict.tsv" ] && dicts+=("$work/dict.tsv")
if [ -z "$prompt_file" ]; then
  prompt_file="$dir/dialogue-prompt.txt"
  [ -f "$work/dialogue-prompt.txt" ] && prompt_file="$work/dialogue-prompt.txt"
fi

# 作り直すか: -f のとき、ファイルがないとき、PDF のほうが新しいとき
stale() {
  [ "$force" -eq 1 ] || [ ! -s "$1" ] || [ "$pdf" -nt "$1" ]
}

# 1. 文字を取り出す。ページの横に柱がある本は、柱を除いた範囲だけを取り出す
#    （柱の隣の本文の行が、柱と一緒にページの終わりに回されて、順が崩れるため）。
#    決めた範囲は crop.txt に残す。crop.txt がなければ、範囲を決める前の回の文字とみなして取り出し直す
if stale "$work/text.txt" || [ ! -f "$work/crop.txt" ]; then
  pdftotext -enc UTF-8 -bbox-layout "$pdf" "$work/layout.html" || { echo "pdftotext に失敗しました" >&2; exit 1; }
  crop=$(text crop < "$work/layout.html") || exit 1
  read -ra crop_args <<< "$crop"
  pdftotext -enc UTF-8 "${crop_args[@]}" "$pdf" "$work/text.txt" || { echo "pdftotext に失敗しました" >&2; exit 1; }
  printf '%s\n' "$crop" > "$work/crop.txt"
fi
if ! text has-text < "$work/text.txt"; then
  echo "PDF から文字が取れません（画像だけの PDF のようです）。OCR にはまだ対応していません" >&2
  exit 3
fi

need swift "Xcode の Command Line Tools"
if [ "$prepare" -eq 0 ]; then
  need ffmpeg "brew install ffmpeg"
  need ffprobe "brew install ffmpeg"
  if [ "$mode" = dialogue ]; then
    need gcloud "brew install --cask gcloud-cli"
    need curl "macOS の標準のコマンド"
  else
    need say "macOS の標準のコマンド"
  fi
fi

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
if [ "$prepare" -eq 1 ]; then
  echo "$work/chapters.tsv"
  exit 0
fi
# トークンの使用量の1行を標準エラーに出す。<「入力<TAB>出力<TAB>うち音声」のファイル>。ファイルがなければ何もしない
tokens_line() {
  [ -f "$1" ] || return 0
  awk -F'\t' '{ printf "トークン: 入力 %d、出力 %d（うち音声 %d）\n", $1, $2, $3 }' "$1" >&2
}

if [ -n "$chapter" ]; then
  n=$(printf '%03d' "$chapter")
  [ -f "$work/chapters/$n.txt" ] || { echo "章 $chapter はありません（$(wc -l < "$work/chapters.tsv" | tr -d ' ') 章）" >&2; exit 1; }
fi

# 4. 章ごとに、読む文字を作る
if [ "$mode" = read ]; then
  # 朗読: 題と本文をつなぎ、読みの辞書で置き換える
  adir="$work/audio" meta_dir="$work" rel="audio/"
  rm -rf "$work/read"
  mkdir -p "$work/read" "$adir"
  while IFS=$'\t' read -r n _; do
    {
      head -n 1 "$work/chapters/$n.txt" | sed 's/$/。/'
      tail -n +2 "$work/chapters/$n.txt" | text join
    } | text dict "${dicts[@]}" > "$work/read/$n.txt" || exit 1
  done < "$work/chapters.tsv"
else
  # 対話: 台本を確かめ、発言に読みの辞書を当てる。先頭にエンジン・モデル・声・話し方の指示を書き、変えたら作り直すようにする。
  # 1文の長さは、長い文を断る chirp のときだけ確かめる
  adir="$work/dialogue-audio" meta_dir="$work/dialogue-audio" rel=""
  missing=()
  while IFS=$'\t' read -r n _; do
    [ -z "$chapter" ] || [ "$n" = "$(printf '%03d' "$chapter")" ] || continue
    [ -f "$work/dialogue/$n.tsv" ] || missing+=("$work/dialogue/$n.tsv")
  done < "$work/chapters.tsv"
  if [ ${#missing[@]} -gt 0 ]; then
    echo "対話の台本がない節があります（${#missing[@]} 節）:" >&2
    printf '  %s\n' "${missing[@]}" >&2
    exit 4
  fi
  script_args=("${dicts[@]}")
  [ "$engine" = chirp ] || script_args=(--no-sentence-check "${dicts[@]}")
  rm -rf "$adir/speak"
  mkdir -p "$adir/speak"
  while IFS=$'\t' read -r n _; do
    # -c のときは、その節の台本だけを確かめる
    [ -z "$chapter" ] || [ "$n" = "$(printf '%03d' "$chapter")" ] || continue
    [ -f "$work/dialogue/$n.tsv" ] || continue
    {
      if [ "$engine" = chirp ]; then
        printf '# 声\tA=%s\tB=%s\n' "$voice_a" "$voice_b"
      else
        printf '# 声\t%s\t%s\tA=%s\tB=%s\n' "$engine" "$model" "$voice_a" "$voice_b"
        printf '# 指示\t%s\n' "$(tr '\n' ' ' < "$prompt_file")"
      fi
      text script "${script_args[@]}" < "$work/dialogue/$n.tsv" || { echo "台本の誤り: $work/dialogue/$n.tsv" >&2; exit 1; }
    } > "$adir/speak/$n.tsv" || exit 1
  done < "$work/chapters.tsv"
fi

# 対話の台本の発言の数
utterances() {
  grep -c $'^[AB]\t' "$adir/speak/$1.tsv"
}

# 音声化はここだけで行う（エンジンを差し替えるときはこの関数を変える）。<読む文字のファイル> <出力の .m4a>
synthesize() {
  local args=(-v "$voice" -f "$1" -o "$2" --data-format=aac)
  [ -z "$rate" ] || args+=(-r "$rate")
  say "${args[@]}"
}

# 対話の1節を音声にする。<番号> <出力の .m4a>。gemini と cloud-gemini は約3,600 バイトのまとまりごと、chirp は発言ごとに
# 音声にし、短い無音をはさんでつなぐ。gemini は、応答のトークンの使用量を合わせて出す
synthesize_dialogue() {
  local n=$1 m4a=$2 tmpd="$adir/.tmp-$1" count
  rm -rf "$tmpd"
  mkdir -p "$tmpd"
  case "$engine" in
    chirp) count=$(text tts-requests "$tmpd" "$voice_a" "$voice_b" < "$adir/speak/$n.tsv") || return 1 ;;
    cloud-gemini) count=$(text gemini-requests "$tmpd" "$model" "$voice_a" "$voice_b" "$prompt_file" < "$adir/speak/$n.tsv") || return 1 ;;
    *) count=$(text generate-requests "$tmpd" "$voice_a" "$voice_b" "$prompt_file" < "$adir/speak/$n.tsv") || return 1 ;;
  esac
  PDF_AUDIO_TOKEN=$(gcloud auth print-access-token) || { echo "gcloud の認証のトークンを取れません（gcloud auth login で入り直してください）" >&2; return 1; }
  export PDF_AUDIO_TOKEN PDF_AUDIO_PROJECT="$project" PDF_AUDIO_ENGINE="$engine" PDF_AUDIO_MODEL="$model"
  printf '%s\0' "$tmpd"/*.json | xargs -0 -n 1 -P "$jobs" "$0" __tts || return 1
  # 節のトークンの数（入力<TAB>出力<TAB>うち音声）。gemini のときだけ
  if [ "$engine" = gemini ]; then
    cat "$tmpd"/*.usage | awk -F'\t' '{ i += $1; o += $2; a += $3 } END { printf "%d\t%d\t%d\n", i, o, a }' > "$adir/$n.tokens" || return 1
  else
    rm -f "$adir/$n.tokens"
  fi
  ffmpeg -v error -y -f lavfi -i anullsrc=r=24000:cl=mono -t 0.35 -c:a pcm_s16le "$tmpd/gap.wav" < /dev/null || return 1
  text concat-list "$count" gap.wav > "$tmpd/list.txt" || return 1
  ffmpeg -v error -y -f concat -safe 0 -i "$tmpd/list.txt" -c:a aac -b:a 96k "$m4a" < /dev/null || return 1
  rm -rf "$tmpd"
}

# 5. 章ごとの音声。読む文字（対話は台本と声）が前の回と同じなら作り直さない
make_audio() {
  if [ "$mode" = dialogue ]; then
    make_dialogue_audio "$1"
  else
    make_read_audio "$1"
  fi
}

make_dialogue_audio() {
  local n=$1 tmp
  if [ "$force" -eq 0 ] && [ -s "$adir/$n.m4a" ] && cmp -s "$adir/speak/$n.tsv" "$adir/$n.key"; then
    return 0
  fi
  echo "対話を音声にしています: $n $(head -n 1 "$work/chapters/$n.txt")（$(utterances "$n") 発言）" >&2
  tmp="$adir/.tmp-$n.m4a"
  rm -f "$tmp"
  synthesize_dialogue "$n" "$tmp" || { rm -f "$tmp"; echo "対話の音声化に失敗しました: $n" >&2; return 1; }
  mv "$tmp" "$adir/$n.m4a" && cp "$adir/speak/$n.tsv" "$adir/$n.key"
}

make_read_audio() {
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

# 対話で発言のない台本の節は、音声を作らず章にしない
has_audio() {
  [ "$mode" = read ] || [ "$(utterances "$1")" -gt 0 ]
}

# 音声の長さ（ミリ秒）。<.m4a>
duration_ms() {
  ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$1" < /dev/null | awk '{printf "%d", $1 * 1000}'
}

# 使用量の1行を標準エラーに出す。<発言の字数> <ミリ秒> [後ろに足す文]。費用の見積もりに使う（Gemini の音声は1秒25トークン）
usage_line() {
  awk -v c="$1" -v ms="$2" -v tail="${3:-}" 'BEGIN {
    s = int(ms / 1000 + 0.5)
    if (s >= 3600) d = sprintf("%d 時間 %d 分", int(s / 3600), int(s % 3600 / 60))
    else if (s >= 60) d = sprintf("%d 分 %d 秒", int(s / 60), s % 60)
    else d = sprintf("%d 秒", s)
    printf "使用量: 発言 %d 字、音声 %s%s\n", c, d, tail
  }' >&2
}

if [ -n "$chapter" ]; then
  n=$(printf '%03d' "$chapter")
  has_audio "$n" || { echo "台本に発言がありません: $work/dialogue/$n.tsv" >&2; exit 1; }
  make_audio "$n" || exit 1
  if [ "$mode" = dialogue ]; then
    usage_line "$(text chars < "$adir/speak/$n.tsv")" "$(duration_ms "$adir/$n.m4a")"
    tokens_line "$adir/$n.tokens"
  fi
  echo "$adir/$n.m4a"
  exit 0
fi

: > "$meta_dir/durations.tsv"
: > "$meta_dir/concat.txt"
[ "$mode" = read ] || : > "$meta_dir/usage.tsv"
while IFS=$'\t' read -r n t; do
  has_audio "$n" || continue
  make_audio "$n" < /dev/null || exit 1
  ms=$(duration_ms "$adir/$n.m4a")
  printf '%s\t%s\n' "$t" "$ms" >> "$meta_dir/durations.tsv"
  if [ "$mode" = dialogue ]; then
    # 使用量: 節の題<TAB>発言の字数<TAB>音声の秒数
    # gemini は、後ろにトークンの数（入力<TAB>出力<TAB>うち音声）を足す
    {
      printf '%s\t%s\t%s' "$t" "$(text chars < "$adir/speak/$n.tsv")" "$(awk -v ms="$ms" 'BEGIN { printf "%.1f", ms / 1000 }')"
      [ ! -f "$adir/$n.tokens" ] || printf '\t%s' "$(cat "$adir/$n.tokens")"
      printf '\n'
    } >> "$meta_dir/usage.tsv"
  fi
  printf "file '%s%s.m4a'\n" "$rel" "$n" >> "$meta_dir/concat.txt"
done < "$work/chapters.tsv"
[ -s "$meta_dir/concat.txt" ] || { echo "音声にする節がありません" >&2; exit 1; }

# 6. 1冊1ファイルの .m4b にまとめ、章の印と書名のタグを付ける
book_title="$title"
[ "$mode" = read ] || book_title="${title}（対話）"
text ffmeta "$book_title" "$author" < "$meta_dir/durations.tsv" > "$meta_dir/metadata.txt" || exit 1
tmp_out="$meta_dir/.tmp-book.m4b"
if ! ffmpeg -v error -y -f concat -safe 0 -i "$meta_dir/concat.txt" -i "$meta_dir/metadata.txt" \
  -map 0:a -map_metadata 1 -map_chapters 1 -c copy -f ipod "$tmp_out" < /dev/null; then
  rm -f "$tmp_out"
  echo "ffmpeg に失敗しました" >&2
  exit 1
fi
mv "$tmp_out" "$out" || exit 1
if [ "$mode" = dialogue ]; then
  total=$(awk -F'\t' '{ c += $2; s += $3 } END { printf "%d %d", c, s * 1000 }' "$meta_dir/usage.tsv")
  usage_line "${total% *}" "${total#* }" "（節ごとは ${meta_dir}/usage.tsv）"
  if [ "$engine" = gemini ]; then
    awk -F'\t' 'NF >= 6 { i += $4; o += $5; a += $6 } END { printf "%d\t%d\t%d\n", i, o, a }' "$meta_dir/usage.tsv" > "$meta_dir/tokens.tsv"
    tokens_line "$meta_dir/tokens.tsv"
  fi
fi
echo "完了: ${out}（$(wc -l < "$meta_dir/concat.txt" | tr -d ' ') 章）"
