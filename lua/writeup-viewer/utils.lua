local M = {}

--- Check if a command exists in PATH
---@param cmd string
---@return boolean
M.command_exists = function(cmd)
  return vim.fn.executable(cmd) == 1
end

--- Check if running inside tmux
---@return boolean
M.in_tmux = function()
  return vim.env.TMUX ~= nil
end

--- Check if terminal supports images (kitty protocol)
---@return boolean
M.terminal_supports_images = function()
  local term = vim.env.TERM or ''
  local term_program = vim.env.TERM_PROGRAM or ''

  -- Known terminals with kitty graphics protocol support
  local supported = {
    'kitty',
    'wezterm',
    'WezTerm',
  }

  for _, t in ipairs(supported) do
    if term:find(t) or term_program:find(t) then
      return true
    end
  end

  -- Check for kitty graphics support via KITTY_WINDOW_ID
  if vim.env.KITTY_WINDOW_ID then
    return true
  end

  -- Check for WezTerm (even through tmux)
  if vim.env.WEZTERM_PANE then
    return true
  end

  -- Check TERM_PROGRAM of parent (sometimes set even in tmux)
  if vim.env.LC_TERMINAL and vim.env.LC_TERMINAL:lower():find('wezterm') then
    return true
  end

  return false
end

--- Debounce a function
---@param fn function
---@param ms number
---@return function
M.debounce = function(fn, ms)
  local timer = vim.uv.new_timer()
  return function(...)
    local args = { ... }
    timer:stop()
    timer:start(ms, 0, vim.schedule_wrap(function()
      fn(unpack(args))
    end))
  end
end

--- Generate a hash for content (for caching)
---@param content string
---@return string
M.hash = function(content)
  return vim.fn.sha256(content):sub(1, 16)
end

--- Parse YAML frontmatter from buffer
---@param bufnr number
---@return table|nil
M.parse_frontmatter = function(bufnr)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, 50, false)

  -- Check for opening ---
  if #lines == 0 or lines[1] ~= '---' then
    return nil
  end

  local frontmatter = {}
  local in_frontmatter = true
  local i = 2

  while i <= #lines and in_frontmatter do
    local line = lines[i]

    if line == '---' then
      in_frontmatter = false
    else
      -- Simple YAML key: value parsing
      -- Handles: key: value, key: "value", key: 'value'
      local key, value = line:match('^([%w_%-]+):%s*(.*)$')
      if key and value then
        -- Strip quotes
        value = value:gsub('^["\']', ''):gsub('["\']$', '')
        -- Strip inline comments
        value = value:gsub('%s*#.*$', '')
        value = vim.trim(value)
        if value ~= '' then
          frontmatter[key] = value
        end
      end
    end

    i = i + 1
  end

  return frontmatter
end

--- Get git root for a directory
---@param dir string|nil
---@return string|nil
M.get_git_root = function(dir)
  dir = dir or vim.fn.getcwd()
  local result = vim.fn.systemlist('git -C ' .. vim.fn.shellescape(dir) .. ' rev-parse --show-toplevel 2>/dev/null')
  if vim.v.shell_error == 0 and result[1] then
    return result[1]
  end
  return nil
end

--- Get the basename of a path
---@param path string
---@return string
M.basename = function(path)
  return vim.fn.fnamemodify(path, ':t')
end

--- Expand path with ~ and env vars
---@param path string
---@return string
M.expand_path = function(path)
  return vim.fn.expand(path)
end

--- Check if path exists and is a directory
---@param path string
---@return boolean
M.is_directory = function(path)
  return vim.fn.isdirectory(M.expand_path(path)) == 1
end

--- Check if path exists and is a file
---@param path string
---@return boolean
M.is_file = function(path)
  return vim.fn.filereadable(M.expand_path(path)) == 1
end

--- Create directory if it doesn't exist
---@param path string
---@return boolean success
M.ensure_directory = function(path)
  local expanded = M.expand_path(path)
  if not M.is_directory(expanded) then
    return vim.fn.mkdir(expanded, 'p') == 1
  end
  return true
end

--- Run async shell command
---@param cmd string
---@param callback fun(code: number, stdout: string, stderr: string)
M.async_cmd = function(cmd, callback)
  local stdout_data = {}
  local stderr_data = {}

  vim.fn.jobstart(cmd, {
    on_stdout = function(_, data)
      if data then
        for _, line in ipairs(data) do
          if line ~= '' then
            table.insert(stdout_data, line)
          end
        end
      end
    end,
    on_stderr = function(_, data)
      if data then
        for _, line in ipairs(data) do
          if line ~= '' then
            table.insert(stderr_data, line)
          end
        end
      end
    end,
    on_exit = function(_, code)
      vim.schedule(function()
        callback(code, table.concat(stdout_data, '\n'), table.concat(stderr_data, '\n'))
      end)
    end,
  })
end

return M
