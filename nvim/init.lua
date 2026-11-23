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

--------------------------------------------------------------------------------
-- クリップボード（WSL）
--   y / p が Windows のクリップボードとつながる。
--   コピーは clip.exe（UTF-16 に変換して日本語の文字化けを防ぐ）、
--   貼り付けは powershell.exe。:h clipboard-wsl の例をもとにしている。
--------------------------------------------------------------------------------
if vim.fn.has("wsl") == 1 then
    vim.g.clipboard = {
        name = "WslClipboard",
        copy = {
            ["+"] = { "sh", "-c", "iconv -f utf-8 -t utf-16le | clip.exe" },
            ["*"] = { "sh", "-c", "iconv -f utf-8 -t utf-16le | clip.exe" },
        },
        paste = {
            ["+"] = 'powershell.exe -NoLogo -NoProfile -c [Console]::Out.Write($(Get-Clipboard -Raw).tostring().replace("`r", ""))',
            ["*"] = 'powershell.exe -NoLogo -NoProfile -c [Console]::Out.Write($(Get-Clipboard -Raw).tostring().replace("`r", ""))',
        },
        cache_enabled = 0,
    }
end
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
            require("tokyonight").setup({ style = "night" })
            vim.cmd.colorscheme("tokyonight")
        end,
    },

    -- キーを押して待つと、続けて押せるキーの一覧が出る
    {
        "folke/which-key.nvim",
        event = "VeryLazy",
        opts = {},
    },

    -- LSP サーバーのインストーラー（:Mason）。rust-analyzer はここから入れている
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

vim.lsp.config("rust_analyzer", {
    cmd = { "rust-analyzer" },
    filetypes = { "rust" },
    -- Cargo.lock（workspace のルート）を優先。なければ近い Cargo.toml
    root_markers = { "Cargo.lock", "Cargo.toml" },
    settings = {
        ["rust-analyzer"] = {
            check = { command = "clippy", allTargets = true },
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

        -- 補完: 入力中に候補が出る
        --   <C-n> / <C-p> で選ぶ、<C-y> で確定、<C-e> で閉じる
        if client and client:supports_method("textDocument/completion") then
            vim.lsp.completion.enable(true, client.id, ev.buf, { autotrigger = true })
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
--   結果は下のターミナルに出る。<Esc><Esc> でノーマルモードへ、:q で閉じる。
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
        vim.cmd("botright 15split")
        vim.fn.jobstart({ "cargo", "compete", sub, problem }, { cwd = dir, term = true })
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
