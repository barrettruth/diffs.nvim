local M = {}

local integration_metadata = require('diffs.integrations')

---@class diffs.TreesitterConfig
---@field max_lines integer

---@class diffs.VimConfig
---@field max_lines integer

---@class diffs.IntraConfig
---@field max_lines integer

---@class diffs.ViewConfig
---@field prefix boolean

---@class diffs.Highlights
---@field background boolean
---@field blend_alpha? number
---@field warn_max_lines boolean
---@field treesitter diffs.TreesitterConfig
---@field vim diffs.VimConfig|false
---@field intra diffs.IntraConfig

---@class diffs.IntegrationsConfig
---@field fugitive? boolean
---@field neogit? boolean
---@field neojj? boolean
---@field gitsigns? boolean
---@field telescope? boolean

---@class diffs.Config
---@field debug boolean|string
---@field view diffs.ViewConfig
---@field highlights diffs.Highlights
---@field integrations diffs.IntegrationsConfig

---@param options any
---@param default integer
---@return { max_lines: integer }
local function line_limit(options, default)
  return { max_lines = type(options) == 'table' and options.max_lines or default }
end

---@param opts? table
---@return string[]
function M.compute_filetypes(opts)
  return integration_metadata.filetypes(opts or {})
end

---@param opts? table
---@return diffs.Config
function M.new(opts)
  opts = opts or {}
  local view = opts.view or {}
  local highlights = opts.highlights or {}
  return {
    debug = opts.debug or false,
    view = { prefix = view.prefix ~= false },
    highlights = {
      background = highlights.background ~= false,
      blend_alpha = highlights.blend_alpha,
      warn_max_lines = highlights.warn_max_lines ~= false,
      treesitter = line_limit(highlights.treesitter, 500),
      vim = highlights.vim ~= false and line_limit(highlights.vim, 200),
      intra = line_limit(highlights.intra, 500),
    },
    integrations = integration_metadata.normalize(opts.integrations),
  }
end

return M
