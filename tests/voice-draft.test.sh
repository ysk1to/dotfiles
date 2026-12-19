#!/bin/bash
# bin/voice-draft と bin/voice-draft-check のテスト。実行: tests/voice-draft.test.sh
# 録音（ffmpeg）・文字起こし（whisper-cli）・LLM の呼び出し（curl）・Keychain（security）は、
# PATH の先頭に置いた偽物に差し替える。本物のマイク・whisper・LLM は使わない

cd "$(dirname "$0")/.." || exit 1
bin="$PWD/bin"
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

# 整えた文章（2つ目）が、文字起こし（1つ目）の部分列なら ok、そうでなければ ng
check() {
  if "$bin/voice-draft-check" <(printf '%s' "$1") <(printf '%s' "$2") 2>/dev/null; then echo ok; else echo ng; fi
}

# -- 部分列の確かめ（voice-draft-check） --------------------------------------
raw='えー、今日はあの、ブログの、ブログの原稿を書きます。'
assert_eq "つなぎ言葉と言い直しを消しただけなら通す" ok \
  "$(check "$raw" '今日はブログの原稿を書きます。')"
assert_eq "句読点・空白・改行の足し引きは通す" ok \
  "$(check "$raw" "えー 今日は、あの ブログのブログの原稿を、書きます！
")"
assert_eq "何も消さないものは通す" ok "$(check "$raw" "$raw")"
assert_eq "言い換えは落とす" ng "$(check "$raw" '本日はブログの原稿を書きます。')"
assert_eq "並べ替えは落とす" ng "$(check "$raw" 'ブログの原稿を今日は書きます。')"
assert_eq "文字の追加は落とす" ng "$(check "$raw" '今日はブログの原稿を早く書きます。')"
assert_eq "空の文章は落とす" ng "$(check "$raw" '。')"

# -- voice-draft の流れ -------------------------------------------------------
# 偽物のコマンドを置く。whisper-cli は -of で渡された名前に .txt を書く。
# curl は FAKE_CURL_MODE で振る舞いを変え、受け取った引数を curl.args に残す
setup() {
  tmp=$(mktemp -d "$tmp_root/XXXXXX")
  mkdir "$tmp/fakebin" "$tmp/out"
  model="$tmp/model.bin"
  : > "$model"
  cat > "$tmp/fakebin/whisper-cli" <<'EOF'
#!/bin/bash
of=""
f=""
while [ $# -gt 0 ]; do
  [ "$1" = "-of" ] && of="$2"
  [ "$1" = "-f" ] && f="$2"
  shift
done
# 区切りの WAV（seg_ で始まる）には、その名前を入れた文字起こしを返す
case "$(basename "$f")" in
  seg_*) printf ' 区切り:%s\n' "$(basename "$f")" > "$of.txt" ;;
  *) printf '%s\n' "$FAKE_RAW" > "$of.txt" ;;
esac
EOF
  cat > "$tmp/fakebin/curl" <<'EOF'
#!/bin/bash
printf '%s\n' "$@" > "$FAKE_DIR/curl.args"
case "$FAKE_CURL_MODE" in
  fail) exit 7 ;;
  *) jq -n --arg t "$FAKE_CLEAN" '{content: [{type: "thinking", thinking: "x"}, {type: "text", text: $t}]}' ;;
esac
EOF
  cat > "$tmp/fakebin/security" <<'EOF'
#!/bin/bash
echo "test-key"
EOF
  # ffmpeg は出力の WAV（.wav で終わり % を含まない引数）を書き、止められるまで待つ。
  # 受け取った引数を ffmpeg.args に残す。-segment_list があれば、そのフォルダに
  # 声の大きさ（levels.txt）と区切りの WAV を書き、閉じた区切りを一覧に足す
  cat > "$tmp/fakebin/ffmpeg" <<'EOF'
#!/bin/bash
trap 'exit 0' TERM
printf '%s\n' "$@" > "$FAKE_DIR/ffmpeg.args"
list=""
prev=""
for a in "$@"; do
  case "$a" in
    *%*) ;;
    *.wav) echo "wav" > "$a" ;;
  esac
  [ "$prev" = "-segment_list" ] && list="$a"
  prev="$a"
done
if [ -n "$list" ]; then
  dir=$(dirname "$list")
  printf 'frame:0 pts:0 pts_time:0\nlavfi.astats.Overall.RMS_level=-inf\nframe:1 pts:1600 pts_time:0.1\nlavfi.astats.Overall.RMS_level=-5.0\n' > "$dir/levels.txt"
  echo "wav" > "$dir/seg_0000.wav"
  echo "seg_0000.wav" >> "$list"
  sleep 0.3
  echo "wav" > "$dir/seg_0001.wav"
  echo "seg_0001.wav" >> "$list"
fi
while :; do sleep 0.1; done
EOF
  chmod +x "$tmp/fakebin/"*
  wav="$tmp/in.wav"
  echo "wav" > "$wav"
  export FAKE_DIR="$tmp"
  export FAKE_RAW="$raw"
  export FAKE_CLEAN='今日はブログの原稿を書きます。'
  export FAKE_CURL_MODE=ok
}

run() {
  PATH="$tmp/fakebin:$PATH" VOICE_DRAFT_MODEL="$model" VOICE_DRAFT_LIVE="${TEST_LIVE:-}" \
    VOICE_DRAFT_LLM_URL="http://llm.example:8080" VOICE_DRAFT_LLM_MODEL="test-model" \
    VOICE_DRAFT_LLM_KEY_ITEM="test-item" "$bin/voice-draft" "$@" 2>&1
}

only_md() { find "$tmp/out" -name '*.md' | head -1; }

# 整えた文章が部分列なら、それを保存し、生の文字起こしを .raw.txt で横に残す
setup
out=$(run --input "$wav" "$tmp/out")
md=$(only_md)
assert_eq "整えた文章を .md に保存する" '今日はブログの原稿を書きます。' "$(cat "$md" 2>/dev/null)"
assert_eq "生の文字起こしを .raw.txt で横に残す" "$raw" "$(cat "${md%.md}.raw.txt" 2>/dev/null)"
assert_eq "ファイル名は YYYY-MM-DD-HHMM.md" yes \
  "$(basename "$md" | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{4}\.md$' && echo yes || echo no)"
assert_eq "保存した場所を表示する" yes "$(grep -qF "$md" <<< "$out" && echo yes || echo no)"
assert_eq "LLM に Anthropic 互換の /v1/messages で頼む" yes \
  "$(grep -qx 'http://llm.example:8080/v1/messages' "$tmp/curl.args" && echo yes || echo no)"
assert_eq "Keychain の鍵を x-api-key で渡す" yes \
  "$(grep -qx 'x-api-key: test-key' "$tmp/curl.args" && echo yes || echo no)"
assert_eq "--input で渡した WAV は消さない" yes "$([ -f "$wav" ] && echo yes || echo no)"

# LLM機につながらないときは、文字起こしをそのまま保存する
setup
FAKE_CURL_MODE=fail
out=$(run --input "$wav" "$tmp/out")
md=$(only_md)
assert_eq "LLM につながらないときは文字起こしをそのまま保存する" "$raw" "$(cat "$md" 2>/dev/null)"
assert_eq "LLM につながらないことを表示する" yes "$(grep -q 'LLM' <<< "$out" && echo yes || echo no)"

# 整えた文章が部分列でないときは、捨てて文字起こしをそのまま保存する
setup
FAKE_CLEAN='本日はブログの原稿を書きます。'
out=$(run --input "$wav" "$tmp/out")
md=$(only_md)
assert_eq "部分列でないときは文字起こしをそのまま保存する" "$raw" "$(cat "$md" 2>/dev/null)"
assert_eq "部分列でないことを表示する" yes "$(grep -q '部分列' <<< "$out" && echo yes || echo no)"

# LLM の URL を渡していないときは、LLM を呼ばずに文字起こしをそのまま保存する
setup
out=$(PATH="$tmp/fakebin:$PATH" VOICE_DRAFT_MODEL="$model" VOICE_DRAFT_LLM_URL= \
  "$bin/voice-draft" --input "$wav" "$tmp/out" 2>&1)
md=$(only_md)
assert_eq "LLM の URL がなければ文字起こしをそのまま保存する" "$raw" "$(cat "$md" 2>/dev/null)"
assert_eq "LLM の URL がなければ curl を呼ばない" no "$([ -f "$tmp/curl.args" ] && echo yes || echo no)"

# 保存先は、引数がなければ VOICE_DRAFT_DIR、それもなければカレントディレクトリ
setup
mkdir "$tmp/envdir" "$tmp/cwd"
(cd "$tmp/envdir" && VOICE_DRAFT_DIR="$tmp/out" run --input "$wav" > /dev/null)
assert_eq "引数がなければ VOICE_DRAFT_DIR に保存する" 1 "$(find "$tmp/out" -name '*.md' | wc -l | tr -d ' ')"
(cd "$tmp/cwd" && VOICE_DRAFT_DIR= run --input "$wav" > /dev/null)
assert_eq "どちらもなければカレントディレクトリに保存する" 1 "$(find "$tmp/cwd" -name '*.md' | wc -l | tr -d ' ')"

# 同じ分に2回保存しても、前のファイルを上書きしない
setup
run --input "$wav" "$tmp/out" > /dev/null
run --input "$wav" "$tmp/out" > /dev/null
assert_eq "同じ分の2回目は別の名前で保存する" 2 "$(find "$tmp/out" -name '*.md' | wc -l | tr -d ' ')"

# 録音: Enter で止め、録音の WAV は既定で消す。--keep-wav で残す。
# 偽の ffmpeg が動き出してから Enter を送る
setup
{ sleep 1; printf '\n'; } | run "$tmp/out" > /dev/null
assert_eq "録音から保存まで通す" '今日はブログの原稿を書きます。' "$(cat "$(only_md)" 2>/dev/null)"
assert_eq "録音の WAV は既定で消す" 0 "$(find "$tmp/out" -name '*.wav' | wc -l | tr -d ' ')"
setup
{ sleep 1; printf '\n'; } | run --keep-wav "$tmp/out" > /dev/null
md=$(only_md)
assert_eq "--keep-wav で録音の WAV を .md の横に残す" yes "$([ -f "${md%.md}.wav" ] && echo yes || echo no)"

# 録音中の表示: 経過の時間・声の大きさ・区切りごとの文字起こし。
# テストの出力は端末ではないので、VOICE_DRAFT_LIVE=1 で表示を出させる
setup
out=$({ sleep 1.5; printf '\n'; } | TEST_LIVE=1 run "$tmp/out")
assert_eq "録音中は経過の時間を出す" yes "$(grep -q '録音中 0:0[0-9]' <<< "$out" && echo yes || echo no)"
assert_eq "経過の行は同じ行を書き換える" yes "$(grep -q $'\r\033\\[K録音中' <<< "$out" && echo yes || echo no)"
assert_eq "声の大きさのメーターを出す（無音は ▁、大きい声は █）" yes \
  "$(grep -q '録音中 0:0[0-9] .*▁.*█' <<< "$out" && echo yes || echo no)"
assert_eq "区切りの WAV が閉じるごとに文字起こしを足す" yes \
  "$(grep -q '区切り:seg_0000.wav' <<< "$out" && grep -q '区切り:seg_0001.wav' <<< "$out" && echo yes || echo no)"
assert_eq "区切りの文字起こしは順に出す" yes \
  "$([ "$(grep -n '区切り:seg_0000' <<< "$out" | cut -d: -f1)" -lt "$(grep -n '区切り:seg_0001' <<< "$out" | cut -d: -f1)" ] && echo yes || echo no)"
assert_eq "マイクを開く ffmpeg は1つで、区切りの WAV も書く" yes \
  "$(grep -qx -- '-segment_list' "$tmp/ffmpeg.args" && grep -qx 'segment' "$tmp/ffmpeg.args" && echo yes || echo no)"
assert_eq "区切りの長さの既定は10秒" yes "$(grep -A1 -x -- '-segment_time' "$tmp/ffmpeg.args" | grep -qx 10 && echo yes || echo no)"
md=$(only_md)
assert_eq "止めたあとは全体の WAV から原稿を作る" '今日はブログの原稿を書きます。' "$(cat "$md" 2>/dev/null)"
assert_eq "区切りの文字起こしは原稿に使わない" "$raw" "$(cat "${md%.md}.raw.txt" 2>/dev/null)"

# 区切りの長さは VOICE_DRAFT_SEGMENT_SEC で変える
setup
{ sleep 0.5; printf '\n'; } | TEST_LIVE=1 VOICE_DRAFT_SEGMENT_SEC=5 run "$tmp/out" > /dev/null
assert_eq "VOICE_DRAFT_SEGMENT_SEC で区切りの長さを変える" yes \
  "$(grep -A1 -x -- '-segment_time' "$tmp/ffmpeg.args" | grep -qx 5 && echo yes || echo no)"

# 端末でないとき（既定）と --input のときは、書き換えの表示を出さない
setup
out=$({ sleep 1; printf '\n'; } | run "$tmp/out")
assert_eq "端末でないときは経過の行を出さない" no "$(grep -q '録音中 ' <<< "$out" && echo yes || echo no)"
assert_eq "端末でないときは行を書き換えない" no "$(grep -q $'\033\\[K' <<< "$out" && echo yes || echo no)"
assert_eq "端末でないときは区切りの WAV を書かない" no "$(grep -qx -- '-segment_list' "$tmp/ffmpeg.args" && echo yes || echo no)"
setup
out=$(TEST_LIVE=1 run --input "$wav" "$tmp/out")
assert_eq "--input のときは経過の行を出さない" no "$(grep -q '録音中 ' <<< "$out" && echo yes || echo no)"
assert_eq "--input のときは ffmpeg を呼ばない" no "$([ -f "$tmp/ffmpeg.args" ] && echo yes || echo no)"

# モデルがなければ、取得の手順を表示して止める
setup
rm "$model"
out=$(run --input "$wav" "$tmp/out")
status=$?
assert_eq "モデルがなければ失敗で終わる" 1 "$status"
assert_eq "モデルがなければ取得の手順を表示する" yes "$(grep -q 'ggml-large-v3-turbo.bin' <<< "$out" && echo yes || echo no)"
assert_eq "モデルがなければ何も保存しない" 0 "$(find "$tmp/out" -type f | wc -l | tr -d ' ')"

echo ""
if [ "$failures" -eq 0 ]; then
  echo "All tests passed"
else
  echo "$failures test(s) failed"
  exit 1
fi
