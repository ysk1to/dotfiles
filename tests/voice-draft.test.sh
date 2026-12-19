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
while [ $# -gt 0 ]; do
  [ "$1" = "-of" ] && of="$2"
  shift
done
printf '%s\n' "$FAKE_RAW" > "$of.txt"
echo "$*" > /dev/null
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
  # ffmpeg は最後の引数（出力の WAV）を書き、止められるまで待つ
  cat > "$tmp/fakebin/ffmpeg" <<'EOF'
#!/bin/bash
for last; do :; done
echo "wav" > "$last"
trap 'exit 0' TERM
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
  PATH="$tmp/fakebin:$PATH" VOICE_DRAFT_MODEL="$model" \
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
