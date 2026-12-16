# Move comparisons, reviews, and conflicts to diffs-collection.nvim

If you only highlight diffs, keep `diffs.nvim` on `main`. You need no other plugin.

To compare files, review repositories, or resolve conflicts, install
[diffs-collection.nvim](https://forge.barrettruth.com/barrettruth/diffs-collection.nvim).
Set the component tables before you load either plugin. Omit a table to disable
that component. Load core first.

```lua
vim.g.diffs_diff = {}
vim.g.diffs_review = {}
vim.g.diffs_conflict = {}

vim.pack.add({
  'https://forge.barrettruth.com/barrettruth/diffs.nvim',
  'https://forge.barrettruth.com/barrettruth/diffs-collection.nvim',
}, { load = true })
```

If you used the preview, remove the `dev` pin and update both plugins together.

## Commands and configuration

| Previous setting or command | Replacement |
| --- | --- |
| `:Diff [object]` and `:Diff files [left] [right]` | Keep the commands. Set `vim.g.diffs_diff = {}`. |
| `:Diff review [spec]` | Use `:Review [spec]`. Set `vim.g.diffs_review = {}`. Keep `++layout`, `++nountracked`, and revision arguments. |
| `vim.g.diffs.view.default_layout` | Set `vim.g.diffs_diff.layout` and `vim.g.diffs_review.layout` separately. Both default to `'unified'`. |
| `vim.g.diffs.integrations.difftastic` or the list entry `'difftastic'` | Set `vim.g.diffs_diff.difftastic` to `true` or `{ args = { ... } }`. |
| Default conflict handling or `vim.g.diffs.conflict = true` | Set `vim.g.diffs_conflict = {}`. |
| `vim.g.diffs.conflict = false` | Omit `vim.g.diffs_conflict`. |

Keep `debug`, `view.prefix`, `highlights`, and the other integrations in
`vim.g.diffs`. See `:help diffs.nvim-configuration`.

## Mappings

Keep the existing `<Plug>` names. Enable the corresponding components.

| Component | Mappings |
| --- | --- |
| File comparisons | `<Plug>(diffs-diff)`, `<Plug>(diffs-diff-vertical)`, and Fugitive status keys `du` and `dU` |
| Comparisons or reviews | `<Plug>(diffs-refresh)`, `<Plug>(diffs-diff-open-source)`, `CTRL-L`, `<CR>`, `q`, `]c`, `[c`, `]C`, `[C`, and, for applicable Git hunks, `dp` and `do` |
| Reviews | `<Plug>(diffs-review-open-split)`, `<Plug>(diffs-review-toggle-layout)` (`gs`), `<Plug>(diffs-review-next-file)` (`]f`, `]q`), `<Plug>(diffs-review-prev-file)` (`[f`, `[q`), and `<Plug>(diffs-review-select-file)` (`gO`) |
| Conflicts | `<Plug>(diffs-conflict-{action})` in working buffers and `<Plug>(diffs-merge-{action})` in generated merge views |

For each conflict mapping, replace `{action}` with `ours`, `theirs`, `both`,
`none`, `next`, or `prev`. Use `vim.keymap.set()` to assign keys.
See `:help diffs-collection-mappings` and `:help diffs-collection-actions`.

## Lua calls

| `require('diffs')` | `require('diffs-review')` |
| --- | --- |
| `open_review` | `open` |
| `review_files` | `files` |
| `review_current` | `current` |
| `review_goto` | `goto_file` |
| `review_next_file` | `next_file` |
| `review_prev_file` | `prev_file` |
| `review_toggle_layout` | `toggle_layout` |
| `select_review_file` | `select_file` |

Use `require('diffs-diff').refresh()` to reload a comparison.
Keep `require('diffs').refresh(bufnr)` for highlighting.
Use `require('diffs-conflict')` for working-buffer conflict actions.
See `:help diffs-collection-api`.
