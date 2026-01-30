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

-- Re-apply rendering when window is resized (for mermaid images and tables)
vim.api.nvim_create_autocmd('VimResized', {
  group = augroup,
  callback = function()
    local bufnr = vim.api.nvim_get_current_buf()
    if modes.is_view_mode(bufnr) then
      -- Re-render mermaid
      local mermaid = require('writeup-viewer.mermaid')
      mermaid.clear(bufnr)
      mermaid.render_all(bufnr)

      -- Refresh render-markdown (for tables)
      pcall(vim.cmd, 'RenderMarkdown buf_disable')
      vim.defer_fn(function()
        pcall(vim.cmd, 'RenderMarkdown buf_enable')
      end, 50)
    end
  end,
  desc = 'Re-render on window resize',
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
