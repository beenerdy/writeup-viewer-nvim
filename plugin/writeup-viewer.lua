-- Prevent double loading
if vim.g.loaded_writeup_viewer then
  return
end
vim.g.loaded_writeup_viewer = true

local config = require('writeup-viewer.config')
local modes = require('writeup-viewer.modes')

-- Autocommand group
local augroup = vim.api.nvim_create_augroup('WriteupViewer', { clear = true })

-- Check if a buffer is a writeup file
local function is_writeup_file(bufnr)
  local bufname = vim.api.nvim_buf_get_name(bufnr)
  local opts = config.get()
  local writeups_folder = opts.writeups_folder or 'Claude Writeups'
  -- Check if path contains the writeups folder and ends with .md
  return bufname:find(writeups_folder, 1, true) and bufname:match('%.md$')
end

-- Auto-enter view mode for writeup files
vim.api.nvim_create_autocmd({ 'BufRead', 'BufNewFile' }, {
  group = augroup,
  pattern = '*.md',
  callback = function(args)
    if not is_writeup_file(args.buf) then
      return
    end

    local opts = config.get()

    if opts.auto_view_mode then
      -- Defer to ensure buffer is fully loaded
      vim.defer_fn(function()
        -- Only if buffer still exists and is current
        if vim.api.nvim_buf_is_valid(args.buf) then
          modes.enter_view_mode(args.buf)
        end
      end, 100)
    end
  end,
  desc = 'Auto-enter view mode for writeup files',
})

-- Cleanup when buffer is unloaded
vim.api.nvim_create_autocmd('BufUnload', {
  group = augroup,
  pattern = '*.md',
  callback = function(args)
    if is_writeup_file(args.buf) then
      modes.cleanup(args.buf)
    end
  end,
  desc = 'Cleanup writeup state on buffer unload',
})

-- Note: Mermaid diagrams use browser preview (gm keymap) instead of inline rendering
-- This avoids image.nvim setup issues and tmux compatibility problems

-- Restore window options when entering a window with a writeup
vim.api.nvim_create_autocmd('WinEnter', {
  group = augroup,
  callback = function()
    local bufnr = vim.api.nvim_get_current_buf()
    if modes.is_view_mode(bufnr) then
      -- Ensure conceallevel is set for this window
      vim.wo.conceallevel = 2
      vim.wo.concealcursor = 'nc'
    end
  end,
  desc = 'Restore conceal settings on window enter',
})

-- Re-enforce writeup split width when layout changes (e.g. neo-tree toggle)
vim.api.nvim_create_autocmd('WinResized', {
  group = augroup,
  callback = function()
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.api.nvim_win_is_valid(win) then
        local fixed = vim.w[win].writeup_fixed_width
        if fixed and fixed > 0 then
          local current_width = vim.api.nvim_win_get_width(win)
          if current_width ~= fixed then
            vim.api.nvim_win_set_width(win, fixed)
          end
        end
      end
    end
  end,
  desc = 'Re-enforce writeup split width after layout changes',
})
