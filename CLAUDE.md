# CLAUDE.md

リポジトリ共通のガイドは AGENTS.md にまとめている。

@AGENTS.md

## Claude Code 向けの補足

- `claude/.claude/` を変更すると、Stow でリンクしている環境の `~/.claude/` へすぐ反映される。スキルやスクリプトを直したら、次の呼び出しで壊れないようにその場で動かして確かめる。
- Claude Code は `settings.json` を自動で書き換えることがあるため、コミット前に差分を確認する。
- 確実に止めたい操作は指示文だけに頼らず、`settings.json` の `deny` や hooks に書く。
