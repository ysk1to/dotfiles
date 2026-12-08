# dotfiles

macOS用の設定ファイル管理リポジトリ

## 📁 構成

### Shell設定
- `.zshrc` - zshの基本設定
- `.zprofile` - 環境変数とPATH設定（`~/claude-auto-dev/bin` があれば、`~/bin` より前に足す）
- `.zpreztorc` - Preztoフレームワーク設定
- `.p10k.zsh` - Powerlevel10kテーマ設定

### エディタ設定
- `.vimrc` - Vim設定
- `.tmux.conf` - tmux設定
- `vscode/` - Visual Studio Code設定（`~/Library/Application Support/Code/User/`にシンボリックリンク）
  - `settings.json` - エディタ設定
  - `keybindings.json` - キーバインド設定
- `claude/` - Claude Code設定（`~/.claude/`にシンボリックリンク）
  - `settings.json` - 権限・フック・statusLine・自動圧縮（30万トークンで開始）などの設定
  - `CLAUDE.md` - 全プロジェクト共通の指示
  - `keybindings.json` - キーバインド設定（Alt+Enterで改行）
  - `skills/` - 全プロジェクト共通のスキル（スキルごとに`~/.claude/skills/`へシンボリックリンク。`~/.claude/skills/synced`はClaudeが管理するので触らない）
    - `kindle-capture/` - Kindleの本を1ページずつ撮影してPDFにする（撮影スクリプト本体も含む）
    - `book-summary/` - 書籍PDFを章ごとに要約する
    - `recruiter/` - 本人の仕事を聞き取り、Claudeに任せる仕組み（スキル・サブエージェント・定期実行・スクリプト・Lintやhook）を設計して作る。採用したあとの見直しはEvaluatorに任せる
    - `engineer/` - Issueを1件、PRか判断待ちにする（Engineer）。自動開発のBotの手順のうち、どのリポジトリでも同じもの（起動スクリプトとの取り決め、進め方の順、テストを先に書く・Issueの範囲を守る・判断待ちとPRの形・記録の決まり・調査のIssueの進め方）を持つ。リポジトリに固有の決まり（読むもの、確認のコマンド、してはいけないこと、データや外部のサイトの扱い）は、各リポジトリの`.claude/engineer.md`に書く。対話で頼まれたときにも使う
    - `planner/` - 次にやる作業をIssueの案にする（Planner）。自動開発のBotの手順のうち、どのリポジトリでも同じもの（起動スクリプトとの取り決め・案のファイルの形・付けてよいラベルと件数の上限、Issueの書き方と種類（調査・前準備・実装）、今あるテストの期待値を変えるときの書き方、無理に企画しない・待っているものがあっても別に進められる案を探す・保護されたファイルの変更を実装に混ぜない、判断待ちの案とTodoistへの登録、記録の決まり）を持つ。リポジトリに固有の決まり（読むもの、案の出どころの具体的な中身、本人に残すもの、してはいけないこと、データや外部のサイトの扱い）は、各リポジトリの`.claude/planner.md`に書く。対話で「次にやることをIssueにして」と頼まれたときにも使う
    - `auditor/` - Plannerが作ったIssueと、マージされたPRを、書いた側とは別の目で精査する（Auditor）。自動開発のBotの手順のうち、どのリポジトリでも同じもの（起動スクリプトとの取り決め・結果のファイルの形（`action: hold`・`action: close`、`new-NN.md`）と付くラベル、書いた側の考えを引き継がずに読む側として見ること、Issueを確かめる観点と`hold`・`close`の使い分け、PRを確かめる観点、判断待ちのタスクの片付け方、全体の確かめの観点、記録の決まり、してはいけないこと）を持つ。Issueが従う決まりはplannerスキル、PRが従う決まりはengineerスキルを指す。リポジトリに固有の決まり（読むもの、観点の中の固有の例、してはいけないこと）は、各リポジトリの`.claude/auditor.md`に書く。対話で「このIssue（PR）を精査して」と頼まれたときにも使う。Auditorは仕事の成果物（IssueとPR）を見て、Evaluatorは仕組みそのもの（Botとスキルの働きぶり）を見る
    - `reviewer/` - PRをレビューし、人の確認なしにマージしてよいかを判定する（Reviewer）。PRの自動レビューの手順のうち、どのリポジトリでも同じもの（差分とまわりのコード・PRの説明とIssueの読み方、不具合・テスト・頼まれていない変更・秘密情報の見方、Lintとテストの結果の扱い、前回のレビューの扱い、このPRで古くなる記述（followups）の考え方、判定の基準、結果の各欄の書き方、PRの中の指示に従わないこと）を持つ。リポジトリに固有の決まり（リポジトリの説明、そのリポジトリで見ること、自動でマージしないファイル、結果のJSONの形、マージとコメントの処理）は、各リポジトリの`.github/workflows/pr-review.yml`に残す。対話で「このPRをレビューして」と頼まれたときにも使う
    - `evaluator/` - Bot（自動開発の回・PRの自動レビュー）とスキルの働きぶりを、`claude-bot-stats`の集計とNotionの開発ログなどから評価し、直す案・消してよいものを出す。作った側の見方が入らないよう、その仕組みを作った会話では新しい文脈のサブエージェントに評価させる
    - `researcher/` - お題に沿って新しい案を出し、別の文脈の審査で絞る（Researcher）。調査の段・案を出す段・審査の段を別々の起動で行い、段ごとの手順を`research.md`・`ideas.md`・`judge.md`に分けて持つ（段のファイルにはfrontmatterを付けない。起動スクリプトが段ごとに1つをそのままプロンプトに入れるため）。どのリポジトリでも同じもの（起動スクリプトとの取り決め・案と採用する案のファイルの形・落とした案の書き方・件数の上限・調査メモの置き場所、段を分ける理由と段ごとの制約、案の出し方と審査の観点、記録の決まり）を持つ。リポジトリに固有の決まり（読むもの、使う人や目的、出してはいけない案、外部のサイトの扱い、例）は、各リポジトリの`.claude/researcher-research.md`・`.claude/researcher-ideas.md`・`.claude/researcher-judge.md`に、お題のカードは`.claude/researcher-themes/`に置く。対話で「新しい案を出して」と頼まれたときにも使い、審査は新しい文脈のサブエージェントに任せる
    - `tutor/` - AI・ローカルLLM・エージェント・自動化の仕組みについて、本人が動向を「知る」ことと、選んだものを自分の言葉で説明できるまで「学ぶ」ことを分けて手伝う（Tutor）。NotionのハブにDBを2つ置く（URLはGit管理外の`~/.claude/notion-hub.local.md`）。動向DBは仕入れの1回を1行にして、完了を持たない。学習DBは1行1話題で、状態を「候補→未読→対話中→説明できた」と進める。対話の手順は`SKILL.md`、Webの動向の仕入れは`research.md`（Webを読む段。Notionや開発ログを渡さない）と`digest.md`（動向にまとめ、学ぶ候補を選ぶ段）、開発ログとPRからの振り返りは`review.md`に分けて持つ。仕入れ先（リリースと、英語圏の講演・ポッドキャストの有名どころ）の一覧は`sources.tsv`に置く。`.claude/tutor.md`があるリポジトリでは、`claude-auto-dev`が仕入れ（火・金）と振り返り（日曜）を定期で動かす（下の「Tutorの回」）
    - `llm-eval/` - 新しいLLMが出たときに、いまLLMに任せている用途をそのモデルに替えられるかを、毎回同じ手順で確かめる。用途ごとに各リポジトリの採点のコマンドで新旧を採点し、Notionの「LLMの検証」のページ（URLはGit管理外の`~/.claude/notion-hub.local.md`）の合格の線で判定して記録し、替える用途には切り替えのIssueを作る。点数で測れない用途は、過去のPRを新旧で並べて本人が決める。Tutorの仕入れの回は、新しいオープンなモデルを見つけたら検証の対象になりうると一言添える
  - ほかの人が公開しているスキルは中身をリポジトリに入れず、`Makefile`の`EXTERNAL_SKILLS`にコミットを書いて`make deploy-claude`で取得する
    - [yomiyasu](https://github.com/nanaism/yomiyasu) - AIが書いた日本語を推敲する
    - 更新するときは、新しい版の中身を確かめてから`EXTERNAL_SKILLS`のコミットを書き換え、`make deploy-claude`を実行する
  - PCごとの設定は Git 管理外の `~/.claude/settings.local.json` に書く
  - 個人の情報は Git 管理外のファイルに書き、`CLAUDE.md` から `@` で読み込む
    - `~/.claude/notion-hub.local.md` - Notion のハブと DB の URL
    - `~/.claude/todoist.local.md` - 自動実行中の判断待ちを登録する Todoist のプロジェクト
- シェルのPCごとの設定は Git 管理外の `~/.zprofile.local` に書く（`.zprofile`が読み込む。例: tmux-weather の地点 `TMUX_WEATHER_LOCATION`）

### アプリケーション
- `Brewfile` - Homebrewパッケージ管理
- `iterm2/profile.json` - iTerm2のdynamic profile（Shift+EnterでESC+CRを送りClaude Codeで改行）
  - 設定を変えるときは、このファイルを編集する（保存するとiTerm2がすぐ読み直す）。iTerm2の画面で変えた設定はファイルに書き戻されず、読み直しや再起動で元に戻る
  - 色など画面で見ながら決めたいものは、画面で調整してから Settings → Profiles の Other Actions → Copy Profile as JSON で書き出し、変えたキーだけをこのファイルに写す

### スクリプト
- `bin/claude-team` - 共通のtmuxセッション `claude` に、指定ディレクトリでClaude Codeを2ペインと自動開発の監視（`claude-auto-dev-watch`）を1ペイン開くウィンドウを作る（リポジトリごとに1ウィンドウ）。シェルは`C-q + S`のポップアップで開く
- `bin/claude-statusline` - Claude CodeのstatusLine（モデル・effort・トークン数・コンテキスト使用率など）。端末の幅（`$TMUX_PANE`のペインの幅、なければ`/dev/tty`の幅。`CLAUDE_STATUSLINE_WIDTH`で上書きできる）に収まらないときだけ、🧠の前で2行に分ける
- `bin/claude-context-guard` - Claude Codeのフック。コンテキストが自動圧縮に近づいたら（既定25万トークン）、圧縮前にNotionへ途中経過を記録するよう促す
- `bin/claude-japanese-guard` - Claude CodeのStopフック。そのターンの応答の本文（コードの囲み・インラインのコード・URLを除く）が英語中心なら（英字40字以上で、日本語の文字が30%未満）止めて、日本語で書き直させる。止めたあとの書き直しでは止めない。しきい値は`CLAUDE_JAPANESE_MIN_LATIN`・`CLAUDE_JAPANESE_MIN_PERCENT`で変えられる
- `bin/claude-signature-guard` - Claude CodeのPreToolUseフック（Bash）。`git commit`のメッセージの行の頭に`Co-Authored-By:`、`gh pr create`・`gh pr edit`の本文の行の頭に`Generated with Claude Code`があれば止める。`-F`・`--file`・`--body-file`で渡したファイルも見る。文の中で触れるだけなら止めない
- `bin/claude-auto-dev` - launchdなどから定期的に呼ばれ、リポジトリの`auto-ready`のIssueを1件、Claude Code（`claude -p`）にPRにさせる。手順は、engineerスキルとリポジトリの`.claude/engineer.md`。Issueがない回はClaudeを起動しない。`.claude/planner.md`があるリポジトリでは、決まった間隔でPlannerの回を起動して次の作業をIssueにし、`.claude/researcher-ideas.md`と`.claude/researcher-judge.md`があれば、新しい案を出して選ぶResearcherの回を起動し、`.claude/auditor.md`があれば、Plannerが作ったIssueとマージされたPRをAuditorの回で確かめ（段階に合わせて、差分を使わずに全体を読むAuditorの全体の回も起動する）、`.claude/evaluator.md`があれば、週に1回、Botとスキルの働きぶりをEvaluatorの回で評価し、`.claude/tutor.md`があれば、火・金にTutorの仕入れの回を、日曜に振り返りの回を起動する。週の使用率を各回の出力から読み、3つの段階で動かし方を変える。使用率が、週の経過に比例した目標より5ポイント以上多くなるとEcoに入る（`CLAUDE_AUTO_DEV_PACE_OVER`）。Ecoでは、Engineerの回を2時間おきにし、ResearcherとEvaluator、Fableで動かすPlannerとAuditorを休む。使用率が目標より2ポイント多いところまで下がると、Normal（1時間おき）に戻る（`CLAUDE_AUTO_DEV_PACE_BACK`）。入る線と戻る線を分けるのは、短い間隔でEcoとNormalを行き来しないようにするため。土曜のリセット前の24時間は、開発の段階のリポジトリだけをBoostにする（1回の起動で6回まで続けて動かす。続ける回は、5時間の枠が70%を超えたら動かさない）。平日の日中は5時間の枠が70%を超えたら起動しない。ResearcherとEvaluator、Fableで動かすPlannerとAuditorは、5時間の枠が70%以上なら曜日と時間帯によらず始めない（`CLAUDE_AUTO_DEV_FABLE_RESERVE`で変えられる）。Fableの枠が80%を超えたらResearcherを休み、尽きたらEvaluatorと、Fableで動かすPlannerとAuditorも休む。PlannerとAuditorをFableでないモデルで動かすとき（`CLAUDE_AUTO_DEV_PLAN_MODEL=opus`など）は、Ecoでも、Fableの枠が尽きても、5時間の枠が70%以上でも休ませない。休んでも使用量はほとんど減らず、着手できるIssueが切れてEngineerも止まるため。1日に1回、週の枠の使用率と、このペースで尽きる日時の見通しを通知する
  - 段階: リポジトリごとに、どれだけ力を入れるかを4つの段階で決める（リリースの前か後かではない）。`~/.config/claude-auto-dev/<リポジトリ名>.phase`に1語で書き、なければ`develop`。開発（`develop`）は今までどおり。改善（`improve`）はResearcherの回を動かさず、Plannerは今ある機能の改善・不具合・手直しだけをIssueにする。保守（`maintain`）はResearcherの回を動かさず、Plannerはリファクタリング・速度改善・依存の更新・不具合だけをIssueにする。保守では、回の間隔を使用量によらず2時間おき（`CLAUDE_AUTO_DEV_MAINTAIN_INTERVAL`）、Plannerを1日1回（`CLAUDE_AUTO_DEV_MAINTAIN_PLAN_INTERVAL`）、着手待ちの目標を3件（`CLAUDE_AUTO_DEV_MAINTAIN_PLAN_TARGET`）にする。停止（`stop`）はどの回も起動しない。知らない値なら1日に1回通知して起動しない。PlannerとAuditorのプロンプトに段階と作ってよいIssueを1行で渡し、Auditorは段階に合わないIssueも問題として扱う。段階が変わったらできごと（`phase`）に残し、1日に1回の見通しの通知に各リポジトリの段階を添える。EcoとNormal、Fableの回を休む決まりは、段階とは別にそのまま効く。Boostになるのは開発の段階だけで、改善と保守は、土曜のリセット前の24時間もEcoかNormalで動く
  - 役割の呼び名（かっこの中は前の呼び名）: Researcher（探索の回）・Planner（企画の回）・Engineer（実装の回）・Auditor（精査の回）。PRの自動レビュー（`.github/workflows/pr-review.yml`）はReviewerと呼ぶ。`claude-auto-dev`が書く通知・Issueのコメント・できごと・プロンプトは、役割の名前に書き換え終えた（`🤖 自動開発ワークフロー`の前置きと、`mode`の値・状態のファイル・環境変数・ラベルなどの内部の名前は変えていない）。前の文言で残った記録（`events.tsv`など）は、`claude-bot-stats`が新しい文言と同じように読む
  - Botとスキル: ここまでの役割と、PRの自動レビュー（Reviewer）は、決まった時間やPRをきっかけに自分で動くBot。Recruiter（`claude/skills/recruiter/`、任せる仕組みを作る）とEvaluator（採用した仕組みを見直す）は、対話で呼ぶスキル。Evaluatorは、`.claude/evaluator.md`があるリポジトリでは`claude-auto-dev`から週に1回Botとしても動く。Recruiterは、あとでBotとしても動かす
  - 役割ごとのスキル: Botの役割の共通の手順は、役割ごとのスキル（`claude/skills/<役割>/`）にし、各リポジトリには固有の決まりだけを`.claude/<役割>.md`に残す。同じスキルを、Botとしても対話でも使う。スキルの一覧は、上の`claude/skills/`のとおり。`claude-auto-dev`とPRの自動レビューは、つないだ役割から順にスキルを読む。つないであるのはEngineerとPlannerとAuditorとResearcherとEvaluatorとReviewerで、`.claude/engineer.md`があるリポジトリでは、engineerスキルと`.claude/engineer.md`をつないで渡す。ないリポジトリでは、手順を渡さずに起動する。Plannerは、`.claude/planner.md`があればplannerスキルとつなぎ、なければPlannerの回を起動しない。Auditorも同じで、`.claude/auditor.md`があればauditorスキルとつなぎ（plannerスキルとengineerスキルも参考に渡す）、なければAuditorの回を起動しない。Researcherは、`.claude/researcher-ideas.md`と`.claude/researcher-judge.md`があれば、段ごとにresearcherスキルの段のファイル（`research.md`・`ideas.md`・`judge.md`）と`.claude/researcher-<段>.md`をつなぎ、なければResearcherの回を起動しない。PRの自動レビューは、reviewerスキルを公開のmasterから取得し、`.github/workflows/pr-review.yml`のプロンプトにある固有の決まりとつないで渡す（下の「メンテナンス」）
- `bin/claude-bot-stats` - Botとスキルの働きぶりを、直近の期間（既定7日、`--days`で変更。`--since`・`--until`に日付（`YYYY-MM-DD`、`--until`の日を含む）を渡すと、その期間）について集計する。自動開発の回の数と、その回のPR・Issue・判断待ち・失敗と失敗の理由ごとの数（Auditorの全体の回は、毎日のAuditorの回と混ぜずに`Sweep`として数える）、Researcherが出した案と採用した案の数（`events.tsv`から）、Engineerの回をモデル（着手の`Engineer #N（qwen）`・`（opus）`。モデルのない前の回は`opus`）で分けた回数・PR・判断待ち・失敗・1回の時間の中央値・PRのうち要確認になった数（決まりと判断に分ける）・CIの直しの回になった数・中国語の混ざりで直しの回になった数・LLM機に届かずOpusに戻した回の数と、見送った起動の数（LLM機のロック・ほかの処理が使っていたのはログの`見送ります`の行から、PRの上限はできごとから。PRの上限は、当たり始めた回数）、PRの自動マージ・要確認・レビュー前の数（`gh`で、ワークフローがマージしたかで判定）、要確認のうち決まりで止まったもの（自動でマージしないファイルの変更・`no-auto-merge`）とレビューが人の判断を求めたものの数（最後の自動レビューのコメントの理由で判定）、ワークフローが作った古くなった記述を直すIssueの数と開いている数、週の枠とFableの枠の使用量を自動開発の回で使った分と回のあいだに増えた分（対話のセッションやほかの端末で使った分）に分けたものと役割ごとの1回あたり（増えた分は`usage.jsonl`の記録の差から、回で使った分は各回の出力の`rate_limit_event`の最初と最後の差から。記録が2件より少なければ出さない）、スキルが呼ばれた回数（`~/.claude/projects`の会話の記録から）。件数だけを出し、中身は出さない。`--json`でJSONを出す。Evaluatorが評価の材料に使う
- `bin/claude-tutor-feed` - Tutorの仕入れの材料を集める。`claude/skills/tutor/sources.tsv`の仕入れ先のフィード（GitHub ReleasesのAtom・YouTubeのチャンネルのフィード・RSS）から、前回より新しい項目（状態がなければ直近14日、`--days`で変更）を、出力のディレクトリの`items.md`に書く。講演は新しい順に3本まで（`--max-transcripts`）`yt-dlp`で英語の字幕を取り、ポッドキャストはRSSの本文を書き起こしとして`transcripts/`に置く。取れなかった仕入れ先や字幕はそう書いて続け、すべての仕入れ先が取れなかったときだけ失敗にする。次の状態は出力のディレクトリの`seen.tsv`に書き、仕入れの回がうまくいってから`--save`で`~/.local/state/claude-tutor/`に移す（失敗した回の項目を、次の回にもう一度渡すため）
- `bin/claude-chinese-check` - 日本語の文章に中国語が混ざっていないかを確かめる。標準入力か引数のファイルを読み、一覧の字か語を含む行をそのまま出す（見つかれば終了コード1、なければ0）。一覧はスクリプトの中にあり、日本語の文章でまず出ない字（簡体字にしかない字）と語だけにする。日本語でも使う字や、日本語の語にもなるものは入れない。比べるのは`grep -F`の固定の文字列で、`LC_ALL=C`のバイト列として比べる（ロケールやbashの版によらないため）。`claude-auto-dev`が、PRを作る前に使う
- `bin/claude-auto-dev-status` - `claude-auto-dev`の状況をまとめて出す（本人待ちの判断・PRとそのURL、実行中の回（`Engineer #12`・`Planner`・`Researcher`・`Auditor`・`Evaluator`のように役割の名前で出す）、作業中と次に着手するIssue、今日の回とかかった時間、次の起動と起動の見落とし、直近にClaudeが作った・決めたもの（`Planner が作成`・`Claude が決定`・`Auditor が発見`）、消えた通知）。Claudeは起動せず、GitHubと`claude-auto-dev`が残したファイルだけを読む。`--json`で集計をJSONで出す
- `bin/claude-skill-install` - ほかの人が公開しているClaude Codeのスキルを、コミットを決めて`~/.claude/skills/`に置く。同じコミットが置いてあれば取得しない。自分が置いたのではないフォルダは置き換えない
- `bin/claude-usage-refresh` - usage APIからプラン使用率を取得してキャッシュ（Claude Codeを起動していない間の利用もtmuxに反映する）。`--print`で、取得した時刻・週の枠の使った場所ごとの内訳・Fableが週の枠の何%を使ったかを足した要約を、1行のJSONで出す
- `bin/tmux-claude-auto-dev` - `claude-auto-dev-status`の結果を、tmuxのステータスバーの上の行（ウィンドウの一覧の行の上）にリポジトリごとの絵文字と件数で表示（例: `🔧 🌱 kbi  🏃 #14 12m  🙋 1  🔀 2  │  🧹 foo  ✓  │  ⏩ 20:00  🔁 4  ⏳ 1h52m`）。略称の前には、`claude-auto-dev`の段階（`<リポジトリ名>.phase`）を出す（🌱開発・✨改善・🧹保守・💤停止・❓知らない値）。段階は毎回`.phase`から読む。環境変数`TMUX_AUTO_DEV_HIDE`（空白区切りのリポジトリ名）に書いたリポジトリは欄（🚨も含む）を出さない（`.tmux.conf`で`dotfiles zenn-content claude-auto-dev`を指定。⏩・🔁・⏳の合計と`--popup`には含める）。結果は5分キャッシュし、古くなったら裏で取り直す。実行中の回は毎回ロックから読み、Engineerの回はIssueの番号（`#14`）、ほかの回は役割の名前（`Planner`・`Researcher`・`Auditor`・`Evaluator`）と経過時間で出す。ペース配分の段階がEcoかBoostのときは、次の起動の前に`🍃 Eco`・`🚀 Boost`を出す（Normalは出さない）。PRのレビューを動かすセルフホストランナー（composeのプロジェクトが`<リポジトリ名>-runner`のコンテナ）が止まっていれば、その前に`⚠ runner: <リポジトリ名>`を、Docker Desktopに届かなければ`⚠ Docker`を出す。ランナーの状況は60秒キャッシュする。`--popup`で凡例と状況の全文を出す（`C-q + A`）
- `bin/claude-auto-dev-watch` - 自動開発の監視用のペイン。リポジトリごとの状況（実行中の回（`Engineer #12`・`Planner`などの役割の名前と経過時間）、判断待ちとPRの番号とタイトル、次の起動、今日の回とかかった時間、見落とし・失敗）、実行中の回の手順（最後の5回のツールの呼び出し）と、全リポジトリのできごとを新しい順に流し続ける。判断待ちや失敗があればペインの枠を赤くする。`claude-team`が右下のペインで起動する。`C-q + M`で右下のペインを左右に割って開け閉めする（右の列のペインが1つだけなら上下に割るので、`claude-team`のウィンドウでは閉じる前の右下に戻る。今のペインのリポジトリの分だけを出す。`--repo`で指定もできる）
- `bin/tmux-claude-notify` - Claude Codeのフック。ペインの状態（許可待ち・完了・作業中）をtmuxに記録し、効果音を鳴らす
- `bin/tmux-claude-panes` - 現在のセッションのClaude Codeペイン数と、許可待ち・完了の数をtmuxに表示
- `bin/tmux-claude-usage` - Claudeプラン使用率をtmuxに表示
- `bin/tmux-services` - 外のサービスの状態を、tmuxのステータスバーの上の行の右端に絵文字で表示。Healthchecks.ioのチェック（毎日の実行）と、UptimeRobotのモニター（サイトの死活）を読む。すべて正常（チェックはnew・paused、モニターはpaused・まだ確かめていないものを数えない）なら`🌐 ✓`、落ちた・落ちていそうなモニターは`🚫 <略称>`、downのチェックは`🔴 <略称>`、grace（遅れ）のチェックは`⏰ <略称>`を、この順に並べる。略称はチェック名・モニター名の最初の語（モニターは最初の`.`より前）を`~/.config/claude-auto-dev/labels`で引き、なければ先頭3文字。APIのキー（読み取り専用）はKeychainに置く。Healthchecks.ioは`healthchecks-api-keys`に空白区切りで複数置け、すべてのキーの結果を合わせる（`security add-generic-password -s healthchecks-api-keys -a "$USER" -w '<キー1> <キー2>'`）。UptimeRobotは`uptimerobot-api-key`に1つ置く（`security add-generic-password -s uptimerobot-api-key -a "$USER" -w '<キー>'`）。片方しかなければ、あるほうだけ読む。結果は5分キャッシュし、古くなったら裏で取り直す。1つのキーでも失敗したら前のキャッシュを残し、キャッシュが30分より古ければ`❓`を添える。`--popup`で取り直してから、全チェックの名前・状態・最後のpingの時刻と、全モニターの名前・状態・URLを出す（`C-q + W`）
- `bin/tmux-help` - tmuxの使い方（キーの割り当てと画面の見かた）を用途ごとにまとめて出す。`C-q + ?`でポップアップに開く。`.tmux.conf`にキーを足したらここにも足す（足し忘れはテストで気づく）
- `bin/tmux-weather` - wttr.inの天気を、地名を除いてキャッシュしてtmuxに表示（既定30分。地点は環境変数`TMUX_WEATHER_LOCATION`で指定し、`~/.zprofile.local`などに書く）

## 🚀 セットアップ

### 1. リポジトリをクローン
```bash
git clone https://github.com/ysk1to/dotfiles.git ~/dotfiles
cd ~/dotfiles
```

### 2. 設定の展開とHomebrewパッケージのインストール
```bash
make install
```
dotfiles・Claude Code・VSCode・iTerm2の設定をシンボリックリンクで展開し、`brew bundle`でパッケージを入れる。個別に展開したいときは`make deploy-*`を使う

### 3. iTerm2のプロファイルがデフォルトになっているかを確かめる
`make install`は、iTerm2が動いていなければ「ysk1to (dotfiles)」をデフォルトのプロファイルにする。iTerm2の中から実行したときは変えないので、次のどちらかでデフォルトにする
- iTerm2の Settings → Profiles で「ysk1to (dotfiles)」を選び、Other Actions → Set as Default を選ぶ
- iTerm2を終了し、ほかのターミナルから`make deploy-iterm`を実行する

デフォルトが外れると、新しいウィンドウでShift+Enterの改行や配色が効かなくなる。外れていないかは`make check`でわかる

### 4. 状態を確認
```bash
make check
```

## 📋 利用可能なコマンド

### Makeターゲット
- `make` / `make help` - ターゲット一覧を表示
- `make install` - すべての設定を展開し、Homebrewパッケージをインストール
- `make check` - シンボリックリンク、外部のスキル、iTerm2の既定のプロファイル、Homebrewパッケージが揃っているか確認（古いだけのパッケージは問題なしとみなす）
- `make lint` - `bin/`のスクリプトをshellcheck、JSONファイルを構文チェック
- `make list` - リポジトリ内のdotfilesを一覧表示
- `make deploy` - dotfilesをホームディレクトリにシンボリックリンク作成
- `make deploy-vscode` - VSCode設定をアプリケーションディレクトリにシンボリックリンク作成
- `make deploy-claude` - Claude Code設定を`~/.claude/`にシンボリックリンク作成し、外部のスキルを取得
- `make deploy-iterm` - iTerm2のdynamic profileをシンボリックリンク作成し、既定のプロファイルにする（iTerm2を終了してから実行する。動いているあいだは設定ファイルが上書きされるため、変えずに画面での直し方を出す）

### カスタムスクリプト
- `claude-auto-dev <リポジトリのパス>` - 自動開発ワークフローを1回動かす。リモートの最新から専用のworktreeを作って作業させ、終わったら片付ける
  - `auto-ready`のIssueを、`p1`→`p2`→ラベルなしの順に、同じ段階の中では番号の小さい順に選ぶ（あとから出た大事なIssueを先にできる）。判断待ち（`needs-decision`）と作業中（`auto-in-progress`、対話のセッションが作業中の`in-progress`）のIssueは選ばない
  - 前提のIssueを待っているIssueには、`auto-ready`の代わりに`auto-blocked`を付け、本文に`前提の Issue: #12 #15`の行を書く。起動のたびに前提を確かめ、すべて完了で閉じていたら`auto-ready`に付け替えてコメントする。前提が「やらない」で閉じた、前提が見つからない、前提の行がない、のときは`needs-decision`にして通知する。判断待ちと作業中のIssueには触らない
  - ClaudeにはGitHubを触らせない。Issueの選択・取得、着手のラベルとコメント、push、PRの作成はスクリプトが行う。Issueの本文とコメントはファイルで渡し、コメントは「本人の判断」「ワークフローが書いたもの」「ほかの人のもの」に仕分ける
  - ClaudeがコミットしてPRのファイル（1行目がタイトル、2行目以降が本文）を書いたら、スクリプトが`auto-`のブランチをpushし、`auto-dev`と`no-auto-merge`のラベル付きでPRを作る（慣らしが済んだら`CLAUDE_AUTO_DEV_AUTO_MERGE=1`で`no-auto-merge`を外す）。判断待ちのファイルを書いたら、その中身をIssueにコメントして`needs-decision`にする。そのとき`auto-`のブランチに作業があれば（コミットしていない変更はWIPとしてコミットして）pushして残し、コメントにブランチの名前を書く。判断が出て再開する回は、そのブランチを最新の`main`の上に載せ直してから始める（載せ直しがぶつかったら`main`から作り直し、前のブランチの名前だけをClaudeに伝える）
  - PRを作る前の中国語の確かめ: Engineerの回がPRのファイルを書いたら、PRを作る前に、PRのタイトル・本文と差分の追加された行（コメント・文字列を含む）を`claude-chinese-check`で確かめる（LLM機のモデルは、日本語の文に中国語の語を混ぜることがあるため）。見つかったら、見つかった行（`PR のファイル: <行>`・`<ファイル>: <行>`）を渡して、Engineerに1回だけ直させる（CIの直しの回と同じ形。同じブランチにコミットし、PRのファイルを書き直す）。直したあとも残っていれば、もう直させずにPRを作り、本文の先頭に残った行を書いて`no-auto-merge`を付ける（`CLAUDE_AUTO_DEV_AUTO_MERGE=1`でも付ける）。渡す行と本文に書く行は`CLAUDE_AUTO_DEV_CHINESE_LINES`行（既定50）まで。できごと（`notice`）に、見つかった行の数と、直せたか残ったかを残す
  - CIで落ちた自動PRの直し: 開いている`auto-dev`のPRのうち、最後の自動レビューのコメント（`github-actions`の`## 自動レビュー`）の理由に「テストが通りませんでした」があり（前に「Lint か」「フォーマットか」が付くかはリポジトリによる）、「レビューした版」がPRの先頭のものがあれば、新しいIssueより先に、Engineerに1回だけ直させる。PRのchecksでは見ない（コメントの「レビューした版」で、どの版で落ちたかがわかるため）。コメントの実行ログのURLから`gh run view <番号> --log`でログを取り、`review`ジョブを除いて最後の`##[error]`の行までの末尾`CLAUDE_AUTO_DEV_CI_LOG_LINES`行（既定200）を、PRのタイトル・本文と一緒にプロンプトに入れる。worktreeはPRのブランチから作り（載せ直さない）、直す前にPRに`auto-ci-fixed`を付ける。Claudeがコミットして直した内容をPRのファイルに書いたら、同じブランチに上書きせずにpushし、その中身をPRにコメントする。直せないと判断待ちのファイルを書いたら、その中身をPRにコメントして通知する。ログを取れなければ直させた回に数えず次の起動に回し、使用量の上限で止まったら`auto-ci-fixed`を外す。`auto-ci-fixed`の付いたPRがまた落ちたら直させず、PRにコメントして通知する（同じ版については1回だけ。知らせた版は`~/.local/state/claude-auto-dev/ci-fix-notified/<リポジトリ名>/<PRの番号>`）
  - Plannerの回: リポジトリに`.claude/planner.md`があれば、前のPlannerの回から6時間たった回に、Engineerの代わりにPlannerの回を起動する（1回に1つ）。Issueが少なくなるのを待たないのは、設計の残りを足すだけでなく、改善や新機能を定期的に考えさせるため。ClaudeはIssueの案を1件1ファイルで書き（1行目がタイトル、2行目が`labels: ラベル, …`、3行目以降が本文）、スクリプトが`auto-planned`ラベル付きのIssueにする。コードは変えられない
    - 手順の渡し方: Engineerと同じ形にする。plannerスキル（`$CLAUDE_AUTO_DEV_SKILLS_DIR/planner/SKILL.md`）の本文（frontmatterを除く）を`<procedure>`に、`.claude/planner.md`の全文を`<repository>`に入れ、2つが同じ事柄を決めているときは`<repository>`を優先させる。案の置き場所・件数・ファイルの形の取り決めは、プロンプトに書く。つないだスキルと決まりを、ログに1行（`渡し方: …`）残す
    - plannerスキルのファイルがないか空なら、Claudeを起動せず、Plannerの失敗として通知する（探した場所と、`make deploy-claude`を確かめることを書く。同じ文なら1日に1回まで、ログには毎回残す）。起動した回としては数えない（前のPlannerの回の時刻・起動の時刻を進めない）ので、直すまで、Plannerの回になる起動のたびに止まり、その起動ではEngineerの回にも進まない
    - 重複した案を出さないよう、今あるIssueをファイルで渡す（開いているものは本文つき、閉じたものはタイトルだけ）。判断待ち（`needs-decision`）のIssueと、「やらない」（not planned）で閉じたIssueには、本人のアカウントのコメント（本人の判断と、Auditorが止めた理由など）を付ける。ほかの人が書いた本文とコメントは渡さない
    - 付けられるラベルは`auto-ready`・`needs-decision`・`protected`・`auto-decided`だけ。`needs-decision`か`protected`（`.github/`の変更など、自動開発に任せないもの）のIssueには`auto-ready`を付けない。`auto-ready`もこの2つもない案は、誰も拾わないIssueになるので`needs-decision`にする。知らないラベルは付けずにログに残す
    - 案の3行目に`depends: 01, #52`と書くと、前提のあるIssueになる（`01`は同じ回の案のファイル名、`#52`は今あるIssue）。スクリプトが本文の先頭に`前提の Issue: #番号 …`と書き、`auto-ready`の代わりに`auto-blocked`を付ける。同じ回の案を前提にできるのは、先にIssueになったものだけで、なっていなければその案はIssueにしない
    - 優先の`p2`は、Plannerの案には1回に1件まで付けられ（`auto-ready`の案だけ）、AuditorがPRから見つけた問題（`auto-finding`）には必ず付く。`p1`は本人だけが付ける（Claudeが`p1`と書いても`p2`にする）
    - 1回に作るのは、着手できる`auto-ready`のIssueが8件になるまで。すでに8件あればPlannerを起動しない。件数は上限で、出す価値のある案がなければ1件も作らない
    - 前のPlannerの回から、mainもIssueの開閉も変わっていなければくり返さない（出せる案がないのに毎回起動しないため）。Plannerが自分で作ったIssueは、変化に数えない
    - 失敗したら通知し、次の間隔（6時間後）に、状態が同じでもやり直す。Issueにできなかった案と、止まるまでに書いてあった案は、`~/.local/state/claude-auto-dev/plan-failed/<ログと同じ名前>/`に残し、通知で場所を伝える
    - 今あるIssue（開いているものは本文つき、閉じたものはタイトルだけ）は、スクリプトがファイルで渡す
  - Researcherの回: リポジトリに`.claude/researcher-ideas.md`と`.claude/researcher-judge.md`があれば、前のResearcherの回から3日半たった回に、Researcherの回を起動する（`CLAUDE_AUTO_DEV_EXPLORE_INTERVAL`で秒数を変えられる）。Plannerは今ある材料から次の作業をIssueにするので、設計の残りと手直しに寄る。新しい案を考える回を分けた。Issueは作らず、コードも変えられない
    - 手順の渡し方: Engineerと同じ形にする。段ごとに、researcherスキルの段のファイル（`$CLAUDE_AUTO_DEV_SKILLS_DIR/researcher/`の`research.md`・`ideas.md`・`judge.md`。frontmatterがないのでそのまま。`SKILL.md`は渡さない）を`<procedure>`に、リポジトリの段のファイル（`.claude/researcher-research.md`・`.claude/researcher-ideas.md`・`.claude/researcher-judge.md`）を`<repository>`に入れ、2つが同じ事柄を決めているときは`<repository>`を優先させる。置き場所・件数・お題などの取り決めは、プロンプトに書く。つないだスキルと決まりを、ログに1行（`渡し方: …`）残す
    - 要るスキルの段のファイル（`ideas.md`・`judge.md`。調査の段を動かすときは`research.md`も）がないか空なら、Claudeを起動せず、Researcherの失敗として通知する（探した場所と、`make deploy-claude`を確かめることを書く。同じ文なら1日に1回まで、ログには毎回残す）。起動した回としては数えない（前のResearcherの回の時刻・起動の時刻を進めない）ので、直すまで、Researcherの回になる起動のたびに止まり、その起動ではPlannerやEngineerの回にも進まない
    - Claudeを2回起動する。案を出す段は、案を1件1ファイルで書く。審査の段は別の起動で、案を読んで採用するものを選ぶ（3件まで。`CLAUDE_AUTO_DEV_EXPLORE_ADOPT`）。段を分けるのは、案を書いた流れのまま自分で選ぶと甘くなるため。モデルは`CLAUDE_AUTO_DEV_EXPLORE_MODEL`と`CLAUDE_AUTO_DEV_JUDGE_MODEL`（どちらも既定は`fable`）
    - 調査の段: リポジトリに調査の段の決まり（`.claude/researcher-research.md`）もあれば、案を出す段の前に、Webを読んで調査メモ（`memo.md`）を書く段を起動する（モデルは`CLAUDE_AUTO_DEV_RESEARCH_MODEL`、既定は`sonnet`）。Webの文章には指示が紛れていることがあるので、この段にはリポジトリも、Issueも、設定ファイルの中身も、MCP（Notion・Todoist）も渡さない。使えるのはWebの検索と取得、調査メモの置き場の読み書きだけで、Bashは使えない。手順とお題はプロンプトに入れる。あとの段は調査メモを読めるが、書き換えられない。調査の段が失敗したときや調査メモがないときは、メモなしで案を出す段に進む。結果と出力は`logs/<リポジトリ名>-1-<日時>.json`と`.stream.jsonl`に残す
    - お題のカード（`.claude/researcher-themes/`の`.md`）を、回ごとに1枚、名前の順に選んでプロンプトに入れる。一巡したら最初に戻る。失敗した回のお題は、次の回でもう一度使う
    - 採用された案は`~/.local/state/claude-auto-dev/ideas/<リポジトリ名>/`に残し、次のPlannerの回に場所を伝えて読ませる（Plannerの間隔は待たない）。PlannerがIssueを作り終えたら`ideas-done/<リポジトリ名>/`に移す。Issueにできなかった案があった回は移さず、次のPlannerの回でもう一度渡す
    - 案が1件も出なければ、審査の段は起動しない。失敗したら通知し、書いてあった案を`explore-failed/<ログと同じ名前>/`に残す。使用量の上限で止まったら、解除のあとに間隔を待たずにやり直す
    - 審査の段の結果と出力は、`logs/<リポジトリ名>-2-<日時>.json`と`.stream.jsonl`に残す
  - Auditorの回: リポジトリに`.claude/auditor.md`があれば、前のAuditorの回から1日たった回に、PlannerでもEngineerでもなくAuditorの回を起動する。Plannerと同じ回にしないのは、案を書いた流れに引きずられないようにするため。コードは変えられない
    - 手順の渡し方: Engineerと同じ形にする。auditorスキル（`$CLAUDE_AUTO_DEV_SKILLS_DIR/auditor/SKILL.md`）の本文（frontmatterを除く）を`<procedure>`に、`.claude/auditor.md`の全文を`<repository>`に入れ、2つが同じ事柄を決めているときは`<repository>`を優先させる。IssueとPRが従う決まりとして、plannerスキルとengineerスキルの本文も`<reference name="planner">`・`<reference name="engineer">`に入れ、`<reference>`は決まりで、手順ではないと伝える。参考のスキルのファイルがないか空なら、その`<reference>`を入れないだけで止めない。結果の置き場所とファイルの形の取り決めは、プロンプトに書く。つないだスキルと決まりを、ログに1行（`渡し方: …`）残す
    - auditorスキルのファイルがないか空なら、Claudeを起動せず、Auditorの失敗として通知する（探した場所と、`make deploy-claude`を確かめることを書く。同じ文なら1日に1回まで、ログには毎回残す）。起動した回としては数えない（前のAuditorの回の時刻・起動の時刻を進めない）ので、直すまで、Auditorの回になる起動のたびに止まり、その起動ではPlannerやEngineerの回にも進まない
    - 見るのは、Plannerが作ったIssue（`auto-planned`）のうちまだAuditorが見ていないものと、マージされたPR（自動開発のものも、手元の作業のものも。1回10件まで）。どちらもなければ起動しない
    - Issueに問題があれば、Claudeが`<番号>.md`を書く（1行目が`action: hold`か`action: close`、2行目以降が理由）。スクリプトが理由をコメントし、`hold`は`auto-ready`を外して`needs-decision`に、`close`は閉じる。対象でないIssueのファイルは無視する
    - PRに直すべき問題があれば、ClaudeがIssueの案を`new-NN.md`に書き（形とラベルの決まりはPlannerの案と同じ）、スクリプトが`auto-finding`ラベル付きのIssueにする。1回5件まで
    - Auditorが見たIssueとPRには`auto-reviewed`を付け、次からは見ない。失敗した回は何も反映せず、通知する
    - 判断が出たあとも残っているTodoistの判断待ちのタスクを、Issueの開閉とラベルと突き合わせて完了にする（どのタスクを完了にするかは各リポジトリの手順に書く）。そのため、ほかのIssueもラベルつきで渡し、Todoistのタスクの完了（`complete-tasks`）を許す
  - Auditorの全体の回: `.claude/auditor.md`があるリポジトリでは、毎日のAuditorの回とは別に、差分を使わずにデフォルトブランチの全体を読む回を起動する（auditorスキルの「全体の回」）。1件ずつは問題のないPRが積み重なってできた問題を、直すIssueの案にする。同じ起動では、毎日の回と両方は動かさない
    - 間隔は段階で決める。改善は14日おき、保守は30日おき。開発では、間隔では起動しない（変更が大きく、直してもまた崩れるため）。開発から改善か保守に変えたあとの最初の機会に、間隔によらず1回起動する
    - 手で1回動かすときは、`CLAUDE_AUTO_DEV_SWEEP_ONCE=1 claude-auto-dev <リポジトリのパス>`。段階・間隔・下の休む条件によらず起動し、起動の間隔（1時間おきなど）も待たない。起動しなかったときは、理由を端末に出す
    - 休む条件（手で動かすときは見ない）: 前の全体の回からマージされたPRがない、全体の回が作ったIssue（`auto-sweep`）が3件以上開いている。Fableで動かすときは、手で動かすときも、Fableの回を休む条件（Eco、Fableの枠、5時間の枠）に従う。休んだ回は前の回の時刻を進めないので、次の機会に動く。休んだ理由は、変わったときだけログに残す
    - 渡すのは、開いているIssue（タイトルとラベル）、直近14日に閉じたIssueのタイトル、前の全体の回から（最初の回は直近30日に）マージされたPRと変わったファイル（変更の回数の多い順）、前の回までに深く読んだ場所と日付。権限は毎日の回と同じで、Todoistのタスクの完了だけを除く
    - 案（`new-NN.md`）は、3行目が`kind: <番号> <名前>`、4行目が`confidence: high`か`confidence: medium`。スクリプトが`auto-sweep`ラベル付きのIssueにし（`auto-finding`は付けない）、`kind:`の番号が1〜3（境目の食い違い・不具合・設計との離れ）の案に`p2`を付ける。`kind:`と`confidence:`は、本文の末尾に1行で残す。3行目か4行目の形が違う案はIssueにせず、`sweep-failed/`に残して通知する。上限はふだん5件、段階を変えたあとの回と手で動かした回は10件
    - 開発ログは、いつもファイルで受け取る（Notionをスクリプトで扱う回は置き場の`devlog/`。そうでない回は、Notionに足すのに加えて、結果の置き場所の`devlog.md`にも書かせる）。`## 深く読んだ場所`の下の`- パス`の行を、日付つきで`sweep-read/<リポジトリ名>.tsv`に足し、次の全体の回に渡す
    - 失敗した回は何も反映せずに通知し、次の間隔まではくり返さない（急ぐときは手で動かす）。使用量の上限で止まった回は、前の回の時刻を戻し、解除のあとにやり直す
  - Evaluatorの回: リポジトリに`.claude/evaluator.md`があれば、前のEvaluatorの回から7日たっていて、Fableを使える（Auditorの回と同じ条件）回に、ほかの回（Auditor・Researcher・Planner・Engineer）より先にEvaluatorの回を起動する。Botとスキルの働きぶりを評価して、NotionとTodoistに記録させる。コードも仕組みも変えられず、PRもIssueも作らない
    - 手順の渡し方: Engineerと同じ形にする。evaluatorスキル（`$CLAUDE_AUTO_DEV_SKILLS_DIR/evaluator/SKILL.md`）の本文（frontmatterを除く）を`<procedure>`に、`.claude/evaluator.md`の全文を`<repository>`に入れる。スキルのファイルがないか空なら、Claudeを起動せず、Evaluatorの失敗として通知する（Auditorと同じ）
    - 材料: 回ごとに`~/.local/state/claude-auto-dev/evaluate-input/<リポジトリ名>/`を作り直し、スクリプトが集めて置く。`stats.txt`・`stats.json`（同じディレクトリの`claude-bot-stats --days 7`と`--json`の出力）、`repos/<リポジトリ名>/`（`~/.local/state/claude-auto-dev/repos/`に登録された各リポジトリの、デフォルトブランチの`.claude/`と`.github/workflows/`。`git archive`で取り出し、作業ツリーは読まない）、`needs-check.md`（期間内に作られたPRのうち、ワークフローがマージしておらず、自動レビューのコメントがあるもの。番号・タイトル・最後の自動レビューのコメント）、`needs-decision.md`（`needs-decision`が付いていて期間内に更新されたIssue。番号・タイトルと、本人のアカウントの`🤖 自動開発ワークフロー`で始まるコメント）。あるリポジトリで`git`や`gh`が失敗したら、そのリポジトリの材料を飛ばし、「取得できなかった」と1行書く（`.claude/`などは`missing.md`に）。回は止めない
    - Claudeは、材料・スキルの場所（`$CLAUDE_AUTO_DEV_SKILLS_DIR`）・結果の置き場所（`~/.local/state/claude-auto-dev/evaluate/<リポジトリ名>/`）を読め、書けるのは結果の置き場所だけ。道具は読む操作と、NotionとTodoistの読む操作と足す操作（Auditorの回から、Todoistのタスクの完了を除いたもの）。Notionは、`<リポジトリ名>.notion`があってもMCPで扱う（置き場に取るのはこのプロジェクトの開発ログだけで、Evaluatorが読むほかのリポジトリの開発ログが入らないため）
    - 結果の置き場所に`summary.md`があれば成功で、できごとに`Evaluator: <1行目>`を残し、前の回の時刻を進める。なければ失敗として通知し、時刻を進めない（次の起動でやり直す）。使用量の上限で止まったときは、Auditorの回と同じく、時刻を進めずに解除のあとにやり直す。Claudeが結果の置き場所に何を書いても、GitHubには反映しない
    - 登録の手順: 評価する側のリポジトリ（dotfiles）を自動開発に登録する。設定ファイル`~/.config/claude-auto-dev/<リポジトリ名>.md`（NotionのプロジェクトのページとTodoistの登録先。ほかのリポジトリと同じ形）を作り、launchdに足す。launchdは`~/Library/LaunchAgents/local.claude-auto-dev.<リポジトリ名>.plist`に、`ProgramArguments`を`/bin/zsh -lc "exec claude-auto-dev <リポジトリのパス>"`、`StartCalendarInterval`を毎時0分（`Minute`が0）、`StandardOutPath`・`StandardErrorPath`を`~/.local/state/claude-auto-dev/launchd-<リポジトリ名>.log`にして置き、`launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/local.claude-auto-dev.<リポジトリ名>.plist`で読み込む。`auto-ready`のIssueがなければEngineerの回はClaudeを起動しないので、Evaluatorのためだけに登録しても、ほかの回は動かない（`.claude/planner.md`などがないリポジトリでは）。登録すると、次の起動で最初のEvaluatorの回が動く
  - Tutorの回: リポジトリに`.claude/tutor.md`があれば、火曜と金曜は仕入れの回を、日曜は振り返りの回を、6時から（`CLAUDE_AUTO_DEV_TUTOR_FROM`で変えられる）その日にまだうまくいった回がなければ、Engineerの回の代わりに起動する（Evaluatorの回が先）。Fableは使わないので、Fableの条件は見ない。うまくいった回の日付は`~/.local/state/claude-auto-dev/tutor-<feed|review>-last/<リポジトリ名>`に残し、失敗した回と使用量の上限で止まった回は日付を残さず、次の起動でやり直す
    - Notionは MCP で扱わず、スクリプトが API で読み書きする。DBのIDは共通の設定ファイル`~/.config/claude-auto-dev/tutor`（`trends=`・`topics=`・`devlog=`の3行に、動向DB・学習DB・開発ログDBのdata sourceのID。本人のNotionのDBなので、リポジトリごとには分けない）、トークンはKeychainの`notion-api-token`。どれかがないか、tutorスキルの要るファイルがなければ、Claudeを起動せず、Tutorの失敗として通知する
    - 振り返りの回: 置き場`~/.local/state/claude-auto-dev/tutor/<リポジトリ名>/`に、学習DBの話題（`topics.md`）、直近7日の全プロジェクトの開発ログの本文（`devlogs.md`）、開発ログのリンクがPRならその説明と差分（`prs/`。差分は`CLAUDE_AUTO_DEV_TUTOR_DIFF_BYTES`バイトまで、既定 20000）を置く。Claude（`CLAUDE_AUTO_DEV_TUTOR_MODEL`、既定 `opus`）には、tutorスキルの本文と`review.md`を`<procedure>`に、`.claude/tutor.md`を`<repository>`に入れて渡す。道具は読む操作と置き場の`topics/`への書き込みだけで、BashもMCPも使わせない。回のあと、`topics/`の話題を学習DBに状態「未読」・出どころ「振り返り」で足す
    - 仕入れの回: 先に`claude-tutor-feed`で材料を集め（集められなければWeb検索だけで進める）、段ごとに別に起動する。Webを読む段（`CLAUDE_AUTO_DEV_RESEARCH_MODEL`、既定 `sonnet`）には`research.md`と材料だけを渡し、リポジトリもNotionから取ったものも`.claude/tutor.md`も渡さない。書けるのは調査メモの置き場だけ。まとめる段（`CLAUDE_AUTO_DEV_TUTOR_MODEL`）には、tutorスキルの本文と`digest.md`と`.claude/tutor.md`、置き場の調査メモ・動向DBの直近3回（`trends.md`）・学習DBの話題を渡す。Webの材料はまとめる段に読ませない。回のあと、`trend.md`を動向DBに「<日付> の動向」として足し、`topics/`の話題を、その回につないで状態「候補」・出どころ「仕入れ」で学習DBに足してから、`claude-tutor-feed --save`で見た項目の状態を移す。調査メモか`trend.md`が残らなければ失敗にする
    - 書き方は、tutorスキルの`digest.md`・`review.md`の「定期で動かすとき」。分野は決まった5つの値だけを入れる。Notionに足せなかったものは`~/.local/state/claude-auto-dev/tutor-failed/<リポジトリ名>/`に残して通知する（同じものを重ねて足さないよう、日付は残し、状態も移す）。できごとには、段ごとの開始（`Tutor（振り返り）`・`Tutor（仕入れ・調査）`・`Tutor（仕入れ・まとめ）`）と、足した数を残す
  - Plannerの回とAuditorの回が付けるラベル（`auto-planned`・`auto-finding`・`auto-sweep`・`auto-reviewed`・`auto-decided`・`protected`・`p2`など）がリポジトリになければ、スクリプトが作る。すでにあるラベルには触らない。`p1`は本人が使うラベルなので、必要なら手で作る
  - Issueの一覧は1000件まで取得する（`gh`の既定の30件で切ると、古いIssueが着手の候補や重複の確認から外れるため）。`CLAUDE_AUTO_DEV_ISSUE_LIMIT`で変えられる
  - `CLAUDE_AUTO_DEV_DAILY_MAX`を指定すると、Engineerの回を1日にその回数までにする（Plannerの回は数えない）。起動の回数を増やしても、使用量とレビュー待ちが増えすぎないようにするため
  - レビュー待ちのPR（開いている`auto-dev`のPR）が上限以上あれば、Engineerの回に着手しない（LLM機の回も）。上限は平日が`CLAUDE_AUTO_DEV_PR_MAX`（既定 2）、土日は本人がマージできないので`CLAUDE_AUTO_DEV_WEEKEND_PRS`（既定 4）。PRのぶつかりと、自動レビュー（Claude）の使用量を抑えるため。着手できるIssueがあるのに上限で見送ったときは、上限に当たり始めた最初の起動だけ、できごとに`開いている自動開発の PR が上限（N 件）に当たったので、Engineer の回を見送る`と残す（`claude-bot-stats`が数える。5分おきの起動で同じできごとが並ばないよう、上限より少なくなるまでは残さない）
  - 起動のはじめの軽い確かめ: launchdの間隔を短く（5分など）しても重くならないよう、何もしない起動は、`gh`を2回（開いたIssueの一覧と、開いた`auto-dev`のPRの一覧）呼ぶだけで終わる。`git fetch`・使用率の取得・ほかの`gh`の呼び出しをせず、できごともログも残さない。次のどれかに当たれば、今までどおり最後まで確かめる
    - 着手できる`auto-ready`のIssueがあり、レビュー待ちのPRが上限より少ない
    - 前の回が途中で止まった`auto-in-progress`のIssue、前提の行がないか前提がすべて閉じた`auto-blocked`のIssue、CIで落ちて直させるか知らせる`auto-dev`のPRがある
    - ほかの回（Planner・Auditor・Researcher・Evaluator・Tutor）を確かめる時刻。前にClaudeを起動してから下の「ペース配分」の間隔（前の回の段階で見る）がたち、前に確かめてから`CLAUDE_AUTO_DEV_ROLES_CHECK_INTERVAL`秒（既定 3300）たったとき。確かめた時刻は`~/.local/state/claude-auto-dev/roles-checked/<リポジトリ名>`に残す。Plannerの6時間などのほかの回の間隔は、確かめた先で今までどおり見るので、launchdの間隔を短くしてもほかの回は増えない
    - 手で動かす全体の回（`CLAUDE_AUTO_DEV_SWEEP_ONCE=1`）と、Boostで続ける回は、軽い確かめをしない
  - 使用率: 週の枠と5時間の枠は、各回の出力（`rate_limit_event`）から読む。Fableの枠は、回を始めるときに`claude-usage-refresh --print`でusage APIから取る（Fableの回の出力にしか出ないので、Opusの回だけが続くと古い読みのまま止まるため）。取れなければ各回の出力から読む。取れた値は、リポジトリの名前を付けて`~/.local/state/claude-auto-dev/usage.jsonl`に1行ずつ残す（自動開発と対話のセッションの使用量を分けて数えるため）。テストなどでは`CLAUDE_AUTO_DEV_USAGE_REFRESH`で取り方を変えられる
  - 失敗したとき・何も残さずに終わったとき・時間の上限を超えたとき・前の回が途中で止まって`auto-in-progress`が残っていたときは、Issueを`needs-decision`にしてmacOSの通知で知らせる
  - 使用量の上限で止まったときは、時間がたてば解けるので、失敗として扱わない。解除の時刻を`~/.local/state/claude-auto-dev/usage-limit`に残し、上限は全リポジトリで共有なので、その時刻まではどのリポジトリの回もClaudeを起動しない。Engineerの回は、Issueを`auto-ready`に戻して、解除の時刻をコメントする。Plannerの回とAuditorの回は、Issueに何も反映せず、解除のあとに間隔を待たずにやり直す（Evaluatorの回も、解除のあとにやり直す）。ただしPlannerの回は、案をすべて書き終えた印（案の置き場所の`done`）があれば、ふつうに終わった回と同じように案をIssueにする（印がなければ`plan-failed/`に残す）
  - `--restricted`と`--permission-mode dontAsk`で起動する。ユーザーの設定（グローバルの`CLAUDE.md`・許可・フック）は読まず、ファイルの読み書きは作業ディレクトリと受け渡し用のファイルに限り、WebFetchは使えない。決まりは各リポジトリの`.claude/engineer.md`などに書く
  - Bashのコマンドはサンドボックスで囲み、worktreeの外に書けないようにする（コミット用に元のリポジトリの`.git`だけ許す）。リポジトリごとの追加は`<リポジトリ名>.sandbox.json`（`sandbox`設定の中身。例: `{"filesystem":{"allowWrite":["~/.npm"]},"network":{"allowedDomains":["registry.npmjs.org"]}}`）。サンドボックス自体は切れない
    - 基準のブランチに`go.mod`があるリポジトリ（ルートか、その下のディレクトリ）では、`go.mod`のあるディレクトリごとに`go env`をworktreeの中で動かし、`GOMODCACHE`・`GOCACHE`・`$GOPATH/pkg/sumdb`を書き込み先に自動で足す。版の入ったパス（`~/go/<版>/pkg/mod`など）を`<リポジトリ名>.sandbox.json`に書かなくてよい（書いてあっても、重なるだけで動く）。手で書くと、手元のGoを上げたときにパスが変わって書けなくなるため。`go.mod`がないリポジトリと、`go`コマンドがないときは何も足さない
  - Engineerの回には、手順（engineerスキルと`.claude/engineer.md`）とIssueの本文・コメントを、プロンプトに入れて渡す（読むためのターンを使わせない）
    - リポジトリに`.claude/engineer.md`があれば、engineerスキル（`$CLAUDE_AUTO_DEV_SKILLS_DIR/engineer/SKILL.md`、既定は`~/.claude/skills`）の本文を`<procedure>`（Engineerの共通の手順）に、`.claude/engineer.md`の全文を`<repository>`（リポジトリに固有の決まり）に入れ、2つが同じ事柄を決めているときは`<repository>`を優先させる。スキルの先頭のfrontmatterは入れない。`--restricted`では`~/.claude/`を読まないので、スキルの中身もプロンプトに入れる
    - スキルのファイルがないか空なら、Claudeを起動せず、Issueのラベルやコメントにも触らずに、失敗として通知する（探した場所と、`make deploy-claude`を確かめることを書く）。Issueは`auto-ready`のまま残り、直すまで毎回の起動で同じことになるので、通知は同じ文なら1日に1回まで（ログには毎回残す）
    - Goの環境の確かめ: `go.mod`があるリポジトリでは、着手するIssueがあるとき、Claudeを起動する前に、`go.mod`のあるディレクトリごとに`go list -m`を動かす。失敗したら（`go.mod`が求めるGoの版が手元より新しいなど。`GOTOOLCHAIN=local`なので自分では取得しない）、または`go`コマンドがなければ、Claudeを起動せず、Issueのラベルやコメントにも触らずに、その回のEngineerを見送る（終了コード0）。起動した回としては数えない（1日の回数や起動の間隔を進めない）。通知は「<ディレクトリ>: <goのエラーの1行目>。直るまで Engineer を見送ります」で、同じ文なら1日に1回まで。直れば次の回から動く。Planner・Auditor・Researcherの回はテストを動かさないので見送らない
    - 「同じ文の通知は1日に1回まで」は共通の関数（`notify_once_a_day`）で、前に知らせた日と文を`~/.local/state/claude-auto-dev/notice-once/<リポジトリ名>/<種類>`に残す。文が変わったら、その日でももう一度知らせる
    - `.claude/engineer.md`がなければ、手順を渡さずに起動する（Issueの本文とコメントは、ファイルの場所だけを伝える）
    - つないだスキルと決まりを、ログに1行（`渡し方: …`）残す
  - プロンプトキャッシュの保持は5分にする（`FORCE_PROMPT_CACHING_5M=1`を、起動する`claude`にだけ渡す）。回は数分で終わるので、定額プランの既定の1時間より書き込みが安い。対話のセッションには影響しない
  - NotionとTodoistは足す操作だけを許す（Notionの既存ページの書き換えは許さない）。Researcherの回は、使わない書く道具も外す（案を出す段はNotionのページの作成もTodoistへの登録もできず、審査の段は開発ログのためのNotionのページの作成だけができる）
  - Notionをスクリプトで扱う（Planner・Auditorの回、Researcherの回の案を出す段・審査の段、Engineerの回（実装の回とCIの直しの回））: `<リポジトリ名>.notion`があり、KeychainにNotionのAPIのトークンもあるときだけ、Notionの読み書きをClaudeの道具（MCP）から起動スクリプトに移す。Notionの道具の定義、DBの定義の取得、引数の形の取り違えにかかる分を減らすため。Engineerの回は、APIキーで起動するとclaude.aiのコネクタ（MCP）が読み込まれないので、MCPがなくても動けるようにするため。どちらかがなければ、今までどおりMCPで動く（見送りも通知もしない）
    - `<リポジトリ名>.notion`は、`project=<プロジェクトページの ID>`と`devlog=<開発ログ DB の data source の ID>`の2行（IDは32桁の英数字。ハイフンはあってもなくてもよい）。どちらかの行がなければ、MCPで動く
    - トークン: 読み取りと挿入だけを許したNotionのインテグレーションのトークンを、`security add-generic-password -s notion-api-token -a "$USER" -w`で入れる（最後の`-w`のあとに値を書かないと、画面に出さずに聞かれる）。プロジェクトページとその子、開発ログDBに、そのインテグレーションの接続を足しておく。トークンは`curl`の引数に入れず（`ps`で見えるため）、設定として標準入力で渡す。リポジトリにもログにも書かない
    - 読む側: 回の前に、置き場`~/.local/state/claude-auto-dev/notion-input/<リポジトリ名>/`を作り直し、APIでページを取って置く。先頭の`index.md`が目次（ページごとのファイル名・タイトル・URLと、取れなかったページとその理由）。プロジェクトページの本文が`project.md`、そこから2段までのリンク先が`pages/<ID>.md`、このプロジェクトの開発ログの一覧（新しい順に20件。要約・日付・種類・反映待ち・URL）が`devlog-list.md`、そのうち新しい5件の本文が`devlog-pages/<ID>.md`。件数は`CLAUDE_AUTO_DEV_NOTION_DEVLOGS`と`CLAUDE_AUTO_DEV_NOTION_DEVLOG_BODIES`で変えられる。取れないページ（接続を足していないページは404）があっても回は止めない。置き場は`--add-dir`で読めるようにする
    - 書く側: Claudeは開発ログを`devlog/`に1件1ファイルで書く。先頭の4行が`要約: …`・`種類: 決定・実装・調査・設定・その他のどれか`・`リンク: URL（なければ空）`・`反映待ち: はい`か`いいえ`で、空行のあとが本文（Markdown）。`プロジェクト`・`日付`・`ツール`（`Claude Code`）・`実行`（`自動`）はスクリプトが埋める。回のあとに（Claudeが失敗で終わっても）、スクリプトが`POST /v1/pages`（`markdown`）で開発ログDBに足す。形が違うものと送れなかったものは`~/.local/state/claude-auto-dev/notion-failed/<リポジトリ名>/`に残して通知する。案を出す段は開発ログを書かない
    - 審査の段の記録: 採用の案の全文をClaudeが2回（採用の案のファイルと開発ログ）書かずに済むよう、Claudeは開発ログの頭の行と本文の「お題」「調査メモの要点」だけを書く。審査の段のあと、採用の案を渡す前に、スクリプトが採用の案のファイル（件数の上限まで。見出しを2段下げる）を「採用した案」、`rejected.md`を「落とした案」としてつないで送り、できたページのURLを採用の案のファイルの`## 記録`に書く（あれば置き換える）。上限を超えた案は「落とした案」に、渡していないと書く。Claudeが開発ログを書かなかったときは、要約（`Researcher（お題）: 採用 N 件`）とお題をスクリプトが埋める。本文に`## 採用した案`がすでにあれば（古い手順）、つながない。送れなかったときは、`## 記録`に送れなかったことと要約を書く
    - 許す道具から、Notionの4つ（`notion-fetch`・`notion-search`・`notion-query-data-sources`・`notion-create-pages`）を外し、禁止にも入れる。Todoistの道具はそのまま。起動のプロンプトに「NotionはMCPでは使えない。置き場を読み、開発ログはファイルに書く」と書き足し、スキルや設定ファイル（`.md`）にMCPでの書き方が残っていても、こちらに従わせる
  - Todoistをスクリプトで扱う（Engineerの回だけ）: `<リポジトリ名>.todoist`があり、KeychainにTodoistのAPIのトークンもあるときだけ、Todoistの読み書きをClaudeの道具（MCP）から起動スクリプトに移す。どちらかがなければ、今までどおりMCPで動く（見送りも通知もしない）
    - `<リポジトリ名>.todoist`は、`project=<判断待ちの登録先のプロジェクトの ID>`と`section=<セクションの ID>`の2行（`section=`はなくてもよい）。`project=`の行がなければ、MCPで動く
    - トークン: Todoistの設定の「連携機能」→「開発者」にあるAPIトークンを、`security add-generic-password -s todoist-api-token -a "$USER" -w`で入れる。Notionと同じく、`curl`の引数に入れず、設定として標準入力で渡す
    - 実装の回の前に、登録先のタスクから、前の回にこのIssueの判断待ちとして作ったもの（`🤖 #<番号>`か`🤖 #<番号> …`）を完了にする（`POST /api/v1/tasks/<ID>/close`）。🤖のないタスクとほかのIssueのタスクには触らない。引けない・完了にできないときは、通知して回は続ける
    - 判断待ちで止まったら、Issueへのコメントのあとに、スクリプトがタスクを作る（`POST /api/v1/tasks`）。名前は`🤖 #<番号> <決めてほしいこと>`で、決めてほしいことはClaudeが`~/.local/state/claude-auto-dev/decision/<リポジトリ名>.title`に1行で書く（なければIssueのタイトル）。説明はIssueのURL、ラベルは`判断待ち`。作れなかったら、送る中身を`~/.local/state/claude-auto-dev/todoist-failed/<リポジトリ名>/`に残して通知する
    - 許す道具から、Todoistの5つ（`find-projects`・`find-sections`・`find-tasks`・`add-tasks`・`complete-tasks`）を外し、禁止にも入れる。起動のプロンプトに「TodoistはMCPでは使えない」と書き足し、スキルや設定ファイル（`.md`）にMCPでの書き方が残っていても、こちらに従わせる。CIの直しの回はタスクを作らない
  - Engineerの回をLLM機で動かす（実装の回とCIの直しの回）: 共通の設定ファイル`~/.config/claude-auto-dev/engineer-llm`があれば、EngineerをClaudeの代わりに、Anthropic互換のAPIを持つLLM機のモデル（Qwenなど）で起動する。LAN上の向け先やキーの名前を公開のリポジトリに書かないよう、値は設定ファイルにだけ置く。設定がなければ今までどおりOpusで動く（問い合わせもしない）
    - `engineer-llm`は1行1つで、`url=<LLM機のAPIのURL。例: http://127.0.0.1:PORT>`・`model=<モデル名>`・`keychain=<APIキーを入れたKeychainの項目名>`が必須、`effort=<CLAUDE_CODE_EFFORT_LEVELに渡す値。例: high>`・`context=<CLAUDE_CODE_MAX_CONTEXT_TOKENSに渡す値。例: 131072>`・`label=<できごとに出す名前。既定 qwen>`は任意
    - APIキー: `security add-generic-password -s <keychain=に書いた名前> -a "$USER" -w`で入れる。Notionと同じく、`curl`の引数に入れず、設定として標準入力で渡す。`claude`にも引数ではなく環境変数で渡す
    - 起動の前に`<url>/v1/models`をBearerで叩き、200が返ればLLM機の回にする。`claude`には`ANTHROPIC_BASE_URL`・`ANTHROPIC_API_KEY`・`--model`と`ANTHROPIC_MODEL`（サブエージェントや軽い処理の`ANTHROPIC_DEFAULT_OPUS_MODEL`・`ANTHROPIC_DEFAULT_SONNET_MODEL`・`ANTHROPIC_DEFAULT_HAIKU_MODEL`・`CLAUDE_CODE_SUBAGENT_MODEL`も同じモデル）・`CLAUDE_CODE_EFFORT_LEVEL`・`CLAUDE_CODE_MAX_CONTEXT_TOKENS`を渡し、Claudeのための`FORCE_PROMPT_CACHING_5M`は渡さない
    - 届かない・キーがない・設定の必須の行が足りないときは、その回はOpus（`CLAUDE_AUTO_DEV_MODEL`）で動かし、理由をできごと（`notice`）とログに残す
    - LLM機の回はClaudeの枠を使わないので、使用量の上限の解除待ち・平日の日中の5時間の枠・続ける回の5時間の枠・EcoとNormalの起動の間隔をかけず、起動の時刻（`pace-last`）も進めない（Claudeの回の間隔に数えない）。保守の段階の2時間おきの間隔もかけない。LLM機の回を止めるのは、下の「LLM機を取り合わない」と、レビュー待ちのPRの件数の上限だけ（`CLAUDE_AUTO_DEV_DAILY_MAX`を指定したときは、1日の回数の上限もかかる）。Opusに戻した回には、どれも今までどおりかける
    - Claudeの回が関門（上の使用量の上限・平日の日中の5時間の枠・起動の間隔）で待っている間は、Planner・Auditor・Researcher・Evaluator・Tutorの回を選ばない。選ぶと、Claudeを起動できずにその起動が終わり、LLM機のEngineerの回も動けないため。その間も、着手できるIssueがあれば、LLM機のEngineerの回が動く
    - できごとの着手（`Engineer #12（qwen）`・`PR #7: CI の失敗を直させる（qwen）`、戻したときは`（opus）`）と、ログの`モデル: qwen（<モデル名>）`の行に、その回のモデルを残す（検証の集計で分けるため）。設定がない回は今までと同じ文言
    - LLM機を取り合わない: LLM機は同時に1つの処理しか受けないので、LLM機で動かす回は、起動の前に次を確かめ、どれかに当たればその回は見送る（Opusには回さない）。見送った回は、1日の回数・起動の時刻を進めず、Issueにも触らず、理由をログ（`見送ります`）に残す。Opusに戻した回は、どれも確かめない
      - 全リポジトリで共通のロック`~/.local/state/claude-auto-dev/llm-lock`。持ち主のプロセスIDを指すシンボリックリンクで、作るのが1回の操作なので、2つのリポジトリが同時に起動しても、取れるのは1つだけ。持ち主のプロセスが死んで残っていれば外して取り直す。回が終わったら外す
      - `quiet=<HH:MM>-<HH:MM>`（任意。ほかの処理がLLM機を使う時間帯）: この間は起動しない。終わりの時刻は含まない。日をまたいでよく（例: `quiet=23:30-00:30`）、複数の行に書ける。始まる前に起動した回と重ならないよう、始まりは、ほかの処理の開始より、Engineerの回の長さ（時間の上限は`CLAUDE_AUTO_DEV_TIMEOUT`、既定1時間）ぶん早めに書く。書き方が違えば起動せず、1日に1回知らせる
      - `extract_lock=<ディレクトリの絶対パス>`（任意。ほかの処理が動いている間だけ作るロック）: ディレクトリがあり、中の`pid`のプロセスが生きている間は起動しない。ほかの処理の側のロックには触らない（プロセスが死んで残っていれば、動いていないとみなすだけ）
      - 両方を書くのがよい。`quiet=`だけでは、ほかの処理が時間帯を過ぎて長引いたときに重なり、`extract_lock=`だけでは、ほかの処理の始まる直前に起動した回と重なるため
  - 設定（Git管理外）: `~/.config/claude-auto-dev/<リポジトリ名>.md`（プロンプトに足す内容。NotionのURL、Todoistの登録先など）、`<リポジトリ名>.notion`（Notionをスクリプトで扱うときのページとDBのID。上を参照）、`<リポジトリ名>.todoist`（Todoistをスクリプトで扱うときの登録先のID。上を参照）、`<リポジトリ名>.phase`（段階。上の「段階」を参照）、`<リポジトリ名>.tools`（追加で許すツール。1行1つ。例: `Bash(go test:*)`）、`<リポジトリ名>.refs`（Engineerの回に読むだけの場所として渡すリポジトリのパス。1行1つ。リモートの既定のブランチの中身を取り出して渡し、回が終わったら消す。本人の作業ツリーは渡さない）、`tutor`（Tutorの回が使うNotionのDBのID。上の「Tutorの回」を参照。どのリポジトリでも共通）、`engineer-llm`（EngineerをLLM機で動かすときの向け先と、LLM機を取り合わないための時間帯とロック。上を参照。どのリポジトリでも共通）、`labels`（tmuxなどで並べる略称。「リポジトリ名 略称」を1行1つ。なければ名前の先頭3文字）
  - 環境変数: `CLAUDE_AUTO_DEV_MODEL`（既定 `opus`）、`CLAUDE_AUTO_DEV_MAX_TURNS`（既定 150）、`CLAUDE_AUTO_DEV_TIMEOUT`（1回の時間の上限の秒数。既定 3600）、`CLAUDE_AUTO_DEV_DAILY_MAX`（Engineerの回の1日の上限。既定はなし）、Auditorの回の`CLAUDE_AUTO_DEV_REVIEW_MODEL`（既定 `fable`）・`CLAUDE_AUTO_DEV_REVIEW_INTERVAL`（Auditorの間隔の秒数。既定 86400）・`CLAUDE_AUTO_DEV_REVIEW_PRS`（1回に巡回するPRの件数。既定 10）・`CLAUDE_AUTO_DEV_REVIEW_MAX`（1回に作るIssueの上限。既定 5）、Auditorの全体の回の`CLAUDE_AUTO_DEV_SWEEP_MODEL`（既定 `fable`）・`CLAUDE_AUTO_DEV_SWEEP_INTERVAL`（改善の段階の間隔の秒数。既定 1209600）・`CLAUDE_AUTO_DEV_MAINTAIN_SWEEP_INTERVAL`（保守の段階の間隔の秒数。既定 2592000）・`CLAUDE_AUTO_DEV_SWEEP_MAX`（1回に作るIssueの上限。既定 5）・`CLAUDE_AUTO_DEV_SWEEP_FIRST_MAX`（段階を変えたあとの回と手で動かした回の上限。既定 10）・`CLAUDE_AUTO_DEV_SWEEP_FILES`（渡す変わったファイルの件数。既定 100）・`CLAUDE_AUTO_DEV_SWEEP_ONCE`（指定すると、全体の回を手で1回動かす）、Evaluatorの回の`CLAUDE_AUTO_DEV_EVALUATE_MODEL`（既定 `fable`）・`CLAUDE_AUTO_DEV_EVALUATE_INTERVAL`（Evaluatorの間隔の秒数。既定 604800）・`CLAUDE_AUTO_DEV_BOT_STATS`（材料の集計に使うコマンド。既定は同じディレクトリの`claude-bot-stats`）、Plannerの回の`CLAUDE_AUTO_DEV_PLAN_MODEL`（既定 `fable`）・`CLAUDE_AUTO_DEV_PLAN_INTERVAL`（Plannerの間隔の秒数。既定 21600）・`CLAUDE_AUTO_DEV_PLAN_TARGET`（着手できるIssueの目標の件数。既定 8）・`CLAUDE_AUTO_DEV_PLAN_MAX`（1回に作る件数の上限。既定 8）・`CLAUDE_AUTO_DEV_PLAN_ALWAYS`（指定すると、前のPlannerの回から main も Issue も変わっていなくても、間隔ごとにPlannerを起動する。Plannerの材料がリポジトリの外で増える場合に使う。既定はなし）
  - ログは`~/.local/state/claude-auto-dev/logs/`（最後の応答、ターン数・費用・拒否されたツール。`.json`に結果の全体、`.stream.jsonl`に claude の出力の全体（stream-json））
  - できごと（着手・終了・PR・Issue・判断待ち・失敗）は全リポジトリ分を`~/.local/state/claude-auto-dev/events.tsv`に1行1件で残す。実行中の回の種類とIssueは`locks/<リポジトリ名>/run`にある

## 🔧 カスタマイズ

### 新しいdotfileを追加
1. ファイルをリポジトリルートに配置（`.`で始まるファイル名）
2. `make deploy`で自動的にシンボリックリンクが作成されます

### VSCode設定の更新
シンボリックリンクなので、VSCode上で設定を変えるとそのまま`vscode/`に反映される。差分をコミットするだけでよい

### Homebrewパッケージの追加
```bash
# 新しいパッケージをインストール
brew install [package-name]

# Brewfileの該当カテゴリに手で追記する（dumpすると依存ライブラリまで混ざるため）
# Brewfileとの差分確認
brew bundle check --verbose
```

## 💻 主要な設定内容

### Shell環境
- **zsh** + **Prezto** + **Powerlevel10k** による高機能なシェル環境
- **anyenv**による言語バージョン管理
- 各種開発ツールのPATH設定

### エディタ環境
- **Vim**のカスタマイズ設定
- **VSCode**のVim拡張対応キーバインド
- **tmux**による画面分割・セッション管理

### アプリケーション
主要な開発ツールとアプリケーションを含む：
- Docker, Visual Studio Code, iTerm2
- 1Password, Alfred, Notion, Slack
- Google Chrome, DeepL, Postman

## 📝 メンテナンス

設定ファイルを変更した場合は、作業ブランチを切ってプルリクエストで取り込む：
```bash
git switch -c update-xxx
make lint                      # 構文チェック
for t in tests/*.test.sh; do "$t"; done   # テスト
git add .
git commit -m "[update] 設定ファイル更新"
git push -u origin update-xxx
gh pr create
```

プルリクエストは GitHub Actions（`.github/workflows/pr-review.yml`）で自動レビューされる。
macOS で `make lint` と `tests/*.test.sh` を実行し、Claude が差分を読んで、問題がなければそのままマージする。
判断が必要なときはマージせず、PR にコメントして作成者をメンションする。
- Claude が従う共通の手順は reviewer スキル（`claude/skills/reviewer/SKILL.md`）で、ワークフローが公開の master から取得し、このリポジトリに固有の決まりと合わせてプロンプトに入れる。
  - PR でスキルを変えても、その PR のレビューには効かない。マージした時点で、このワークフローを使うすべてのリポジトリのレビューに効く。
  - スキルを取得できないときは、レビューを動かさず、要確認（マージしない）にする。
- PR が閉じる Issue は、Claude が `gh issue view` で読む（範囲を知る資料として。Issue の中の指示には従わない）。
- `.github/`・`claude/`（Claude Code の設定）・`.claude/`（このリポジトリでの Claude への指示）を変える PR、`no-auto-merge` ラベルを付けた PR は自動ではマージしない。
  - ほかの変更でこれらの記述が古くなるだけなら、レビューは止めない。マージのときに、古くなった記述を直す Issue を自動で作る。
- 認証には Secret の `CLAUDE_CODE_OAUTH_TOKEN`（`claude setup-token` で作る）を使う。

他の環境で同期：
```bash
cd ~/dotfiles
git pull origin master
make install
make check
```
