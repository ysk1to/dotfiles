#!/bin/bash
# bin/claude-tutor-feed のテスト。実行: tests/claude-tutor-feed.test.sh
# curl と yt-dlp は偽物に差し替え、ネットにはつながない。フィードはこのファイルの中で作る。

cd "$(dirname "$0")/.." || exit 1
bin="$PWD/bin"
failures=0

# setup が作るフォルダは1つのフォルダの下に置き、終わるときにまとめて消す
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

# 時刻は固定する（2026-11-30 00:00 UTC）
now=$(date -j -u -f '%Y-%m-%d %H:%M:%S' '2026-11-30 00:00:00' +%s)

# 仕入れ先の一覧・状態のディレクトリ・偽物の curl と yt-dlp を作る。
# curl は、URL を名前にしたファイル（/ を _ に置き換えたもの）が feeds/ にあれば返し、なければ失敗する
# yt-dlp は、URL の動画の ID のファイルが subs/ にあれば、-o の名前に .en.vtt を付けて置く
setup() {
  tmp=$(mktemp -d "$tmp_root/XXXXXX")
  out="$tmp/out"
  export CLAUDE_TUTOR_STATE_DIR="$tmp/state" CLAUDE_TUTOR_NOW="$now"
  export PATH="$tmp/bin:$PATH" FAKE_FEEDS="$tmp/feeds" FAKE_SUBS="$tmp/subs" FAKE_LOG="$tmp/fake.log"
  mkdir -p "$tmp/bin" "$tmp/feeds" "$tmp/subs"
  printf '# コメント\n' > "$tmp/sources.tsv"
  cat > "$tmp/bin/curl" <<'EOF'
#!/bin/bash
url="${*: -1}"
echo "curl $url" >> "$FAKE_LOG"
f="$FAKE_FEEDS/$(printf '%s' "$url" | tr '/:?=&' '_____')"
[ -f "$f" ] || exit 22
cat "$f"
EOF
  cat > "$tmp/bin/yt-dlp" <<'EOF'
#!/bin/bash
echo "yt-dlp $*" >> "$FAKE_LOG"
o= url=
while [ $# -gt 0 ]; do
  case "$1" in
    -o) o="$2"; shift 2 ;;
    --*) shift ;;
    *) url="$1"; shift ;;
  esac
done
id="${url##*v=}"
[ -f "$FAKE_SUBS/$id" ] || exit 1
cp "$FAKE_SUBS/$id" "$o.en.vtt"
EOF
  chmod +x "$tmp/bin/curl" "$tmp/bin/yt-dlp"
}

source_line() { # 種類 名前 URL
  printf '%s\t%s\t%s\n' "$1" "$2" "$3" >> "$tmp/sources.tsv"
}

feed() { # URL（標準入力がフィードの中身）
  cat > "$FAKE_FEEDS/$(printf '%s' "$1" | tr '/:?=&' '_____')"
}

run() {
  "$bin/claude-tutor-feed" --sources "$tmp/sources.tsv" "$@" "$out" 2>"$tmp/err"
}

# GitHub Releases の Atom を作る。引数は「版 更新日時 本文の HTML（エスケープ済み）」の組を並べる
release_feed() {
  echo '<?xml version="1.0" encoding="UTF-8"?><feed xmlns="http://www.w3.org/2005/Atom"><title>Release notes</title>'
  while [ $# -gt 0 ]; do
    printf '<entry><id>tag:%s</id><updated>%s</updated><link rel="alternate" type="text/html" href="https://github.com/o/r/releases/tag/%s"/><title>%s</title><content type="html">%s</content></entry>\n' \
      "$1" "$2" "$1" "$1" "$3"
    shift 3
  done
  echo '</feed>'
}

# YouTube のチャンネルのフィードを作る。引数は「動画の ID 公開日時 題」の組を並べる
youtube_feed() {
  echo '<?xml version="1.0" encoding="UTF-8"?><feed xmlns:yt="http://www.youtube.com/xml/schemas/2015" xmlns:media="http://search.yahoo.com/mrss/" xmlns="http://www.w3.org/2005/Atom"><title>Channel</title>'
  while [ $# -gt 0 ]; do
    printf '<entry><id>yt:video:%s</id><title>%s</title><link rel="alternate" href="https://www.youtube.com/watch?v=%s"/><published>%s</published><media:group><media:description>%s の説明</media:description></media:group></entry>\n' \
      "$1" "$3" "$1" "$2" "$3"
    shift 3
  done
  echo '</feed>'
}

# ---- リリース ----

setup
source_line release Tool https://example.com/tool.atom
release_feed v2 2026-11-28T10:00:00Z '&lt;h2&gt;What&#39;s Changed&lt;/h2&gt;&lt;ul&gt;&lt;li&gt;新しい機能&lt;/li&gt;&lt;/ul&gt;' \
  v1 2026-11-01T10:00:00Z '&lt;p&gt;古い版&lt;/p&gt;' | feed https://example.com/tool.atom
run
assert_eq "成功する" 0 $?
assert_eq "新しいリリースの見出しを items.md に書く" 1 "$(grep -c '^## \[release\] Tool: v2$' "$out/items.md")"
assert_eq "URL を書く" 1 "$(grep -c '^- URL: https://github.com/o/r/releases/tag/v2$' "$out/items.md")"
assert_eq "日付を書く" 1 "$(grep -c '^- 日付: 2026-11-28$' "$out/items.md")"
assert_eq "本文の HTML のタグを外して書く" "What's Changed 新しい機能" "$(grep -A1 '^- 概要:' "$out/items.md" | tail -1 | tr -s ' \n' ' ' | sed 's/^ //; s/ $//')"
assert_eq "既定の14日より古いリリースは書かない" 0 "$(grep -c 'v1' "$out/items.md")"
assert_eq "次の状態を出力のディレクトリに書く" "Tool	2026-11-28T10:00:00Z" "$(cat "$out/seen.tsv")"
assert_eq "--save の前は状態を変えない" no "$([ -e "$tmp/state/seen.tsv" ] && echo yes || echo no)"

"$bin/claude-tutor-feed" --save "$out"
assert_eq "--save で次の状態を状態のディレクトリに移す" "Tool	2026-11-28T10:00:00Z" "$(cat "$tmp/state/seen.tsv")"

release_feed v3 2026-11-29T10:00:00Z '&lt;p&gt;もっと新しい&lt;/p&gt;' v2 2026-11-28T10:00:00Z '&lt;p&gt;新しい機能&lt;/p&gt;' | feed https://example.com/tool.atom
run
assert_eq "前回より新しいものだけを書く" "## [release] Tool: v3" "$(grep '^## ' "$out/items.md")"
assert_eq "次の状態を新しい日時にする" "Tool	2026-11-29T10:00:00Z" "$(cat "$out/seen.tsv")"

run --days 60
assert_eq "--days より状態が新しければ、状態を使う" "## [release] Tool: v3" "$(grep '^## ' "$out/items.md")"

# 長いリリースノートは切り詰める
setup
source_line release Tool https://example.com/tool.atom
release_feed v2 2026-11-28T10:00:00Z "$(printf 'a%.0s' $(seq 1 3000))" | feed https://example.com/tool.atom
run
len=$(grep -A1 '^- 概要:' "$out/items.md" | tail -1 | tr -d ' \n' | wc -m | tr -d ' ')
assert_eq "長い概要は2000字ほどで切り詰める" yes "$([ "$len" -le 2010 ] && [ "$len" -ge 1990 ] && echo yes || echo no)"

# ---- 講演（YouTube） ----

setup
source_line session Talks https://example.com/yt.xml
youtube_feed vid4 2026-11-29T10:00:00+00:00 'Talk four' vid3 2026-11-28T10:00:00+00:00 'Talk three' \
  vid2 2026-11-27T10:00:00+00:00 'Talk two' vid1 2026-11-26T10:00:00+00:00 'Talk one' | feed https://example.com/yt.xml
printf 'WEBVTT\n\n00:00:00.000 --> 00:00:02.000\nhello world\n\n00:00:02.000 --> 00:00:04.000\nhello world\nthis is a talk\n' > "$tmp/subs/vid4"
printf 'WEBVTT\n\n00:00:00.000 --> 00:00:02.000\n<c>talk</c> three\n' > "$tmp/subs/vid3"
run --max-transcripts 2
assert_eq "講演を4件とも書く" 4 "$(grep -c '^## \[session\] Talks: ' "$out/items.md")"
assert_eq "動画の説明を概要に書く" 1 "$(grep -c 'Talk four の説明' "$out/items.md")"
assert_eq "新しい順に上限の数だけ字幕を取る" 2 "$(grep -c '^yt-dlp ' "$tmp/fake.log")"
assert_eq "字幕の時刻と重なった行を外して書く" "hello world
this is a talk" "$(cat "$out/transcripts/session-Talks-vid4.txt")"
assert_eq "字幕のタグを外す" "talk three" "$(cat "$out/transcripts/session-Talks-vid3.txt")"
assert_eq "字幕のファイル名を items.md に書く" 1 "$(grep -c '^- 字幕: transcripts/session-Talks-vid4.txt$' "$out/items.md")"
assert_eq "字幕を取らなかった講演には字幕の行を書かない" 2 "$(grep -c '^- 字幕:' "$out/items.md")"

# 字幕が取れなくても止めない
setup
source_line session Talks https://example.com/yt.xml
youtube_feed vid1 2026-11-29T10:00:00+00:00 'Talk one' | feed https://example.com/yt.xml
run
assert_eq "字幕が取れなくても成功する" 0 $?
assert_eq "字幕が取れなかったことを書く" 1 "$(grep -c '^- 字幕: 取れなかった$' "$out/items.md")"

# ---- ポッドキャスト（RSS） ----

setup
source_line podcast Cast https://example.com/feed
cat <<'EOF' | feed https://example.com/feed
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:content="http://purl.org/rss/1.0/modules/content/"><channel><title>Cast</title>
<item><title>Episode 2</title><link>https://example.com/p/ep2</link><pubDate>Sat, 28 Nov 2026 12:00:00 GMT</pubDate>
<description><![CDATA[<p>エピソード2の説明</p>]]></description>
<content:encoded><![CDATA[<p>Speaker: first line.</p><p>Second &amp; last line.</p>]]></content:encoded></item>
<item><title>Episode 1</title><link>https://example.com/p/ep1</link><pubDate>Sun, 01 Nov 2026 12:00:00 GMT</pubDate>
<description>古い回</description></item>
</channel></rss>
EOF
run
assert_eq "新しい回だけを書く" "## [podcast] Cast: Episode 2" "$(grep '^## ' "$out/items.md")"
assert_eq "RSS の日付を読む" 1 "$(grep -c '^- 日付: 2026-11-28$' "$out/items.md")"
assert_eq "説明を概要に書く" 1 "$(grep -c 'エピソード2の説明' "$out/items.md")"
assert_eq "本文を書き起こしとして書く" "Speaker: first line.
Second & last line." "$(cat "$out/transcripts/podcast-Cast-1.txt")"
assert_eq "書き起こしのファイル名を items.md に書く" 1 "$(grep -c '^- 書き起こし: transcripts/podcast-Cast-1.txt$' "$out/items.md")"
assert_eq "RSS の状態を UTC の日時で書く" "Cast	2026-11-28T12:00:00Z" "$(cat "$out/seen.tsv")"

# ---- 取れなかった仕入れ先 ----

setup
source_line release Tool https://example.com/tool.atom
source_line release Missing https://example.com/missing.atom
release_feed v2 2026-11-28T10:00:00Z '&lt;p&gt;新しい&lt;/p&gt;' | feed https://example.com/tool.atom
run
assert_eq "取れない仕入れ先があっても成功する" 0 $?
assert_eq "取れなかった仕入れ先を items.md に書く" 1 "$(grep -c '^- Missing（https://example.com/missing.atom）$' "$out/items.md")"
assert_eq "ほかの仕入れ先は書く" 1 "$(grep -c '^## \[release\] Tool: v2$' "$out/items.md")"
printf 'Missing\t2026-11-20T00:00:00Z\n' > "$tmp/prev.tsv"
mkdir -p "$tmp/state" && cp "$tmp/prev.tsv" "$tmp/state/seen.tsv"
run
assert_eq "取れなかった仕入れ先は前の状態を残す" "Missing	2026-11-20T00:00:00Z
Tool	2026-11-28T10:00:00Z" "$(sort "$out/seen.tsv")"

setup
source_line release Missing https://example.com/missing.atom
run
assert_eq "すべての仕入れ先が取れなければ失敗する" 1 $?

# 新しい項目がない
setup
source_line release Tool https://example.com/tool.atom
release_feed v1 2026-11-01T10:00:00Z '&lt;p&gt;古い&lt;/p&gt;' | feed https://example.com/tool.atom
run
assert_eq "新しい項目がなくても成功する" 0 $?
assert_eq "新しい項目がないことを書く" 1 "$(grep -c '^新しい項目はなかった。$' "$out/items.md")"

# 出力のディレクトリは作り直す
setup
source_line release Tool https://example.com/tool.atom
release_feed v2 2026-11-28T10:00:00Z '&lt;p&gt;新しい&lt;/p&gt;' | feed https://example.com/tool.atom
mkdir -p "$out/transcripts" && echo old > "$out/transcripts/old.txt"
run
assert_eq "前の回の材料を消す" no "$([ -e "$out/transcripts/old.txt" ] && echo yes || echo no)"

# 引数の誤り
setup
"$bin/claude-tutor-feed" 2>/dev/null
assert_eq "出力のディレクトリがなければ使い方の誤り" 2 $?
"$bin/claude-tutor-feed" --save "$tmp/none" 2>/dev/null
assert_eq "--save で次の状態がなければ失敗する" 1 $?

# bin へのリンク（~/bin → ~/dotfiles/bin のような）から呼んでも、既定でリポジトリの一覧を読む
setup
ln -s "$bin" "$tmp/linkbin"
"$tmp/linkbin/claude-tutor-feed" "$out" 2>"$tmp/err"
assert_eq "リンクから呼んでも既定の仕入れ先の一覧を見つける" "" "$(grep '仕入れ先の一覧がありません' "$tmp/err")"

# 本物の仕入れ先の一覧を読める（種類が3つのどれか）
assert_eq "claude/skills/tutor/sources.tsv の種類を読める" "" "$(grep -v '^#' claude/skills/tutor/sources.tsv | cut -f1 | grep -vxE 'release|session|podcast')"

echo
if [ "$failures" -eq 0 ]; then
  echo "すべて成功"
else
  echo "${failures} 件失敗"
  exit 1
fi
