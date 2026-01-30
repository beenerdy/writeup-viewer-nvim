local M = {}
local config = require('writeup-viewer.config')
local utils = require('writeup-viewer.utils')

-- File extension whitelist to avoid false positives
local VALID_EXTENSIONS = {
  -- Code
  'ts', 'tsx', 'js', 'jsx', 'mjs', 'cjs',
  'py', 'rb', 'go', 'rs', 'java', 'kt', 'scala',
  'c', 'cpp', 'h', 'hpp', 'cc',
  'lua', 'vim', 'sh', 'bash', 'zsh',
  'php', 'swift', 'cs', 'fs',
  'ex', 'exs', 'erl', 'hrl',
  'clj', 'cljs', 'cljc',
  'hs', 'ml', 'mli',
  'r', 'R', 'jl',
  -- Config/data
  'json', 'yaml', 'yml', 'toml', 'xml',
  'env', 'ini', 'conf', 'cfg',
  -- Web
  'html', 'htm', 'css', 'scss', 'sass', 'less',
  'vue', 'svelte', 'astro',
  -- Docs
  'md', 'mdx', 'txt', 'rst',
  -- Other
  'sql', 'graphql', 'gql', 'prisma',
  'dockerfile', 'Dockerfile',
  'makefile', 'Makefile',
}

local extension_set = {}
for _, ext in ipairs(VALID_EXTENSIONS) do
  extension_set[ext:lower()] = true
end

--- Check if extension is valid for code files
---@param ext string
---@return boolean
local function is_valid_extension(ext)
  return extension_set[ext:lower()] ~= nil
end

--- Extract file reference from text at position
--- Returns match info if cursor is within a valid file reference
---@param line string
---@param col number 1-indexed cursor column
---@return table|nil {file: string, line: number|nil, start_col: number, end_col: number}
M.get_link_at_position = function(line, col)
  -- Pattern components:
  -- Path: word chars, hyphens, underscores, dots, slashes
  -- Must have at least one slash (to distinguish from version numbers)
  -- Extension: 2-10 chars
  -- Optional line number: :digits

  -- Try backtick-wrapped first (higher priority)
  local patterns = {
    -- `path/to/file.ext:123`
    { pattern = '`([%w_%-./]+/[%w_%-./]+%.([%w]+)):(%d+)`', has_line = true },
    -- `path/to/file.ext`
    { pattern = '`([%w_%-./]+/[%w_%-./]+%.([%w]+))`', has_line = false },
    -- path/to/file.ext:123 (bare)
    { pattern = '([%w_%-./]+/[%w_%-./]+%.([%w]+)):(%d+)', has_line = true },
    -- path/to/file.ext (bare, but be careful)
    { pattern = '([%w_%-./]+/[%w_%-./]+%.([%w]+))', has_line = false },
  }

  for _, p in ipairs(patterns) do
    local search_start = 1
    while search_start <= #line do
      local match_start, match_end, file, ext, line_num

      if p.has_line then
        match_start, match_end, file, ext, line_num = line:find(p.pattern, search_start)
      else
        match_start, match_end, file, ext = line:find(p.pattern, search_start)
      end

      if not match_start then
        break
      end

      -- Check if cursor is within this match
      if col >= match_start and col <= match_end then
        -- Validate extension
        if is_valid_extension(ext) then
          return {
            file = file,
            line = line_num and tonumber(line_num) or nil,
            start_col = match_start,
            end_col = match_end,
            extension = ext,
          }
        end
      end

      search_start = match_end + 1
    end
  end

  return nil
end

--- Get the link under cursor in current buffer
---@return table|nil
M.get_link_under_cursor = function()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1
  return M.get_link_at_position(line, col)
end

--- Get project root for current buffer
---@param bufnr number|nil
---@return string|nil
M.get_project_root = function(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local opts = config.get()

  -- Check frontmatter first
  local frontmatter = utils.parse_frontmatter(bufnr)
  if frontmatter and frontmatter.project then
    local project_path = utils.expand_path(frontmatter.project)
    if utils.is_directory(project_path) then
      return project_path
    end
  end

  -- Derive from folder structure
  local bufname = vim.api.nvim_buf_get_name(bufnr)
  local writeups_path = config.get_writeups_path()

  if bufname:find(writeups_path, 1, true) then
    -- Extract project name from path
    local relative = bufname:sub(#writeups_path + 2)
    local project_name = relative:match('^([^/]+)/')

    if project_name then
      -- Check configured project roots
      if opts.project_roots[project_name] then
        return opts.project_roots[project_name]
      end

      -- Try common locations
      local common_paths = {
        vim.env.HOME .. '/code/' .. project_name,
        vim.env.HOME .. '/projects/' .. project_name,
        vim.env.HOME .. '/dev/' .. project_name,
        vim.env.HOME .. '/' .. project_name,
      }

      for _, path in ipairs(common_paths) do
        if utils.is_directory(path) then
          return path
        end
      end
    end
  end

  return nil
end

--- Resolve relative path to absolute
---@param relative_path string
---@param bufnr number|nil
---@return string|nil absolute_path
---@return string|nil error
M.resolve_path = function(relative_path, bufnr)
  local project_root = M.get_project_root(bufnr)

  if not project_root then
    return nil, 'No project root configured for this writeup'
  end

  -- Clean up the path (remove leading ./)
  relative_path = relative_path:gsub('^%./', '')

  local absolute = project_root .. '/' .. relative_path

  if utils.is_file(absolute) then
    return absolute, nil
  end

  -- Try common path transformations
  local alternatives = {
    -- Without src/ prefix
    relative_path:match('^src/(.+)') and (project_root .. '/' .. relative_path:match('^src/(.+)')),
    -- With src/ prefix added
    project_root .. '/src/' .. relative_path,
    -- In app/ directory (Next.js)
    project_root .. '/app/' .. relative_path,
  }

  for _, alt in ipairs(alternatives) do
    if alt and utils.is_file(alt) then
      return alt, nil
    end
  end

  return nil, 'File not found: ' .. relative_path
end

--- Find all file references in buffer
---@param bufnr number
---@return table[] Array of {line_num, start_col, end_col, file, line}
M.find_all_links = function(bufnr)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local links = {}

  for line_num, line in ipairs(lines) do
    -- Scan entire line for links
    local col = 1
    while col <= #line do
      local link = M.get_link_at_position(line, col)
      if link then
        table.insert(links, {
          line_num = line_num,
          start_col = link.start_col,
          end_col = link.end_col,
          file = link.file,
          target_line = link.line,
        })
        col = link.end_col + 1
      else
        col = col + 1
      end
    end
  end

  return links
end

return M
