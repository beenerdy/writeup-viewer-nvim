local M = {}
local mermaid = require('writeup-viewer.mermaid')
local links = require('writeup-viewer.links')

-- Namespace for extmarks and highlights
local ns = vim.api.nvim_create_namespace('writeup-viewer')

-- Store original window options per buffer
local original_options = {}

--- Disable render-markdown updates for buffer (keeps existing rendering)
---@param bufnr number
local function pause_render_markdown(bufnr)
  -- Set a buffer variable that we can check to skip render-markdown's autocmds
  vim.b[bufnr].render_markdown_disabled = true
  -- Use the command if available
  pcall(vim.cmd, 'RenderMarkdown buf_disable')
end

--- Re-enable render-markdown for buffer
---@param bufnr number
local function resume_render_markdown(bufnr)
  vim.b[bufnr].render_markdown_disabled = nil
  pcall(vim.cmd, 'RenderMarkdown buf_enable')
end


--- Apply view mode rendering to buffer
---@param bufnr number
---@param callback fun()|nil Called when rendering is complete
M.apply = function(bufnr, callback)
  bufnr = bufnr or vim.api.nvim_get_current_buf()

  -- Store original window options
  local win = vim.api.nvim_get_current_win()
  original_options[bufnr] = {
    conceallevel = vim.wo[win].conceallevel,
    concealcursor = vim.wo[win].concealcursor,
  }

  -- Set conceal for markdown rendering
  vim.api.nvim_set_option_value('conceallevel', 2, { win = win })
  vim.api.nvim_set_option_value('concealcursor', 'nc', { win = win })

  -- Pause render-markdown updates (conflicts with non-modifiable buffer)
  pause_render_markdown(bufnr)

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
    original_options[bufnr] = nil
  else
    vim.api.nvim_set_option_value('conceallevel', 0, { win = win })
  end

  -- Resume render-markdown
  resume_render_markdown(bufnr)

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
