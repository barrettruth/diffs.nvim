require('spec.helpers')
local diff = require('diffs.diff')

describe('diff', function()
  describe('extract_change_groups', function()
    it('returns empty for all context lines', function()
      local groups = diff.extract_change_groups({ ' line1', ' line2', ' line3' })
      assert.are.equal(0, #groups)
    end)

    it('returns empty for pure additions', function()
      local groups = diff.extract_change_groups({ '+line1', '+line2' })
      assert.are.equal(0, #groups)
    end)

    it('returns empty for pure deletions', function()
      local groups = diff.extract_change_groups({ '-line1', '-line2' })
      assert.are.equal(0, #groups)
    end)

    it('extracts single change group', function()
      local groups = diff.extract_change_groups({
        ' context',
        '-old line',
        '+new line',
        ' context',
      })
      assert.are.equal(1, #groups)
      assert.are.equal(1, #groups[1].del_lines)
      assert.are.equal(1, #groups[1].add_lines)
      assert.are.equal('old line', groups[1].del_lines[1].text)
      assert.are.equal('new line', groups[1].add_lines[1].text)
    end)

    it('extracts multiple change groups separated by context', function()
      local groups = diff.extract_change_groups({
        '-old1',
        '+new1',
        ' context',
        '-old2',
        '+new2',
      })
      assert.are.equal(2, #groups)
      assert.are.equal('old1', groups[1].del_lines[1].text)
      assert.are.equal('new1', groups[1].add_lines[1].text)
      assert.are.equal('old2', groups[2].del_lines[1].text)
      assert.are.equal('new2', groups[2].add_lines[1].text)
    end)

    it('tracks correct line indices', function()
      local groups = diff.extract_change_groups({
        ' context',
        '-deleted',
        '+added',
      })
      assert.are.equal(2, groups[1].del_lines[1].idx)
      assert.are.equal(3, groups[1].add_lines[1].idx)
    end)

    it('handles multiple del lines followed by multiple add lines', function()
      local groups = diff.extract_change_groups({
        '-del1',
        '-del2',
        '+add1',
        '+add2',
        '+add3',
      })
      assert.are.equal(1, #groups)
      assert.are.equal(2, #groups[1].del_lines)
      assert.are.equal(3, #groups[1].add_lines)
    end)
  end)

  describe('compute_intra_hunks', function()
    it('returns nil for all-addition hunks', function()
      local result = diff.compute_intra_hunks({ '+line1', '+line2' })
      assert.is_nil(result)
    end)

    it('returns nil for all-deletion hunks', function()
      local result = diff.compute_intra_hunks({ '-line1', '-line2' })
      assert.is_nil(result)
    end)

    it('returns nil for context-only hunks', function()
      local result = diff.compute_intra_hunks({ ' line1', ' line2' })
      assert.is_nil(result)
    end)

    it('identifies correct byte offsets for word change', function()
      local result = diff.compute_intra_hunks({
        '-local x = 1',
        '+local x = 2',
      })
      assert.is_not_nil(result)

      assert.are.equal(1, #result.del_spans)
      assert.are.equal(1, #result.add_spans)
      local del_span = result.del_spans[1]
      local add_span = result.add_spans[1]
      local del_text = ('local x = 1'):sub(del_span.col_start, del_span.col_end - 1)
      local add_text = ('local x = 2'):sub(add_span.col_start, add_span.col_end - 1)
      assert.are.equal('1', del_text)
      assert.are.equal('2', add_text)
    end)

    it('handles multiple change groups separated by context', function()
      local result = diff.compute_intra_hunks({
        '-local a = 1',
        '+local a = 2',
        ' local b = 3',
        '-local c = 4',
        '+local c = 5',
      })
      assert.is_not_nil(result)
      assert.is_true(#result.del_spans >= 2)
      assert.is_true(#result.add_spans >= 2)
    end)

    it('handles uneven line counts (2 old, 1 new)', function()
      local result = diff.compute_intra_hunks({
        '-line one',
        '-line two',
        '+line combined',
      })
      assert.is_not_nil(result)
    end)

    it('covers whole changed characters at byte offsets', function()
      local result = diff.compute_intra_hunks({ '-本かき', '+本がき' })
      assert.is_not_nil(result)
      assert.are.same({ { line = 1, col_start = 4, col_end = 7 } }, result.del_spans)
      assert.are.same({ { line = 2, col_start = 4, col_end = 7 } }, result.add_spans)
    end)

    it('includes the base character when combining marks change', function()
      local acute = vim.fn.nr2char(0x0301)
      local grave = vim.fn.nr2char(0x0300)
      local dakuten = vim.fn.nr2char(0x3099)
      local cases = {
        { 'cafe', 'cafe' .. acute, 4, 5, 7 },
        { 'cafe' .. acute, 'cafe', 4, 7, 5 },
        { 'cafe' .. acute, 'cafe' .. grave, 4, 7, 7 },
        { '本かき', '本か' .. dakuten .. 'き', 4, 7, 10 },
        { 'cafe' .. acute .. 'x', 'cafe' .. acute .. grave .. 'x', 4, 7, 9 },
      }
      for _, case in ipairs(cases) do
        local result = diff.compute_intra_hunks({ '-' .. case[1], '+' .. case[2] })
        assert.is_not_nil(result)
        assert.are.same({ { line = 1, col_start = case[3], col_end = case[4] } }, result.del_spans)
        assert.are.same({ { line = 2, col_start = case[3], col_end = case[5] } }, result.add_spans)
      end
    end)

    it('returns nil when del and add are identical', function()
      local result = diff.compute_intra_hunks({
        '-local x = 1',
        '+local x = 1',
      })
      assert.is_nil(result)
    end)
  end)

  describe('diff API results', function()
    local original_diff

    before_each(function()
      original_diff = vim.text.diff
    end)

    after_each(function()
      vim.text.diff = original_diff
    end)

    it('ignores diff errors', function()
      vim.text.diff = function()
        error('Cannot compute the diff')
      end
      assert.is_nil(diff.compute_intra_hunks({ '-hello', '+hallo' }))
    end)
  end)

  describe('compute_intra_hunks inline granularity', function()
    local saved

    before_each(function()
      saved = vim.o.diffopt
    end)

    after_each(function()
      vim.o.diffopt = saved
    end)

    --- Spans of the added line, rendered as the text they cover.
    ---@param lines string[]
    ---@return string[]
    local function add_texts(lines)
      local result = diff.compute_intra_hunks(lines)
      if not result then
        return {}
      end
      local out = {}
      for _, span in ipairs(result.add_spans) do
        out[#out + 1] = lines[span.line]:sub(1 + span.col_start, span.col_end)
      end
      table.sort(out)
      return out
    end

    local changed = { '-local foo_bar = 1 + qux', '+local foo_baz = 2 + qux' }

    it('skips intra-line work entirely on inline:none', function()
      vim.o.diffopt = 'internal,filler,inline:none'
      assert.is_nil(diff.compute_intra_hunks(changed))
    end)

    it('spans first to last difference on inline:simple', function()
      vim.o.diffopt = 'internal,filler,inline:simple'
      assert.are.same({ 'z = 2' }, add_texts(changed))
    end)

    it('spans each differing run on inline:char', function()
      vim.o.diffopt = 'internal,filler,inline:char'
      assert.are.same({ '2', 'z' }, add_texts(changed))
    end)

    it('grows spans to whole words on inline:word', function()
      vim.o.diffopt = 'internal,filler,inline:word'
      assert.are.same({ 'foo_baz = 2' }, add_texts(changed))
    end)

    it('merges word spans only across short non-word gaps', function()
      vim.o.diffopt = 'internal,filler,inline:word'
      assert.are.same({ 'B', 'F' }, add_texts({ '-a+b+c+d+e+f+g', '+a+B+c+d+e+F+g' }))
      assert.are.same({ 'xxx', 'yyy' }, add_texts({ '-aaa bbb ccc ddd', '+aaa xxx ccc yyy' }))
    end)

    it('falls back to simple when diffopt sets no inline value', function()
      vim.o.diffopt = 'internal,filler'
      assert.are.same({ 'z = 2' }, add_texts(changed))
    end)
  end)
end)
