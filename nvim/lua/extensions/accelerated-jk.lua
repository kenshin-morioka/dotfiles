-- accelerated-jk.nvim: j/k/h/l を押し続けると移動量が加速する
require('accelerated-jk').setup {
  mode = 'time_driven',
  enable_deceleration = false,
  acceleration_motions = { 'h', 'l' },
  acceleration_limit = 150,
  acceleration_table = { 7, 12, 17, 21, 24, 26, 28, 30 },
  deceleration_table = { { 150, 9999 } },
}

vim.keymap.set('n', 'j', '<Plug>(accelerated_jk_gj)')
vim.keymap.set('n', 'k', '<Plug>(accelerated_jk_gk)')
