-- git-conflict.nvim: マージ競合箇所のハイライトと解消操作を提供する
require('git-conflict').setup {
  default_mappings = true,
  default_commands = true,
  disable_diagnostics = false,
  list_opener = 'copen',
  highlights = {
    incoming = 'DiffAdd',
    current = 'DiffText',
  },
}
