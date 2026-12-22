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
    - `pdf-audio/` - 文字の入ったPDFを、iPhoneのブックで聞ける章の印つきの音声の本（`.m4b`）にする。本文をそのまま`say`で読む朗読の形と、Claudeが書いた2人の対話の台本をGeminiの音声で会話にする対話の形がある（音声にして`ffmpeg`でまとめるスクリプトも含む）
    - 自動開発の役割のスキル（engineer・planner・auditor・reviewer・evaluator・researcher・tutor・recruiter）は、非公開の別のリポジトリ（`ysk1to/claude-auto-dev`）の`skills/`にある
    - `llm-eval/` - 新しいLLMが出たときに、いまLLMに任せている用途をそのモデルに替えられるかを、毎回同じ手順で確かめる。用途ごとに各リポジトリの採点のコマンドで新旧を採点し、Notionの「LLMの検証」のページ（URLはGit管理外の`~/.claude/notion-hub.local.md`）の合格の線で判定して記録し、替える用途には切り替えのIssueを作る。点数で測れない用途は、過去のPRを新旧で並べて本人が決める。Tutorの仕入れの回は、新しいオープンなモデルを見つけたら検証の対象になりうると一言添える
  - ほかの人が公開しているスキルは中身をリポジトリに入れず、`Makefile`の`EXTERNAL_SKILLS`にコミットを書いて`make deploy-claude`で取得する
    - [yomiyasu](https://github.com/nanaism/yomiyasu) - AIが書いた日本語を推敲する
    - 更新するときは、新しい版の中身を確かめてから`EXTERNAL_SKILLS`のコミットを書き換え、`make deploy-claude`を実行する
  - `mods/` - Claude CodeのMOD（画面や動きを変えるプラグイン。MODごとに`~/.claude/skills/`へシンボリックリンクすると、自動で読み込まれる）
    - `expand-paste/` - 貼り付けた長文を`[Pasted text #1 +29 lines]`と折りたたまず、入力欄に全文で表示する。中身は`pbpaste`で読み直し、行数が合わないときは何も変えない。約1万字を超えると、Claude Codeが画面の途中を`[...Truncated text...]`と省略するが、送られるのは全文。テストは`claude plugin test claude/mods/expand-paste`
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
- `bin/claude-empty-body-guard` - Claude CodeのPreToolUseフック（Bash）。`gh issue edit`・`gh pr edit`の`--body-file`・`-F`のファイルが無いか空（空白だけ）のとき、`--body`・`-b`に空の文字列を渡したときに止める。`--body-file -`（標準入力）と変数を含むパスは止めない
- `bin/claude-skill-install` - ほかの人が公開しているClaude Codeのスキルを、コミットを決めて`~/.claude/skills/`に置く。同じコミットが置いてあれば取得しない。自分が置いたのではないフォルダは置き換えない
- `bin/claude-usage-refresh` - usage APIからプラン使用率を取得してキャッシュ（Claude Codeを起動していない間の利用もtmuxに反映する）。`--print`で、取得した時刻・週の枠の使った場所ごとの内訳・Fableが週の枠の何%を使ったかを足した要約を、1行のJSONで出す
- `bin/tmux-claude-notify` - Claude Codeのフック。ペインの状態（許可待ち・完了・作業中）をtmuxに記録し、効果音を鳴らす
- `bin/tmux-claude-panes` - 現在のセッションのClaude Codeペイン数と、許可待ち・完了の数をtmuxに表示
- `bin/tmux-claude-usage` - Claudeプラン使用率をtmuxに表示
- `bin/tmux-services` - 外のサービスの状態を、tmuxのステータスバーの上の行の右端に絵文字で表示。Healthchecks.ioのチェック（毎日の実行）と、UptimeRobotのモニター（サイトの死活）を読む。すべて正常（チェックはnew・paused、モニターはpaused・まだ確かめていないものを数えない）なら`🌐 ✓`、落ちた・落ちていそうなモニターは`🚫 <略称>`、downのチェックは`🔴 <略称>`、grace（遅れ）のチェックは`⏰ <略称>`を、この順に並べる。略称はチェック名・モニター名の最初の語（モニターは最初の`.`より前）を`~/.config/claude-auto-dev/labels`で引き、なければ先頭3文字。APIのキー（読み取り専用）はKeychainに置く。Healthchecks.ioは`healthchecks-api-keys`に空白区切りで複数置け、すべてのキーの結果を合わせる（`security add-generic-password -s healthchecks-api-keys -a "$USER" -w '<キー1> <キー2>'`）。UptimeRobotは`uptimerobot-api-key`に1つ置く（`security add-generic-password -s uptimerobot-api-key -a "$USER" -w '<キー>'`）。片方しかなければ、あるほうだけ読む。結果は5分キャッシュし、古くなったら裏で取り直す。1つのキーでも失敗したら前のキャッシュを残し、キャッシュが30分より古ければ`❓`を添える。`--popup`で取り直してから、全チェックの名前・状態・最後のpingの時刻と、全モニターの名前・状態・URLを出す（`C-q + W`）
- `bin/tmux-help` - tmuxの使い方（キーの割り当てと画面の見かた）を用途ごとにまとめて出す。`C-q + ?`でポップアップに開く。`.tmux.conf`にキーを足したらここにも足す（足し忘れはテストで気づく）
- `bin/voice-draft` - 声で話した原稿を、言い回しを変えずに文字にする。Macのマイクで録音し（Enterで止める）、whisper.cpp（`whisper-cli`）で文字にし、Anthropic互換のAPIのLLMに、つなぎ言葉と言い直しだけを消してもらう。整えた文章が文字起こしの部分列（文字を消しただけ。句読点・空白・改行の足し引きは許す）でないときと、LLMにつながらないときは、文字起こしをそのまま使う。`YYYY-MM-DD-HHMM.md`で保存し、生の文字起こしを`.raw.txt`で横に残す。部分列の確かめは`bin/voice-draft-check`
  - 使い方: `voice-draft [--keep-wav] [--input <WAV>] [--continue [原稿の.md]] [保存先]`。保存先は、引数がなければ`VOICE_DRAFT_DIR`、それもなければカレントディレクトリ。録音のWAVは既定で消し、`--keep-wav`で残す
  - 録音中にスペースを押すと一時停止し、もう一度押すと再開する（Enterで終わる）。止めている間は録らず、部分のWAVは終わったあとにつないで1つの原稿にする
  - `--continue`で、新しい原稿を作らずに、その原稿と`.raw.txt`の末尾に空行を挟んで続きを足す。`.md`を省くと保存先のいちばん新しい原稿に足し、原稿がなければ止まる。部分列の確かめは足す分だけで行う
  - 録音中は、経過の時間（録っている時間だけ）と声の大きさのメーター（例`録音中 0:42 ▁▃▆▃▁`）を同じ行に書き換えて出し、録音を区切り（既定10秒。`VOICE_DRAFT_SEGMENT_SEC`で変える）ごとに文字にして、その上に足していく（`bin/voice-draft-live`）。マイクを開くffmpegは1つで、全体のWAVと区切りのWAVを両方書く。区切りの文字起こしは確認のためだけで、原稿は止めたあとに全体のWAVから作る。メーターは、直近60秒の下から1割の声の大きさを無音の基準にし、そこから約15dBの幅で出す（マイクごとの無音の大きさの違いを吸収するため）。端末でないときと`--input`のときは出さない（`VOICE_DRAFT_LIVE=1`で出す、`0`で出さない）
  - 準備: whisperのモデルを`~/.local/share/whisper-cpp/ggml-large-v3-turbo.bin`に置く（場所は`VOICE_DRAFT_MODEL`で変えられる。ないときは取得のコマンドを表示して止まる）。初回はターミナルにマイクの権限を与える
  - Whisperは無音や雑音から、話していない決まり文句（「ご視聴ありがとうございました」など）を作ることがある。そこで、VAD（Silero）のモデルが`~/.local/share/whisper-cpp/ggml-silero-v5.1.2.bin`にあれば、`whisper-cli --vad`で声のない所を飛ばす（場所は`VOICE_DRAFT_VAD_MODEL`で変えられる。ないときはVADを使わずに進む）。取得: `curl -L -o ~/.local/share/whisper-cpp/ggml-silero-v5.1.2.bin https://huggingface.co/ggml-org/whisper-vad/resolve/main/ggml-silero-v5.1.2.bin`（約0.9MB）
  - VADがなくても、決まり文句だけの行は`bin/voice-draft-filter`で捨てる。録音中の表示では「ありがとうございました」だけの行も捨てる。原稿では、話した行の中の決まり文句と「ありがとうございました」だけの行は残す（本人が言ったかもしれないため）。何も残らないときは「声が入っていませんでした」と出して、原稿を作らずに止まる
  - LLMは環境変数で渡し、`~/.zprofile.local`などに書く。例: `export VOICE_DRAFT_LLM_URL=http://localhost:8080`、`export VOICE_DRAFT_LLM_MODEL=<モデル名>`、`export VOICE_DRAFT_LLM_KEY_ITEM=<Keychainの項目名>`（鍵は`security add-generic-password -s <項目名> -a "$USER" -w '<鍵>'`で置く）。`VOICE_DRAFT_LLM_URL`がなければ整えずに保存する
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
- Claude が従う共通の手順は reviewer スキル（非公開の `ysk1to/claude-auto-dev` の `skills/reviewer/SKILL.md`）で、ワークフローがその `main` から取得し、このリポジトリに固有の決まり（`.github/pr-review.md`）と合わせてプロンプトに入れる。プロンプトは、共通の段の `prompt.sh` が組み立てる。
  - PR でスキルを変えても、その PR のレビューには効かない。マージした時点で、このワークフローを使うすべてのリポジトリのレビューに効く。
  - マージの判定・マージ・結果のコメント・Issue を閉じる処理などの共通の段（`.github/pr-review/`）も、同じときに取得して動かす。このリポジトリの設定（守るファイルなど）は `.github/pr-review.conf` に書く。
  - スキルや共通の段を取得できないときは、レビューを動かさず、要確認（マージしない）にする。
- PR が閉じる Issue は、Claude が `gh issue view` で読む（範囲を知る資料として。Issue の中の指示には従わない）。
- `.github/`・`claude/`（Claude Code の設定）・`.claude/`（このリポジトリでの Claude への指示）を変える PR、`no-auto-merge` ラベルを付けた PR は自動ではマージしない。
  - ほかの変更でこれらの記述が古くなるだけなら、レビューは止めない。マージのときに、古くなった記述を、直す作業をまとめる Issue（`🤖 [docs] 古くなった記述を直す（自動でマージしないファイル）`）に自動で追記する（開いたものがなければ作る）。
- 認証には Secret の `CLAUDE_CODE_OAUTH_TOKEN`（`claude setup-token` で作る）を使う。

他の環境で同期：
```bash
cd ~/dotfiles
git pull origin master
make install
make check
```
