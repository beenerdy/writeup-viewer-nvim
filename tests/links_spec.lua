-- Run with: nvim --headless -c "PlenaryBustedDirectory tests/ {minimal_init = 'tests/minimal_init.lua'}"

describe('links', function()
  local links = require('writeup-viewer.links')

  describe('get_link_at_position', function()
    it('matches path/file.ext:line format', function()
      local line = 'See src/components/Button.tsx:42 for implementation'
      local result = links.get_link_at_position(line, 10)

      assert.is_not_nil(result)
      assert.equals('src/components/Button.tsx', result.file)
      assert.equals(42, result.line)
    end)

    it('matches path/file.ext format without line', function()
      local line = 'Check lib/utils.ts for helpers'
      local result = links.get_link_at_position(line, 10)

      assert.is_not_nil(result)
      assert.equals('lib/utils.ts', result.file)
      assert.is_nil(result.line)
    end)

    it('matches backtick-wrapped references', function()
      local line = 'See `src/api/client.ts:100` for the API'
      local result = links.get_link_at_position(line, 15)

      assert.is_not_nil(result)
      assert.equals('src/api/client.ts', result.file)
      assert.equals(100, result.line)
    end)

    it('handles hyphenated directory names', function()
      local line = 'Check my-app/src/index.ts:1 here'
      local result = links.get_link_at_position(line, 10)

      assert.is_not_nil(result)
      assert.equals('my-app/src/index.ts', result.file)
      assert.equals(1, result.line)
    end)

    it('handles underscored names', function()
      local line = 'In src/my_module/helper_utils.py:50'
      local result = links.get_link_at_position(line, 15)

      assert.is_not_nil(result)
      assert.equals('src/my_module/helper_utils.py', result.file)
      assert.equals(50, result.line)
    end)

    it('does not match version numbers', function()
      local line = 'Using version 1.2.3 of the package'
      local result = links.get_link_at_position(line, 18)

      assert.is_nil(result)
    end)

    it('does not match without slash (not a path)', function()
      local line = 'The file utils.ts is important'
      local result = links.get_link_at_position(line, 12)

      assert.is_nil(result)
    end)

    it('does not match invalid extensions', function()
      local line = 'See src/data.xyz:10 here'
      local result = links.get_link_at_position(line, 12)

      assert.is_nil(result)
    end)

    it('returns nil when cursor is outside match', function()
      local line = 'See src/file.ts:10 for more'
      -- Cursor at position 1 (before the path)
      local result = links.get_link_at_position(line, 1)

      assert.is_nil(result)
    end)

    it('handles multiple references on same line', function()
      local line = 'Compare src/a.ts:1 with src/b.ts:2'

      local first = links.get_link_at_position(line, 12)
      assert.is_not_nil(first)
      assert.equals('src/a.ts', first.file)
      assert.equals(1, first.line)

      local second = links.get_link_at_position(line, 30)
      assert.is_not_nil(second)
      assert.equals('src/b.ts', second.file)
      assert.equals(2, second.line)
    end)

    it('handles deep paths', function()
      local line = 'In packages/core/src/lib/utils/helpers.ts:99'
      local result = links.get_link_at_position(line, 20)

      assert.is_not_nil(result)
      assert.equals('packages/core/src/lib/utils/helpers.ts', result.file)
      assert.equals(99, result.line)
    end)

    it('handles various extensions', function()
      local extensions = {
        'ts', 'tsx', 'js', 'jsx', 'py', 'rb', 'go', 'rs',
        'lua', 'vim', 'json', 'yaml', 'md', 'sql'
      }

      for _, ext in ipairs(extensions) do
        local line = string.format('See src/file.%s:1 here', ext)
        local result = links.get_link_at_position(line, 12)

        assert.is_not_nil(result, 'Should match .' .. ext)
        assert.equals('src/file.' .. ext, result.file)
      end
    end)
  end)
end)
