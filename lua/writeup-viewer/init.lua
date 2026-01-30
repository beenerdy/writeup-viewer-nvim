local M = {}

--- Setup the plugin
---@param opts table|nil Configuration options
M.setup = function(opts)
  local config = require('writeup-viewer.config')
  config.setup(opts)

  local picker = require('writeup-viewer.picker')
  local modes = require('writeup-viewer.modes')

  -- Main command - open picker for current project
  vim.api.nvim_create_user_command('Writeup', function(cmd_opts)
    local project = cmd_opts.args ~= '' and cmd_opts.args or nil
    picker.open(project)
  end, {
    nargs = '?',
    desc = 'Open writeup picker',
    complete = function()
      return picker.list_projects()
    end,
  })

  -- Project picker command
  vim.api.nvim_create_user_command('WriteupProjects', function()
    picker.open_project_picker()
  end, { desc = 'Open project picker' })

  -- Mode commands
  vim.api.nvim_create_user_command('WriteupView', function()
    modes.enter_view_mode()
  end, { desc = 'Enter writeup view mode' })

  vim.api.nvim_create_user_command('WriteupEdit', function()
    modes.enter_edit_mode()
  end, { desc = 'Enter writeup edit mode' })

  vim.api.nvim_create_user_command('WriteupToggle', function()
    modes.toggle()
  end, { desc = 'Toggle writeup view/edit mode' })

  -- Setup global keymap if configured
  local keymaps = config.get().keymaps
  if keymaps.open_picker and keymaps.open_picker ~= false then
    vim.keymap.set('n', keymaps.open_picker, function()
      picker.open()
    end, { desc = 'Open writeup picker' })
  end
end

-- Expose modules for direct access
M.picker = require('writeup-viewer.picker')
M.modes = require('writeup-viewer.modes')
M.links = require('writeup-viewer.links')
M.navigation = require('writeup-viewer.navigation')

return M
