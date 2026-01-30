# writeup-viewer.nvim

View markdown writeups with rendered mermaid diagrams and navigable file references inside Neovim.

## Features

- **View/Edit modes**: Toggle between rendered view and raw markdown
- **Mermaid rendering**: Inline diagram display using image.nvim
- **File navigation**: Jump directly to `src/file.ts:42` references
- **Project detection**: Auto-detects project from git root or cwd
- **Telescope integration**: Fuzzy-find writeups with preview

## Requirements

- Neovim 0.9+
- [image.nvim](https://github.com/3rd/image.nvim) for mermaid rendering
- [mermaid-cli](https://github.com/mermaid-js/mermaid-cli) for diagram generation
- Terminal with Kitty graphics protocol (Kitty, WezTerm)

## Installation

Using lazy.nvim:

```lua
{
  'your-username/writeup-viewer.nvim',
  dependencies = {
    '3rd/image.nvim',
    'nvim-telescope/telescope.nvim', -- optional
  },
  cmd = { 'Writeup', 'WriteupProjects' },
  keys = {
    { '<leader>ow', '<cmd>Writeup<cr>', desc = 'Open writeup' },
  },
  opts = {
    vault_path = '~/path/to/obsidian/vault',
    writeups_folder = 'Claude Writeups',
    project_roots = {
      ['my-project'] = '~/code/my-project',
    },
  },
}
```

## Configuration

```lua
require('writeup-viewer').setup({
  -- Path to your Obsidian vault or writeups location
  vault_path = '~/Documents/vault',

  -- Folder within vault containing writeups
  writeups_folder = 'Claude Writeups',

  -- Map project names to their root directories
  project_roots = {
    ['my-app'] = '~/code/my-app',
    ['another-project'] = '~/projects/another',
  },

  -- Auto-enter view mode when opening writeup files
  auto_view_mode = true,

  -- Mermaid rendering options
  mermaid_theme = 'dark',
  mermaid_background = 'transparent',

  -- Keymaps
  keymaps = {
    open_picker = '<leader>ow',  -- false to disable
    toggle_mode = '<leader>tv',
    open_vsplit = '<CR>',
    open_hsplit = '<C-x>',
    open_tmux = '<C-t>',
    close = 'q',
  },
})
```

## Usage

### Commands

| Command | Description |
|---------|-------------|
| `:Writeup [project]` | Open writeup picker for current/specified project |
| `:WriteupProjects` | Pick from all projects with writeups |
| `:WriteupView` | Enter view mode |
| `:WriteupEdit` | Enter edit mode |
| `:WriteupToggle` | Toggle between modes |

### View Mode Keymaps

| Key | Action |
|-----|--------|
| `<CR>` | Open file reference in vsplit |
| `<C-x>` | Open file reference in hsplit |
| `<C-t>` | Open file reference in tmux pane |
| `gd` | Go to file (replace current buffer) |
| `<Tab>` | Jump to next file reference |
| `<S-Tab>` | Jump to previous file reference |
| `e` / `i` | Enter edit mode |
| `q` | Close writeup |

### File References

The plugin recognizes file references in these formats:

- `src/components/Button.tsx:42` - file with line number
- `lib/utils.ts` - file only
- `` `src/api/client.ts:100` `` - backtick-wrapped

References are resolved relative to the project root configured in `project_roots`.

### Frontmatter Override

Override project root per-file with YAML frontmatter:

```yaml
---
project: /absolute/path/to/project
---
```

## Health Check

Run `:checkhealth writeup-viewer` to verify your setup.

## License

MIT
