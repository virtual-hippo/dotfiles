# dotfiles

WSL2（Ubuntu）+ Windows の Alacritty で使っている設定。

| ディレクトリ | 置き場所 | 方式 |
| --- | --- | --- |
| `starship/starship.toml` | `~/.config/starship.toml` | リンク |
| `starship/themes/` | `~/.config/starship/themes/` | リンク |
| `mise/config.toml`, `miserc.toml` | `~/.config/mise/` | リンク |
| `claude/settings.json`, `statusline.py` | `~/.claude/` | リンク |
| `claude/skills/` の各スキル | `~/.claude/skills/<名前>` | リンク |
| `nvim/` | `~/.config/nvim` | リンク |
| `bash/bashrc` | `~/.bashrc` から読み込む | 1 行追記 |
| `alacritty/alacritty.toml` | `%APPDATA%\alacritty\alacritty.toml` | コピー |

## 使い方

```bash
git clone https://github.com/virtual-hippo/dotfiles.git ~/dotfiles
~/dotfiles/install.sh
```

- 既存のファイルは `<path>.bak.YYYYMMDD` に退避してから置き換える。何度実行してもよい。
- Alacritty の設定はコピーなので、Windows 側で直したら `alacritty/alacritty.toml` へ書き戻す。

## 前提

- フォント: [UDEV Gothic](https://github.com/yuru7/udev-gothic) の `UDEV Gothic 35NFLG`（Nerd Font 入り）を Windows に入れる。Starship と statusline のアイコンに使う。
- mise: `curl https://mise.run | sh` で入れ、`mise install` で starship / node / pnpm / aws-cli などを入れる。
- Claude Code: `settings.json` の SessionStart フックは herdr の `~/.claude/hooks/herdr-agent-state.sh` を呼ぶ。herdr の版と組で動くファイルなのでこのリポジトリには含めず、`install.sh` が `herdr integration install claude` で入れる（herdr は mise で入る。先に `mise install` しておく）。この hook がないと、herdr を起動し直しても前回の Claude Code のセッションが戻らない。herdr を使わない環境では `hooks` を消す。
- `statusline.py` は python3 を使う。
- Neovim: 0.12 以上（`ppa:neovim-ppa/unstable`）。初回起動でプラグインが入る。rust-analyzer は `:MasonInstall rust-analyzer` で入れる。
- `claude/skills/grilling/` は [mattpocock/skills](https://github.com/mattpocock/skills/tree/main/skills/productivity/grilling)（MIT、4ae2317）の写し。更新するときは `SKILL.md` を取り直す。

## .bashrc

`.bashrc` はマシンごとに違うので管理しない。共通の設定（mise・starship・`starship-theme`・AtCoder の `ac` など）は `bash/bashrc` に書き、`install.sh` が `~/.bashrc` の末尾に読み込みの 1 行を足す。

マシン固有の設定は `~/.bashrc` に、シークレットは `~/.bashrc.local`（`bash/bashrc` が読み込む。Git に入れない）に書く。WSL では次を `~/.bashrc` に書く。

```bash
# Claude Code（WSL から Windows 側のプロファイルを見に行かせない）
export CLAUDE_CODE_SKIP_WINDOWS_PROFILE=1
export USERPROFILE="/mnt/c/Users/<Windows のユーザー名>"
```
