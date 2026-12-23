-- nvim-treesitter: treesitter パーサーの管理と、それを使ったハイライト・インデント
local ts = require('nvim-treesitter')

local ensure_installed = {
  'bash', 'comment', 'css', 'csv', 'dockerfile', 'go', 'graphql', 'html', 'javascript', 'jsdoc', 'json', 'lua', 'markdown', 'mermaid', 'prisma',
  'python', 'ruby', 'rust', 'sql', 'ssh_config', 'tsx', 'typescript', 'vim', 'vimdoc',
}

ts.install(ensure_installed)

---@param bufnr number
---@param lang string
local function enable_treesitter(bufnr, lang)
  -- 初回パースが重い巨大ファイルに加え、minified 等の超長行ファイルも 1 行分のハイライト処理で描画がフリーズする
  local name = vim.api.nvim_buf_get_name(bufnr)
  local stat = name ~= '' and vim.uv.fs_stat(name) or nil
  if (stat ~= nil and stat.size > 1024 * 1024) or require('bigfile').has_long_line(bufnr) then
    return
  end

  -- ハイライト非対応言語などで失敗しうるため pcall
  if not pcall(vim.treesitter.start, bufnr, lang) then
    return
  end

  -- treesitter indent は改行のたびにクエリが走り、巨大ファイルで入力が重くなる
  -- indents クエリのない言語 (prisma 等) は全行インデント 0 になるため、ftplugin の indentexpr / smartindent に任せる
  if not require('bigfile').is_big(bufnr) and vim.treesitter.query.get(lang, 'indents') then
    vim.bo[bufnr].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
  end
end

vim.api.nvim_create_autocmd('FileType', {
  group = vim.api.nvim_create_augroup('nvim_treesitter_attach', {}),
  callback = function(ev)
    local lang = vim.treesitter.language.get_lang(ev.match)
    if not lang then
      return
    end

    if vim.tbl_contains(ts.get_installed(), lang) then
      enable_treesitter(ev.buf, lang)
    elseif vim.tbl_contains(ts.get_available(), lang) then
      ts.install(lang):await(function()
        if vim.api.nvim_buf_is_valid(ev.buf) then
          enable_treesitter(ev.buf, lang)
        end
      end)
    end
  end,
})
