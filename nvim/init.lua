--------------------------------------------------------------------------------
-- Neovim 設定（v0.12+）。AtCoder（Rust + cargo-compete）向けの最小構成
--
-- 困ったら:
--   <Space> を押して待つ   → 使えるキーの一覧（which-key）
--   :Tutor                 → 組み込みのチュートリアル
--   :checkhealth           → 環境の診断
--------------------------------------------------------------------------------

-- Leader キー（スペース）。プラグインより先に設定する
vim.g.mapleader = " "
vim.g.maplocalleader = " "

--------------------------------------------------------------------------------
-- 基本オプション
--------------------------------------------------------------------------------
local opt = vim.opt

opt.number         = true          -- 行番号
opt.cursorline     = true          -- カーソル行をハイライト
opt.signcolumn     = "yes"         -- サイン列を常に表示（診断が出ても画面がずれない）

opt.expandtab      = true          -- タブをスペースに展開
opt.tabstop        = 4
opt.shiftwidth     = 4
opt.smartindent    = true

opt.ignorecase     = true          -- 検索で大文字小文字を無視
opt.smartcase      = true          -- 大文字が含まれれば区別する

opt.splitbelow     = true          -- 水平分割は下に開く
opt.splitright     = true          -- 垂直分割は右に開く
opt.scrolloff      = 8
opt.wrap           = false

opt.termguicolors  = true
opt.undofile       = true          -- 閉じても undo できる
opt.updatetime     = 250
opt.timeoutlen     = 600
opt.mouse          = "a"           -- 慣れるまではマウスも使える
opt.completeopt    = "menuone,noinsert,popup" -- 補完は先頭を選んだ状態で出し、確定するまで挿入しない

--------------------------------------------------------------------------------
-- クリップボード
--   y / p が Windows のクリップボードとつながる。WSL では PATH の
--   win32yank.exe（mise で導入）を Neovim が自動で使う。
--   clip.exe / powershell.exe を使うと日本語が化け、1 回 1 秒かかる
--------------------------------------------------------------------------------
opt.clipboard = "unnamedplus"

--------------------------------------------------------------------------------
-- プラグイン（lazy.nvim）。初回起動時に自動で入る
--   :Lazy で一覧・更新
--------------------------------------------------------------------------------
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
    vim.fn.system({
        "git", "clone", "--filter=blob:none",
        "https://github.com/folke/lazy.nvim.git",
        "--branch=stable",
        lazypath,
    })
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup({
    -- カラーテーマ
    {
        "folke/tokyonight.nvim",
        lazy = false,
        priority = 1000,
        config = function()
            -- transparent: 背景を塗らず、Alacritty の半透過を透かす。浮動ウィンドウは読みやすさのため塗ったまま
            require("tokyonight").setup({ style = "night", transparent = true })
            vim.cmd.colorscheme("tokyonight")
        end,
    },

    -- キーを押して待つと、続けて押せるキーの一覧が出る
    {
        "folke/which-key.nvim",
        event = "VeryLazy",
        opts = {},
    },

    -- カッコやクォートを打つと閉じる側も入る。閉じ記号の上で同じ記号を打つと素通りする
    {
        "windwp/nvim-autopairs",
        event = "InsertEnter",
        opts = {},
    },

    -- 開いているファイル（バッファ）を上にタブで並べる。マウスで選べる
    --   <S-h> / <S-l> で前 / 次のタブ、<Leader>x で閉じる
    {
        "akinsho/bufferline.nvim",
        event = "VeryLazy",
        opts = {
            options = {
                show_buffer_icons = false, -- Nerd Font なしでも崩れないように
                always_show_bufferline = true,
            },
        },
    },

    -- fzf でファイルを探して開く（fzf / fd / ripgrep は mise で導入）
    --   <Leader>f ファイル   <Leader>b 開いているファイル   <Leader>g 中身を検索
    --   一覧では打って絞り込み、<C-n> / <C-p>（↓ / ↑）で選び、<CR> で開く
    {
        "ibhagwan/fzf-lua",
        cmd = "FzfLua",
        keys = {
            { "<Leader>f", "<Cmd>FzfLua files<CR>", desc = "ファイルを開く" },
            { "<Leader>b", "<Cmd>FzfLua buffers<CR>", desc = "開いているファイルから選ぶ" },
            { "<Leader>g", "<Cmd>FzfLua live_grep<CR>", desc = "中身を検索" },
        },
        opts = {
            defaults = { file_icons = false },
        },
    },

    -- LSP サーバーのインストーラー（:Mason）。rust-analyzer は rustup 版を使う（下の LSP 設定を参照）
    {
        "mason-org/mason.nvim",
        opts = {},
    },
}, {
    -- lazy.nvim は起動時に runtimepath を作り直し、Ubuntu（apt）版が
    -- tree-sitter パーサーを置く /usr/lib/x86_64-linux-gnu/nvim を落とす。
    -- 落とすとヘルプや :Tutor が「Parser could not be created」で開けない
    performance = {
        rtp = {
            paths = vim.fn.glob("/usr/lib/*/nvim", true, true),
        },
    },
})

--------------------------------------------------------------------------------
-- LSP（Neovim 組み込みの vim.lsp.config / vim.lsp.enable）
--
-- 0.11 以降は次のキーが最初から使える:
--   K    ホバー（型やドキュメント）     grn  名前の変更
--   grr  参照一覧                       gra  コードアクション
--   gri  実装へジャンプ                 ]d [d  次 / 前の診断へ
--   <C-s>（挿入モード）引数のヒント
--------------------------------------------------------------------------------
vim.env.PATH = vim.fn.stdpath("data") .. "/mason/bin:" .. vim.env.PATH

-- 自作ライブラリのスニペット（~/atcoder/snippets/rust.json）を読み込む
--   lib_dfs のように "lib_" で始まる名前で補完候補に出る。<Tab> で確定すると関数がまるごと入る
--   出るのは関数を定義できる場所（ファイルの一番外側）だけ（scope = "item"）
--   ファイルは ~/atcoder/scripts/snippet.sh で作り直す。反映は Neovim の開き直し
local function load_lib_snippets()
    local path = vim.fn.expand("~/atcoder/snippets/rust.json")
    if vim.fn.filereadable(path) == 0 then
        return {}
    end
    local ok, snippets = pcall(vim.json.decode, table.concat(vim.fn.readfile(path), "\n"))
    if not ok then
        vim.notify("スニペットの読み込みに失敗: " .. path, vim.log.levels.WARN)
        return {}
    end
    for name, s in pairs(snippets) do
        s.scope = "item"
        s.description = s.description or ("ライブラリ: " .. name)
    end
    return snippets
end

vim.lsp.config("rust_analyzer", {
    -- Mason 版ではなく rustup 版を使う。rustup 版は rust-toolchain.toml を読み、
    -- そのツールチェーン用の rust-analyzer を起動する（Mason の最新版は古い
    -- ツールチェーンを「outdated」と警告するため。AtCoder は 1.89.0 固定）
    cmd = { vim.fn.expand("~/.cargo/bin/rust-analyzer") },
    filetypes = { "rust" },
    -- Cargo.lock（workspace のルート）を優先。なければ近い Cargo.toml
    root_markers = { "Cargo.lock", "Cargo.toml" },
    settings = {
        ["rust-analyzer"] = {
            check = { command = "clippy", allTargets = true },
            completion = { snippets = { custom = load_lib_snippets() } },
        },
    },
})
vim.lsp.enable("rust_analyzer")

-- エラーや警告を行末に表示する（VSCode に近い見た目）
vim.diagnostic.config({ virtual_text = true })

vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("UserLsp", { clear = true }),
    callback = function(ev)
        local client = vim.lsp.get_client_by_id(ev.data.client_id)
        local map = function(lhs, rhs, desc)
            vim.keymap.set("n", lhs, rhs, { buffer = ev.buf, desc = desc })
        end

        map("gd", vim.lsp.buf.definition, "定義へジャンプ")
        map("<Leader>d", vim.diagnostic.open_float, "診断の詳細")

        -- 補完: 入力中に候補が出る（VSCode 風）
        --   先頭の候補が選ばれた状態で出る。<Tab> で確定、<C-n> / <C-p>（↓ / ↑）で選び直す、<C-e> で閉じる
        --   候補が出ていないときの <Tab> は普通のタブ
        if client and client:supports_method("textDocument/completion") then
            -- 既定では "." や "::" を打ったときしか候補が出ない。英数字と "_" でも出す
            local triggers = client.server_capabilities.completionProvider.triggerCharacters or {}
            for c in ("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"):gmatch(".") do
                if not vim.list_contains(triggers, c) then -- 同じサーバーに 2 つ目のバッファがつながったとき重複させない
                    table.insert(triggers, c)
                end
            end
            client.server_capabilities.completionProvider.triggerCharacters = triggers
            vim.lsp.completion.enable(true, client.id, ev.buf, { autotrigger = true })
            vim.keymap.set("i", "<Tab>", function()
                return vim.fn.pumvisible() == 1 and "<C-y>" or "<Tab>"
            end, { buffer = ev.buf, expr = true, desc = "補完を確定" })
        end

        -- 保存時に rustfmt で整形（VSCode の formatOnSave と同じ）
        if client and client:supports_method("textDocument/formatting") then
            vim.api.nvim_create_autocmd("BufWritePre", {
                buffer = ev.buf,
                callback = function()
                    vim.lsp.buf.format({ bufnr = ev.buf, id = client.id })
                end,
            })
        end
    end,
})

--------------------------------------------------------------------------------
-- AtCoder（cargo-compete）
--   abc448/src/bin/a.rs を開いて <Leader>t → cargo compete test a
--                                <Leader>s → cargo compete submit a（提出前にテストも走る）
--   結果は下のターミナルに出る。終わったら何かキーを押すと閉じる。
--   ノーマルモード（実行中は <Esc><Esc>）では q で閉じる。
--------------------------------------------------------------------------------
local function compete(sub)
    return function()
        local file = vim.fn.expand("%:p")
        local problem = file:match("/src/bin/([^/]+)%.rs$")
        if not problem then
            vim.notify("src/bin/<問題>.rs を開いてください", vim.log.levels.WARN)
            return
        end
        vim.cmd("write")
        local dir = vim.fn.fnamemodify(file, ":h:h:h") -- src/bin の 2 つ上（コンテストのディレクトリ）
        -- 空のバッファを開いてからターミナルにする（split だと元のファイルのバッファがターミナルに置き換わる）
        vim.cmd("botright 15new")
        vim.fn.jobstart({ "cargo", "compete", sub, problem }, { cwd = dir, term = true })
        vim.keymap.set("n", "q", "<Cmd>bwipeout!<CR>", { buffer = true, desc = "結果を閉じる" })
        vim.cmd("startinsert")
    end
end
vim.keymap.set("n", "<Leader>t", compete("test"), { desc = "AtCoder: テスト" })
vim.keymap.set("n", "<Leader>s", compete("submit"), { desc = "AtCoder: 提出" })

--------------------------------------------------------------------------------
-- 一般キーマップ
--------------------------------------------------------------------------------
local map = vim.keymap.set

map("n", "<Esc>", "<Cmd>nohlsearch<CR>", { desc = "検索ハイライトを消す" })
map("t", "<Esc><Esc>", [[<C-\><C-n>]], { desc = "ターミナルからノーマルモードへ" })

-- ウィンドウ移動
map("n", "<C-h>", "<C-w>h")
map("n", "<C-j>", "<C-w>j")
map("n", "<C-k>", "<C-w>k")
map("n", "<C-l>", "<C-w>l")

-- 選択範囲のインデント後も選択を保つ
map("v", "<", "<gv")
map("v", ">", ">gv")

map("n", "<Leader>e", "<Cmd>Explore<CR>", { desc = "ファイル一覧" })

-- 開いているファイル（バッファ）の切り替え。上のタブと対応する
map("n", "<S-h>", "<Cmd>bprevious<CR>", { desc = "前のファイル" })
map("n", "<S-l>", "<Cmd>bnext<CR>", { desc = "次のファイル" })
map("n", "<Leader>x", "<Cmd>bdelete<CR>", { desc = "ファイルを閉じる" })

-- チートシート（nvim/cheatsheet.md）を浮かせて開く。q か <Esc> で閉じる
map("n", "<Leader>?", function()
    local path = vim.fn.stdpath("config") .. "/cheatsheet.md"
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.fn.readfile(path))
    vim.bo[buf].modifiable = false
    vim.bo[buf].filetype = "markdown"
    local width = math.min(90, vim.o.columns - 4)
    local height = math.min(vim.api.nvim_buf_line_count(buf), vim.o.lines - 4)
    vim.api.nvim_open_win(buf, true, {
        relative = "editor", style = "minimal", border = "rounded",
        width = width, height = height,
        row = math.floor((vim.o.lines - height) / 2), col = math.floor((vim.o.columns - width) / 2),
    })
    for _, key in ipairs({ "q", "<Esc>" }) do
        vim.keymap.set("n", key, "<Cmd>close<CR>", { buffer = buf })
    end
end, { desc = "チートシート" })

--------------------------------------------------------------------------------
-- 自動コマンド
--------------------------------------------------------------------------------
local augroup = vim.api.nvim_create_augroup("UserConfig", { clear = true })

-- ヤンク（コピー）した範囲を一瞬光らせる
vim.api.nvim_create_autocmd("TextYankPost", {
    group = augroup,
    callback = function() vim.hl.on_yank({ timeout = 200 }) end,
})

-- 前回閉じた位置から開く
vim.api.nvim_create_autocmd("BufReadPost", {
    group = augroup,
    callback = function(args)
        local mark = vim.api.nvim_buf_get_mark(args.buf, '"')
        if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(args.buf) then
            pcall(vim.api.nvim_win_set_cursor, 0, mark)
        end
    end,
})
