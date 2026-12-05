# dotfiles

置き場所と導入方法は [README.md](README.md)。

## 変更の進め方

- 変更は main に直接コミットして push してよい。push したらそう伝える。
- 「まだ直っていない」と言われたら、調べる前に `git pull` して手元が最新か確かめる。
- コミットの前に、下の手順で実際の環境で確かめる。確かめたことと、確かめられなかったこと（目視が要るものなど）を報告に書く。
- 対話的なコマンド（`starship config`、エディタなど）で確かめない。止まって返ってこない。

## 確かめる手順

### Neovim（`nvim/`）

- 起動時のエラー: `nvim --headless "+qa" 2>&1` が何も出さない
- `nvim --headless "+checkhealth" "+w! /tmp/health.txt" "+qa"` で、変えた部分に ERROR がない
- ヘルプと `:Tutor` が開く（vimdoc のパーサーのエラーが出ない）
- 補完やキー入力に関わる変更は、`--headless` ではなく tmux で起動し、`send-keys` で打って `capture-pane` で画面を見る。rust-analyzer は準備に 30 秒ほどかかる
- クリップボードに関わる変更は、日本語を含む文字列でヤンクと貼り付けを往復させ、化けないか見る

### Starship・statusline（`starship/`、`claude/statusline.py`）

- `starship print-config` が通る。プロンプトは `starship prompt` の出力で見る
- Nerd Font のアイコンを使うときは、そのコードポイントが UDEV Gothic 35NFLG にあるかを fontTools で確かめる。チートシートに載っていても入っていないことがある
- `statusline.py` は、サンプルの JSON を標準入力に渡して実行し、出力を見る

### Claude Code の設定（`claude/settings.json`）

- `python3 -m json.tool claude/settings.json` が通る
- 公開リポジトリなので、ほかの非公開リポジトリの中身や個人情報を書かない。コミットメッセージも同じ

### mise（`mise/`）

- `mise doctor` と `mise ls` でエラーが出ない

### Alacritty（`alacritty/`）

- Windows 側にコピーして使うので、ここからは確かめられない。ユーザーに反映して見てもらう
