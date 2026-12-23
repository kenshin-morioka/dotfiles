-- vscode.nvim: VS Code 風のカラースキーム
require('vscode').setup({
  transparent = true,
  italic_comments = false,
  underline_links = true,
  disable_nvimtree_bg = true,

  group_overrides = {
    ['@keyword'] = { bold = true },
    ['@keyword.function'] = { bold = true },
    ['@keyword.return'] = { bold = true },
    ['@keyword.operator'] = { bold = true },
    ['@conditional'] = { bold = true },
    ['@repeat'] = { bold = true },
    ['@include'] = { bold = true },
    ['@exception'] = { bold = true },
    Keyword = { bold = true },
    Conditional = { bold = true },
    Repeat = { bold = true },
    Statement = { bold = true },

    ['@function'] = { bold = true },
    ['@function.call'] = { bold = true },
    ['@function.builtin'] = { bold = true },
    ['@method'] = { bold = true },
    ['@method.call'] = { bold = true },
    Function = { bold = true },

    Normal = { bg = '#1e1e1e' },

    Visual = { bg = '#3a3520' },

    -- neo-tree のカーソル行からインデントマーカーへの背景色漏れを防止
    NeoTreeCursorLine = { bg = 'NONE', bold = true, underline = true },

    MatchParen = { fg = 'NONE', bg = 'NONE', bold = true, underline = true },
    GitSignsAddLnInline = { fg = 'NONE', bg = 'NONE', underline = true },
    GitSignsChangeLnInline = { fg = 'NONE', bg = 'NONE', underline = true },
    GitSignsDeleteLnInline = { fg = 'NONE', bg = 'NONE', bold = true, underline = true },
  },
})

vim.cmd.colorscheme('vscode')
