local M = {}
local config = require('writeup-viewer.config')
local utils = require('writeup-viewer.utils')

--- Detect current project from cwd or git root
---@return string|nil project_name
M.get_current_project = function()
  -- Try git root first
  local git_root = utils.get_git_root()
  if git_root then
    return utils.basename(git_root)
  end

  -- Fall back to cwd basename
  return utils.basename(vim.fn.getcwd())
end

--- Get writeups directory for a project
---@param project_name string
---@return string|nil path
M.get_writeups_dir = function(project_name)
  local writeups_path = config.get_writeups_path() .. '/' .. project_name

  if utils.is_directory(writeups_path) then
    return writeups_path
  end

  return nil
end

--- List all writeups for a project
---@param project_name string
---@return table[] Array of {path, name, display}
M.list_writeups = function(project_name)
  local dir = M.get_writeups_dir(project_name)
  if not dir then
    return {}
  end

  local files = vim.fn.globpath(dir, '*.md', false, true)
  local writeups = {}

  for _, file in ipairs(files) do
    table.insert(writeups, {
      path = file,
      name = vim.fn.fnamemodify(file, ':t:r'),
      display = vim.fn.fnamemodify(file, ':t'),
    })
  end

  -- Sort by modification time (newest first)
  table.sort(writeups, function(a, b)
    return vim.fn.getftime(a.path) > vim.fn.getftime(b.path)
  end)

  return writeups
end

--- List all projects that have writeups
---@return string[] project names
M.list_projects = function()
  local writeups_base = config.get_writeups_path()
  if not utils.is_directory(writeups_base) then
    return {}
  end

  local dirs = vim.fn.globpath(writeups_base, '*', false, true)
  local projects = {}

  for _, dir in ipairs(dirs) do
    if utils.is_directory(dir) then
      local name = utils.basename(dir)
      -- Only include if it has .md files
      local md_files = vim.fn.globpath(dir, '*.md', false, true)
      if #md_files > 0 then
        table.insert(projects, name)
      end
    end
  end

  return projects
end

--- Open writeup in view mode (fixed-width left split)
---@param path string
local function open_writeup(path)
  local opts = config.get()
  local width = opts.split_width or 90

  if width > 0 then
    -- Open in a left split with fixed width
    vim.cmd('topleft vsplit ' .. vim.fn.fnameescape(path))
    vim.cmd('vertical resize ' .. width)
  else
    vim.cmd('edit ' .. vim.fn.fnameescape(path))
  end

  -- Enter view mode after buffer loads
  vim.defer_fn(function()
    require('writeup-viewer.modes').enter_view_mode()
  end, 50)
end

--- Create writeups folder for a project
---@param project_name string
---@return boolean success
M.create_project_folder = function(project_name)
  local writeups_path = config.get_writeups_path() .. '/' .. project_name

  if utils.ensure_directory(writeups_path) then
    vim.notify('Created: ' .. writeups_path, vim.log.levels.INFO)
    return true
  end

  vim.notify('Failed to create: ' .. writeups_path, vim.log.levels.ERROR)
  return false
end

--- Open picker with telescope
---@param project string|nil
M.open_telescope = function(project)
  local has_telescope = pcall(require, 'telescope')
  if not has_telescope then
    vim.notify('telescope.nvim not installed, using fallback picker', vim.log.levels.WARN)
    M.open_select(project)
    return
  end

  local pickers = require('telescope.pickers')
  local finders = require('telescope.finders')
  local conf = require('telescope.config').values
  local actions = require('telescope.actions')
  local action_state = require('telescope.actions.state')

  project = project or M.get_current_project()
  local writeups_dir = M.get_writeups_dir(project)

  if not writeups_dir then
    vim.ui.select({ 'Yes', 'No' }, {
      prompt = 'No writeups for "' .. project .. '". Create folder?',
    }, function(choice)
      if choice == 'Yes' then
        M.create_project_folder(project)
      end
    end)
    return
  end

  local writeups = M.list_writeups(project)

  if #writeups == 0 then
    vim.notify('No writeups found in: ' .. writeups_dir, vim.log.levels.INFO)
    return
  end

  pickers.new({}, {
    prompt_title = 'Writeups: ' .. project,
    finder = finders.new_table({
      results = writeups,
      entry_maker = function(entry)
        return {
          value = entry,
          display = entry.name,
          ordinal = entry.name,
          path = entry.path,
        }
      end,
    }),
    sorter = conf.generic_sorter({}),
    previewer = conf.file_previewer({}),
    attach_mappings = function(prompt_bufnr)
      actions.select_default:replace(function()
        actions.close(prompt_bufnr)
        local selection = action_state.get_selected_entry()
        if selection then
          open_writeup(selection.path)
        end
      end)
      return true
    end,
  }):find()
end

--- Fallback picker using vim.ui.select
---@param project string|nil
M.open_select = function(project)
  project = project or M.get_current_project()
  local writeups = M.list_writeups(project)

  if #writeups == 0 then
    vim.ui.select({ 'Yes', 'No' }, {
      prompt = 'No writeups for "' .. project .. '". Create folder?',
    }, function(choice)
      if choice == 'Yes' then
        M.create_project_folder(project)
      end
    end)
    return
  end

  local items = {}
  for _, w in ipairs(writeups) do
    table.insert(items, w.name)
  end

  vim.ui.select(items, {
    prompt = 'Writeups (' .. project .. '):',
  }, function(_, idx)
    if idx and writeups[idx] then
      open_writeup(writeups[idx].path)
    end
  end)
end

--- Open project picker (select project first, then writeup)
M.open_project_picker = function()
  local projects = M.list_projects()

  if #projects == 0 then
    vim.notify('No writeup projects found', vim.log.levels.INFO)
    return
  end

  vim.ui.select(projects, {
    prompt = 'Select project:',
  }, function(project)
    if project then
      M.open(project)
    end
  end)
end

--- Main entry point
---@param project string|nil Override project detection
M.open = function(project)
  if not config.is_valid() then
    vim.notify('writeup-viewer: Invalid configuration. Run :checkhealth writeup-viewer', vim.log.levels.ERROR)
    return
  end

  local has_telescope = pcall(require, 'telescope')
  if has_telescope then
    M.open_telescope(project)
  else
    M.open_select(project)
  end
end

return M
