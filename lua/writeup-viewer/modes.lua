local M = {}
local render = require('writeup-viewer.render')
local config = require('writeup-viewer.config')

--- Update visual indicator for current mode
---@param bufnr number
---@param mode string
local function update_mode_indicator(bufnr, mode)
  local win = vim.fn.bufwinid(bufnr)
  if win == -1 then return end

  if mode == 'view' then
    vim.wo[win].winbar = '%#DiagnosticInfo#  VIEW %* %t'
  elseif mode == 'edit' then
    vim.wo[win].winbar = '%#DiagnosticWarn#  EDIT %* %t'
  else
    vim.wo[win].winbar = ''
  end
end

--- Clear mode indicator
---@param bufnr number
local function clear_mode_indicator(bufnr)
  local win = vim.fn.bufwinid(bufnr)
  if win == -1 then return end
  vim.wo[win].winbar = ''
end

--- Get current mode for buffer
---@param bufnr number|nil
---@return string|nil 'view' | 'edit' | nil
M.get_mode = function(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  return vim.b[bufnr].writeup_mode
end

--- Check if buffer is in view mode
---@param bufnr number|nil
---@return boolean
M.is_view_mode = function(bufnr)
  return M.get_mode(bufnr) == 'view'
end

--- Setup view mode keymaps for buffer
---@param bufnr number
local function setup_view_keymaps(bufnr)
  local nav = require('writeup-viewer.navigation')
  local mermaid = require('writeup-viewer.mermaid')
  local opts = { buffer = bufnr, silent = true, nowait = true }

  -- Navigation
  vim.keymap.set('n', '<CR>', nav.open_link, vim.tbl_extend('force', opts, { desc = 'Preview file (stay in writeup)' }))
  vim.keymap.set('n', 'gd', nav.open_link, vim.tbl_extend('force', opts, { desc = 'Preview file (stay in writeup)' }))
  vim.keymap.set('n', 'go', nav.open_link_and_stay, vim.tbl_extend('force', opts, { desc = 'Go to file (focus file)' }))
  vim.keymap.set('n', '<C-v>', nav.open_link_vsplit, vim.tbl_extend('force', opts, { desc = 'Open link in NEW vsplit' }))
  vim.keymap.set('n', '<C-x>', nav.open_link_hsplit, vim.tbl_extend('force', opts, { desc = 'Open link in NEW hsplit' }))
  vim.keymap.set('n', '<C-t>', nav.open_link_tmux, vim.tbl_extend('force', opts, { desc = 'Open link in tmux pane' }))

  -- Link navigation
  vim.keymap.set('n', '<Tab>', nav.next_link, vim.tbl_extend('force', opts, { desc = 'Next link' }))
  vim.keymap.set('n', '<S-Tab>', nav.prev_link, vim.tbl_extend('force', opts, { desc = 'Previous link' }))

  -- Mermaid preview
  vim.keymap.set('n', 'gm', mermaid.open_in_browser, vim.tbl_extend('force', opts, { desc = 'Open mermaid in browser' }))
  vim.keymap.set('n', 'gO', mermaid.open_in_obsidian, vim.tbl_extend('force', opts, { desc = 'Open in Obsidian' }))

  -- Mode switching - explicit key to enter edit mode
  -- Using 'E' (uppercase) to not conflict with vim's 'e' (end of word)
  vim.keymap.set('n', 'E', M.enter_edit_mode, vim.tbl_extend('force', opts, { desc = 'Enter edit mode' }))
  vim.keymap.set('n', '<leader>e', M.enter_edit_mode, vim.tbl_extend('force', opts, { desc = 'Enter edit mode' }))

  -- Close
  vim.keymap.set('n', 'q', '<cmd>q<CR>', vim.tbl_extend('force', opts, { desc = 'Close writeup' }))

  -- The built-in markdown ftplugin (Neovim 0.10+) and some plugins
  -- set gO to TOC. Override it on events that fire after ftplugins.
  local function reapply_gO()
    if vim.api.nvim_buf_is_valid(bufnr) and vim.b[bufnr].writeup_mode == 'view' then
      vim.keymap.set('n', 'gO', mermaid.open_in_obsidian, {
        buffer = bufnr,
        silent = true,
        nowait = true,
        desc = 'Open in Obsidian',
      })
    end
  end

  local group = vim.api.nvim_create_augroup(
    'WriteupViewerKeymaps' .. bufnr, { clear = true }
  )

  vim.api.nvim_create_autocmd({ 'BufWinEnter', 'FileType' }, {
    buffer = bufnr,
    group = group,
    callback = reapply_gO,
    desc = 'Re-apply writeup gO override after ftplugins',
  })
end

--- Clear view mode keymaps from buffer
---@param bufnr number
local function clear_view_keymaps(bufnr)
  local keys = { '<CR>', '<C-v>', '<C-x>', '<C-t>', 'gd', 'go', 'gO', '<Tab>', '<S-Tab>', 'gm', 'E', '<leader>e', 'q' }
  for _, key in ipairs(keys) do
    pcall(vim.keymap.del, 'n', key, { buffer = bufnr })
  end

  -- Clear the re-apply autogroup
  pcall(vim.api.nvim_del_augroup_by_name, 'WriteupViewerKeymaps' .. bufnr)
end

--- Enter view mode for current buffer
---@param bufnr number|nil
M.enter_view_mode = function(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()

  if M.get_mode(bufnr) == 'view' then
    return
  end

  vim.b[bufnr].writeup_mode = 'view'
  -- Not setting modifiable=false to allow render-markdown.nvim to work

  setup_view_keymaps(bufnr)
  update_mode_indicator(bufnr, 'view')

  render.apply(bufnr, function()
    -- Rendering complete
  end)
end

--- Enter edit mode for current buffer
---@param bufnr number|nil
M.enter_edit_mode = function(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()

  if M.get_mode(bufnr) == 'edit' then
    return
  end

  vim.b[bufnr].writeup_mode = 'edit'

  clear_view_keymaps(bufnr)
  update_mode_indicator(bufnr, 'edit')
  render.clear(bufnr)
end

--- Toggle between view and edit mode
---@param bufnr number|nil
M.toggle = function(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()

  local current = M.get_mode(bufnr) or 'edit'

  if current == 'view' then
    M.enter_edit_mode(bufnr)
  else
    M.enter_view_mode(bufnr)
  end
end

--- Cleanup when buffer is unloaded
---@param bufnr number
M.cleanup = function(bufnr)
  render.clear(bufnr)
  clear_mode_indicator(bufnr)
  vim.b[bufnr].writeup_mode = nil
end

return M
