local M = {}
local utils = require('writeup-viewer.utils')

---@class WriteupViewerKeymaps
---@field open_picker string|false
---@field toggle_mode string
---@field open_vsplit string
---@field open_hsplit string
---@field open_tmux string
---@field close string

---@class WriteupViewerConfig
---@field vault_path string
---@field writeups_folder string
---@field project_roots table<string, string>
---@field cache_dir string
---@field keymaps WriteupViewerKeymaps
---@field auto_view_mode boolean
---@field mermaid_theme string
---@field mermaid_background string

---@type WriteupViewerConfig
M.defaults = {
  vault_path = '',
  writeups_folder = 'Claude Writeups',
  project_roots = {},
  cache_dir = vim.fn.stdpath('cache') .. '/writeup-viewer',
  keymaps = {
    open_picker = '<leader>ow',
    toggle_mode = '<leader>tv',
    open_vsplit = '<CR>',
    open_hsplit = '<C-x>',
    open_tmux = '<C-t>',
    close = 'q',
  },
  auto_view_mode = true,
  mermaid_theme = 'dark',
  mermaid_background = 'transparent',
  split_width = 120, -- Width of writeup split (0 for no fixed width)
}

---@type WriteupViewerConfig
M.options = {}

---@type string[]
M.validation_errors = {}

--- Validate configuration
---@param opts WriteupViewerConfig
---@return boolean valid
---@return string[] errors
local function validate(opts)
  local errors = {}

  if not opts.vault_path or opts.vault_path == '' then
    table.insert(errors, 'vault_path is required')
  elseif not utils.is_directory(opts.vault_path) then
    table.insert(errors, 'vault_path does not exist: ' .. opts.vault_path)
  end

  -- Validate project_roots paths exist
  for name, path in pairs(opts.project_roots or {}) do
    if not utils.is_directory(path) then
      table.insert(errors, string.format('project_roots[%s] does not exist: %s', name, path))
    end
  end

  return #errors == 0, errors
end

--- Setup configuration
---@param opts table|nil
M.setup = function(opts)
  M.options = vim.tbl_deep_extend('force', {}, M.defaults, opts or {})

  -- Expand paths
  M.options.vault_path = utils.expand_path(M.options.vault_path)
  M.options.cache_dir = utils.expand_path(M.options.cache_dir)

  for name, path in pairs(M.options.project_roots) do
    M.options.project_roots[name] = utils.expand_path(path)
  end

  -- Validate
  local valid, errors = validate(M.options)
  M.validation_errors = errors

  if not valid then
    for _, err in ipairs(errors) do
      vim.notify('writeup-viewer: ' .. err, vim.log.levels.WARN)
    end
  end

  -- Create cache directory
  utils.ensure_directory(M.options.cache_dir)
end

--- Get current configuration
---@return WriteupViewerConfig
M.get = function()
  return M.options
end

--- Check if configuration is valid
---@return boolean
M.is_valid = function()
  return #M.validation_errors == 0
end

--- Get writeups base path
---@return string
M.get_writeups_path = function()
  return M.options.vault_path .. '/' .. M.options.writeups_folder
end

return M
