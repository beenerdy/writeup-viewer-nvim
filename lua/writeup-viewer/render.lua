local M = {}
local links = require('writeup-viewer.links')
local config = require('writeup-viewer.config')

-- Namespace for extmarks and highlights
local ns = vim.api.nvim_create_namespace('writeup-viewer')

-- Store original window options per buffer
local original_options = {}



--- Apply view mode rendering to buffer
---@param bufnr number
---@param callback fun()|nil Called when rendering is complete
M.apply = function(bufnr, callback)
  bufnr = bufnr or vim.api.nvim_get_current_buf()

  -- Store original window options
  local win = vim.api.nvim_get_current_win()
  local opts = config.get()

  original_options[bufnr] = {
    conceallevel = vim.wo[win].conceallevel,
    concealcursor = vim.wo[win].concealcursor,
    wrap = vim.wo[win].wrap,
    linebreak = vim.wo[win].linebreak,
    breakindent = vim.wo[win].breakindent,
    showbreak = vim.wo[win].showbreak,
  }

  -- Set conceal for markdown rendering
  vim.api.nvim_set_option_value('conceallevel', 2, { win = win })
  vim.api.nvim_set_option_value('concealcursor', 'nc', { win = win })

  -- Soft-wrap at the window edge for clean display
  -- Control the effective wrap column via split_width in config
  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  vim.wo[win].breakindent = true
  vim.wo[win].showbreak = '  '

  -- Highlight file references
  M.highlight_links(bufnr)

  -- Mermaid diagrams: use 'gm' keymap to open in browser (no inline rendering)
  -- This avoids tmux/terminal compatibility issues

  if callback then
    callback()
  end
end

--- Clear view mode rendering from buffer
---@param bufnr number
M.clear = function(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()

  -- Restore original window options
  local win = vim.api.nvim_get_current_win()
  local orig = original_options[bufnr]
  if orig then
    vim.api.nvim_set_option_value('conceallevel', orig.conceallevel, { win = win })
    vim.api.nvim_set_option_value('concealcursor', orig.concealcursor, { win = win })
    vim.wo[win].wrap = orig.wrap
    vim.wo[win].linebreak = orig.linebreak
    vim.wo[win].breakindent = orig.breakindent
    vim.wo[win].showbreak = orig.showbreak
    original_options[bufnr] = nil
  else
    vim.api.nvim_set_option_value('conceallevel', 0, { win = win })
  end

  -- Clear link highlights
  vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
end

--- Highlight all file references as links
---@param bufnr number
M.highlight_links = function(bufnr)
  -- Clear existing highlights
  vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)

  local all_links = links.find_all_links(bufnr)

  for _, link in ipairs(all_links) do
    if link.is_source_block then
      -- Virtual text on the fence line to indicate navigable source
      local short_file = link.file:match('[^/]+$') or link.file
      local label = link.target_line
        and string.format(' [source: %s:%d]', short_file, link.target_line)
        or string.format(' [source: %s]', short_file)

      vim.api.nvim_buf_set_extmark(bufnr, ns, link.line_num - 1, 0, {
        virt_text = { { label, 'DiagnosticHint' } },
        virt_text_pos = 'eol',
      })
    else
      -- Add underline highlight for inline file references
      vim.api.nvim_buf_add_highlight(
        bufnr,
        ns,
        'Underlined',
        link.line_num - 1,  -- 0-indexed
        link.start_col - 1,
        link.end_col
      )
    end
  end
end

--- Refresh link highlights (useful after buffer changes)
---@param bufnr number
M.refresh_links = function(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  M.highlight_links(bufnr)
end

return M
