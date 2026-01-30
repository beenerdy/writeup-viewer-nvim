local M = {}
local config = require('writeup-viewer.config')
local utils = require('writeup-viewer.utils')

-- Track rendering state per buffer
-- { [bufnr]: { images = {}, blocks = {}, rendering = boolean } }
M.state = {}

--- Check if mermaid-cli is available
---@return boolean
M.is_available = function()
  return utils.command_exists('mmdc')
end

--- Get cache path for mermaid content
---@param content string
---@return string
local function get_cache_path(content)
  local opts = config.get()
  local hash = utils.hash(content)
  return opts.cache_dir .. '/mermaid-' .. hash .. '.png'
end

--- Find all mermaid code blocks in buffer
---@param bufnr number
---@return table[] Array of {start_line, end_line, content}
M.find_blocks = function(bufnr)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local blocks = {}
  local in_block = false
  local block_start = nil
  local block_content = {}

  for i, line in ipairs(lines) do
    if line:match('^%s*```mermaid') then
      in_block = true
      block_start = i
      block_content = {}
    elseif in_block and line:match('^%s*```%s*$') then
      in_block = false
      table.insert(blocks, {
        start_line = block_start,
        end_line = i,
        content = table.concat(block_content, '\n'),
      })
    elseif in_block then
      table.insert(block_content, line)
    end
  end

  return blocks
end

--- Render mermaid content to PNG asynchronously
---@param content string
---@param callback fun(path: string|nil, err: string|nil)
M.render_async = function(content, callback)
  local cache_path = get_cache_path(content)

  -- Check cache first
  if utils.is_file(cache_path) then
    callback(cache_path, nil)
    return
  end

  -- Write temp input file
  local temp_input = vim.fn.tempname() .. '.mmd'
  local f = io.open(temp_input, 'w')
  if not f then
    callback(nil, 'Failed to create temp file')
    return
  end
  f:write(content)
  f:close()

  local opts = config.get()
  local cmd = string.format(
    'mmdc -i %s -o %s -b %s -t %s 2>&1',
    vim.fn.shellescape(temp_input),
    vim.fn.shellescape(cache_path),
    vim.fn.shellescape(opts.mermaid_background),
    vim.fn.shellescape(opts.mermaid_theme)
  )

  utils.async_cmd(cmd, function(code, _, stderr)
    -- Clean up temp file
    vim.fn.delete(temp_input)

    if code == 0 and utils.is_file(cache_path) then
      callback(cache_path, nil)
    else
      callback(nil, 'mmdc failed: ' .. (stderr or 'unknown error'))
    end
  end)
end

--- Display a single mermaid image using image.nvim
---@param bufnr number
---@param png_path string
---@param block table {start_line, end_line}
---@return table|nil image object
local function display_image(bufnr, png_path, block)
  local has_image, image = pcall(require, 'image')
  if not has_image then
    return nil
  end

  -- Get the image API
  local img = image.from_file(png_path, {
    buffer = bufnr,
    window = vim.api.nvim_get_current_win(),
    with_virtual_padding = true,
    inline = true,
    -- Position after the ```mermaid line
    x = 0,
    y = block.start_line,
  })

  if img then
    -- Render the image
    pcall(function() img:render() end)
  end

  return img
end

--- Render and display all mermaid diagrams in buffer
---@param bufnr number
---@param callback fun()|nil Called when all rendering is complete
M.render_all = function(bufnr, callback)
  if not M.is_available() then
    vim.notify('writeup-viewer: mmdc not found. Install: npm i -g @mermaid-js/mermaid-cli', vim.log.levels.WARN)
    if callback then callback() end
    return
  end

  if not utils.terminal_supports_images() then
    vim.notify('writeup-viewer: Terminal does not support inline images', vim.log.levels.WARN)
    if callback then callback() end
    return
  end

  -- Initialize state for this buffer
  M.state[bufnr] = M.state[bufnr] or { images = {}, blocks = {}, rendering = false }

  if M.state[bufnr].rendering then
    -- Already rendering, skip
    if callback then callback() end
    return
  end

  M.state[bufnr].rendering = true

  local blocks = M.find_blocks(bufnr)
  M.state[bufnr].blocks = blocks

  if #blocks == 0 then
    M.state[bufnr].rendering = false
    if callback then callback() end
    return
  end

  local pending = #blocks
  local function on_block_done()
    pending = pending - 1
    if pending == 0 then
      M.state[bufnr].rendering = false
      if callback then callback() end
    end
  end

  for _, block in ipairs(blocks) do
    M.render_async(block.content, function(png_path, err)
      if err then
        vim.notify('writeup-viewer: ' .. err, vim.log.levels.WARN)
        on_block_done()
        return
      end

      if png_path then
        local img = display_image(bufnr, png_path, block)
        if img then
          table.insert(M.state[bufnr].images, img)
        end
      end

      on_block_done()
    end)
  end
end

--- Clear all rendered mermaid images from buffer
---@param bufnr number
M.clear = function(bufnr)
  local state = M.state[bufnr]
  if not state then return end

  for _, img in ipairs(state.images or {}) do
    pcall(function() img:clear() end)
  end

  M.state[bufnr] = { images = {}, blocks = {}, rendering = false }
end

--- Clear all state (for plugin cleanup)
M.clear_all = function()
  for bufnr, _ in pairs(M.state) do
    M.clear(bufnr)
  end
  M.state = {}
end

return M
