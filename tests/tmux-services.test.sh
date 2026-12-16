#!/bin/bash
# bin/tmux-services のテスト。実行: tests/tmux-services.test.sh
# curl と security は偽物に差し替え、呼ばれたかを記録する。

cd "$(dirname "$0")/.." || exit 1
bin="$PWD/bin"
failures=0
export TZ=Asia/Tokyo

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

# 偽の security は、healthchecks-api-keys なら FAKE_KEYS、uptimerobot-api-key なら FAKE_UR_KEY を出す（空なら失敗で終わる）。
# 偽の curl は、標準入力で受け取ったキー（Healthchecks.io はヘッダー、UptimeRobot は本文）を記録し、$tmp/response-<キー> を出す（なければ失敗で終わる）。
# FAKE_DELAY（秒）があれば、出す前にその分だけ待つ
setup() {
  tmp=$(mktemp -d "$tmp_root/XXXXXX")
  export XDG_CACHE_HOME="$tmp" FAKE_LOG="$tmp/fake.log" FAKE_DIR="$tmp" FAKE_KEYS='key1' FAKE_UR_KEY='' FAKE_DELAY=0 \
    CLAUDE_AUTO_DEV_CONFIG_DIR="$tmp/config"
  cache="$tmp/tmux-services.json"
  cat > "$tmp/security" <<'EOF'
#!/bin/bash
echo "security $*" >> "$FAKE_LOG"
case "$*" in
  *uptimerobot-api-key*) keys=$FAKE_UR_KEY ;;
  *) keys=$FAKE_KEYS ;;
esac
[ -n "$keys" ] || exit 44
echo "$keys"
EOF
  cat > "$tmp/curl" <<'EOF'
#!/bin/bash
input=$(cat)
key=$(printf '%s\n' "$input" | sed -n -e 's/^X-Api-Key: //p' -e 's/^api_key=\([^&]*\)&.*/\1/p')
echo "curl $key ${*: -1}" >> "$FAKE_LOG"
sleep "$FAKE_DELAY"
[ -f "$FAKE_DIR/response-$key" ] || { echo "curl: (22) error" >&2; exit 22; }
cat "$FAKE_DIR/response-$key"
EOF
  chmod +x "$tmp/security" "$tmp/curl"
  export TMUX_SERVICES_SECURITY="$tmp/security" TMUX_SERVICES_CURL="$tmp/curl"
}
calls() { if [ -f "$FAKE_LOG" ]; then grep -c '^curl ' "$FAKE_LOG"; else echo 0; fi; }
# チェック1つ分。引数の jq の式で項目を上書きする（例: check '.status = "down"'）
check() {
  jq -cn "{name: \"my-app daily\", slug: \"my-app-daily\", status: \"up\", started: false,
    last_ping: \"2026-12-04T00:34:52+00:00\", n_pings: 3} | ${1:-.}"
}
# API の返す形（{checks: [...]}）をキーごとに置く。使い方: respond <キー> <チェックの JSON>...
respond() { local key=$1; shift; local IFS=,; echo "{\"checks\":[$*]}" > "$tmp/response-$key"; }
# UptimeRobot のモニター1つ分。API の返す形で、引数の jq の式で項目を上書きする（例: monitor '.status = 9'）
monitor() {
  jq -cn "{id: 1, friendly_name: \"keibai-archive.com\", url: \"https://keibai-archive.com\", type: 1, status: 2} | ${1:-.}"
}
# UptimeRobot の API の返す形（{stat: "ok", monitors: [...]}）を置く。使い方: respond_ur <キー> <モニターの JSON>...
respond_ur() { local key=$1; shift; local IFS=,; echo "{\"stat\":\"ok\",\"monitors\":[$*]}" > "$tmp/response-$key"; }
# キャッシュに入れる形のモニター（monitor の出力から作る）
cached_monitor() { monitor "$1" | jq -c '{source: "uptimerobot", name: .friendly_name, url, status}'; }
# キャッシュを直接置く（取り直さないよう新しいままにする）
cached() { local IFS=,; echo "[$*]" > "$cache"; }
show() { "$bin/tmux-services"; }
wait_cache() { for _ in $(seq 25); do [ -s "$cache" ] && return; sleep 0.2; done; }

# ---- 表示 ----
setup
cached "$(check)" "$(check '.name = "foo nightly"')"
assert_eq "すべて up なら 🌐 ✓" "🌐 ✓" "$(show)"

setup
cached "$(check)" "$(check '.name = "foo" | .status = "new"')" "$(check '.name = "bar" | .status = "paused"')"
assert_eq "new と paused は数えない" "🌐 ✓" "$(show)"

setup
cached "$(check '.status = "grace"')"
assert_eq "grace は ⏰ と略称（チェック名の最初の語の先頭3文字）" "🌐 ⏰ my-" "$(show)"

setup
cached "$(check '.status = "down"')"
assert_eq "down は 🔴 と略称" "🌐 🔴 my-" "$(show)"

setup
cached "$(check '.name = "aaa x" | .status = "grace"')" "$(check '.name = "bbb y" | .status = "down"')" "$(check '.name = "ccc z"')" \
  "$(check '.name = "ddd w" | .status = "down"')"
assert_eq "複数あれば、down を先に並べる" "🌐 🔴 bbb  🔴 ddd  ⏰ aaa" "$(show)"

setup
cached "$(check '.name = "sumai-hojokin daily" | .status = "down"')" "$(check '.name = "sumai-hojokin weekly" | .status = "down"')"
assert_eq "同じ印と同じ略称の組は1つにまとめる" "🌐 🔴 sum" "$(show)"

setup
cached "$(check '.name = "sumai-hojokin daily" | .status = "down"')" "$(check '.name = "sumai-hojokin weekly" | .status = "grace"')" \
  "$(check '.name = "aaa x" | .status = "down"')" "$(check '.name = "sumai-hojokin monthly" | .status = "down"')"
assert_eq "印か略称が違えば別に出し、まとめても並びは変えない" "🌐 🔴 sum  🔴 aaa  ⏰ sum" "$(show)"

setup
mkdir -p "$CLAUDE_AUTO_DEV_CONFIG_DIR"
printf 'keibai-archive kbi\nmy-app app\n' > "$CLAUDE_AUTO_DEV_CONFIG_DIR/labels"
cached "$(check '.name = "keibai-archive daily" | .status = "down"')" "$(check '.name = "akiya-archive daily" | .status = "grace"')"
assert_eq "略称は labels から読み、なければ先頭3文字" "🌐 🔴 kbi  ⏰ aki" "$(show)"

setup
cached
assert_eq "チェックが1つもなければ 🌐 ✓" "🌐 ✓" "$(show)"

setup
FAKE_DELAY=2
export FAKE_DELAY
respond key1 "$(check)"
assert_eq "キャッシュがなければ、取り直している間は 🌐 …" "🌐 …" "$(show)"
wait_cache
assert_eq "取り直したら状態を出す" "🌐 ✓" "$(show)"

# ---- 表示（UptimeRobot のモニター） ----
setup
cached "$(check)" "$(cached_monitor)"
assert_eq "モニターがすべて up なら 🌐 ✓" "🌐 ✓" "$(show)"

setup
cached "$(cached_monitor '.status = 0')" "$(cached_monitor '.status = 1')"
assert_eq "paused（0）とまだ確かめていない（1）は数えない" "🌐 ✓" "$(show)"

setup
cached "$(cached_monitor '.status = 9')"
assert_eq "落ちた（9）は 🚫 と略称（最初の . より前の先頭3文字）" "🌐 🚫 kei" "$(show)"

setup
cached "$(cached_monitor '.status = 8')"
assert_eq "落ちていそう（8）も 🚫" "🌐 🚫 kei" "$(show)"

setup
cached "$(check '.name = "aaa x" | .status = "grace"')" "$(check '.name = "bbb y" | .status = "down"')" \
  "$(cached_monitor '.friendly_name = "akiya-shirabetai.com" | .status = 9')"
assert_eq "並びは 🚫 → 🔴 → ⏰" "🌐 🚫 aki  🔴 bbb  ⏰ aaa" "$(show)"

setup
mkdir -p "$CLAUDE_AUTO_DEV_CONFIG_DIR"
printf 'keibai-archive kbi\n' > "$CLAUDE_AUTO_DEV_CONFIG_DIR/labels"
cached "$(cached_monitor '.status = 9')" "$(cached_monitor '.friendly_name = "akiya-shirabetai.com" | .status = 9')"
assert_eq "モニターの略称は、最初の語の最初の . より前を labels で引き、なければ先頭3文字" "🌐 🚫 kbi  🚫 aki" "$(show)"

# tmux は幅が狭い（East Asian Width が W でない）絵文字を1桁と数え、iTerm2 は2桁で描くので、後ろの文字に重なる。
# 絵文字は幅が広いものだけを使う（✓ と … は1桁で描かれるので除く）
narrow() { python3 -c 'import sys, unicodedata as u; print("".join(sorted({c for c in sys.stdin.read() if ord(c) > 0x2000 and c not in "✓│…" and u.east_asian_width(c) != "W"})))'; }
setup
cached "$(check '.status = "grace"')" "$(check '.name = "b" | .status = "down"')"
touch -t 202601010000 "$cache"
assert_eq "幅が狭い絵文字を使わない" "" "$(show | narrow)"
setup
cached "$(cached_monitor '.status = 9')"
assert_eq "幅が狭い絵文字を使わない（モニターが落ちたとき）" "" "$(show | narrow)"
setup
FAKE_UR_KEY='ur-key'
respond key1 "$(check '.status = "down"')" "$(check '.status = "grace"')"
respond_ur ur-key "$(monitor '.status = 9')" "$(monitor '.status = 8')" "$(monitor '.status = 0')" "$(monitor '.status = 1')" "$(monitor)"
assert_eq "幅が狭い絵文字を使わない（ポップアップ）" "" "$("$bin/tmux-services" --popup | narrow)"
setup
assert_eq "幅が狭い絵文字を使わない（取り直し中）" "" "$(show | narrow)"

# ---- 取り方 ----
setup
FAKE_KEYS='key1 key2'
respond key1 "$(check '.name = "aaa x" | .status = "down"')"
respond key2 "$(check '.name = "bbb y" | .status = "grace"')"
show > /dev/null
wait_cache
assert_eq "Keychain の healthchecks-api-keys を読む" "yes" "$(grep -q '^security find-generic-password -s healthchecks-api-keys -w$' "$FAKE_LOG" && echo yes || echo no)"
assert_eq "キーごとに API を呼ぶ" "curl key1 https://healthchecks.io/api/v3/checks/
curl key2 https://healthchecks.io/api/v3/checks/" "$(grep '^curl ' "$FAKE_LOG" | sort)"
assert_eq "すべてのキーの結果を合わせる" "🌐 🔴 aaa  ⏰ bbb" "$(show)"

setup
cat > "$tmp/curl" <<'EOF'
#!/bin/bash
echo "curl $*" >> "$FAKE_LOG"
EOF
export FAKE_KEYS='secret-key'
show > /dev/null
sleep 0.5
assert_eq "キーをコマンドの引数に入れない（ps で見えるため）" "no" "$(grep -q 'secret-key' "$FAKE_LOG" && echo yes || echo no)"

# ---- 取り方（UptimeRobot） ----
setup
FAKE_UR_KEY='ur-key'
respond key1 "$(check '.name = "aaa x" | .status = "down"')"
respond_ur ur-key "$(monitor '.status = 9')" "$(monitor '.friendly_name = "akiya-shirabetai.com"')"
show > /dev/null
wait_cache
assert_eq "Keychain の uptimerobot-api-key を読む" "yes" "$(grep -q '^security find-generic-password -s uptimerobot-api-key -w$' "$FAKE_LOG" && echo yes || echo no)"
assert_eq "UptimeRobot の getMonitors を呼ぶ" "yes" "$(grep -q '^curl ur-key https://api.uptimerobot.com/v2/getMonitors$' "$FAKE_LOG" && echo yes || echo no)"
assert_eq "Healthchecks.io と UptimeRobot の結果を合わせる" "🌐 🚫 kei  🔴 aaa" "$(show)"
assert_eq "モニターの名前・URL・状態をキャッシュする" \
  '{"source":"uptimerobot","name":"keibai-archive.com","url":"https://keibai-archive.com","status":9}' \
  "$(jq -c '.[] | select(.source == "uptimerobot")' "$cache" | head -1)"

setup
FAKE_KEYS='' FAKE_UR_KEY='ur-key'
respond_ur ur-key "$(monitor '.status = 9')"
show > /dev/null
wait_cache
assert_eq "UptimeRobot のキーしかなければ、それだけ読む" "🌐 🚫 kei" "$(show)"
assert_eq "UptimeRobot のキーしかなければ、Healthchecks.io は呼ばない" "0" "$(grep -c healthchecks.io "$FAKE_LOG")"

setup
FAKE_UR_KEY=''
respond key1 "$(check '.status = "down"')"
show > /dev/null
wait_cache
assert_eq "Healthchecks.io のキーしかなければ、それだけ読む" "🌐 🔴 my-" "$(show)"
assert_eq "Healthchecks.io のキーしかなければ、UptimeRobot は呼ばない" "0" "$(grep -c uptimerobot.com "$FAKE_LOG")"

setup
cached "$(check)" "$(cached_monitor)"
touch -t 202601010000 "$cache"
FAKE_UR_KEY='ur-key'
respond key1 "$(check '.status = "down"')"
show > /dev/null
sleep 0.5
assert_eq "UptimeRobot だけ失敗しても、前のキャッシュを残す（モニターが消えて ✓ にならないよう）" "up 2" "$(jq -r '.[0].status, .[1].status' "$cache" | paste -sd' ' -)"

setup
cached "$(check)" "$(cached_monitor)"
touch -t 202601010000 "$cache"
FAKE_UR_KEY='ur-key'
respond_ur ur-key "$(monitor '.status = 9')"
show > /dev/null
sleep 0.5
assert_eq "Healthchecks.io だけ失敗しても、前のキャッシュを残す" "up 2" "$(jq -r '.[0].status, .[1].status' "$cache" | paste -sd' ' -)"

setup
cached "$(check)" "$(cached_monitor)"
touch -t 202601010000 "$cache"
FAKE_KEYS='' FAKE_UR_KEY='ur-key'
echo '{"stat":"fail","error":{"type":"invalid_parameter"}}' > "$tmp/response-ur-key"
show > /dev/null
sleep 0.5
assert_eq "stat が ok でなければ、前のキャッシュを残す" "up 2" "$(jq -r '.[0].status, .[1].status' "$cache" | paste -sd' ' -)"

setup
cat > "$tmp/curl" <<'EOF'
#!/bin/bash
echo "curl $*" >> "$FAKE_LOG"
EOF
export FAKE_KEYS='' FAKE_UR_KEY='secret-ur-key'
show > /dev/null
sleep 0.5
assert_eq "UptimeRobot のキーをコマンドの引数に入れない" "no" "$(grep -q 'secret-ur-key' "$FAKE_LOG" && echo yes || echo no)"

# ---- キャッシュ ----
setup
cached "$(check)"
respond key1 "$(check '.status = "down"')"
show > /dev/null
sleep 0.5
assert_eq "キャッシュが新しければ取り直さない" "0" "$(calls)"

setup
cached "$(check)"
touch -t 202601010000 "$cache"
respond key1 "$(check '.status = "down"')"
FAKE_DELAY=2
export FAKE_DELAY
assert_eq "古いキャッシュでも、待たずにそれを出す" "🌐 ✓  ❓" "$(show)"
for _ in $(seq 35); do grep -q '"down"' "$cache" 2>/dev/null && break; sleep 0.2; done
assert_eq "古いキャッシュは裏で取り直す" "🌐 🔴 my-" "$(show)"

setup
cached "$(check)"
touch -t 202601010000 "$cache"
show > /dev/null
sleep 0.5
assert_eq "取り直しに失敗したら、前のキャッシュを残す" "[$(check)]" "$(jq -c . "$cache")"

setup
cached "$(check)"
touch -t 202601010000 "$cache"
FAKE_KEYS='key1 key2'
respond key1 "$(check '.status = "down"')"
show > /dev/null
sleep 0.5
assert_eq "1つのキーでも失敗したら、前のキャッシュを残す（一部のチェックが消えて ✓ にならないよう）" "up" "$(jq -r '.[0].status' "$cache")"

setup
cached "$(check)"
touch -t 202601010000 "$cache"
echo 'not json' > "$tmp/response-key1"
show > /dev/null
sleep 0.5
assert_eq "JSON でない応答なら、前のキャッシュを残す" "up" "$(jq -r '.[0].status' "$cache")"

setup
cached "$(check)"
touch -t 202601010000 "$cache"
FAKE_KEYS=''
show > /dev/null
sleep 0.5
assert_eq "Keychain にキーがなければ API を呼ばない" "0" "$(calls)"

setup
cached "$(check)"
touch -t 202601010000 "$cache"
assert_eq "30分より古いキャッシュには ❓ を添える" "🌐 ✓  ❓" "$(show)"
setup
cached "$(check)"
touch -t "$(date -v-20M +%Y%m%d%H%M)" "$cache"
touch "$cache.checked"
assert_eq "30分より新しければ ❓ を添えない" "🌐 ✓" "$(show)"

setup
cached "$(check)"
touch -t 202601010000 "$cache"
touch "$cache.checked"
show > /dev/null
sleep 0.5
assert_eq "取り直しを始めたばかりなら、続けて呼ばない" "0" "$(calls)"

setup
cat > "$tmp/curl" <<'EOF'
#!/bin/bash
echo "curl: (6) Could not resolve host: healthchecks.io" >&2
exit 6
EOF
assert_eq "curl のエラーを出さない" "" "$("$bin/tmux-services" --popup 2>&1 > /dev/null)"

# ---- ポップアップ ----
setup
respond key1 "$(check '.name = "keibai-archive daily" | .status = "down"')" "$(check '.name = "foo" | .status = "new" | .last_ping = null')"
popup=$("$bin/tmux-services" --popup)
assert_eq "ポップアップは、取り直してから全チェックの名前・状態・最後の ping（ローカルの時刻）を出す" "yes" \
  "$(echo "$popup" | grep -q '🔴 down.*12/04 09:34.*keibai-archive daily' && echo yes || echo no)"
assert_eq "ping がまだないチェックは - を出す" "yes" "$(echo "$popup" | grep -q 'new.* - .*foo' && echo yes || echo no)"
assert_eq "ポップアップに凡例を出す" "yes" "$(echo "$popup" | grep -q '⏰ grace' && echo yes || echo no)"
assert_eq "ポップアップで取り直した結果をキャッシュする" "down" "$(jq -r '.[0].status' "$cache")"

setup
cached "$(check)"
touch -t 202612040900 "$cache"
popup=$("$bin/tmux-services" --popup)
assert_eq "取り直せなければ、そう書いてキャッシュを出す" "yes" \
  "$(echo "$popup" | grep -q '取り直せません' && echo "$popup" | grep -q 'my-app daily' && echo yes || echo no)"

setup
FAKE_KEYS='very-secret'
respond very-secret "$(check)"
assert_eq "ポップアップにキーと URL を出さない" "no" \
  "$("$bin/tmux-services" --popup 2>&1 | grep -qE 'very-secret|https://' && echo yes || echo no)"

setup
FAKE_UR_KEY='ur-key'
respond key1 "$(check)"
respond_ur ur-key "$(monitor '.status = 9')" "$(monitor '.friendly_name = "akiya-shirabetai.com" | .url = "https://akiya-shirabetai.com"')"
popup=$("$bin/tmux-services" --popup)
assert_eq "ポップアップに、モニターの名前・状態・URL を出す" "yes" \
  "$(echo "$popup" | grep -q '🚫 down.*https://keibai-archive.com.*keibai-archive.com' && echo "$popup" | grep -q '✓ up.*https://akiya-shirabetai.com.*akiya-shirabetai.com' && echo yes || echo no)"
assert_eq "ポップアップに、モニターの凡例を出す" "yes" "$(echo "$popup" | grep -q '🚫' && echo "$popup" | head -3 | grep -q '🚫' && echo yes || echo no)"

setup
FAKE_UR_KEY='very-secret-ur'
respond key1 "$(check)"
respond_ur very-secret-ur "$(monitor)"
assert_eq "ポップアップに UptimeRobot のキーと API の URL を出さない" "no" \
  "$("$bin/tmux-services" --popup 2>&1 | grep -qE 'very-secret-ur|api.uptimerobot.com' && echo yes || echo no)"

[ "$failures" -eq 0 ] || exit 1
