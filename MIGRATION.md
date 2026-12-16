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

## Commands

| Before the split | After the split | Enable |
| --- | --- | --- |
| `:Diff [object]` | `:Diff [object]` | `vim.g.diffs_diff = {}` |
| `:Diff files [left] [right]` | `:Diff files [left] [right]` | `vim.g.diffs_diff = {}` |
| `:Diff review [spec]` | `:Review [spec]` | `vim.g.diffs_review = {}` |

Replace `:Diff review` in mappings, commands, and scripts. With `:Diff review`,
Git now resolves `review` as a revision for a file comparison. If you defined your own
`:Review` wrapper, remove or rename it before loading the collection.
For example, replace `command! Review Diff review ++nountracked` with
`command! ReviewTracked Review ++nountracked`.

- In a working file, `:Diff` compares the index with the current buffer,
  including unsaved edits. To compare HEAD with the index, use `du` or `dU` on
  a staged file in Fugitive status.
- `:Diff files` compares the last save with the current buffer. Supply one
  path to compare that file with the buffer, or two paths to compare files on disk.
- `:Review` uses the default branch from `origin/HEAD`. Supply a base such as
  `HEAD` to review the current state against it. Keep `++nountracked` to omit
  untracked files. Use `A..B` or `A B` for a direct comparison, or `A...B` to
  compare the merge base with B.

Keep these `:Diff` arguments. Use `%` for the current file.

| Source | Arguments |
| --- | --- |
| Git revision | `HEAD`, `@`, `HEAD~3`, a branch, a tag, or a commit hash |
| File at a revision | `rev:%` or `rev:path` |
| Index | `:`, `:%`, `:0:%`, `:path`, or `:0:path` |
| Merge stage | `:1:%` (base), `:2:%` (ours), or `:3:%` (theirs). Replace `%` with a path for another unmerged file. |

Put options before the object, paths, or review arguments. All three commands
accept `++layout=unified` and `++layout=stacked`. Use `:vertical` to open either
layout in a vertical split. Only `:Diff` and `:Review` support `++layout=split`,
which opens its own pair of windows.

For example, change `:vertical Diff review ++layout=stacked ++nountracked HEAD`
to `:vertical Review ++layout=stacked ++nountracked HEAD`.

## Configuration

### Move these settings out of `vim.g.diffs`

| Previous setting | Replacement |
| --- | --- |
| `view.default_layout` | Set `vim.g.diffs_diff.layout` and `vim.g.diffs_review.layout` separately. Both default to `'unified'`. Use `'stacked'` or `'split'` for other layouts. |
| `integrations.difftastic` or the list entry `'difftastic'` | Set `vim.g.diffs_diff.difftastic` to `true` to enable Difftastic. The default is `false`. |
| `integrations.difftastic.args` | Move the list to `vim.g.diffs_diff.difftastic.args`. For example, set `vim.g.diffs_diff = { difftastic = { args = { '--ignore-comments' } } }`. |
| `conflict = true` or the previous default | Set `vim.g.diffs_conflict = {}` to enable conflict handling. |
| `conflict = false` | Omit `vim.g.diffs_conflict`. |

An explicit `++layout` overrides the configured layout. For `:Diff files`,
the default is always `unified`. Use `:Diff files ++layout=stacked` for one
line-number column.

### Keep these settings in `vim.g.diffs`

| Setting | Default | Effect |
| --- | --- | --- |
| `debug` | `false` | Use `true` for messages or a file path for a log. |
| `view.prefix` | `true` | Show diff prefixes. |
| `highlights.background` | `true` | Color added and removed lines. |
| `highlights.blend_alpha` | `0.6` | Set the proportion of the diff color from 0 to 1. |
| `highlights.warn_max_lines` | `true` | Warn when a hunk exceeds a line limit. |
| `highlights.treesitter.max_lines` | `500` | Limit Treesitter highlighting per hunk. |
| `highlights.vim` | `{ max_lines = 200 }` | Set `false` to disable Vim syntax fallback or `true` for the default limit. |
| `highlights.vim.max_lines` | `200` | Limit Vim syntax fallback per hunk. |
| `highlights.intra.max_lines` | `500` | Limit intra-line highlighting per hunk. |
| `integrations.fugitive` | Off | Highlight Fugitive buffers. Enable file comparisons for `du` and `dU` independently. |
| `integrations.neogit` | Off | Highlight Neogit buffers. |
| `integrations.neojj` | Off | Highlight neojj buffers. |
| `integrations.gitsigns` | Off | Highlight Gitsigns previews and blame popups. |
| `integrations.telescope` | Off | Highlight Telescope diff previews. |

Keep either a list of integration names or a table of booleans.
For example, `integrations = { 'fugitive' }` and
`integrations = { fugitive = true }` enable the same highlighting.
Keep your Neovim `'diffopt'` settings for intra-line and whitespace handling.

## Mappings

Keep the existing `<Plug>` names. Enable the corresponding components.
The keys below apply in Normal mode unless otherwise specified.
The collection preserves existing buffer-local mappings.

### File comparisons and generated views

| Key or mapping | Action |
| --- | --- |
| `<Plug>(diffs-diff)` | Open a file comparison horizontally. |
| `<Plug>(diffs-diff-vertical)` | Open a file comparison vertically. |
| `du` / `dU` in Fugitive status | Compare the selected file or section horizontally or vertically. |
| `CTRL-L` or `<Plug>(diffs-refresh)` | Refresh the generated view. You can also use `:edit`. |
| `<CR>` in a generated view | Open the corresponding worktree line when available. In a split, use the worktree pane. |
| `<Plug>(diffs-diff-open-source)` | Open the worktree source from a generated diff. |
| `q` | Close the view or both panes of a split. |
| `]c` / `[c` | Go to the next or previous hunk. |
| `]C` / `[C` | Go to the next or previous block of changed lines. |
| `dp` | Stage an unstaged hunk or the selected lines in Visual mode. |
| `do` | Unstage a staged hunk or the selected lines in Visual mode. |

Use `dp` and `do` in unified or stacked Git views with the corresponding
changes. In Visual mode, select lines within one hunk. Split views,
`:Diff files`, and ordinary patch buffers have no staging mappings.

### Reviews and lists

| Key | Mapping | Action |
| --- | --- | --- |
| No default | `<Plug>(diffs-review-open-split)` | Open the selected review file in a split. |
| `gs` | `<Plug>(diffs-review-toggle-layout)` | Switch between the full review and a split for the selected file. |
| `]f` / `]q` | `<Plug>(diffs-review-next-file)` | Select the next file in a split review. |
| `[f` / `[q` | `<Plug>(diffs-review-prev-file)` | Select the previous file in a split review. |
| `gO` | `<Plug>(diffs-review-select-file)` | Choose a file in a split review. |

In a unified or stacked review, use `:cnext` and `:cprev` to move between files.
Use `:lnext` and `:lprev` to move between hunks of the current file.

- In the quickfix window, press `<CR>` to jump to the selected file in the
  visible review. If the full review is hidden, `<CR>` selects that file in
  the matching split review in the current tab.
- In the location list, press `<CR>` to jump to the selected hunk.
- A split review leaves the quickfix list unchanged. Use the split review
  keys above to change files.

### Conflicts

Enable `vim.g.diffs_conflict` for working buffers. Also enable
`vim.g.diffs_diff` to open a generated merge view with `:Diff` on an unmerged
file. Use `unified` or `stacked` for this comparison. You can also use `du` or
`dU` on an unmerged file in Fugitive status.

| Action | Working buffer | Generated merge view |
| --- | --- | --- |
| Keep our lines | `<Plug>(diffs-conflict-ours)` | `<Plug>(diffs-merge-ours)` |
| Keep their lines | `<Plug>(diffs-conflict-theirs)` | `<Plug>(diffs-merge-theirs)` |
| Keep our lines followed by theirs | `<Plug>(diffs-conflict-both)` | `<Plug>(diffs-merge-both)` |
| Remove both sides | `<Plug>(diffs-conflict-none)` | `<Plug>(diffs-merge-none)` |
| Go to the next conflict or merge hunk | `<Plug>(diffs-conflict-next)` | `<Plug>(diffs-merge-next)` |
| Go to the previous conflict or merge hunk | `<Plug>(diffs-conflict-prev)` | `<Plug>(diffs-merge-prev)` |

Keep your own key assignments. The collection has no default conflict keys.
For buffer-local mappings, use the `DiffsConflictDetected` and
`DiffsMergeReady` events with `event.data.bufnr`. Keep any handlers for
`DiffsConflictResolved` and `DiffsConflictDetached`. Both sets of resolution
actions edit the working buffer. Save that buffer to write the changes to disk.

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
