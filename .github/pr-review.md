## リポジトリの説明
このリポジトリは macOS 用の dotfiles（zsh・tmux・Vim・VSCode・iTerm2・Claude Code の設定と、bin/ のシェルスクリプト）で、
Makefile でホームディレクトリにシンボリックリンクを張って使う。**公開リポジトリ**なので、載せたものは誰でも読める。

## 合わせて読むもの
- 変更された設定やスクリプトを使っている側（Makefile、tmux や Claude Code の設定から呼ばれる bin/ のスクリプトなど）
- README.md と Makefile。決まりや構成に沿っているかを確かめる

## 見ること
共通の手順の「見ること」に加えて、次を見る。
- 載せてはいけないもの: API キー・トークン・パスワード、メールアドレス、Notion などの個人の URL、社内や個人のホスト名。
  PC ごとの設定は Git 管理外の `*.local` や `~/.claude/settings.local.json` に置く決まりになっている
- 正しさ: シェルスクリプトのバグ（クォート漏れ、失敗時の扱い、macOS の BSD 系コマンドとの違い）、設定の書き間違い、
  既存の動作を壊していないか（キーバインドの衝突、PATH の上書きなど）
- 構成: ファイルを足した・移したときに、Makefile のリンク対象（DOTFILES、LINKS、deploy-* ）と README の構成の説明が揃っているか
- テスト: bin/ のスクリプトの振る舞いを変える・足す変更には、tests/ のテストが要る

## 自動でマージしないファイル
`.github/`、`claude/`（Claude Code のグローバルな設定。CLAUDE.md・スキル・権限・hooks など）、`.claude/`（このリポジトリでの Claude への指示）。
「この PR で古くなる記述（followups）」に書くのは、これらのファイルの記述だけにする。
（.github/pr-review.conf の FOLLOWUP_EXTRA_RE で足したもの（サブディレクトリの CLAUDE.md など）があれば、それも書く。今は足していない）
