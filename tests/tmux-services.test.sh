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

# 偽の security は FAKE_KEYS を出す（空なら失敗で終わる）。
# 偽の curl は、標準入力で受け取ったヘッダーのキーを記録し、$tmp/response-<キー> を出す（なければ失敗で終わる）。
# FAKE_DELAY（秒）があれば、出す前にその分だけ待つ
setup() {
  tmp=$(mktemp -d "$tmp_root/XXXXXX")
  export XDG_CACHE_HOME="$tmp" FAKE_LOG="$tmp/fake.log" FAKE_DIR="$tmp" FAKE_KEYS='key1' FAKE_DELAY=0 \
    CLAUDE_AUTO_DEV_CONFIG_DIR="$tmp/config"
  cache="$tmp/tmux-services.json"
  cat > "$tmp/security" <<'EOF'
#!/bin/bash
echo "security $*" >> "$FAKE_LOG"
[ -n "$FAKE_KEYS" ] || exit 44
echo "$FAKE_KEYS"
EOF
  cat > "$tmp/curl" <<'EOF'
#!/bin/bash
key=$(sed -n 's/^X-Api-Key: //p')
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

# tmux は幅が狭い（East Asian Width が W でない）絵文字を1桁と数え、iTerm2 は2桁で描くので、後ろの文字に重なる。
# 絵文字は幅が広いものだけを使う（✓ と … は1桁で描かれるので除く）
narrow() { python3 -c 'import sys, unicodedata as u; print("".join(sorted({c for c in sys.stdin.read() if ord(c) > 0x2000 and c not in "✓│…" and u.east_asian_width(c) != "W"})))'; }
setup
cached "$(check '.status = "grace"')" "$(check '.name = "b" | .status = "down"')"
touch -t 202601010000 "$cache"
assert_eq "幅が狭い絵文字を使わない" "" "$(show | narrow)"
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

[ "$failures" -eq 0 ] || exit 1
