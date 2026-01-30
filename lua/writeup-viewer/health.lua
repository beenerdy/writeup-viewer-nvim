local M = {}
local utils = require('writeup-viewer.utils')
local config = require('writeup-viewer.config')

M.check = function()
  vim.health.start('writeup-viewer.nvim')

  -- Check configuration
  local opts = config.get()

  if not opts.vault_path or opts.vault_path == '' then
    vim.health.error('vault_path not configured', {
      'Add vault_path to your setup() call',
      'Example: require("writeup-viewer").setup({ vault_path = "~/path/to/vault" })',
    })
  elseif not utils.is_directory(opts.vault_path) then
    vim.health.error('vault_path does not exist: ' .. opts.vault_path)
  else
    vim.health.ok('vault_path: ' .. opts.vault_path)
  end

  -- Check writeups folder
  local writeups_path = config.get_writeups_path()
  if utils.is_directory(writeups_path) then
    vim.health.ok('writeups folder: ' .. writeups_path)
  else
    vim.health.warn('writeups folder does not exist: ' .. writeups_path, {
      'This folder will be created when you save your first writeup',
    })
  end

  -- Check project roots
  local roots = opts.project_roots or {}
  local root_count = 0
  for name, path in pairs(roots) do
    root_count = root_count + 1
    if utils.is_directory(path) then
      vim.health.ok('project_roots.' .. name .. ': ' .. path)
    else
      vim.health.warn('project_roots.' .. name .. ' does not exist: ' .. path)
    end
  end

  if root_count == 0 then
    vim.health.info('No project_roots configured', {
      'Configure project_roots to enable file path resolution',
      'Example: project_roots = { ["my-app"] = "~/code/my-app" }',
    })
  end

  -- Check mermaid-cli
  vim.health.start('Mermaid support')

  if utils.command_exists('mmdc') then
    local version = vim.fn.system('mmdc --version 2>/dev/null'):gsub('%s+', '')
    vim.health.ok('mermaid-cli (mmdc) installed: ' .. version)
  else
    vim.health.warn('mermaid-cli (mmdc) not found', {
      'Mermaid diagrams will not render',
      'Install with: npm install -g @mermaid-js/mermaid-cli',
    })
  end

  -- Check image.nvim
  vim.health.start('Image support')

  local has_image, _ = pcall(require, 'image')
  if has_image then
    vim.health.ok('image.nvim installed')
  else
    vim.health.warn('image.nvim not installed', {
      'Mermaid diagrams will not display inline',
      'Install 3rd/image.nvim for inline image support',
    })
  end

  -- Check terminal support
  if utils.terminal_supports_images() then
    local detected = vim.env.WEZTERM_PANE and 'WezTerm' or
                     vim.env.KITTY_WINDOW_ID and 'Kitty' or
                     vim.env.TERM_PROGRAM or 'unknown'
    vim.health.ok('Terminal supports inline images (' .. detected .. ')')
  else
    local term = vim.env.TERM_PROGRAM or vim.env.TERM or 'unknown'
    vim.health.warn('Terminal may not support inline images: ' .. term, {
      'Use Kitty, WezTerm, or another terminal with Kitty graphics protocol',
      'Detected env: TERM=' .. (vim.env.TERM or 'nil') ..
        ', TERM_PROGRAM=' .. (vim.env.TERM_PROGRAM or 'nil') ..
        ', WEZTERM_PANE=' .. (vim.env.WEZTERM_PANE or 'nil'),
    })
  end

  -- Check optional dependencies
  vim.health.start('Optional dependencies')

  local has_telescope = pcall(require, 'telescope')
  if has_telescope then
    vim.health.ok('telescope.nvim installed (enhanced picker)')
  else
    vim.health.info('telescope.nvim not installed', {
      'Falling back to vim.ui.select for picker',
      'Install nvim-telescope/telescope.nvim for better experience',
    })
  end

  local has_render_md = pcall(require, 'render-markdown')
  if has_render_md then
    vim.health.ok('render-markdown.nvim installed (pretty markdown rendering)')
  else
    vim.health.warn('render-markdown.nvim not installed', {
      'Install MeanderingProgrammer/render-markdown.nvim for pretty markdown rendering',
    })
  end

  -- Check cache directory
  vim.health.start('Cache')

  if utils.is_directory(opts.cache_dir) then
    vim.health.ok('cache directory: ' .. opts.cache_dir)

    -- Count cached files
    local pattern = vim.fn.escape(opts.cache_dir, ' ') .. '/mermaid-*.png'
    local cached = vim.fn.glob(pattern, false, true)
    vim.health.info('Cached mermaid diagrams: ' .. #cached)
  else
    vim.health.info('Cache directory will be created: ' .. opts.cache_dir)
  end
end

return M
