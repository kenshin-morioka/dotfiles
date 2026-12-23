local M = {}

M.size_limit_bytes = 256 * 1024
M.line_count_limit = 3000
-- 超長行は treesitter のキャプチャ処理が1行に集中し描画がフリーズする
M.line_length_limit = 5000

---@param bufnr number|nil
---@return boolean
function M.has_long_line(bufnr)
  if bufnr == nil or bufnr == 0 then
    bufnr = vim.api.nvim_get_current_buf()
  end
  local cached = vim.b[bufnr].bigfile_long_line
  if cached ~= nil then
    return cached
  end
  if not vim.api.nvim_buf_is_loaded(bufnr) then
    return false
  end

  local long = false
  for _, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)) do
    if #line > M.line_length_limit then
      long = true
      break
    end
  end
  vim.b[bufnr].bigfile_long_line = long
  return long
end

---@param bufnr number|nil
---@return boolean
function M.is_big(bufnr)
  if bufnr == nil or bufnr == 0 then
    bufnr = vim.api.nvim_get_current_buf()
  end
  local cached = vim.b[bufnr].bigfile
  if cached ~= nil then
    return cached
  end

  local name = vim.api.nvim_buf_get_name(bufnr)
  local stat = name ~= '' and vim.uv.fs_stat(name) or nil
  local big = (stat ~= nil and stat.size > M.size_limit_bytes)
    or (vim.api.nvim_buf_is_loaded(bufnr) and vim.api.nvim_buf_line_count(bufnr) > M.line_count_limit)
    or M.has_long_line(bufnr)

  -- 読み込み前のバッファは行数が確定していないためキャッシュしない
  if vim.api.nvim_buf_is_loaded(bufnr) then
    vim.b[bufnr].bigfile = big
  end
  return big
end

---@param bufnr number
local function clear_cached_result(bufnr)
  vim.b[bufnr].bigfile = nil
  vim.b[bufnr].bigfile_long_line = nil
end

local group = vim.api.nvim_create_augroup('bigfile_detect', {})

vim.api.nvim_create_autocmd('BufWritePost', {
  group = group,
  callback = function(ev)
    clear_cached_result(ev.buf)
  end,
})

vim.api.nvim_create_autocmd('BufReadPost', {
  group = group,
  callback = function(ev)
    clear_cached_result(ev.buf)
    if M.is_big(ev.buf) then
      vim.notify(
        ('bigfile: %s は巨大ファイルのため一部の重い機能を無効化しました'):format(
          vim.fn.fnamemodify(vim.api.nvim_buf_get_name(ev.buf), ':t')
        ),
        vim.log.levels.INFO
      )
    end
  end,
})

return M
