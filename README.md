# 📍tiny-cmdline.nvim

[![Neovim](https://img.shields.io/badge/Neovim-0.12+-blue.svg)](https://neovim.io/)

A Neovim plugin that repositions the cmdline as a centered floating window, powered by Neovim's native `ui2` system.

<img width="1085" height="625" alt="image" src="https://github.com/user-attachments/assets/a8dd229d-dff8-40b5-8727-58fb8fce7c64" />


## Table of Contents

- [Requirements](#requirements)
- [Installation](#installation)
- [Configuration](#configuration)
  - [Replacing the prompt character](#replacing-the-prompt-character)
- [Highlight Groups](#highlight-groups)
- [Events](#events)
- [How It Works](#how-it-works)
- [Integrations](#integrations)
  - [blink.cmp](#blinkcmp)
  - [nvim-cmp](#nvim-cmp)
  - [mini.cmdline](#minicmdline)
  - [Default (built-in) completion](#default-built-in-completion)
- [Troubleshooting](#troubleshooting)

## Requirements

- Neovim >= 0.12
- `cmdheight=0` (better to have for `ui2`)
- `ui2` must be enabled explicitly:
  ```lua
  require("vim._core.ui2").enable({})
  ```

## Installation

The plugin is setup-less: it auto-initializes on `UIEnter` with sensible defaults. No `setup()` call is required.

There are three ways to configure it:

- **Minimal**: just install and set `cmdheight=0`
- **`vim.g`**: set `vim.g.tiny_cmdline` before the plugin loads (no `setup()` needed)
- **`setup()`**: explicit call, takes priority over `vim.g`

### vim.pack (Neovim built-in, >= 0.12)

Minimal:

```lua
vim.o.cmdheight = 0
vim.pack.add({ "https://github.com/rachartier/tiny-cmdline.nvim" })
```

With `vim.g`:

```lua
vim.o.cmdheight = 0
vim.g.tiny_cmdline = {
    width = { value = "70%" },
}
vim.pack.add({ "https://github.com/rachartier/tiny-cmdline.nvim" })
```

With `setup()`:

```lua
vim.pack.add({
    "https://github.com/rachartier/tiny-cmdline.nvim",
    config = function()
        vim.o.cmdheight = 0
        require("tiny-cmdline").setup()
    end,
})
```

### lazy.nvim

Minimal:

```lua
{
    "rachartier/tiny-cmdline.nvim",
    init = function()
        vim.o.cmdheight = 0
    end,
}
```

With `vim.g`:

```lua
{
    "rachartier/tiny-cmdline.nvim",
    init = function()
        vim.o.cmdheight = 0
        vim.g.tiny_cmdline = {
            width = { value = "70%" },
        }
    end,
}
```

With `setup()`:

```lua
{
    "rachartier/tiny-cmdline.nvim",
    config = function()
        vim.o.cmdheight = 0
        require("tiny-cmdline").setup()
    end,
}
```

## Configuration

<details>
<summary>Full default configuration</summary>

```lua
require("tiny-cmdline").setup({
    -- Cmdline window width
    width = {
        value = "60%",  -- "N%" = fraction of editor columns, integer = absolute columns
        min = 40,       -- minimum width in columns
        max = 80,       -- maximum width in columns
    },

    -- Window position ("N%" = fraction of available space, integer = absolute columns/rows)
    position = {
        x = "50%",  -- horizontal: "0%" = left, "50%" = center, "100%" = right
        y = "50%",  -- vertical:   "0%" = top,  "50%" = center, "100%" = bottom
    },

    -- Border style for the floating window
    -- nil inherits vim.o.winborder at setup() time, falling back to "rounded"
    -- Set to "none" to disable the border
    border = nil,

    -- Horizontal offset of the completion menu anchor from the window's left inner edge
    -- Used to align blink.cmp / nvim-cmp menus with the cmdline window
    menu_col_offset = 3,

    -- Cmdline types rendered at the bottom of the screen instead of centered
    -- "/" and "?" (search) are kept native by default
    native_types = { "/", "?" },

    -- Keep dialog-backed prompts (confirm, wildlist, etc.) at the bottom
    -- Set to false to center them too (see stack_dialog)
    native_dialogs = true,

    -- With native_dialogs = false, move ui2's dialog window (the confirm() message,
    -- inputlist() items, ...) directly above the floating cmdline, in the same style.
    -- Otherwise the dialog stays at the bottom while its prompt is centered.
    stack_dialog = false,

    -- Dynamic popup title (rendered on the floating border)
    -- Disabled by default; set enabled = true to opt in
    -- Has no effect when border = "none" or when the cmdline is rendered via native_types
    title = {
        enabled = false,
        pos = "center",  -- "left" | "center" | "right"
        -- formats = { ... }: ordered { type, pattern, title, symbol?, symbol_hl? } entries,
        -- first match wins. Also supplies replace_prompt's symbol (see "Replacing the prompt
        -- character"), even when the title itself is disabled.
    },

    -- Show the matching title format's `symbol` instead of the cmdline type character (":" etc.)
    -- See "Replacing the prompt character" below
    replace_prompt = false,

    -- Optional callback invoked after every reposition
    on_reposition = nil,
})
```

</details>

### Replacing the prompt character

With `replace_prompt = true`, the first `title.formats` entry that matches the cmdline can show a `symbol` instead of the type character (`:`, `=`, ...). The formats are shared with the title, so the title doesn't have to be enabled. Entries without a `symbol` keep the normal character. A `symbol` is a string (`">"`, `"$"`, an icon), or a function `fun(cmdline, cmdtype): symbol, hl?`, which is handy for icon plugins:

```lua
local function ft_icon(ft)
    return function()
        return require("mini.icons").get("filetype", ft) -- icon, highlight group
    end
end

require("tiny-cmdline").setup({
    replace_prompt = true,
    title = {
        formats = {
            { type = ":", pattern = { "^%s*lua%s+", "^%s*lua%s*=", "^%s*=" }, title = " Lua ", symbol = ft_icon("lua") },
            { type = ":", pattern = "^%s*!",          title = " Shell ", symbol = ft_icon("sh") },
            { type = ":", pattern = "^%s*he?l?p?%s+", title = " Help ",  symbol = ft_icon("help") },
            { type = "=",                             title = " Expression ", symbol = "=" },
            {                                         title = " CmdLine ", symbol = ">", symbol_hl = "DiagnosticSignInfo" },
        },
    },
})
```

The type character stays in the buffer under the symbol, so `:` lines keep ui2's Vimscript highlighting. The prompt is padded to the symbol's display width, so symbols of any width fit (e.g. a two-cell icon, or text such as `"lua "`).

## Highlight Groups

| Group | Default link | Description |
| --- | --- | --- |
| `TinyCmdlineNormal` | `MsgArea` | Background of the cmdline window |
| `TinyCmdlineBorder` | `FloatBorder` | Border of the cmdline window |
| `TinyCmdlineTitle` | `FloatTitle` | Title shown on the border |
| `TinyCmdlineSymbol` | `TinyCmdlineTitle` | `replace_prompt` symbol, unless a format sets `symbol_hl` |

Override them in your colorscheme or config:

```lua
vim.api.nvim_set_hl(0, "TinyCmdlineBorder", { fg = "#your_color" })
vim.api.nvim_set_hl(0, "TinyCmdlineNormal", { bg = "#your_color" })
```

## Events

| Event | Description |
| --- | --- |
| `User TinyCmdlineMoved` | Fired after the cmdline window is moved or resized (position or width changed). `vim.g.ui_cmdline_pos` is already updated when it fires. |

The event is triggered from within ui2's cmdline handlers, so wrap anything that redraws or feeds keys in `vim.schedule()`:

```lua
vim.api.nvim_create_autocmd("User", {
    pattern = "TinyCmdlineMoved",
    callback = function()
        vim.schedule(function()
            -- e.g. reposition your own completion menu using vim.g.ui_cmdline_pos
        end)
    end,
})
```

On Neovim 0.12, tiny-cmdline itself listens to this event to move an open wildmenu popup (built-in completion) along with the window. From 0.13 the popup follows the window natively.

## How It Works

tiny-cmdline hooks into Neovim's internal `vim._core.ui2` system, which manages the floating cmdline window introduced in Neovim 0.12. It wraps ui2's `cmdline_show` and `cmdline_hide` handlers: on every show it repositions that window to the center of the editor, and once the last cmdline level is hidden it restores ui2's original window state so that post-command messages still render correctly at the bottom. Nested cmdlines (e.g. `<C-r>=`) and cmdline blocks (e.g. `:function`) keep the centered window until they are fully closed.

Prompts backed by ui2's dialog window (`confirm()`, `inputlist()`, `:s///c`, ...) stay at the bottom while `native_dialogs = true`. With `native_dialogs = false` the prompt line is centered like any other cmdline, and `stack_dialog = true` also moves the dialog window (the question, list items, ...) directly above it, with the same width, border and highlights. tiny-cmdline also wraps ui2's message `set_pos` handler for this, because ui2 repositions the dialog whenever its content changes. The dialog window's original state is restored together with the cmdline window's.

With `replace_prompt`, the cmdline is passed to ui2 with its type character padded with spaces to the symbol's display width (at least one, e.g. `": "`), and the matching format's symbol is drawn over them with an overlay extmark. The `:` stays in the buffer, because ui2 only highlights a line starting with `:` as Vimscript, and ui2 measures the prompt itself, so the cursor stays aligned.

Cmdline types listed in `native_types` (search by default) are left to ui2, which renders them at the bottom at full width, preserving the native search experience.

The window position is also updated on `VimResized` and `TabEnter` to stay correctly centered after layout changes.

## Integrations

tiny-cmdline is compatible with the most common completion plugins. The table below summarises compatibility details for each.

| Plugin | Menu repositions on open | Menu repositions on window resize | Extra config required |
| --- | --- | --- | --- |
| **blink.cmp** | :heavy_check_mark: with adapter | :heavy_check_mark: with adapter | :heavy_check_mark: see below |
| **nvim-cmp** | :heavy_check_mark: | :x: (not yet supported) | :x: |
| **mini.cmdline** | :heavy_check_mark: | :x: (not yet supported) | :x: |
| **Default (built-in)** | :heavy_check_mark: | :x: (not yet supported) | :x: |

### blink.cmp

blink.cmp manages its own menu position independently. Use the built-in adapter so it follows the repositioned cmdline window:

```lua
require("tiny-cmdline").setup({
    on_reposition = require("tiny-cmdline").adapters.blink,
})
```


## Troubleshooting

- **Cmdline stays at the bottom**: Ensure `vim.o.cmdheight = 0` is set before the plugin initializes (use `init` in lazy.nvim, or set it early in your config).
- **Completion menu misaligned**: Tune `menu_col_offset` to match your border/padding.
- **Border doesn't match the rest of Neovim**: Leave `border = nil` to inherit `vim.o.winborder`.
- **confirm() question at the bottom, prompt centered**: with `native_dialogs = false`, set `stack_dialog = true` to move the question above the cmdline.
- **confirm()/inputlist() question in the msg window instead of the dialog** (on Neovim 0.13+ with ui2's `targets = "msg"`): after a cancelled cmdline, Neovim can send the question before its prompt, so ui2 routes it like any other message ([neovim/neovim#42154](https://github.com/neovim/neovim/issues/42154)). Send `confirm` messages to the `cmd` target instead; ui2 moves them into the dialog when the prompt opens: `require("vim._core.ui2").enable({ msg = { targets = { default = "msg", confirm = "cmd" } } })`.
- **Gap after the `replace_prompt` symbol**: at least one space is reserved after the type character, so the prompt is always two cells or wider; one-cell symbols such as `>` leave that space visible as a gap.
- **Search feels different**: `/` and `?` are in `native_types` by default and rendered at the bottom; remove them from that list to also center them.
- **Pending keys not shown** (e.g. `d3`, `c3`, `y3`): either move it to statusline with `vim.o.showcmdloc = "statusline"`, or just show cmdline at the bottom. If you do choose statusline just remember to put the `%S` item into your statusline configuration.
- **Macro recording indicator not shown** (`recording @a`): either add the `vim.fn.reg_recording()` in your statusline configuration, or just show cmdline at the bottom.
