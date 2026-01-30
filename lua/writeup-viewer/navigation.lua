local M = {}
local links = require('writeup-viewer.links')
local utils = require('writeup-viewer.utils')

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

--- Find a non-writeup window to the right, or return nil to create one
---@return number|nil win_id of right window
local function get_or_create_right_window()
  local current_win = vim.api.nvim_get_current_win()
  local current_pos = vim.api.nvim_win_get_position(current_win)
  local modes = require('writeup-viewer.modes')

  -- Find windows to the right that are not writeup windows
  local wins = vim.api.nvim_tabpage_list_wins(0)
  local right_win = nil
  local right_col = math.huge

  for _, win in ipairs(wins) do
    if win ~= current_win then
      local pos = vim.api.nvim_win_get_position(win)
      local buf = vim.api.nvim_win_get_buf(win)
      local is_writeup = modes.get_mode(buf) ~= nil

      -- Window is to the right and not a writeup
      if pos[2] > current_pos[2] and pos[2] < right_col and not is_writeup then
        right_win = win
        right_col = pos[2]
      end
    end
  end

  return right_win
end

--- Open file in the right panel (reuse existing or create new)
---@param path string
---@param line number|nil
local function open_in_right_panel(path, line)
  local right_win = get_or_create_right_window()

  if right_win then
    -- Reuse existing right window
    vim.api.nvim_set_current_win(right_win)
    vim.cmd('edit ' .. vim.fn.fnameescape(path))
  else
    -- Create new split to the right
    vim.cmd('rightbelow vsplit ' .. vim.fn.fnameescape(path))
  end

  if line then
    pcall(function()
      vim.api.nvim_win_set_cursor(0, { line, 0 })
      vim.cmd('normal! zz')
    end)
  end
end

--- Open link under cursor with given split command
---@param split_cmd string
---@return boolean success
local function open_link_with(split_cmd)
  local link = links.get_link_under_cursor()

  if not link then
    vim.notify('No file reference under cursor', vim.log.levels.INFO)
    return false
  end

  local path, err = links.resolve_path(link.file)

  if not path then
    vim.notify('writeup-viewer: ' .. (err or 'Unknown error'), vim.log.levels.WARN)
    return false
  end

  open_file(path, link.line, split_cmd)
  return true
end

--- Open link under cursor in right panel (reuse or create)
M.open_link = function()
  local link = links.get_link_under_cursor()

  if not link then
    vim.notify('No file reference under cursor', vim.log.levels.INFO)
    return false
  end

  local path, err = links.resolve_path(link.file)

  if not path then
    vim.notify('writeup-viewer: ' .. (err or 'Unknown error'), vim.log.levels.WARN)
    return false
  end

  open_in_right_panel(path, link.line)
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
    -- Fall back to vsplit
    M.open_link_vsplit()
    return
  end

  local link = links.get_link_under_cursor()

  if not link then
    vim.notify('No file reference under cursor', vim.log.levels.INFO)
    return
  end

  local path, err = links.resolve_path(link.file)

  if not path then
    vim.notify('writeup-viewer: ' .. (err or 'Unknown error'), vim.log.levels.WARN)
    return
  end

  local line_arg = link.line and ('+' .. link.line) or ''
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

return M
