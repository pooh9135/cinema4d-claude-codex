# Claude Code 向けインストール手順

このファイルは、ユーザーが Claude Code に「このページの手順でインストールして」と頼んだときに、Claude Code が読んで実行するための手順書です。人が読む説明は https://pooh9135.github.io/cinema4d-claude-codex/ にあります。

作るもの: Claude Code に頼むと Codex が Cinema 4D を操作し、結果を Claude が確かめてまとめる仕組み。Codex の作業を見せる「作業モニター」も入れる。

## Claude Code へ: 進め方の約束

- ユーザーとは日本語で、専門用語を避けて話す。
- 手順 2 で「何を変えるか」を一覧で見せ、ユーザーの OK をもらってから変更を始める。OK は 1 回でよい。一覧にないことはしない。
- 合言葉(C4D_MCP_TOKEN)の値は、画面にもファイルにも出さない。
- AI に Python を実行させる機能(C4D_MCP_ENABLE_EXEC_PYTHON、Maxon 公式版の「exec_python コマンドを許可」など)は有効にしない。
- Maxon 公式版の MCP の設定は、ユーザーが Cinema 4D の画面で行う。Claude は案内するだけで、公式版の設定ファイルやプログラムには手を加えない。
- このリポジトリのスクリプトは、実行する前に中身を読んで、手順書と食いちがいがないか確かめる。
- 失敗したら、そこで止めて、何が起きたかをそのまま伝える。
- 環境は Windows 11 を前提にしている。ほかの OS なら、その時点で止めて伝える。

## 手順 1: 状態を確かめる(変更はしない)

PowerShell で次を確かめ、結果を短くユーザーに伝える。

- `claude --version`、`codex --version`、`node --version`(Node.js は 24 以上)。足りないものがあれば、インストール方法を伝えて止める。
- `codex login status` でサインイン済みか。
- Cinema 4D のインストール先(`C:\Program Files\Maxon Cinema 4D *`)と版。
- `codex mcp list` と `claude mcp list` に、Cinema 4D の MCP がすでにあるか。

そのうえで、つなぎ方をユーザーに選んでもらう。

- A. 公式版(Maxon。Cinema 4D 2026.4 以上。追加のインストールなし)
- B. 有志版(kumoproductions/mcp-cinema4d。Cinema 4D 2026.0 以上。プラグインを 1 つ入れる)

すでに片方が登録されていて、もう片方を選んだ場合は、両方を同時に使わないよう、先に登録を外すことも一覧に含める。

## 手順 2: 変更の一覧を見せて OK をもらう

選んだつなぎ方に合わせて、次のうち実際に行うものだけを見せる。

1. このリポジトリを一時フォルダにダウンロードする
2. Claude Code に Codex プラグイン(openai/codex-plugin-cc)を入れる
3. (B のみ)有志版のブリッジを Cinema 4D の plugins フォルダに置く、合言葉を作る、Codex と Claude Code に登録する
4. (A のみ)Cinema 4D の画面での操作を案内する
5. Codex の設定ファイル(.codex\config.toml)で、Cinema 4D の道具だけ確認なしで使えるようにする
6. Claude 用メモ(.claude\CLAUDE.md)の最後に決まりごとを追記する(控えを残す)
7. 作業モニターをドキュメントフォルダに置き、デスクトップにショートカットを作る

## 手順 3: ダウンロードする

```powershell
$z = "$env:TEMP\c4dcc.zip"; Invoke-WebRequest https://github.com/pooh9135/cinema4d-claude-codex/archive/refs/heads/main.zip -OutFile $z -UseBasicParsing; Expand-Archive $z "$env:TEMP\c4dcc" -Force; $repo = "$env:TEMP\c4dcc\cinema4d-claude-codex-main"
```

以降のスクリプトは `$repo` の中のものを使う。実行する前に中身を読む。

## 手順 4: Codex プラグインを入れる

```powershell
claude plugin marketplace add openai/codex-plugin-cc; claude plugin install codex@openai-codex
```

すでに入っていれば飛ばす。

## 手順 5A: 公式版でつなぐ

ユーザーに次の操作を伝え、終わったら知らせてもらう。

1. Cinema 4D を起動し、`編集 > 一般設定 > MCP` を開く。項目がなければ、版が 2026.4 以上か確かめてもらう。それでもなければ、有志版(B)をすすめる。
2. 「MCP サーバーを許可」にチェックを入れる。
3. 「セキュリティ」の「exec_python コマンドを許可」と「Python を含む操作を許可」はオフのまま。
4. 「クライアント」で「OpenAI ChatGPT & Codex (デスクトップアプリ & CLI)」を選び、「選択したクライアントを更新」を押す。続けて「Anthropic Claude Code (デスクトップアプリ)」を選んで同じように押す。

そのあと `codex mcp list` と `claude mcp list` で、登録された名前を確かめる。Claude Code 側に見当たらないときは、ユーザーに「その他」→「設定をコピー」で写してもらい、その内容で `claude mcp add --scope user` で登録する(合言葉が入っているので、値を画面に出さない)。

Codex 側の登録名(例: `<名前>`)で、次を実行する。

```powershell
& "$repo\tools\install\configure-codex-approval.ps1" -Server "<名前>"
```

## 手順 5B: 有志版でつなぐ

```powershell
& "$repo\tools\install\install-community-mcp.ps1"
```

まず `-DryRun` を付けて実行し、予定どおりかを確かめてから本番を実行してもよい。

## 手順 6: 決まりごとと作業モニターを入れる

`<名前>` は Cinema 4D の MCP の登録名(有志版は `cinema4d`)、`<route>` は `official` か `community`。

```powershell
& "$repo\tools\install\install-claude-rules.ps1" -Server "<名前>" -Route <route>; & "$repo\tools\install\install-monitor.ps1"
```

## 手順 7: 確かめる

1. ユーザーに、Cinema 4D を起動し直してもらう(有志版は、コンソールに `listening on 127.0.0.1:18710` が出るか見てもらう)。
2. ユーザーに、Claude Code と Codex を完全に終了して起動し直してもらう。新しい会話から、次を試すよう伝える。
   - 「Cinema 4D のシーンのオブジェクトを一覧にして」(Claude が直接読む)
   - 「Codexモード。Cinema 4D のシーンのオブジェクトを一覧にして」(Codex が読み、作業モニターに表示される)
3. デスクトップの「Codexの作業モニター」を開いてもらう。

## 手順 8: まとめて伝える

行ったこと、行わなかったこと、ユーザーに残っている操作を、短く日本語で伝える。控えを残したファイル(`*.bak-c4dcc`)の場所も伝える。
