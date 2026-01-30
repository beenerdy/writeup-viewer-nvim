local M = {}
local config = require('writeup-viewer.config')
local utils = require('writeup-viewer.utils')

-- Track rendering state per buffer
-- { [bufnr]: { images = {}, blocks = {}, rendering = boolean } }
M.state = {}

--- Base64 encode a string
---@param data string
---@return string
local function base64_encode(data)
  local b = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
  return ((data:gsub('.', function(x)
    local r, b_val = '', x:byte()
    for i = 8, 1, -1 do r = r .. (b_val % 2 ^ i - b_val % 2 ^ (i - 1) > 0 and '1' or '0') end
    return r
  end) .. '0000'):gsub('%d%d%d?%d?%d?%d?', function(x)
    if #x < 6 then return '' end
    local c = 0
    for i = 1, 6 do c = c + (x:sub(i, i) == '1' and 2 ^ (6 - i) or 0) end
    return b:sub(c + 1, c + 1)
  end) .. ({ '', '==', '=' })[#data % 3 + 1])
end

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

--- Get mermaid block under cursor
---@param bufnr number|nil
---@return table|nil {start_line, end_line, content}
M.get_block_under_cursor = function(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local cursor = vim.api.nvim_win_get_cursor(0)
  local current_line = cursor[1]

  local blocks = M.find_blocks(bufnr)

  for _, block in ipairs(blocks) do
    if current_line >= block.start_line and current_line <= block.end_line then
      return block
    end
  end

  return nil
end

--- Open mermaid block under cursor in browser (mermaid.live)
M.open_in_browser = function()
  local block = M.get_block_under_cursor()

  if not block then
    vim.notify('No mermaid block under cursor', vim.log.levels.INFO)
    return
  end

  -- Create mermaid.live URL with base64 encoded content
  -- Format: https://mermaid.live/edit#base64:<base64-encoded-json>
  local json = vim.fn.json_encode({
    code = block.content,
    mermaid = { theme = 'default' },
    autoSync = true,
  })

  local encoded = base64_encode(json)
  local url = 'https://mermaid.live/edit#base64:' .. encoded

  -- Open in browser
  local open_cmd
  if vim.fn.has('mac') == 1 then
    open_cmd = 'open'
  elseif vim.fn.has('unix') == 1 then
    open_cmd = 'xdg-open'
  else
    open_cmd = 'start'
  end

  vim.fn.jobstart({ open_cmd, url }, { detach = true })
  vim.notify('Opened mermaid diagram in browser', vim.log.levels.INFO)
end

--- URL encode a string
---@param str string
---@return string
local function url_encode(str)
  str = str:gsub('([^%w%-_.~])', function(c)
    return string.format('%%%02X', string.byte(c))
  end)
  return str
end

--- Open current file in Obsidian at mermaid block location
--- Requires Advanced URI plugin for line number support
M.open_in_obsidian = function()
  local block = M.get_block_under_cursor()
  local line = block and block.start_line or vim.api.nvim_win_get_cursor(0)[1]

  local filepath = vim.api.nvim_buf_get_name(0)
  if filepath == '' then
    vim.notify('Buffer has no file path', vim.log.levels.WARN)
    return
  end

  local opts = config.get()
  local vault_name = vim.fn.fnamemodify(opts.vault_path, ':t')

  -- Get relative path within vault
  local relative_path = filepath:gsub('^' .. vim.pesc(opts.vault_path) .. '/', '')

  -- Advanced URI with reading/preview mode
  -- Format: obsidian://advanced-uri?vault=NAME&filepath=PATH&line=LINE&viewmode=preview
  local url = string.format(
    'obsidian://advanced-uri?vault=%s&filepath=%s&line=%d&viewmode=preview',
    url_encode(vault_name),
    url_encode(relative_path),
    line
  )

  local open_cmd = vim.fn.has('mac') == 1 and 'open' or 'xdg-open'
  vim.fn.jobstart({ open_cmd, url }, { detach = true })
  vim.notify('Opening in Obsidian at line ' .. line, vim.log.levels.INFO)
end

return M
