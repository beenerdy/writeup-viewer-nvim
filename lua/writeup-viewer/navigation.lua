local M = {}
local links = require('writeup-viewer.links')
local utils = require('writeup-viewer.utils')

-- Track the code preview window per tab
local preview_windows = {}

--- Open a file at a specific line
---@param path string
---@param line number|nil
---@param cmd string vim command to use (edit, vsplit, split)
local function open_file(path, line, cmd)
  vim.cmd(cmd .. ' ' .. vim.fn.fnameescape(path))

  if line then
    -- Use pcall in case line is out of range
    pcall(function()
      vim.api.nvim_win_set_cursor(0, { line, 0 })
      vim.cmd('normal! zz')
    end)
  end
end

--- Get or create the preview window for the current tab
---@return number|nil win_id
local function get_preview_window()
  local tabpage = vim.api.nvim_get_current_tabpage()
  local win = preview_windows[tabpage]

  -- Check if stored window is still valid
  if win and vim.api.nvim_win_is_valid(win) then
    return win
  end

  -- Invalid or no window stored
  preview_windows[tabpage] = nil
  return nil
end

--- Set the preview window for the current tab
---@param win number
local function set_preview_window(win)
  local tabpage = vim.api.nvim_get_current_tabpage()
  preview_windows[tabpage] = win
end

-- Expose for use by picker
M.set_preview_window = set_preview_window

--- Open file in the right panel (reuse existing or create new)
---@param path string
---@param line number|nil
---@param stay_in_file boolean|nil if true, don't return to writeup
local function open_in_right_panel(path, line, stay_in_file)
  local writeup_win = vim.api.nvim_get_current_win()
  local preview_win = get_preview_window()

  if preview_win then
    -- Reuse existing preview window
    vim.api.nvim_set_current_win(preview_win)
    vim.cmd('edit ' .. vim.fn.fnameescape(path))
  else
    -- Create new split to the right
    vim.cmd('rightbelow vsplit ' .. vim.fn.fnameescape(path))
    -- Store this as our preview window
    set_preview_window(vim.api.nvim_get_current_win())
  end

  if line then
    pcall(function()
      vim.api.nvim_win_set_cursor(0, { line, 0 })
      vim.cmd('normal! zz')
    end)
  end

  -- Return focus to writeup window unless told to stay
  if not stay_in_file then
    vim.api.nvim_set_current_win(writeup_win)
  end
end

--- Resolve the link or code block source under cursor
--- Falls back to source annotation when inside an annotated code block
---@return string|nil path, number|nil line, string|nil error
local function resolve_under_cursor()
  local link = links.get_link_under_cursor()

  if link then
    local path, err = links.resolve_path(link.file, nil, link.is_absolute)
    return path, link.line, err
  end

  -- Fallback: check if cursor is inside an annotated code block
  local source = links.get_code_block_source()
  if source then
    local path, err = links.resolve_path(source.file, nil, source.is_absolute)
    return path, source.line, err
  end

  return nil, nil, nil
end

--- Open link under cursor with given split command
---@param split_cmd string
---@return boolean success
local function open_link_with(split_cmd)
  local path, line, err = resolve_under_cursor()

  if not path and not err then
    vim.notify('No file reference under cursor', vim.log.levels.INFO)
    return false
  end

  if not path then
    vim.notify('writeup-viewer: ' .. (err or 'Unknown error'), vim.log.levels.WARN)
    return false
  end

  open_file(path, line, split_cmd)
  return true
end

--- Open link under cursor in right panel (reuse or create), return to writeup
M.open_link = function()
  local path, line, err = resolve_under_cursor()

  if not path and not err then
    vim.notify('No file reference under cursor', vim.log.levels.INFO)
    return false
  end

  if not path then
    vim.notify('writeup-viewer: ' .. (err or 'Unknown error'), vim.log.levels.WARN)
    return false
  end

  open_in_right_panel(path, line)
  return true
end

--- Open link and stay in the file (for editing)
M.open_link_and_stay = function()
  local path, line, err = resolve_under_cursor()

  if not path and not err then
    vim.notify('No file reference under cursor', vim.log.levels.INFO)
    return false
  end

  if not path then
    vim.notify('writeup-viewer: ' .. (err or 'Unknown error'), vim.log.levels.WARN)
    return false
  end

  open_in_right_panel(path, line, true)
  return true
end

--- Open link under cursor in NEW vertical split (right)
M.open_link_vsplit = function()
  open_link_with('rightbelow vsplit')
end

--- Open link under cursor in NEW horizontal split (below)
M.open_link_hsplit = function()
  open_link_with('rightbelow split')
end

--- Open link under cursor in current window
M.open_link_edit = function()
  open_link_with('edit')
end

--- Open link under cursor in new tmux pane
M.open_link_tmux = function()
  if not utils.in_tmux() then
    vim.notify('writeup-viewer: Not running in tmux', vim.log.levels.WARN)
    M.open_link_vsplit()
    return
  end

  local path, line, err = resolve_under_cursor()

  if not path and not err then
    vim.notify('No file reference under cursor', vim.log.levels.INFO)
    return
  end

  if not path then
    vim.notify('writeup-viewer: ' .. (err or 'Unknown error'), vim.log.levels.WARN)
    return
  end

  local line_arg = line and ('+' .. line) or ''
  local cmd = string.format(
    'tmux split-window -h "nvim %s %s"',
    line_arg,
    vim.fn.shellescape(path)
  )

  vim.fn.system(cmd)
end

--- Navigate to next link in buffer
M.next_link = function()
  local bufnr = vim.api.nvim_get_current_buf()
  local cursor = vim.api.nvim_win_get_cursor(0)
  local current_line = cursor[1]
  local current_col = cursor[2] + 1

  local all_links = links.find_all_links(bufnr)

  -- Find next link after cursor
  for _, link in ipairs(all_links) do
    if link.line_num > current_line or
       (link.line_num == current_line and link.start_col > current_col) then
      vim.api.nvim_win_set_cursor(0, { link.line_num, link.start_col - 1 })
      return
    end
  end

  -- Wrap to first link
  if #all_links > 0 then
    local first = all_links[1]
    vim.api.nvim_win_set_cursor(0, { first.line_num, first.start_col - 1 })
  end
end

--- Navigate to previous link in buffer
M.prev_link = function()
  local bufnr = vim.api.nvim_get_current_buf()
  local cursor = vim.api.nvim_win_get_cursor(0)
  local current_line = cursor[1]
  local current_col = cursor[2] + 1

  local all_links = links.find_all_links(bufnr)

  -- Find previous link before cursor (iterate backwards)
  for i = #all_links, 1, -1 do
    local link = all_links[i]
    if link.line_num < current_line or
       (link.line_num == current_line and link.end_col < current_col) then
      vim.api.nvim_win_set_cursor(0, { link.line_num, link.start_col - 1 })
      return
    end
  end

  -- Wrap to last link
  if #all_links > 0 then
    local last = all_links[#all_links]
    vim.api.nvim_win_set_cursor(0, { last.line_num, last.start_col - 1 })
  end
end

--- Clear preview window tracking for current tab
M.clear_preview = function()
  local tabpage = vim.api.nvim_get_current_tabpage()
  preview_windows[tabpage] = nil
end

return M
