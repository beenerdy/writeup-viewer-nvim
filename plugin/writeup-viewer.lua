-- Prevent double loading
if vim.g.loaded_writeup_viewer then
  return
end
vim.g.loaded_writeup_viewer = true

local config = require('writeup-viewer.config')
local modes = require('writeup-viewer.modes')

-- Autocommand group
local augroup = vim.api.nvim_create_augroup('WriteupViewer', { clear = true })

-- Auto-enter view mode for writeup files
vim.api.nvim_create_autocmd({ 'BufRead', 'BufNewFile' }, {
  group = augroup,
  pattern = '*/Claude Writeups/*/*.md',
  callback = function(args)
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
  pattern = '*/Claude Writeups/*/*.md',
  callback = function(args)
    modes.cleanup(args.buf)
  end,
  desc = 'Cleanup writeup state on buffer unload',
})

-- Re-apply rendering when window is resized (for mermaid images)
vim.api.nvim_create_autocmd('VimResized', {
  group = augroup,
  callback = function()
    local bufnr = vim.api.nvim_get_current_buf()
    if modes.is_view_mode(bufnr) then
      local mermaid = require('writeup-viewer.mermaid')
      mermaid.clear(bufnr)
      mermaid.render_all(bufnr)
    end
  end,
  desc = 'Re-render mermaid on window resize',
})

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
