local M = {}
local mermaid = require('writeup-viewer.mermaid')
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
  }

  -- Set conceal for markdown rendering
  vim.api.nvim_set_option_value('conceallevel', 2, { win = win })
  vim.api.nvim_set_option_value('concealcursor', 'nc', { win = win })

  -- Enable wrap for long lines
  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true

  -- Enable centered reading mode if no-neck-pain is available
  pcall(function()
    local nnp = require('no-neck-pain')
    if not vim.g.no_neck_pain_enabled then
      nnp.enable()
      vim.g.writeup_enabled_nnp = true
    end
  end)

  -- Highlight file references
  M.highlight_links(bufnr)

  -- Render mermaid diagrams (async)
  mermaid.render_all(bufnr, callback)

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
    original_options[bufnr] = nil
  else
    vim.api.nvim_set_option_value('conceallevel', 0, { win = win })
  end

  -- Disable centered reading mode if we enabled it
  if vim.g.writeup_enabled_nnp then
    pcall(function()
      require('no-neck-pain').disable()
    end)
    vim.g.writeup_enabled_nnp = nil
  end

  -- Clear mermaid images
  mermaid.clear(bufnr)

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
    -- Add underline highlight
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

--- Refresh link highlights (useful after buffer changes)
---@param bufnr number
M.refresh_links = function(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  M.highlight_links(bufnr)
end

return M
