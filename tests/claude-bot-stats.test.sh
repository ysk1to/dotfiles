#!/bin/bash
# bin/claude-bot-stats のテスト。実行: tests/claude-bot-stats.test.sh
# gh は偽物に差し替える。自動開発の記録と会話の記録は一時ディレクトリに作る。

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

# 時刻は固定する（2026-11-22 12:00、この Mac のタイムゾーン）
now=$(date -j -f '%Y-%m-%d %H:%M:%S' '2026-11-22 12:00:00' +%s)
iso() { date -u -r "$1" +%Y-%m-%dT%H:%M:%SZ; }
day=86400

# 状態のディレクトリ（リポジトリの場所と events.tsv）と会話の記録を作る。gh は FAKE_PRS を返す
setup() {
  tmp=$(mktemp -d "$tmp_root/XXXXXX")
  state="$tmp/state"
  projects="$tmp/projects"
  export CLAUDE_AUTO_DEV_STATE_DIR="$state" CLAUDE_AUTO_DEV_NOW="$now" CLAUDE_PROJECTS_DIR="$projects"
  mkdir -p "$state/repos" "$tmp/my-app" "$tmp/bin" "$projects/p1"
  echo "$tmp/my-app" > "$state/repos/my-app"
  : > "$state/events.tsv"
  export PATH="$tmp/bin:$PATH" FAKE_LOG="$tmp/fake.log" FAKE_PRS='[]' FAKE_ISSUES='[]' FAKE_GH_FAIL=
  cat > "$tmp/bin/gh" <<'EOF'
#!/bin/bash
echo "gh pwd=$PWD $*" >> "$FAKE_LOG"
[ -z "$FAKE_GH_FAIL" ] || exit 1
case "$1 $2" in
  "pr list") echo "$FAKE_PRS" ;;
  "issue list") echo "$FAKE_ISSUES" ;;
esac
EOF
  chmod +x "$tmp/bin/gh"
}

event() { # 何秒前 リポジトリ 種類 内容
  printf '%s\t%s\t%s\t%s\n' "$((now - $1))" "$2" "$3" "$4" >> "$state/events.tsv"
}

q() { # jq の式 [引数…]
  local expr="$1"
  shift
  "$bin/claude-bot-stats" --json "$@" 2>/dev/null | jq -c "$expr" 2>/dev/null
}

# ---- 自動開発の Bot ----

setup
event 3600 my-app start "#12 に着手"
event 3000 my-app pr "#20 🤖 [add] 何か"
event 2900 my-app end "19 ターン、5m"
event 2000 my-app start "企画"
event 1900 my-app issue "#21 🤖 案その1"
event 1800 my-app issue "#22 🤖 案その2"
event 1700 my-app end "10 ターン、3m"
event 1500 my-app start "精査"
event 1400 my-app end "8 ターン、2m"
event 1200 my-app start "探索（調査）"
event 1100 my-app end "5 ターン、1m"
event 1000 my-app start "探索（審査）"
event 900 my-app end "5 ターン、1m"
event 800 my-app start "#13 に着手"
event 700 my-app decision "#13: 判断待ちで止まりました。Issue のコメントを見てください"
event 600 my-app start "#14 に着手"
event 500 my-app fail "claude が終了コード 1 で止まりました"
assert_eq "着手の回は Engineer として数える" '{"runs":3,"pr":1,"decision":1,"fail":1}' \
  "$(q '.bots["my-app"].Engineer | {runs, pr, decision, fail}')"
assert_eq "企画の回は Planner として、作った Issue を数える" '{"runs":1,"issue":2}' \
  "$(q '.bots["my-app"].Planner | {runs, issue}')"
assert_eq "精査の回は Auditor として数える" '1' "$(q '.bots["my-app"].Auditor.runs')"
assert_eq "探索の段は Researcher として、段ごとに1回と数える" '2' "$(q '.bots["my-app"].Researcher.runs')"

# Auditor の全体の回（着手は「Auditor（全体の回）」）は、毎日の Auditor の回と混ぜずに、Sweep として数える
setup
event 3000 my-app start "Auditor"
event 2900 my-app issue "#40 🤖 毎日の回が見つけた問題"
event 2000 my-app start "Auditor（全体の回）"
event 1900 my-app issue "#41 🤖 全体の回が見つけた問題その1"
event 1800 my-app issue "#42 🤖 全体の回が見つけた問題その2"
assert_eq "全体の回は Sweep として、作った Issue を数える" '{"runs":1,"issue":2}' "$(q '.bots["my-app"].Sweep | {runs, issue}')"
assert_eq "全体の回と作った Issue を、毎日の Auditor の数に混ぜない" '{"runs":1,"issue":1}' "$(q '.bots["my-app"].Auditor | {runs, issue}')"
# 役割の名前で書いたできごと（#102 から）と、前の文言のできごとが混ざっていても、役割ごとに数える
setup
event 5000 my-app start "#11 に着手"
event 4900 my-app pr "#30 🤖 [add] 前の文言の回"
event 4000 my-app start "Engineer #12"
event 3900 my-app pr "#31 🤖 [add] 新しい文言の回"
event 3500 my-app start "企画"
event 3400 my-app issue "#32 🤖 案その1"
event 3000 my-app start "Planner"
event 2900 my-app issue "#33 🤖 案その2"
event 2800 my-app issue "#34 🤖 案その3"
event 2500 my-app start "精査"
event 2000 my-app start "Auditor"
event 1900 my-app issue "#35 🤖 見つけた問題"
event 1500 my-app start "探索（審査）"
event 1400 my-app notice "探索（お題）: 案 5 件、採用 2 件"
event 1000 my-app start "Researcher（審査）"
event 900 my-app notice "Researcher（お題）: 案 3 件、採用 1 件"
event 800 my-app start "Evaluator"
event 700 my-app notice "Evaluator: 直す案 2 件、消す案 0 件"
event 600 my-app start "Evaluator"
event 500 my-app fail "summary.md を残さずに終わりました。ログ: /x.log"
event 400 my-app start "Tutor（仕入れ）"
event 300 my-app start "Tutor（振り返り）"
event 200 my-app fail "trend.md を残さずに終わりました。ログ: /x.log"
assert_eq "前の文言と役割の名前が混ざっていても、Engineer を数える" '{"runs":2,"pr":2}' "$(q '.bots["my-app"].Engineer | {runs, pr}')"
assert_eq "前の文言と役割の名前が混ざっていても、Planner を数える" '{"runs":2,"issue":3}' "$(q '.bots["my-app"].Planner | {runs, issue}')"
assert_eq "前の文言と役割の名前が混ざっていても、Auditor を数える" '{"runs":2,"issue":1}' "$(q '.bots["my-app"].Auditor | {runs, issue}')"
assert_eq "前の文言と役割の名前が混ざっていても、Researcher の回と案を数える" '{"runs":2,"ideas":8,"adopted":3}' \
  "$(q '.bots["my-app"].Researcher | {runs, ideas, adopted}')"
assert_eq "Evaluator の回は Evaluator として、失敗も数える" '{"runs":2,"fail":1}' "$(q '.bots["my-app"].Evaluator | {runs, fail}')"
assert_eq "Tutor の仕入れと振り返りの回は Tutor として、失敗も数える" '{"runs":2,"fail":1}' "$(q '.bots["my-app"].Tutor | {runs, fail}')"

setup
event $((8 * day)) my-app start "#1 に着手"
event $((8 * day - 60)) my-app pr "#2 古い PR"
event 600 my-app start "#3 に着手"
assert_eq "既定では直近7日だけを数える" '{"runs":1,"pr":0}' "$(q '.bots["my-app"].Engineer | {runs, pr}')"
assert_eq "--days で期間を変えられる" '{"runs":2,"pr":1}' "$(q '.bots["my-app"].Engineer | {runs, pr}' --days 10)"
assert_eq "期間を出力に入れる" '7' "$(q '.days')"

setup
event 600 my-app notice "週の枠 10%"
assert_eq "回の外のお知らせは数えない" '{}' "$(q '.bots["my-app"] // {}')"

setup
event 600 my-app start "#1 に着手"
event 500 other-app pr "#9 別のリポジトリ"
assert_eq "リポジトリごとに分けて数える" '0' "$(q '.bots["my-app"].Engineer.pr')"

setup
event 3000 my-app start "#12 に着手"
event 2900 my-app fail "#12: 前の回が途中で止まっていました"
event 2000 my-app start "#15 に着手"
event 1900 my-app fail "#15: claude が終了コード 1 で止まりました。ログ: /tmp/x.log"
event 1000 my-app start "#12 に着手"
event 900 my-app fail "#12: 前の回が途中で止まっていました"
assert_eq "失敗を、先頭の番号を除いた最初の「。」より前の文で、理由ごとに多い順に数える" \
  '{"前の回が途中で止まっていました":2,"claude が終了コード 1 で止まりました":1}' \
  "$(q '.bots["my-app"].Engineer.fail_reasons')"

setup
event 3000 my-app start "探索（審査）"
event 2900 my-app notice "探索（お題）: 案 5 件、採用 2 件"
event 2000 my-app start "探索（審査）"
event 1900 my-app notice "探索（お題）: 案 5 件、採用 2 件"
event 1800 my-app notice "週の枠 10%"
assert_eq "Researcher の出した案と採用した案を、探索のお知らせから足し合わせる" '{"ideas":10,"adopted":4}' \
  "$(q '.bots["my-app"].Researcher | {ideas, adopted}')"

setup
event 3000 my-app start "企画"
event 2900 my-app end "10 ターン、7m"
event 2890 my-app rebuild "作り直し 2 回、500000 トークン"
event 2000 my-app start "企画"
event 1900 my-app end "10 ターン、3m"
event 1000 my-app start "企画"
event 890 my-app rebuild "作り直し 1 回、250000 トークン"
event 800 my-app start "#3 に着手"
assert_eq "作り直しの回数とトークン数を、役割ごとに足し合わせる" '{"rebuilds":3,"rebuild_tokens":750000}' \
  "$(q '.bots["my-app"].Planner | {rebuilds, rebuild_tokens}')"
assert_eq "作り直しのない役割は0にする" '{"rebuilds":0,"rebuild_tokens":0}' \
  "$(q '.bots["my-app"].Engineer | {rebuilds, rebuild_tokens}')"

# ---- Reviewer ----

pr() { # 番号 何秒前に作ったか 状態 マージした人（なければ空） 自動レビューのコメントの1行目（なければ空）
  jq -cn --argjson n "$1" --arg c "$(iso "$((now - $2))")" --arg s "$3" --arg m "$4" --arg h "$5" \
    '{number: $n, createdAt: $c, state: $s, mergedBy: (if $m == "" then null else {login: $m} end),
      comments: (if $h == "" then [] else [{body: ($h + "\n\n本文")}] end)}'
}

setup
FAKE_PRS="[$(pr 1 600 MERGED app/github-actions "## 自動レビュー: マージしました"),$(pr 2 600 OPEN "" "## 自動レビュー: 要確認（マージしていません）"),$(pr 3 600 OPEN "" ""),$(pr 4 $((8 * day)) MERGED app/github-actions "## 自動レビュー: マージしました")]"
assert_eq "期間内の PR を、自動マージ・要確認・レビュー前に分けて数える" \
  '{"prs":3,"auto_merged":1,"needs_check":1,"not_reviewed":1}' "$(q '.reviewer["my-app"] | {prs, auto_merged, needs_check, not_reviewed}')"
assert_eq "gh はリポジトリの場所で呼ぶ" "1" "$(grep -c "gh pwd=$tmp/my-app pr list" "$FAKE_LOG")"

setup
FAKE_PRS="[$(pr 1 600 MERGED ysk1to "## 自動レビュー: 要確認（マージしていません）")]"
assert_eq "ワークフローがマージしたかで判定する（要確認のあとに本人がマージしたものは要確認）" \
  '{"auto_merged":0,"needs_check":1}' "$(q '.reviewer["my-app"] | {auto_merged, needs_check}')"

setup
FAKE_PRS="[$(pr 1 600 MERGED app/github-actions "## 自動レビュー"),$(pr 2 600 MERGED ysk1to "## 自動レビュー")]"
assert_eq "見出しに判定を書かない自動レビューでも、マージした人で分ける" \
  '{"auto_merged":1,"needs_check":1}' "$(q '.reviewer["my-app"] | {auto_merged, needs_check}')"

setup
FAKE_GH_FAIL=1
assert_eq "gh が失敗しても止まらず、そのリポジトリは null にする" 'null' "$(q '.reviewer["my-app"]')"

review() { # 番号 マージした人（なければ空） 自動レビューのコメントの本文…（コメントごとに1つ）
  local n="$1" m="$2"
  shift 2
  jq -cn --argjson n "$n" --arg c "$(iso "$((now - 600))")" --arg m "$m" \
    '{number: $n, createdAt: $c, state: (if $m == "" then "OPEN" else "MERGED" end),
      mergedBy: (if $m == "" then null else {login: $m} end), comments: [$ARGS.positional[] | {body: .}]}' --args "$@"
}
needs_check() { # 理由…
  printf '## 自動レビュー: 要確認（マージしていません）\n\n'
  printf -- '- %s\n' "$@"
  printf '\n@foo 確認をお願いします。\n\n### 判定の理由\n- 直った: 何か\n'
}
rule="自動レビューや Claude への指示にかかわるファイルを変更しています: CLAUDE.md"
judged="レビューで、人の判断が必要と判定されました"

setup
FAKE_PRS="[$(review 1 "" "$(needs_check "$rule")"),$(review 2 "" "$(needs_check "$judged")"),$(review 3 ysk1to "$(needs_check "$rule" "$judged")"),$(review 4 "" "$(needs_check "\`no-auto-merge\` ラベルが付いています" "このワークフローがテストしないファイルを変更しています: a.sh")"),$(review 5 "" "## 自動レビュー: 要確認（マージしていません）")]"
assert_eq "要確認を、決まりで止まったものとレビューが判断を求めたものに分ける" \
  '{"needs_check":5,"needs_check_by_rule":2,"needs_check_by_review":3}' \
  "$(q '.reviewer["my-app"] | {needs_check, needs_check_by_rule, needs_check_by_review}')"

setup
FAKE_PRS="[$(review 1 "" "$(needs_check "$judged")" "途中のコメント" "$(needs_check "$rule")")]"
assert_eq "要確認の理由は、最後の自動レビューのコメントで見る" '{"needs_check_by_rule":1,"needs_check_by_review":0}' \
  "$(q '.reviewer["my-app"] | {needs_check_by_rule, needs_check_by_review}')"

issue() { # 番号 何秒前に作ったか 状態 作った人
  jq -cn --argjson n "$1" --arg c "$(iso "$((now - $2))")" --arg s "$3" --arg a "$4" \
    '{number: $n, createdAt: $c, state: $s, author: {login: $a}}'
}

setup
FAKE_ISSUES="[$(issue 1 600 OPEN app/github-actions),$(issue 2 600 CLOSED app/github-actions),$(issue 3 600 OPEN ysk1to),$(issue 4 $((8 * day)) OPEN app/github-actions)]"
assert_eq "ワークフローが作った期間内の Issue を、作った数と開いている数で数える" '{"created":2,"open":1}' \
  "$(q '.reviewer["my-app"].followup_issues')"

# ---- Engineer の回をモデルで分ける ----

# 着手の「Engineer #N（qwen）」「（opus）」でモデルを決める。モデルのない前の文言の回は opus として数える（替える前は Opus だけのため）
# 時間は、着手から、その回の PR・判断待ち・失敗までの終わり（end）の合計（中国語の直しの回は含め、あとの CI の直しの回は含めない）
engineer_models() {
  event 9000 my-app start "#10 に着手"
  event 8950 my-app end "10 ターン、20m"
  event 8900 my-app pr "#30 🤖 [add] 前の文言の回"
  event 8000 my-app start "Engineer #11（opus）"
  event 7990 my-app notice "LLM機に届かない（/v1/models が HTTP 000）ので、Engineer の回を opus で動かす"
  event 7950 my-app end "5 ターン、10m"
  event 7900 my-app decision "#11: 判断待ちで止まりました。Issue のコメントを見てください"
  event 7000 my-app start "Engineer #12（qwen）"
  event 6900 my-app end "30 ターン、1h05m"
  event 6890 my-app notice "#12: PR に中国語が混ざっていた（2 行）。Engineer に直させる（qwen）"
  event 6800 my-app end "3 ターン、5m"
  event 6790 my-app notice "#12: 中国語の混ざりを直した"
  event 6780 my-app pr "#31 🤖 [add] Qwen の回その1"
  event 6000 my-app start "Engineer #13（qwen）"
  event 5900 my-app end "20 ターン、35m"
  event 5890 my-app pr "#32 🤖 [add] Qwen の回その2"
  event 5000 my-app notice "PR #32: CI の失敗を直させる（qwen）"
  event 4900 my-app end "5 ターン、4m"
  event 4800 my-app notice "PR #32: CI の失敗を直して push した"
  event 4000 my-app start "Engineer #14（qwen）"
  event 3950 my-app end "1 ターン、1m"
  event 3900 my-app fail "#14: claude が終了コード 1 で止まりました"
}
setup
engineer_models
assert_eq "Engineer の回を、着手のモデルで qwen と opus に分けて数える" \
  '{"opus":{"runs":2,"pr":1,"decision":1,"fail":0},"qwen":{"runs":3,"pr":2,"decision":0,"fail":1}}' \
  "$(q '.bots["my-app"].Engineer.models | map_values({runs, pr, decision, fail})')"
assert_eq "モデルで分けても、Engineer 全体の数は今までどおり出す" '{"runs":5,"pr":3}' "$(q '.bots["my-app"].Engineer | {runs, pr}')"
assert_eq "1回の時間の中央値を、モデルごとに分で出す" '{"opus":15,"qwen":35}' \
  "$(q '.bots["my-app"].Engineer.models | map_values(.median_minutes)')"
assert_eq "中国語の直し・CI の直し・LLM機に届かず Opus に戻した回を、モデルごとに数える" \
  '{"opus":{"chinese_fix":0,"ci_fixed":0,"fallback":1},"qwen":{"chinese_fix":1,"ci_fixed":1,"fallback":0}}' \
  "$(q '.bots["my-app"].Engineer.models | map_values({chinese_fix, ci_fixed, fallback})')"

# 要確認は、そのモデルの回が作った PR（できごとの pr の番号）を、Reviewer と同じ決め方で分ける
setup
engineer_models
FAKE_PRS="[$(review 30 "" "$(needs_check "$rule")"),$(review 31 "" "$(needs_check "$judged")"),$(review 32 app/github-actions "## 自動レビュー: マージしました")]"
assert_eq "モデルごとに、PR のうち要確認になった数を、決まりと判断に分けて数える" \
  '{"opus":{"needs_check":1,"needs_check_by_rule":1,"needs_check_by_review":0},"qwen":{"needs_check":1,"needs_check_by_rule":0,"needs_check_by_review":1}}' \
  "$(q '.bots["my-app"].Engineer.models | map_values({needs_check, needs_check_by_rule, needs_check_by_review})')"
assert_eq "Reviewer の出力には、PR ごとの判定を残さない" 'false' "$(q '.reviewer["my-app"] | has("by_pr")')"
setup
engineer_models
FAKE_GH_FAIL=1
assert_eq "gh が失敗したリポジトリは、モデルごとの要確認を null にする" '{"opus":null,"qwen":null}' \
  "$(q '.bots["my-app"].Engineer.models | map_values(.needs_check)')"

# 見送った起動。LLM機のロックとほかの処理は、ログ（logs/<リポジトリ>-<日時>.log）の「LLM機の Engineer の回を見送ります」から、
# PR の上限は、上限に当たり始めた起動のできごとから数える
skip_log() { # 何秒前 ファイル名 本文
  mkdir -p "$state/logs"
  echo "$3" > "$state/logs/$2"
  touch -t "$(date -r "$((now - $1))" +%Y%m%d%H%M.%S)" "$state/logs/$2"
}
setup
event 3000 my-app start "Engineer #12（qwen）"
skip_log 2000 my-app-20261122-112640.log "ほかの LLM機の回が動いているので、LLM機の Engineer の回を見送ります"
skip_log 1700 my-app-20261122-113140.log "ほかの LLM機の回が動いているので、LLM機の Engineer の回を見送ります"
skip_log 1400 my-app-20261122-113640.log "LLM機をほかの処理が使う時間帯（quiet=03:00-05:00）ので、LLM機の Engineer の回を見送ります"
skip_log 1100 other-app-20261122-114140.log "ほかの LLM機の回が動いているので、LLM機の Engineer の回を見送ります"
skip_log $((8 * day)) my-app-20261114-120000.log "ほかの LLM機の回が動いているので、LLM機の Engineer の回を見送ります"
skip_log 800 my-app-20261122-114640.log "claude が終了コード 1 で止まりました"
event 600 my-app notice "開いている自動開発の PR が上限（2 件）に当たったので、Engineer の回を見送る"
assert_eq "見送った起動を、LLM機のロック・ほかの処理・PR の上限に分けて、期間内のものだけ数える" \
  '{"llm_lock":2,"llm_busy":1,"pr_limit":1}' "$(q '.bots["my-app"].Engineer.skips')"
assert_eq "Engineer の回がないリポジトリでも、見送りがあれば Engineer として出す" '{"runs":0,"skips":{"llm_lock":1,"llm_busy":0,"pr_limit":0}}' \
  "$(q '.bots["other-app"].Engineer | {runs, skips}')"

# ---- 期間の指定 ----

skill_line() { # 何秒前 スキル名
  jq -cn --arg t "$(iso "$((now - $1))")" --arg s "$2" \
    '{type: "assistant", timestamp: $t, message: {content: [{type: "tool_use", name: "Skill", input: {skill: $s}}]}}'
}

# --since・--until（この Mac のタイムゾーンの日付。--until の日を含む）で、替える前と後のように期間を決めて比べられる
setup
event $((12 * day)) my-app start "#1 に着手"
event $((11 * day)) my-app start "#2 に着手"
event $((11 * day - 60)) my-app pr "#5 期間内の PR"
event $((6 * day)) my-app start "Engineer #3（qwen）"
FAKE_PRS="[$(pr 5 $((11 * day)) MERGED app/github-actions "## 自動レビュー: マージしました"),$(pr 6 600 MERGED app/github-actions "## 自動レビュー: マージしました")]"
{
  skill_line $((11 * day)) recruiter
  skill_line 600 yomiyasu
} > "$projects/p1/a.jsonl"
touch "$projects/p1/a.jsonl"
assert_eq "--since と --until の期間の回だけを数える" '{"runs":1,"pr":1,"models":["opus"]}' \
  "$(q '.bots["my-app"].Engineer | {runs, pr, models: (.models | keys)}' --since 2026-11-11 --until 2026-11-11)"
assert_eq "期間の始まりと終わりを、時刻（秒）で出力に入れる" \
  "{\"since\":$(date -j -f '%Y-%m-%d %H:%M:%S' '2026-11-11 00:00:00' +%s),\"until\":$(date -j -f '%Y-%m-%d %H:%M:%S' '2026-11-12 00:00:00' +%s)}" \
  "$(q '{since, until}' --since 2026-11-11 --until 2026-11-11)"
assert_eq "--days のときは、今を終わりにする" "{\"since\":$((now - 7 * day)),\"until\":$now}" "$(q '{since, until}')"
assert_eq "--until がなければ、今までを数える" '3' "$(q '.bots["my-app"].Engineer.runs' --since 2026-11-10)"
assert_eq "Reviewer も、期間に作られた PR だけを数える" '1' "$(q '.reviewer["my-app"].prs' --since 2026-11-11 --until 2026-11-11)"
assert_eq "スキルも、期間に呼ばれたものだけを数える" '{"recruiter":1}' "$(q '.skills' --since 2026-11-11 --until 2026-11-11)"
assert_eq "日付の形でない --since は受け付けない" '2' "$("$bin/claude-bot-stats" --since 11/11 >/dev/null 2>&1; echo $?)"

# ---- スキル ----

setup
{
  skill_line 600 recruiter
  skill_line 500 recruiter
  skill_line 400 yomiyasu
  skill_line $((8 * day)) yomiyasu
  jq -cn --arg t "$(iso "$((now - 300))")" '{type: "user", timestamp: $t, message: {content: "スキルの話だけ"}}'
} > "$projects/p1/a.jsonl"
assert_eq "会話の記録から、期間内にスキルが呼ばれた回数を数える" '{"recruiter":2,"yomiyasu":1}' "$(q '.skills')"

setup
assert_eq "会話の記録がなければ空にする" '{}' "$(q '.skills')"

# ---- 週の枠の使用量 ----

week_reset=$((now + 3 * day))
usage_rec() { # 何秒前 リポジトリ 週の枠の% Fable の枠の%（空なら記録しない） [週の枠のリセットの時刻]
  jq -cn --argjson at "$((now - $1))" --arg repo "$2" --argjson w "$3" --arg f "$4" --argjson r "${5:-$week_reset}" \
    '{repo: $repo, at: $at, five_hour: {used_percentage: 1, resets_at: ($at + 3600)},
      seven_day: {used_percentage: $w, resets_at: $r}}
     + (if $f == "" then {} else {seven_day_fable: {used_percentage: ($f | tonumber), resets_at: $r}} end)' >> "$state/usage.jsonl"
}
stream() { # ファイル名（.stream.jsonl の前） 何秒前に書き終えたか 「週の枠の割合:Fable の枠の割合（なければ空）」…
  local f="$state/logs/$1.stream.jsonl" ago="$2" w
  shift 2
  mkdir -p "$state/logs"
  echo '{"type":"system","subtype":"init"}' > "$f"
  for w in "$@"; do
    jq -cn --argjson w "${w%%:*}" --arg f "${w#*:}" --argjson r "$week_reset" \
      '{type: "rate_limit_event", rate_limit_info: {unifiedWindows: ({five_hour: {utilization: 0.1, resetsAt: ($r - 3600)},
         seven_day: {utilization: $w, resetsAt: $r}}
         + (if $f == "" then {} else {seven_day_overage_included: {utilization: ($f | tonumber), resetsAt: $r}} end))}}' >> "$f"
  done
  touch -t "$(date -r "$((now - ago))" +%Y%m%d%H%M.%S)" "$f"
}

setup
usage_rec 5000 my-app 40 60
usage_rec 4000 other-app 43 61
usage_rec 3000 my-app 45 63
usage_rec 2000 other-app 50 63
assert_eq "週の枠の増えた分を、記録の続く2件の差から足し合わせる" '{"seven_day":10,"fable":3}' \
  "$(q '.usage | {seven_day: .seven_day.total, fable: .fable.total}')"
assert_eq "記録の範囲と件数を出す" "{\"from\":$((now - 5000)),\"to\":$((now - 2000)),\"records\":4}" \
  "$(q '.usage | {from, to, records}')"

setup
usage_rec 5000 my-app 90 70
usage_rec 4000 my-app 95 80
usage_rec 3000 my-app 3 2 $((week_reset + 7 * day))
usage_rec 2000 my-app 5 4 $((week_reset + 7 * day))
assert_eq "リセットをまたいだら、リセットのあとの値を増えた分とする" '{"seven_day":10,"fable":14}' \
  "$(q '.usage | {seven_day: .seven_day.total, fable: .fable.total}')"

setup
usage_rec 5000 my-app 40 60
usage_rec 4000 my-app 42 61 $((week_reset - 1))
usage_rec 3000 my-app 44 62
event 2900 my-app start "企画"
stream my-app-20261122-111000 2500 "0.44:0.62" "0.46:0.63"
jq -c --argjson r "$((week_reset - 1))" 'if .type == "rate_limit_event" then .rate_limit_info.unifiedWindows.seven_day.resetsAt = $r else . end' \
  "$state/logs/my-app-20261122-111000.stream.jsonl" > "$tmp/s" && head -n 2 "$tmp/s" > "$state/logs/my-app-20261122-111000.stream.jsonl" &&
  tail -n 1 "$tmp/s" | jq -c --argjson r "$week_reset" '.rate_limit_info.unifiedWindows.seven_day.resetsAt = $r' >> "$state/logs/my-app-20261122-111000.stream.jsonl"
touch -t "$(date -r "$((now - 2500))" +%Y%m%d%H%M.%S)" "$state/logs/my-app-20261122-111000.stream.jsonl"
usage_rec 2000 my-app 47 63
assert_eq "リセットの時刻が1時間以内しか動いていなければ、リセットとみなさない" '{"seven_day":7,"fable":3,"auto":2}' \
  "$(q '.usage | {seven_day: .seven_day.total, fable: .fable.total, auto: .seven_day.auto_dev}')"

setup
usage_rec 5000 my-app 40 ""
usage_rec 4000 my-app 42 60
usage_rec 3000 my-app 44 61
assert_eq "Fable の枠がない記録をはさむ2件は、Fable の枠では数えない" '1' "$(q '.usage.fable.total')"

setup
usage_rec 5000 my-app 40 60
event 4800 my-app start "#1 に着手"
stream my-app-20261122-104000 4500 "0.41:" "0.43:"
event 4400 other-app start "企画"
stream other-app-20261122-104500 4000 "0.43:0.61" "0.44:0.61" "0.46:0.63"
event 3900 my-app start "#2 に着手"
stream my-app-20261122-105500 3500 "0.46:" "0.47:"
usage_rec 3000 my-app 50 64
assert_eq "回の出力の最初と最後の差を、自動開発の回で使った分として役割ごとに足す" \
  '{"Engineer":{"runs":2,"used":3,"per_run":1.5},"Planner":{"runs":1,"used":3,"per_run":3}}' \
  "$(q '.usage.seven_day.roles')"
assert_eq "週の枠の増えた分を、自動開発の回で使った分と回のあいだに増えた分に分ける" '{"total":10,"auto_dev":6,"other":4}' \
  "$(q '.usage.seven_day | {total, auto_dev, other}')"
assert_eq "Fable の枠は、出力に Fable の枠が出た回だけを数える" \
  '{"total":4,"auto_dev":2,"other":2,"roles":{"Planner":{"runs":1,"used":2,"per_run":2}}}' "$(q '.usage.fable')"

setup
event 6000 my-app start "#1 に着手"
stream my-app-20261122-102000 5500 "0.30:" "0.39:"
usage_rec 5000 my-app 40 60
event 4800 my-app start "探索（調査）"
stream my-app-1-20261122-104000 4500 "0.41:" "0.42:"
event 4400 my-app start "探索（審査）"
stream my-app-2-20261122-104000 4000 "0.42:0.60" "0.44:0.62"
usage_rec 3000 my-app 45 62
event 2800 my-app start "#2 に着手"
stream my-app-20261122-112000 2500 "0.45:" "0.48:"
assert_eq "記録の範囲の中で始まった回だけを、名前に段の番号が付いた出力も含めて数える" \
  '{"Researcher":{"runs":2,"used":3,"per_run":1.5}}' "$(q '.usage.seven_day.roles')"

setup
usage_rec 5000 my-app 40 60
event 4800 my-app start "Engineer #1"
stream my-app-20261122-104000 4500 "0.41:" "0.43:"
event 4400 my-app start "Planner"
stream my-app-20261122-104500 4000 "0.43:0.61" "0.44:0.61"
event 3900 my-app start "Auditor"
stream my-app-20261122-105500 3600 "0.44:0.61" "0.45:0.62"
event 3500 my-app start "Researcher（審査）"
stream my-app-2-20261122-110000 3200 "0.45:0.62" "0.47:0.63"
event 3150 my-app start "Evaluator"
stream my-app-20261122-110500 3100 "0.47:0.63" "0.48:0.64"
usage_rec 3000 my-app 50 64
assert_eq "役割の名前で書いた着手からも、使った分の役割を決める" \
  '{"Auditor":{"runs":1,"used":1,"per_run":1},"Engineer":{"runs":1,"used":2,"per_run":2},"Evaluator":{"runs":1,"used":1,"per_run":1},"Planner":{"runs":1,"used":1,"per_run":1},"Researcher":{"runs":1,"used":2,"per_run":2}}' \
  "$(q '.usage.seven_day.roles')"

setup
usage_rec 5000 my-app 40 60
event 4800 my-app start "Auditor"
stream my-app-20261122-104000 4500 "0.41:0.60" "0.42:0.61"
event 4400 my-app start "Auditor（全体の回）"
stream my-app-20261122-104500 4000 "0.42:0.61" "0.45:0.64"
usage_rec 3000 my-app 50 64
assert_eq "使った分も、全体の回は Sweep として分ける" \
  '{"Auditor":{"runs":1,"used":1,"per_run":1},"Sweep":{"runs":1,"used":3,"per_run":3}}' "$(q '.usage.seven_day.roles')"

setup
usage_rec 5000 my-app 40 60
event 4800 my-app start "Tutor（仕入れ）"
stream my-app-1-20261122-104000 4500 "0.41:" "0.42:"
stream my-app-20261122-104000 4400 "0.42:" "0.44:"
usage_rec 3000 my-app 50 64
assert_eq "Tutor の回の使った分を、段ごとの起動を1回として Tutor に数える" \
  '{"Tutor":{"runs":2,"used":3,"per_run":1.5}}' "$(q '.usage.seven_day.roles')"

setup
usage_rec 3000 my-app 45 62
assert_eq "記録が2件より少なければ、使用量は null にする" 'null' "$(q '.usage')"

# ---- テキストの出力 ----

setup
event 600 my-app start "#1 に着手"
event 500 my-app pr "#2 PR"
out=$("$bin/claude-bot-stats" 2>/dev/null)
assert_eq "テキストでは、リポジトリと役割ごとに1行で出す" "1" "$(grep -c '^  Engineer  回 1  PR 1' <<< "$out")"

setup
event 3000 my-app start "企画"
event 2890 my-app rebuild "作り直し 2 回、500000 トークン"
event 2000 my-app start "#1 に着手"
out=$("$bin/claude-bot-stats" 2>/dev/null)
assert_eq "テキストでは、作り直しがあった役割の行に、作り直しの回数とトークン数を続けて出す" "1" \
  "$(grep -c '^  Planner  回 1  .*  失敗 0  作り直し 2 回（500000 トークン）$' <<< "$out")"
assert_eq "テキストでは、作り直しのない役割の行には出さない" "1" "$(grep -c '^  Engineer  回 1  .*  失敗 0$' <<< "$out")"

setup
event 3000 my-app start "#1 に着手"
event 2900 my-app fail "#1: 前の回が途中で止まっていました"
event 2800 my-app fail "#1: gh で Issue を取得できません"
event 2700 my-app fail "#1: 前の回が途中で止まっていました"
event 2000 my-app start "探索（審査）"
event 1900 my-app notice "探索（お題）: 案 5 件、採用 2 件"
FAKE_PRS="[$(review 1 "" "$(needs_check "$rule")")]"
FAKE_ISSUES="[$(issue 1 600 OPEN app/github-actions)]"
out=$("$bin/claude-bot-stats" 2>/dev/null)
assert_eq "テキストでは、失敗の理由を役割の行の下に多い順に字下げして出す" \
  "$(printf '  Engineer  回 1  PR 0  Issue 0  判断待ち 0  失敗 3\n    前の回が途中で止まっていました  2\n    gh で Issue を取得できません  1')" \
  "$(grep -A2 '^  Engineer' <<< "$out")"
assert_eq "テキストでは、Researcher の行に案と採用の数を続けて出す" "1" "$(grep -c '^  Researcher  回 1  .*  失敗 0  案 5  採用 2$' <<< "$out")"
assert_eq "テキストでは、Reviewer の行に要確認の内訳と古くなった記述の Issue を続けて出す" "1" \
  "$(grep -c '要確認 1  レビュー前 0  決まりで要確認 1  判断で要確認 0  古くなった記述の Issue 1（開 1）$' <<< "$out")"

setup
engineer_models
FAKE_PRS="[$(review 30 "" "$(needs_check "$rule")"),$(review 31 "" "$(needs_check "$judged")")]"
event 500 my-app notice "開いている自動開発の PR が上限（2 件）に当たったので、Engineer の回を見送る"
out=$("$bin/claude-bot-stats" 2>/dev/null)
assert_eq "テキストでは、Engineer の失敗の理由の下に、モデルごとの行と見送りの行を出す" \
  "$(printf '    claude が終了コード 1 で止まりました  1\n    opus  回 2  PR 1  判断待ち 1  失敗 0  時間の中央値 15m  要確認 1（決まり 1・判断 0）  CI の直し 0  中国語の直し 0  LLM機に届かず戻した 1\n    qwen  回 3  PR 2  判断待ち 0  失敗 1  時間の中央値 35m  要確認 1（決まり 0・判断 1）  CI の直し 1  中国語の直し 1  LLM機に届かず戻した 0\n    見送り  LLM機のロック 0  LLM機をほかの処理が使用 0  PR の上限 1')" \
  "$(grep -A4 '^  Engineer' <<< "$out" | tail -n 4)"
out=$("$bin/claude-bot-stats" --since 2026-11-20 --until 2026-11-22 2>/dev/null)
assert_eq "テキストでは、期間を指定したら、始まりと終わりの日付を出す" "2026-11-20〜2026-11-22" "$(head -n 1 <<< "$out")"
setup
event 3000 my-app start "Engineer #1（qwen）"
FAKE_GH_FAIL=1
out=$("$bin/claude-bot-stats" 2>/dev/null)
assert_eq "テキストでは、時間と要確認がわからなければ「-」と出す" "1" \
  "$(grep -c '^    qwen  回 1  PR 0  判断待ち 0  失敗 0  時間の中央値 -  要確認 -  CI の直し 0' <<< "$out")"

setup
usage_rec 5000 my-app 40 60
event 4800 my-app start "企画"
stream my-app-20261122-104000 4500 "0.41:0.60" "0.44:0.63"
usage_rec 3000 my-app 50 64
out=$("$bin/claude-bot-stats" 2>/dev/null)
assert_eq "テキストでは、週の枠と Fable の枠の内訳を、役割ごとの1回あたりと一緒に出す" \
  "$(printf '  週の枠  増えた分 10%%  自動開発の回 3%%  回のあいだ 7%%\n    Planner  回 1  計 3%%  1回あたり 3%%\n  Fable の枠  増えた分 4%%  自動開発の回 3%%  回のあいだ 1%%\n    Planner  回 1  計 3%%  1回あたり 3%%')" \
  "$(grep -A3 '^  週の枠' <<< "$out")"

setup
out=$("$bin/claude-bot-stats" 2>/dev/null)
assert_eq "テキストでは、記録が足りなければそう出す" "1" "$(grep -c '^  使用率の記録が2件より少ないので、集計できません$' <<< "$out")"

echo
if [ "$failures" -eq 0 ]; then
  echo "すべて成功"
else
  echo "$failures 件失敗"
  exit 1
fi
