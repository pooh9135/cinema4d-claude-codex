# cinema4d-claude-codex

Claude Code に頼むと Codex が Cinema 4D を操作し、結果を Claude が確かめてまとめて返す仕組みの、導入ガイドと道具一式です。

- ガイド: https://pooh9135.github.io/cinema4d-claude-codex/
- Claude Code 向けの自動インストール手順: [install-for-claude.md](install-for-claude.md)

## 中身

| 場所 | 内容 |
| --- | --- |
| `index.html`, `assets/` | ガイドのページ |
| `install-for-claude.md` | Claude Code が読んで実行するインストール手順 |
| `tools/install/` | インストール用のスクリプト(Windows / PowerShell) |
| `tools/codex-monitor/` | Codex の作業モニター |
| `templates/CLAUDE.md` | Claude に追記する決まりごとのひな形 |

## 動作環境

Windows 11、Cinema 4D 2026 以上、Claude Code(デスクトップアプリか CLI)、Node.js 24 以上。Claude Code の CLI と Codex CLI は、入っていなければ自動インストールで入れます(Codex のログインは ChatGPT のアカウントで本人が行う)。

このリポジトリは個人が作った非公式のものです。Maxon、Anthropic、OpenAI とは関係ありません。
