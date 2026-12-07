---@class diffs.CharSpan
---@field line integer
---@field col_start integer
---@field col_end integer

---@class diffs.IntraChanges
---@field add_spans diffs.CharSpan[]
---@field del_spans diffs.CharSpan[]

---@class diffs.ChangeGroup
---@field del_lines {idx: integer, text: string}[]
---@field add_lines {idx: integer, text: string}[]

local M = {}

local dbg = require('diffs.log').dbg
local diffopt = require('diffs.diffopt')

---@param hunk_lines string[]
---@return diffs.ChangeGroup[]
function M.extract_change_groups(hunk_lines)
  ---@type diffs.ChangeGroup[]
  local groups = {}
  ---@type {idx: integer, text: string}[]
  local del_buf = {}
  ---@type {idx: integer, text: string}[]
  local add_buf = {}

  ---@type boolean
  local in_del = false

  for i, line in ipairs(hunk_lines) do
    local prefix = line:sub(1, 1)
    if prefix == '-' then
      if not in_del and #add_buf > 0 then
        if #del_buf > 0 then
          table.insert(groups, { del_lines = del_buf, add_lines = add_buf })
        end
        del_buf = {}
        add_buf = {}
      end
      in_del = true
      table.insert(del_buf, { idx = i, text = line:sub(2) })
    elseif prefix == '+' then
      in_del = false
      table.insert(add_buf, { idx = i, text = line:sub(2) })
    elseif not line:match('^\\ No newline') then
      if #del_buf > 0 and #add_buf > 0 then
        table.insert(groups, { del_lines = del_buf, add_lines = add_buf })
      end
      del_buf = {}
      add_buf = {}
      in_del = false
    end
  end

  if #del_buf > 0 and #add_buf > 0 then
    table.insert(groups, { del_lines = del_buf, add_lines = add_buf })
  end

  return groups
end

---@param old_text string
---@param new_text string
---@param diff_opts? diffs.DiffOpts
---@return {old_start: integer, old_count: integer, new_start: integer, new_count: integer}[]
local function byte_diff(old_text, new_text, diff_opts)
  local vim_opts = { result_type = 'indices' }
  if diff_opts then
    if diff_opts.algorithm then
      vim_opts.algorithm = diff_opts.algorithm
    end
    if diff_opts.linematch then
      vim_opts.linematch = diff_opts.linematch
    end
  end
  local ok, result = pcall(vim.text.diff, old_text, new_text, vim_opts)
  if not ok then
    return {}
  end
  ---@cast result integer[][]
  ---@type {old_start: integer, old_count: integer, new_start: integer, new_count: integer}[]
  local hunks = {}
  for _, h in ipairs(result) do
    table.insert(hunks, {
      old_start = h[1],
      old_count = h[2],
      new_start = h[3],
      new_count = h[4],
    })
  end
  return hunks
end

---@param s string
---@return string text One character with its combining marks per line for vim.text.diff.
---@return integer[] columns Byte column of each character and the end of the line.
local function split_chars(s)
  local chars, columns = {}, {}
  local col = 1
  for _, char in ipairs(vim.fn.split(s, '\\zs')) do
    columns[#columns + 1] = col
    chars[#chars + 1] = char .. '\n'
    col = col + #char
  end
  columns[#columns + 1] = #s + 1
  return table.concat(chars), columns
end

--- Drop intra-line spans whose covered text is purely whitespace, so that
--- whitespace-only character differences are not highlighted while 'diffopt'
--- ignores whitespace. The byte-level differ cannot express this itself, so it
--- is filtered from the resulting spans.
---@param spans diffs.CharSpan[]
---@param line string
---@param diff_opts diffs.DiffOpts
---@return diffs.CharSpan[]
local function drop_whitespace_spans(spans, line, diff_opts)
  local ignore_all = diff_opts.ignore_whitespace
  local ignore_eol = diff_opts.ignore_whitespace_change_at_eol
  if not (ignore_all or ignore_eol) then
    return spans
  end
  local kept = {}
  for _, span in ipairs(spans) do
    local text = line:sub(span.col_start, span.col_end - 1)
    local whitespace_only = text:match('^%s*$') ~= nil
    local drop
    if ignore_all then
      drop = whitespace_only
    else
      drop = whitespace_only and span.col_end > #line
    end
    if not drop then
      kept[#kept + 1] = span
    end
  end
  return kept
end

--- Gap between two inline:word changes that 'diffopt' folds into a single
--- highlight block, in bytes.
local WORD_GAP_MERGE = 5

--- Whether a byte belongs to a |word| (letters, digits, underscore). Bytes of a
--- multi-byte character are excluded on purpose: 'diffopt' counts emoji and CJK
--- characters as individual words, so a word boundary falls either side of one.
---@param byte string
---@return boolean
local function is_word_byte(byte)
  return byte:match('[%w_]') ~= nil
end

--- Grow a span outward until it covers whole words. The spans reaching here come
--- from a character-wise differ, so inline:word is produced by widening them to
--- the word boundaries they already touch rather than by diffing words.
---@param span diffs.CharSpan
---@param line string
---@return diffs.CharSpan
local function extend_span_to_words(span, line)
  local col_start, col_end = span.col_start, span.col_end
  if is_word_byte(line:sub(col_start, col_start)) then
    while col_start > 1 and is_word_byte(line:sub(col_start - 1, col_start - 1)) do
      col_start = col_start - 1
    end
  end
  if is_word_byte(line:sub(col_end - 1, col_end - 1)) then
    while col_end <= #line and is_word_byte(line:sub(col_end, col_end)) do
      col_end = col_end + 1
    end
  end
  return { line = span.line, col_start = col_start, col_end = col_end }
end

--- Whether the half-open byte range holds no word bytes. A gap containing one
--- means an unchanged word sits between the spans, which must not be swallowed.
---@param line string
---@param from integer
---@param to integer
---@return boolean
local function gap_is_wordless(line, from, to)
  for i = from, to - 1 do
    if is_word_byte(line:sub(i, i)) then
      return false
    end
  end
  return true
end

--- Merge one line's word spans where they overlap or are parted by a short run
--- of non-word bytes, matching how 'diffopt' inline:word blocks read.
---@param spans diffs.CharSpan[]
---@param line string
---@return diffs.CharSpan[]
local function merge_word_spans(spans, line)
  table.sort(spans, function(a, b)
    return a.col_start < b.col_start
  end)

  ---@type diffs.CharSpan[]
  local merged = {}
  for _, span in ipairs(spans) do
    local prev = merged[#merged]
    local gap = prev and span.col_start - prev.col_end or nil
    if
      prev
      and gap
      and gap <= WORD_GAP_MERGE
      and (gap <= 0 or gap_is_wordless(line, prev.col_end, span.col_start))
    then
      prev.col_end = math.max(prev.col_end, span.col_end)
    else
      merged[#merged + 1] = span
    end
  end
  return merged
end

--- Reshape character-wise spans to the granularity 'diffopt' inline: asks for.
--- `char` is what the differs already produce, so it passes through untouched.
---@param spans diffs.CharSpan[]
---@param texts table<integer, string>
---@param mode diffs.InlineMode
---@return diffs.CharSpan[]
local function apply_inline_mode(spans, texts, mode)
  if mode == 'char' or #spans == 0 then
    return spans
  end

  ---@type table<integer, diffs.CharSpan[]>
  local by_line = {}
  ---@type integer[]
  local line_order = {}
  for _, span in ipairs(spans) do
    if not by_line[span.line] then
      by_line[span.line] = {}
      line_order[#line_order + 1] = span.line
    end
    table.insert(by_line[span.line], span)
  end

  ---@type diffs.CharSpan[]
  local out = {}
  for _, line_idx in ipairs(line_order) do
    local line = texts[line_idx] or ''
    if mode == 'simple' then
      local col_start, col_end = math.huge, 0
      for _, span in ipairs(by_line[line_idx]) do
        col_start = math.min(col_start, span.col_start)
        col_end = math.max(col_end, span.col_end)
      end
      out[#out + 1] = { line = line_idx, col_start = col_start, col_end = col_end }
    else
      ---@type diffs.CharSpan[]
      local extended = {}
      for _, span in ipairs(by_line[line_idx]) do
        extended[#extended + 1] = extend_span_to_words(span, line)
      end
      vim.list_extend(out, merge_word_spans(extended, line))
    end
  end
  return out
end

---@param old_line string
---@param new_line string
---@param del_idx integer
---@param add_idx integer
---@param diff_opts? diffs.DiffOpts
---@return diffs.CharSpan[], diffs.CharSpan[]
local function char_diff_pair(old_line, new_line, del_idx, add_idx, diff_opts)
  ---@type diffs.CharSpan[]
  local del_spans = {}
  ---@type diffs.CharSpan[]
  local add_spans = {}

  local old_text, old_cols = split_chars(old_line)
  local new_text, new_cols = split_chars(new_line)

  local char_opts = diff_opts
  if diff_opts and diff_opts.linematch then
    char_opts = { algorithm = diff_opts.algorithm }
  end

  local char_hunks = byte_diff(old_text, new_text, char_opts)

  for _, ch in ipairs(char_hunks) do
    if ch.old_count > 0 then
      table.insert(del_spans, {
        line = del_idx,
        col_start = old_cols[ch.old_start],
        col_end = old_cols[ch.old_start + ch.old_count],
      })
    end

    if ch.new_count > 0 then
      table.insert(add_spans, {
        line = add_idx,
        col_start = new_cols[ch.new_start],
        col_end = new_cols[ch.new_start + ch.new_count],
      })
    end
  end

  if diff_opts then
    del_spans = drop_whitespace_spans(del_spans, old_line, diff_opts)
    add_spans = drop_whitespace_spans(add_spans, new_line, diff_opts)
  end

  return del_spans, add_spans
end

---@class diffs.LinePair
---@field del {idx: integer, text: string}
---@field add {idx: integer, text: string}

--- Pair up the removed and added lines of a change group so they can be diffed
--- (or classified) against each other. A 1:1 group pairs directly; larger
--- groups are line-mapped with a block-level vim.diff() so equal-count runs line
--- up and unequal-count runs pair as many as possible.
---@param group diffs.ChangeGroup
---@param diff_opts? diffs.DiffOpts
---@return diffs.LinePair[]
local function pair_group_lines(group, diff_opts)
  if #group.del_lines == 1 and #group.add_lines == 1 then
    return { { del = group.del_lines[1], add = group.add_lines[1] } }
  end

  local old_texts = {}
  for _, l in ipairs(group.del_lines) do
    table.insert(old_texts, l.text)
  end
  local new_texts = {}
  for _, l in ipairs(group.add_lines) do
    table.insert(new_texts, l.text)
  end

  local old_block = table.concat(old_texts, '\n') .. '\n'
  local new_block = table.concat(new_texts, '\n') .. '\n'

  local pair_opts = diff_opts
  if diff_opts and diff_opts.linematch then
    pair_opts = { algorithm = diff_opts.algorithm }
  end
  local line_hunks = byte_diff(old_block, new_block, pair_opts)

  ---@type diffs.LinePair[]
  local pairs_out = {}
  for _, lh in ipairs(line_hunks) do
    local count = (lh.old_count == lh.new_count) and lh.old_count
      or math.min(lh.old_count, lh.new_count)
    for k = 0, count - 1 do
      local del = group.del_lines[lh.old_start + k]
      local add = group.add_lines[lh.new_start + k]
      if del and add then
        table.insert(pairs_out, { del = del, add = add })
      end
    end
  end
  return pairs_out
end

---@param group diffs.ChangeGroup
---@param diff_opts? diffs.DiffOpts
---@return diffs.CharSpan[], diffs.CharSpan[]
local function diff_group_native(group, diff_opts)
  ---@type diffs.CharSpan[]
  local all_del = {}
  ---@type diffs.CharSpan[]
  local all_add = {}

  for _, pr in ipairs(pair_group_lines(group, diff_opts)) do
    local ds, as = char_diff_pair(pr.del.text, pr.add.text, pr.del.idx, pr.add.idx, diff_opts)
    vim.list_extend(all_del, ds)
    vim.list_extend(all_add, as)
  end

  return all_del, all_add
end

---@param hunk_lines string[]
---@return diffs.IntraChanges?
function M.compute_intra_hunks(hunk_lines)
  local inline = diffopt.inline()
  if inline == 'none' then
    dbg('intra skipped: diffopt inline:none')
    return nil
  end

  local groups = M.extract_change_groups(hunk_lines)
  if #groups == 0 then
    return nil
  end

  local diff_opts = diffopt.resolve()
  if diff_opts.algorithm then
    dbg('diffopt algorithm: %s', diff_opts.algorithm)
  end
  if diff_opts.linematch then
    dbg('diffopt linematch: %d', diff_opts.linematch)
  end

  ---@type diffs.CharSpan[]
  local all_add = {}
  ---@type diffs.CharSpan[]
  local all_del = {}

  dbg('intra: %d change groups', #groups)

  for gi, group in ipairs(groups) do
    dbg('group %d: %d del lines, %d add lines', gi, #group.del_lines, #group.add_lines)
    local ds, as = diff_group_native(group, diff_opts)
    dbg('group %d result: %d del spans, %d add spans', gi, #ds, #as)
    for _, s in ipairs(ds) do
      dbg('  del span: line=%d col=%d..%d', s.line, s.col_start, s.col_end)
    end
    for _, s in ipairs(as) do
      dbg('  add span: line=%d col=%d..%d', s.line, s.col_start, s.col_end)
    end
    vim.list_extend(all_del, ds)
    vim.list_extend(all_add, as)
  end

  if #all_add == 0 and #all_del == 0 then
    return nil
  end

  ---@type table<integer, string>
  local texts = {}
  for i, line in ipairs(hunk_lines) do
    texts[i] = line:sub(2)
  end

  return {
    add_spans = apply_inline_mode(all_add, texts, inline),
    del_spans = apply_inline_mode(all_del, texts, inline),
  }
end

--- Normalize a line for whitespace-insensitive comparison, following the active
--- 'diffopt' flags: iwhiteall drops all whitespace, iwhite collapses runs and
--- trims, iwhiteeol trims only trailing whitespace. iblank has no per-line
--- counterpart and is not handled here (matching drop_whitespace_spans).
---@param line string
---@param diff_opts diffs.DiffOpts
---@return string
local function normalize_ws(line, diff_opts)
  if diff_opts.ignore_whitespace then
    return (line:gsub('%s+', ''))
  end
  if diff_opts.ignore_whitespace_change then
    return (line:gsub('%s+', ' '):gsub('^%s+', ''):gsub('%s+$', ''))
  end
  if diff_opts.ignore_whitespace_change_at_eol then
    return (line:gsub('%s+$', ''))
  end
  return line
end

--- Classify which hunk lines are whitespace-only changes under the active
--- 'diffopt' whitespace flags. Returns a set keyed by the 1-based hunk line
--- index (matching `hunk.lines`). A `+`/`-` line is flagged only when it is
--- reliably paired with a counterpart that is equal once whitespace is
--- normalized; unpaired additions/deletions are never flagged. Returns an empty
--- table immediately when no whitespace flag is active.
---@param hunk_lines string[]
---@return table<integer, boolean>
function M.whitespace_only_lines(hunk_lines)
  local diff_opts = diffopt.resolve()
  if
    not (
      diff_opts.ignore_whitespace
      or diff_opts.ignore_whitespace_change
      or diff_opts.ignore_whitespace_change_at_eol
    )
  then
    return {}
  end

  ---@type table<integer, boolean>
  local result = {}
  for _, group in ipairs(M.extract_change_groups(hunk_lines)) do
    for _, pr in ipairs(pair_group_lines(group, diff_opts)) do
      if normalize_ws(pr.del.text, diff_opts) == normalize_ws(pr.add.text, diff_opts) then
        result[pr.del.idx] = true
        result[pr.add.idx] = true
      end
    end
  end
  return result
end

return M
