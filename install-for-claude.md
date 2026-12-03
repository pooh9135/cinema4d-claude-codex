# Claude Code 向けインストール手順

ユーザーに頼まれたときに、Claude Code がこの手順に従ってインストールする。

## 守ること

- ユーザーとは日本語で、専門用語を避けて話す。
- 手順 2 の一覧にユーザーが OK してから変更を始める。一覧にないことはしない。
- 合言葉(C4D_MCP_TOKEN)の値を、画面にもファイルにも出さない。
- AI に Python を実行させる機能は有効にしない。
- Maxon 公式版の MCP の設定は、ユーザーが Cinema 4D の画面で行う。公式版の設定やプログラムには手を加えない。
- スクリプトは、実行する前に中身を読む。
- 失敗したら止めて、何が起きたかをそのまま伝える。
- Windows 11 以外なら、止めて伝える。

## 手順 1: 状態を確かめる(変更しない)

- `node --version`(24 以上)。足りなければ、インストール方法を伝えて止める。
- `claude --version`。なければ手順 2 の一覧に「Claude Code の CLI を入れる」を入れる(デスクトップアプリだけの人は、この命令がない)。
- `codex --version`。なければ手順 2 の一覧に「Codex CLI を入れる」を入れる。
- `codex login status`。ログインしていなければ、手順 3B で案内する。
- Cinema 4D の版(`C:\Program Files\Maxon Cinema 4D *`)
- `codex mcp list`、`claude mcp list` に Cinema 4D の MCP があるか

つなぎ方をユーザーに選んでもらう。

- A. 公式版: Maxon。Cinema 4D 2026.4 以上
- B. 有志版: kumoproductions/mcp-cinema4d。Cinema 4D 2026.0 以上

もう片方がすでに登録されていれば、その登録を外すことも手順 2 の一覧に入れる。

## 手順 2: 変更の一覧を見せて OK をもらう

実際に行うものだけを見せる。

1. このリポジトリを一時フォルダにダウンロードする
2. Claude Code の CLI(@anthropic-ai/claude-code)と Codex CLI(@openai/codex)のうち、ないものを入れる。Codex の ChatGPT のアカウントでのログインはユーザーが行う(無料版でも可)
3. Claude Code に Codex プラグイン(openai/codex-plugin-cc)を入れる
4. B: ブリッジを Cinema 4D の plugins フォルダに置く、合言葉を作る、Codex と Claude Code に登録する
5. A: Cinema 4D の画面での操作を案内する
6. Codex の設定(.codex\config.toml)で、Cinema 4D の道具を確認なしで使えるようにする
7. .claude\CLAUDE.md の最後に決まりごとを追記する(控えを残す)
8. 作業モニターをドキュメントフォルダに置き、デスクトップにショートカットを作る

## 手順 3: ダウンロード

```powershell
$z = "$env:TEMP\c4dcc.zip"; Invoke-WebRequest https://github.com/pooh9135/cinema4d-claude-codex/archive/refs/heads/main.zip -OutFile $z -UseBasicParsing; Expand-Archive $z "$env:TEMP\c4dcc" -Force; $repo = "$env:TEMP\c4dcc\cinema4d-claude-codex-main"
```

## 手順 3B: Claude Code の CLI と Codex CLI(入っていてログイン済みなら飛ばす)

入っていないものだけを入れて、入ったことを確かめる。

```powershell
npm install -g @anthropic-ai/claude-code; claude --version
```

```powershell
npm install -g @openai/codex; codex --version
```

`claude` や `codex` が見つからなければ、Claude Code を起動し直してもらってから続ける。

ログインしていなければ、ユーザーに PowerShell を開いて `codex login` を実行し、ブラウザで ChatGPT のアカウントにログインしてもらう(無料版でも可)。終わったら知らせてもらい、`codex login status` で確かめる。ログインの操作は代わりに行わない。

## 手順 4: Codex プラグイン(入っていれば飛ばす)

```powershell
claude plugin marketplace add openai/codex-plugin-cc; claude plugin install codex@openai-codex
```

## 手順 5A: 公式版

ユーザーに次の操作を伝え、終わったら知らせてもらう。

1. `編集 > 一般設定 > MCP` を開く。項目がなければ、版を確かめてもらい、それでもなければ有志版をすすめる。
2. 「MCP サーバーを許可」にチェックを入れる。
3. 「セキュリティ」の「exec_python コマンドを許可」と「Python を含む操作を許可」はオフのまま。
4. 「クライアント」で「OpenAI ChatGPT & Codex (デスクトップアプリ & CLI)」を選び「選択したクライアントを更新」。「Anthropic Claude Code (デスクトップアプリ)」も同じように。

`codex mcp list` と `claude mcp list` で登録名を確かめる。Claude Code 側になければ、ユーザーに「その他」→「設定をコピー」で写してもらい、`claude mcp add --scope user` で登録する(合言葉を画面に出さない)。

```powershell
& "$repo\tools\install\configure-codex-approval.ps1" -Server "<Codex 側の登録名>"
```

## 手順 5B: 有志版

```powershell
& "$repo\tools\install\install-community-mcp.ps1"
```

`-DryRun` を付けると、変更せずに予定だけを表示する。

## 手順 6: 決まりごとと作業モニター

`<名前>` は Cinema 4D の MCP の登録名(有志版は `cinema4d`)、`<route>` は `official` か `community`。

```powershell
& "$repo\tools\install\install-claude-rules.ps1" -Server "<名前>" -Route <route>; & "$repo\tools\install\install-monitor.ps1"
```

## 手順 7: 確かめる

1. Cinema 4D を起動し直してもらう(有志版はコンソールに `listening on 127.0.0.1:18710` が出るか)。
2. Claude Code と Codex を起動し直してもらい、新しい会話で次を試すよう伝える。
   - 「Cinema 4D のシーンのオブジェクトを一覧にして」
   - 「Codexモード。Cinema 4D のシーンのオブジェクトを一覧にして」
3. デスクトップの「Codexの作業モニター」を開いてもらう。

## 手順 8: 報告

行ったこと、行わなかったこと、ユーザーに残っている操作、控えのファイル(`*.bak-c4dcc`)の場所を短く伝える。
