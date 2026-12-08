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
- `bin/claude-team` - 共通のtmuxセッション `claude` に、指定ディレクトリでClaude Codeを2ペインと自動開発の監視（別のリポジトリの`claude-auto-dev-watch`）を1ペイン開くウィンドウを作る（リポジトリごとに1ウィンドウ）。シェルは`C-q + S`のポップアップで開く
- `bin/claude-statusline` - Claude CodeのstatusLine（モデル・effort・トークン数・コンテキスト使用率など）。端末の幅（`$TMUX_PANE`のペインの幅、なければ`/dev/tty`の幅。`CLAUDE_STATUSLINE_WIDTH`で上書きできる）に収まらないときだけ、🧠の前で2行に分ける
- `bin/claude-context-guard` - Claude Codeのフック。コンテキストが自動圧縮に近づいたら（既定25万トークン）、圧縮前にNotionへ途中経過を記録するよう促す
- `bin/claude-japanese-guard` - Claude CodeのStopフック。そのターンの応答の本文（コードの囲み・インラインのコード・URLを除く）が英語中心なら（英字40字以上で、日本語の文字が30%未満）止めて、日本語で書き直させる。止めたあとの書き直しでは止めない。しきい値は`CLAUDE_JAPANESE_MIN_LATIN`・`CLAUDE_JAPANESE_MIN_PERCENT`で変えられる
- `bin/claude-signature-guard` - Claude CodeのPreToolUseフック（Bash）。`git commit`のメッセージの行の頭に`Co-Authored-By:`、`gh pr create`・`gh pr edit`の本文の行の頭に`Generated with Claude Code`があれば止める。`-F`・`--file`・`--body-file`で渡したファイルも見る。文の中で触れるだけなら止めない
- `bin/claude-skill-install` - ほかの人が公開しているClaude Codeのスキルを、コミットを決めて`~/.claude/skills/`に置く。同じコミットが置いてあれば取得しない。自分が置いたのではないフォルダは置き換えない
- `bin/claude-usage-refresh` - usage APIからプラン使用率を取得してキャッシュ（Claude Codeを起動していない間の利用もtmuxに反映する）。`--print`で、取得した時刻・週の枠の使った場所ごとの内訳・Fableが週の枠の何%を使ったかを足した要約を、1行のJSONで出す
- `bin/tmux-claude-notify` - Claude Codeのフック。ペインの状態（許可待ち・完了・作業中）をtmuxに記録し、効果音を鳴らす
- `bin/tmux-claude-panes` - 現在のセッションのClaude Codeペイン数と、許可待ち・完了の数をtmuxに表示
- `bin/tmux-claude-usage` - Claudeプラン使用率をtmuxに表示
- `bin/tmux-services` - 外のサービスの状態を、tmuxのステータスバーの上の行の右端に絵文字で表示。Healthchecks.ioのチェック（毎日の実行）と、UptimeRobotのモニター（サイトの死活）を読む。すべて正常（チェックはnew・paused、モニターはpaused・まだ確かめていないものを数えない）なら`🌐 ✓`、落ちた・落ちていそうなモニターは`🚫 <略称>`、downのチェックは`🔴 <略称>`、grace（遅れ）のチェックは`⏰ <略称>`を、この順に並べる。略称はチェック名・モニター名の最初の語（モニターは最初の`.`より前）を`~/.config/claude-auto-dev/labels`で引き、なければ先頭3文字。APIのキー（読み取り専用）はKeychainに置く。Healthchecks.ioは`healthchecks-api-keys`に空白区切りで複数置け、すべてのキーの結果を合わせる（`security add-generic-password -s healthchecks-api-keys -a "$USER" -w '<キー1> <キー2>'`）。UptimeRobotは`uptimerobot-api-key`に1つ置く（`security add-generic-password -s uptimerobot-api-key -a "$USER" -w '<キー>'`）。片方しかなければ、あるほうだけ読む。結果は5分キャッシュし、古くなったら裏で取り直す。1つのキーでも失敗したら前のキャッシュを残し、キャッシュが30分より古ければ`❓`を添える。`--popup`で取り直してから、全チェックの名前・状態・最後のpingの時刻と、全モニターの名前・状態・URLを出す（`C-q + W`）
- `bin/tmux-help` - tmuxの使い方（キーの割り当てと画面の見かた）を用途ごとにまとめて出す。`C-q + ?`でポップアップに開く。`.tmux.conf`にキーを足したらここにも足す（足し忘れはテストで気づく）
- `bin/tmux-weather` - wttr.inの天気を、地名を除いてキャッシュしてtmuxに表示（既定30分。地点は環境変数`TMUX_WEATHER_LOCATION`で指定し、`~/.zprofile.local`などに書く）
- 自動開発（`claude-auto-dev`と、その状況を出す`claude-auto-dev-status`・`claude-auto-dev-watch`・`tmux-claude-auto-dev`など）は、非公開の別のリポジトリ（`~/claude-auto-dev`）にある。`.zprofile`がその`bin/`をPATHに足し、`.tmux.conf`はそこのスクリプトを呼ぶ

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
