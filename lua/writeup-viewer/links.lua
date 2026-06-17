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
---@return table|nil {file: string, line: number|nil, start_col: number, end_col: number, is_absolute: boolean}
M.get_link_at_position = function(line, col)
  -- Pattern components:
  -- Path: word chars, hyphens, underscores, dots, slashes
  -- Must have at least one slash (to distinguish from version numbers)
  -- Extension: 2-10 chars
  -- Optional line number: :digits

  -- Try backtick-wrapped first (higher priority)
  -- Backtick-wrapped paths can contain spaces
  -- Bare paths cannot contain spaces (ambiguous)
  local patterns = {
    -- `~/path with spaces/file.ext:123` or `/abs/path/file.ext:123` (backtick, with line)
    { pattern = '`([~]?/[%w_%-. /%[%]]+%.([%w]+)):(%d+)`', has_line = true, is_absolute = true },
    -- `~/path with spaces/file.ext` or `/abs/path/file.ext` (backtick, no line)
    { pattern = '`([~]?/[%w_%-. /%[%]]+%.([%w]+))`', has_line = false, is_absolute = true },
    -- `path/to/file.ext:123` (relative backtick with line)
    { pattern = '`([%w_%-./%[%]]+/[%w_%-./%[%]]+%.([%w]+)):(%d+)`', has_line = true, is_absolute = false },
    -- `path/to/file.ext` (relative backtick no line)
    { pattern = '`([%w_%-./%[%]]+/[%w_%-./%[%]]+%.([%w]+))`', has_line = false, is_absolute = false },
    -- ~/path/to/file.ext:123 or /abs/path/file.ext:123 (bare, no spaces, with line)
    { pattern = '([~]?/[%w_%-./%[%]]+%.([%w]+)):(%d+)', has_line = true, is_absolute = true },
    -- ~/path/to/file.ext or /abs/path/file.ext (bare, no spaces, no line)
    { pattern = '([~]?/[%w_%-./%[%]]+%.([%w]+))', has_line = false, is_absolute = true },
    -- path/to/file.ext:123 (relative bare with line)
    { pattern = '([%w_%-./%[%]]+/[%w_%-./%[%]]+%.([%w]+)):(%d+)', has_line = true, is_absolute = false },
    -- path/to/file.ext (relative bare no line)
    { pattern = '([%w_%-./%[%]]+/[%w_%-./%[%]]+%.([%w]+))', has_line = false, is_absolute = false },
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
            is_absolute = p.is_absolute,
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

--- Resolve path to absolute (handles both absolute and relative paths)
---@param path string
---@param bufnr number|nil
---@param is_absolute boolean|nil
---@return string|nil absolute_path
---@return string|nil error
M.resolve_path = function(path, bufnr, is_absolute)
  -- Handle absolute paths directly
  if is_absolute or path:match('^[~/]') then
    local expanded = utils.expand_path(path)
    if utils.is_file(expanded) then
      return expanded, nil
    end
    return nil, 'File not found: ' .. path
  end

  -- Relative path - need project root
  local project_root = M.get_project_root(bufnr)

  if not project_root then
    return nil, 'No project root configured for this writeup'
  end

  -- Clean up the path (remove leading ./)
  path = path:gsub('^%./', '')

  local absolute = project_root .. '/' .. path

  if utils.is_file(absolute) then
    return absolute, nil
  end

  -- Try common path transformations
  local alternatives = {
    -- Without src/ prefix
    path:match('^src/(.+)') and (project_root .. '/' .. path:match('^src/(.+)')),
    -- With src/ prefix added
    project_root .. '/src/' .. path,
    -- In app/ directory (Next.js)
    project_root .. '/app/' .. path,
  }

  for _, alt in ipairs(alternatives) do
    if alt and utils.is_file(alt) then
      return alt, nil
    end
  end

  return nil, 'File not found: ' .. path
end

--- Parse source annotation from an HTML comment line
--- Format: <!-- source: /path/to/file.ext:42 -->
---@param line string
---@return table|nil {file: string, line: number|nil, is_absolute: boolean}
M.get_source_annotation = function(line)
  -- Absolute path with line number
  local file, ext, line_num = line:match(
    '<!%-%-%s*source:%s*([~/][%w_%-%./%[%]]+%.([%w]+)):(%d+)%s*%-%->'
  )
  if file and ext and is_valid_extension(ext) then
    return { file = file, line = tonumber(line_num), is_absolute = true }
  end

  -- Absolute path without line number
  file, ext = line:match(
    '<!%-%-%s*source:%s*([~/][%w_%-%./%[%]]+%.([%w]+))%s*%-%->'
  )
  if file and ext and is_valid_extension(ext) then
    return { file = file, line = nil, is_absolute = true }
  end

  -- Relative path with line number
  file, ext, line_num = line:match(
    '<!%-%-%s*source:%s*([%w_%-%./%[%]]+/[%w_%-%./%[%]]+%.([%w]+)):(%d+)%s*%-%->'
  )
  if file and ext and is_valid_extension(ext) then
    return { file = file, line = tonumber(line_num), is_absolute = false }
  end

  -- Relative path without line number
  file, ext = line:match(
    '<!%-%-%s*source:%s*([%w_%-%./%[%]]+/[%w_%-%./%[%]]+%.([%w]+))%s*%-%->'
  )
  if file and ext and is_valid_extension(ext) then
    return { file = file, line = nil, is_absolute = false }
  end

  return nil
end

--- Find the source annotation for the code block at cursor position
--- Looks for <!-- source: path --> on the line(s) above the opening fence
---@param bufnr number|nil
---@return table|nil {file: string, line: number|nil, is_absolute: boolean}
M.get_code_block_source = function(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)

  -- Track fence state to determine if cursor is inside a code block
  local in_block = false
  local block_start = nil

  for i = 1, cursor_line do
    if lines[i]:match('^%s*```') then
      if in_block then
        in_block = false
        block_start = nil
      else
        in_block = true
        block_start = i
      end
    end
  end

  if not in_block or not block_start then
    return nil
  end

  -- Look 1-2 lines above the opening fence for a source annotation
  for i = block_start - 1, math.max(1, block_start - 2), -1 do
    local annotation = M.get_source_annotation(lines[i])
    if annotation then
      return annotation
    end
    -- Stop at non-empty line that isn't an HTML comment
    if lines[i]:match('%S') and not lines[i]:match('^%s*<!%-%-') then
      break
    end
  end

  return nil
end

--- Find all code blocks with source annotations in buffer
---@param bufnr number
---@return table[] Array of {fence_line, annotation_line, source}
M.find_annotated_blocks = function(bufnr)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local blocks = {}

  for i, line in ipairs(lines) do
    if line:match('^%s*```%w') then
      -- Opening fence with language - check lines above for annotation
      for j = i - 1, math.max(1, i - 2), -1 do
        local annotation = M.get_source_annotation(lines[j])
        if annotation then
          table.insert(blocks, {
            fence_line = i,
            annotation_line = j,
            source = annotation,
          })
          break
        end
        if lines[j]:match('%S') and not lines[j]:match('^%s*<!%-%-') then
          break
        end
      end
    end
  end

  return blocks
end

--- Find all file references in buffer
---@param bufnr number
---@return table[] Array of {line_num, start_col, end_col, file, line}
M.find_all_links = function(bufnr)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local result = {}

  for line_num, line in ipairs(lines) do
    -- Check for source annotation (navigable code block)
    local annotation = M.get_source_annotation(line)
    if annotation then
      -- Find the fence line below this annotation
      local fence_line = nil
      for j = line_num + 1, math.min(#lines, line_num + 2) do
        if lines[j]:match('^%s*```%w') then
          fence_line = j
          break
        end
        if lines[j]:match('%S') and not lines[j]:match('^%s*<!%-%-') then
          break
        end
      end
      if fence_line then
        -- Point link at the fence line so Tab lands on the code block
        table.insert(result, {
          line_num = fence_line,
          start_col = 1,
          end_col = #lines[fence_line],
          file = annotation.file,
          target_line = annotation.line,
          is_source_block = true,
        })
      end
    end

    -- Scan entire line for inline file references
    local col = 1
    while col <= #line do
      local link = M.get_link_at_position(line, col)
      if link then
        table.insert(result, {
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

  return result
end

return M
