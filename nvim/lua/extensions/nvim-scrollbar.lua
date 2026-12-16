-- nvim-scrollbar: スクロールバーに検索結果や Git の変更位置を表示する
require('scrollbar').setup()
require('scrollbar.handlers.search').setup()
require('scrollbar.handlers.gitsigns').setup()
