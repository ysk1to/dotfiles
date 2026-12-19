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
# 受け取った引数を、呼ばれるごとに whisper.<n>.args に残す
n=$(find "$FAKE_DIR" -maxdepth 1 -name 'whisper.*.args' | wc -l | tr -d ' ')
printf '%s\n' "$@" > "$FAKE_DIR/whisper.$n.args"
while [ $# -gt 0 ]; do
  [ "$1" = "-of" ] && of="$2"
  [ "$1" = "-f" ] && f="$2"
  shift
done
# 区切りの WAV（seg_ で始まる）には、その名前を入れた文字起こしを返す。
# FAKE_SILENT_SEG に当たる区切りは、無音から Whisper が作る決まり文句を返す
case "$(basename "$f")" in
  ${FAKE_SILENT_SEG:-none}) printf ' %s\n' "${FAKE_SILENT_TEXT:-ご視聴ありがとうございました。}" > "$of.txt" ;;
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
  # ffmpeg は出力の WAV（.wav で終わり % を含まない引数）に「rec:<名前>」を書き、止められるまで待つ。
  # 受け取った引数を ffmpeg.args と、呼ばれた順の ffmpeg.<n>.args に残す。
  # -f concat なら、一覧の WAV の中身をつないで出力に書いてすぐ終わる。
  # -segment_list があれば、ametadata の file= に声の大きさ（FAKE_LEVELS）を書き、
  # 区切りの WAV を2つ（-segment_start_number から）書いて、閉じた区切りを一覧に足す。
  # FAKE_LEVEL_TICK=1 なら、録っている間 0.1秒ごとに声の大きさを1つ足す
  cat > "$tmp/fakebin/ffmpeg" <<'EOF'
#!/bin/bash
trap 'exit 0' TERM
n=$(find "$FAKE_DIR" -maxdepth 1 -name 'ffmpeg.*.args' | wc -l | tr -d ' ')
printf '%s\n' "$@" > "$FAKE_DIR/ffmpeg.args"
printf '%s\n' "$@" > "$FAKE_DIR/ffmpeg.$n.args"
if printf '%s\n' "$@" | grep -qx concat; then
  in=""
  prev=""
  for a in "$@"; do
    [ "$prev" = "-i" ] && in="$a"
    prev="$a"
  done
  out="${*: -1}"
  sed -n "s/^file '\(.*\)'$/\1/p" "$in" | while IFS= read -r f; do cat "$f"; done > "$out"
  exit 0
fi
list=""
levels=""
pattern=""
start=0
prev=""
for a in "$@"; do
  case "$a" in
    *file=*) levels=$(printf '%s' "$a" | sed -n 's/.*file=\([^:]*\):.*/\1/p') ;;
    *%*) pattern="$a" ;;
    *.wav) echo "rec:$(basename "$a")" > "$a" ;;
  esac
  [ "$prev" = "-segment_list" ] && list="$a"
  [ "$prev" = "-segment_start_number" ] && start="$a"
  prev="$a"
done
if [ -n "$list" ]; then
  printf '%b' "${FAKE_LEVELS:-lavfi.astats.Overall.RMS_level=-inf\nlavfi.astats.Overall.RMS_level=-5.0\n}" > "$levels"
  for k in 0 1; do
    # shellcheck disable=SC2059
    f=$(printf "$pattern" $((start + k)))
    echo "wav" > "$f"
    basename "$f" >> "$list"
    sleep 0.3
  done
fi
while :; do
  sleep 0.1
  if [ "${FAKE_LEVEL_TICK:-0}" = 1 ] && [ -n "$levels" ]; then
    echo "lavfi.astats.Overall.RMS_level=-40.0" >> "$levels"
  fi
done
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
    VOICE_DRAFT_LLM_KEY_ITEM="test-item" VOICE_DRAFT_VAD_MODEL="${TEST_VAD:-$tmp/no-vad.bin}" \
    "$bin/voice-draft" "$@" 2>&1
}

# 端末（pty）の中で voice-draft を動かす。キーはパイプでなく端末から届く。
# 1つ目の引数はキーを送る関数。送り終えても、終わるまで端末の入力を開けておく
run_tty() {
  local keys="$1"
  shift
  { "$keys"; sleep 3; } | PATH="$tmp/fakebin:$PATH" VOICE_DRAFT_MODEL="$model" VOICE_DRAFT_LIVE="${TEST_LIVE:-0}" \
    VOICE_DRAFT_LLM_URL="http://llm.example:8080" VOICE_DRAFT_LLM_MODEL="test-model" \
    VOICE_DRAFT_LLM_KEY_ITEM="test-item" VOICE_DRAFT_VAD_MODEL="$tmp/no-vad.bin" \
    script -q /dev/null "$bin/voice-draft" "$@" 2>&1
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

# メーター: 無音の多い録音の中で、無音は ▁、それより大きい話し声は高く出す。
# 本人のマイクのように無音が -33dB ほどあっても、無音を基準にして話し声との差を出す
setup
levels=""
for _ in $(seq 25); do levels="${levels}lavfi.astats.Overall.RMS_level=-33.0\n"; done
for _ in $(seq 5); do levels="${levels}lavfi.astats.Overall.RMS_level=-15.0\n"; done
out=$({ sleep 1; printf '\n'; } | TEST_LIVE=1 FAKE_LEVELS="$levels" run "$tmp/out")
assert_eq "メーターは無音を ▁、話し声を高い棒で出す" yes \
  "$(grep -q '録音中 0:0[0-9] ▁▁▁▁▁[▆▇█][▆▇█][▆▇█][▆▇█][▆▇█]' <<< "$out" && echo yes || echo no)"

# 一時停止: スペースで止め、もう一度押すと再開する。部分の WAV をつないで1つの原稿にする
setup
{ sleep 1; printf ' '; sleep 1; printf ' '; sleep 1; printf '\n'; } | run --keep-wav "$tmp/out" > /dev/null
md=$(only_md)
assert_eq "一時停止を挟むと、録音を2回に分けて録る" 2 \
  "$(grep -L -x concat "$tmp"/ffmpeg.*.args | wc -l | tr -d ' ')"
assert_eq "部分の WAV をつないで全体の WAV にする" 2 \
  "$(grep -c '^rec:' "${md%.md}.wav" 2> /dev/null; true)"
assert_eq "つないだ部分の WAV はそれぞれ別のもの" 2 \
  "$(sort -u "${md%.md}.wav" 2> /dev/null | wc -l | tr -d ' ')"
assert_eq "一時停止を挟んでも原稿は1つ" 1 "$(find "$tmp/out" -name '*.md' | wc -l | tr -d ' ')"
assert_eq "一時停止を挟んだ録音から原稿を作る" '今日はブログの原稿を書きます。' "$(cat "$md" 2>/dev/null)"

# 一時停止の間は「一時停止中」と出し、経過には録っている時間だけを数える。
# 区切りの文字起こしは、再開のあとも続けて出す
setup
out=$({ sleep 1; printf ' '; sleep 2.5; printf ' '; sleep 1; printf '\n'; } | TEST_LIVE=1 FAKE_LEVEL_TICK=1 run "$tmp/out")
assert_eq "一時停止の間は「一時停止中」と出す" yes "$(grep -q '一時停止中' <<< "$out" && echo yes || echo no)"
last=$(tr '\r' '\n' <<< "$out" | sed -n 's/.*録音中 \([0-9]*:[0-9][0-9]\).*/\1/p' | tail -n 1)
assert_eq "止めている間の時間は経過に入らない（最後の経過 ${last}）" yes \
  "$(grep -qE '^0:0[0-2]$' <<< "$last" && echo yes || echo no)"
assert_eq "再開のあとの区切りも文字にして出す" yes \
  "$(grep -c '区切り:seg_' <<< "$out" | awk '{ print ($1 >= 4) ? "yes" : "no" }')"

# 端末でも、スペースで一時停止・再開し、Enter で終わる（パイプでなく pty から打つ）
pause_keys() { sleep 1; printf ' '; sleep 1; printf ' '; sleep 1; printf '\r'; }
setup
out=$(run_tty pause_keys --keep-wav "$tmp/out")
md=$(only_md)
assert_eq "端末でスペースを押すと一時停止する" yes "$(grep -q '一時停止しています' <<< "$out" && echo yes || echo no)"
assert_eq "端末でもう一度スペースを押すと再開する" yes "$(grep -q '再開しました' <<< "$out" && echo yes || echo no)"
assert_eq "端末で一時停止を挟むと、録音を2回に分けて録る" 2 \
  "$(grep -L -x concat "$tmp"/ffmpeg.*.args 2> /dev/null | wc -l | tr -d ' ')"
assert_eq "端末で Enter を押すと終わって原稿を保存する" '今日はブログの原稿を書きます。' "$(cat "$md" 2>/dev/null)"

# 日本語入力がオンだと、スペースキーは全角スペース（U+3000）を送る。これでも一時停止・再開する
pause_keys_fullwidth() { sleep 1; printf '\xe3\x80\x80'; sleep 1; printf '\xe3\x80\x80'; sleep 1; printf '\r'; }
setup
out=$(run_tty pause_keys_fullwidth --keep-wav "$tmp/out")
assert_eq "端末で全角スペースを押すと一時停止する" yes "$(grep -q '一時停止しています' <<< "$out" && echo yes || echo no)"
assert_eq "端末でもう一度全角スペースを押すと再開する" yes "$(grep -q '再開しました' <<< "$out" && echo yes || echo no)"

# 端末の録音中の表示でも、一時停止の間は「一時停止中」と出す
pause_keys_live() { sleep 1; printf ' '; sleep 1.5; printf '\r'; }
setup
out=$(TEST_LIVE=1 run_tty pause_keys_live "$tmp/out")
assert_eq "端末の録音中の表示で「一時停止中」と出す" yes "$(grep -q '一時停止中' <<< "$out" && echo yes || echo no)"

# 無音から Whisper が作る決まり文句（「ご視聴ありがとうございました」など）は、録音中の表示に出さない
setup
out=$({ sleep 1.5; printf '\n'; } | TEST_LIVE=1 FAKE_SILENT_SEG=seg_0001.wav run "$tmp/out")
assert_eq "ほぼ無音の区切りの決まり文句は録音中の表示に出さない" no \
  "$(grep -q 'ご視聴' <<< "$out" && echo yes || echo no)"
assert_eq "話した区切りは録音中の表示に出す" yes "$(grep -q '区切り:seg_0000.wav' <<< "$out" && echo yes || echo no)"

# 雑音から作られやすい「ありがとうございました」だけの区切りも、録音中の表示には出さない
setup
out=$({ sleep 1.5; printf '\n'; } | TEST_LIVE=1 FAKE_SILENT_SEG=seg_0001.wav FAKE_SILENT_TEXT='ありがとうございました' run "$tmp/out")
assert_eq "「ありがとうございました」だけの区切りは録音中の表示に出さない" no \
  "$(grep -q 'ありがとう' <<< "$out" && echo yes || echo no)"

# 全体の文字起こしでは、本人が言ったかもしれないので「ありがとうございました」だけの行は残す
setup
FAKE_RAW=$(printf '%s\n' '今日はブログの原稿を書きます。' 'ありがとうございました。')
FAKE_CURL_MODE=fail
run --input "$wav" "$tmp/out" > /dev/null
md=$(only_md)
assert_eq "全体の文字起こしでは「ありがとうございました」だけの行を残す" "$FAKE_RAW" "$(cat "${md%.md}.raw.txt" 2>/dev/null)"

# 全体の文字起こしでも、決まり文句だけの行は捨てる。話した行の中にある決まり文句は残す
setup
FAKE_RAW=$(printf '%s\n' '今日はブログの原稿を書きます。' 'ご視聴ありがとうございました。' 'ご視聴ありがとうございましたっていう文字が出ます' 'ご視聴ありがとうございました。ご視聴ありがとうございました' 'チャンネル登録お願いします')
FAKE_CURL_MODE=fail
run --input "$wav" "$tmp/out" > /dev/null
md=$(only_md)
assert_eq "全体の文字起こしから決まり文句だけの行を捨てる" \
  "$(printf '%s\n' '今日はブログの原稿を書きます。' 'ご視聴ありがとうございましたっていう文字が出ます')" \
  "$(cat "${md%.md}.raw.txt" 2>/dev/null)"

# 決まり文句を捨てて何も残らない（声が入っていない）ときは、空の原稿を作らずに止める
setup
FAKE_RAW='ご視聴ありがとうございました。'
out=$(run --input "$wav" "$tmp/out")
status=$?
assert_eq "声が入っていないときは失敗で終わる" 1 "$status"
assert_eq "声が入っていないことを表示する" yes "$(grep -q '声が入っていません' <<< "$out" && echo yes || echo no)"
assert_eq "声が入っていないときは何も保存しない" 0 "$(find "$tmp/out" -type f | wc -l | tr -d ' ')"

# VAD のモデルがあれば、whisper-cli に --vad で渡す（全体も区切りも）。なければ渡さずに進む
setup
: > "$tmp/vad.bin"
{ sleep 1.5; printf '\n'; } | TEST_LIVE=1 TEST_VAD="$tmp/vad.bin" run "$tmp/out" > /dev/null
assert_eq "VAD のモデルがあれば、全体の文字起こしで --vad を使う" yes \
  "$(grep -l -x -- '-otxt' "$tmp"/whisper.*.args | xargs grep -L 'seg_' | xargs grep -l -x -- '--vad' > /dev/null 2>&1 && echo yes || echo no)"
assert_eq "VAD のモデルを -vm で渡す" yes \
  "$(cat "$tmp"/whisper.*.args | grep -A1 -x -- '-vm' | grep -qx "$tmp/vad.bin" && echo yes || echo no)"
assert_eq "VAD のモデルがあれば、区切りの文字起こしでも --vad を使う" yes \
  "$(grep -l 'seg_0000.wav' "$tmp"/whisper.*.args | xargs grep -l -x -- '--vad' > /dev/null 2>&1 && echo yes || echo no)"
setup
out=$(run --input "$wav" "$tmp/out")
assert_eq "VAD のモデルがなければ --vad を渡さない" no \
  "$(cat "$tmp"/whisper.*.args | grep -qx -- '--vad' && echo yes || echo no)"
assert_eq "VAD のモデルがなくても原稿を保存する" '今日はブログの原稿を書きます。' "$(cat "$(only_md)" 2>/dev/null)"

# --continue: 指定した原稿の末尾に、空行を挟んで足す。生の文字起こしも .raw.txt に足す
setup
printf '前の原稿です。\n' > "$tmp/out/a.md"
printf '前の文字起こしです\n' > "$tmp/out/a.raw.txt"
out=$(run --continue "$tmp/out/a.md" --input "$wav")
assert_eq "--continue で指定した原稿の末尾に足す" "$(printf '前の原稿です。\n\n今日はブログの原稿を書きます。')" \
  "$(cat "$tmp/out/a.md")"
assert_eq "--continue で .raw.txt の末尾にも足す" "$(printf '前の文字起こしです\n\n%s' "$raw")" \
  "$(cat "$tmp/out/a.raw.txt")"
assert_eq "--continue では新しい原稿を作らない" 1 "$(find "$tmp/out" -name '*.md' | wc -l | tr -d ' ')"
assert_eq "--continue で足した原稿を表示する" yes "$(grep -qF "$tmp/out/a.md" <<< "$out" && echo yes || echo no)"

# --continue でファイルを省くと、保存先のいちばん新しい原稿に足す
setup
printf '古い原稿です。\n' > "$tmp/out/old.md"
printf '新しい原稿です。\n' > "$tmp/out/new.md"
touch -t 202601010000 "$tmp/out/old.md"
touch -t 202601020000 "$tmp/out/new.md"
run --continue --input "$wav" "$tmp/out" > /dev/null
assert_eq "ファイルを省くと、いちばん新しい原稿に足す" "$(printf '新しい原稿です。\n\n今日はブログの原稿を書きます。')" \
  "$(cat "$tmp/out/new.md")"
assert_eq "ほかの原稿には足さない" '古い原稿です。' "$(cat "$tmp/out/old.md")"
assert_eq "ファイルを省いたときも .raw.txt に足す" "$(printf '\n%s' "$raw")" "$(cat "$tmp/out/new.raw.txt" 2>/dev/null)"

# --continue で足す原稿がなければ、録音も保存もせずに止める
setup
out=$(run --continue --input "$wav" "$tmp/out")
status=$?
assert_eq "--continue で原稿がなければ失敗で終わる" 1 "$status"
assert_eq "--continue で原稿がないことを表示する" yes "$(grep -q '原稿がありません' <<< "$out" && echo yes || echo no)"
assert_eq "--continue で原稿がなければ何も保存しない" 0 "$(find "$tmp/out" -type f | wc -l | tr -d ' ')"
setup
out=$(run --continue "$tmp/out/none.md" --input "$wav")
assert_eq "--continue で指定した原稿がなければ失敗で終わる" 1 "$?"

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
