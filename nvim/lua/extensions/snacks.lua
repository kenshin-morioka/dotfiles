-- snacks.nvim: ファイル・文字列などをあいまい検索するファジーファインダー (picker だけを使う)
local snacks = require 'snacks'

-- .env 等を探せるよう gitignore 対象も含めて検索するため、件数が膨らむ依存・生成物はここで除外する
-- (除外しないと 100 万件を超えるリポジトリがあり、絞り込みが終わらなくなる)
local exclude = {
  'node_modules',
  '**/.claude/worktrees',
  '.pnpm-store',
  '.next',
  '.venv',
  '__pycache__',
  '.terraform',
  '**/target/debug',
  '**/target/release',
  '**/vendor/bundle',
  '**/tmp/cache',
}

local wo = { winblend = 20 }

snacks.setup {
  picker = {
    ui_select = false, -- vim.ui.select は標準のまま使う
    layout = { preset = 'telescope' },
    win = {
      input = {
        keys = {
          ['<Esc>'] = { 'close', mode = { 'n', 'i' } },
          ['<C-x>'] = { 'edit_split', mode = { 'n', 'i' } },
          ['<C-h>'] = { 'toggle_help_input', mode = { 'n', 'i' } },
        },
        wo = wo,
      },
      list = { wo = wo },
      preview = { wo = wo },
    },
  },
}

-- 最近開いたファイル (開いているバッファを含む) と全ファイルをまとめ、使用頻度と新しさの順で並べる
vim.keymap.set('n', '<leader>ff', function()
  snacks.picker.smart {
    -- 標準で入っている buffers は <C-x> をバッファ削除に割り当てるため外す
    multi = { 'recent', 'files' },
    cmd = 'rg', -- fd より列挙が速く、シンボリックリンクを含めない
    hidden = true,
    ignored = true,
    exclude = exclude,
    filter = { cwd = true }, -- 履歴を cwd 配下に限る
  }
end)
vim.keymap.set('n', '<leader>fg', function()
  snacks.picker.grep()
end)
