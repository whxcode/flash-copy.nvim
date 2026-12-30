# flash-copy.nvim

Label-based word and range copying for Neovim. Choose a visible token with a short label, then copy it or select a range without moving the cursor character by character.

The interaction is inspired by [flash.nvim](https://github.com/folke/flash.nvim): its in-buffer target labels and character-match disambiguation inform how this plugin reveals and resolves copy targets. It also draws on [Homerow](https://www.homerow.app/) and its keyboard-driven labels for choosing interface targets.

## Features

- Copy a whitespace-delimited token by typing a character it contains. Labels appear only when multiple tokens match.
- Copy a range by choosing a start token, then typing a character from the desired endpoint.
- If the endpoint character is unique in the visible buffer, the range is copied immediately.
- If it occurs more than once, labels appear only at those matching positions so you can disambiguate.
- The range can run forward or backward and can cross lines.
- Keymaps and Neovim modes are configurable.
- Copies to the `+` register (the system clipboard).

## Installation

### lazy.nvim

```lua
{
  "whxcode/flash-copy.nvim",
  main = "flash_copy",
  event = "VeryLazy",
  opts = {
    keymaps = {
      range = { lhs = "f", mode = "n" },
      word = { lhs = "F", mode = "n" },
    },
  },
}
```

The default mappings are `f` for range copying and `F` for one token, both in Normal mode. These are ordinary configurable mappings: change either `lhs`, or disable an action with `false`. Set `mode` to any mode or list accepted by `vim.keymap.set` to use another mode. The interaction is chosen by the mapped action, so assigning the range action to another key keeps the same range flow.

### Manual setup

Add the plugin to your runtime path, then call:

```lua
require("flash_copy").setup({
  keymaps = {
    word = { lhs = "<leader>yw", mode = "n" },
    range = { lhs = "<leader>yR", mode = { "n", "x" } },
  },
})
```

### Why Flash's `f/F` mappings are changed

`flash.nvim`'s character mode uses `f` and `F` for its own character jumps. `flash-copy.nvim` uses those same keys for copying one token and a range, so both plugins would compete for the same mappings. The override below releases only `f/F` to flash-copy and keeps Flash's `t/T/;/,` character motions available.

If you choose different keys for flash-copy, you can keep Flash's defaults and omit this override.


```lua
{
  "folke/flash.nvim",
  opts = {
    modes = {
      char = {
        keys = { "t", "T", ";", "," },
      },
    },
  },
}
```

## Usage

### Copy one token

Press `F` to enter word-copy mode, then type a character from the desired token. The key press alone does not draw labels. If only one visible token contains that character, it is copied immediately. If several tokens match, labels appear only at those matching character positions; choose one to copy that token. Press `Esc` to cancel.

Tokens are non-whitespace runs, so output fields such as `nginx:1.30-alpine`, image IDs, and sizes stay whole. Repeated occurrences inside one token count as one match.

### Copy a range

1. Press `f` and type a character to locate the start. If it occurs once in the visible buffer, that position becomes the start immediately. If it occurs multiple times, labels appear at those matches; choose one.
2. The chosen start stays highlighted with a `◆` marker. Type a character that appears at the desired endpoint.
3. If the endpoint character occurs once in the visible buffer, the range is copied. If it occurs multiple times, temporary labels appear at those matches; choose one to finish.

The selected text starts at the chosen start character and ends after the chosen endpoint character. Endpoints can be in either order and can cross lines. Only visible buffer lines are searched for labels and endpoint characters.

Press `Esc` to cancel at either stage. When a label needs more than one key, type its characters in order. Backspace edits a partially typed label.

## Options

| Option | Default | Description |
| --- | --- | --- |
| `alphabet` | `"asdfghjklqwertyuiopzxcvbnm"` | Characters used to build labels. |
| `keymaps.word.lhs` | `"f"` | Mapping for copying one token. |
| `keymaps.word.mode` | `"n"` | Mode or modes for the word mapping. |
| `keymaps.range.lhs` | `"F"` | Mapping for copying a range. |
| `keymaps.range.mode` | `"n"` | Mode or modes for the range mapping. |

Set `keymaps.word` or `keymaps.range` to `false` to disable that mapping.

## Requirements

Neovim 0.9 or newer. No plugin dependencies.

## License

Apache-2.0. See [LICENSE](LICENSE).
