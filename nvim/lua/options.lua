vim.opt.termguicolors = true
vim.opt.scrolloff = 4
vim.opt.ignorecase = true
vim.opt.smartcase = true
vim.opt.inccommand = 'split'
vim.opt.clipboard = 'unnamedplus'
vim.opt.keymodel = 'startsel,stopsel'
vim.opt.selectmode = 'key'
-- modeline無効化（外部ファイルからの任意コマンド実行を防止）
vim.opt.modeline = false
vim.opt.mouse = ''

vim.opt.number = true
vim.opt.cursorline = true
vim.opt.signcolumn = 'yes:1'
vim.opt.wrap = true
vim.opt.linebreak = true
vim.opt.breakindent = true
vim.opt.list = true
vim.opt.listchars = { eol = '↵', tab = '▸ ' }

vim.filetype.add({
  -- 空の .tf は TinyFugue (ft=tf) と判定され terraform のインデントが効かないため固定する
  extension = {
    tf = 'terraform',
  },
  pattern = {
    ['.*git%-hooks/.*'] = 'sh',
    ['.*%.git/hooks/.*'] = 'sh',
  },
})

vim.opt.swapfile = true

-- インデントのデフォルト値（BufEnter で強制すると ftplugin や editorconfig を
-- 上書きしてしまうため、デフォルト値として設定するだけに留める）
vim.opt.tabstop = 2
vim.opt.expandtab = true
vim.opt.shiftwidth = 0
-- indentexpr のない filetype でも { の後の改行でインデントする (indentexpr があればそちらが優先される)
vim.opt.smartindent = true
