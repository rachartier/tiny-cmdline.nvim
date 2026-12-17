local M = {}

M._initialized = false

---@class TinyCmdlineAdapters
---@field blink fun()
M.adapters = {
  blink = function()
    local ok, menu = pcall(require, "blink.cmp.completion.windows.menu")
    if ok and menu.win and menu.win:is_open() then
      pcall(menu.update_position)
    end
  end,
}

--- Updates wildmenu popup position.
---
--- This function is useful to update the wildmenu position after repositioning/moving tiny cmdline.
--- PUM's position is calculated before cmdline_show gets called, so we need to fix it afterwards.
---
--- This method has the drawback of causing a flicker of PUM in its old place, but no other way
--- exists.
---
--- This must be called in the main event loop, because it feeds keys.
local function fix_pum()
  local info = vim.fn.cmdcomplete_info()
  -- only the popup menu is anchored to the cmd window; a horizontal wildmenu needn't move.
  if vim.fn.wildmenumode() == 0 or info.pum_visible ~= 1 then
    return
  end
  -- An open wildmenu only follows the window when redisplayed: reopen it when nothing is
  -- selected, otherwise step the selection away and back so it stays selected
  local keys = info.selected == -1 and "<C-e><Cmd>call wildtrigger()<CR>" or "<C-n><C-p>"
  vim.api.nvim_feedkeys(vim.keycode(keys), "n", false)
end

---@class TinyCmdlineWidthConfig
---@field value string|integer Width: "60%" = fraction of editor columns, integer = absolute columns
---@field min integer Minimum width in columns
---@field max integer Maximum width in columns

---@class TinyCmdlineWidthOpts
---@field value? string|integer Width: "60%" = fraction of editor columns, integer = absolute columns
---@field min? integer Minimum width in columns
---@field max? integer Maximum width in columns

---@class TinyCmdlinePositionConfig
---@field x string|integer Horizontal position: "50%" = center, integer = absolute columns from left
---@field y string|integer Vertical position: "50%" = center, integer = absolute rows from top

---@class TinyCmdlinePositionOpts
---@field x? string|integer Horizontal position: "50%" = center, integer = absolute columns from left
---@field y? string|integer Vertical position: "50%" = center, integer = absolute rows from top

---@class TinyCmdlineTitleFormat
---@field type? string|string[] getcmdtype() value(s) to match; nil = any
---@field pattern? string|string[] Lua pattern(s) matched against getcmdline(); nil = always
---@field title? string Title text to display (include leading/trailing spaces as desired); may be omitted for symbol-only formats
---@field symbol? string|fun(cmdline: string, cmdtype: string): string?, string? Shown instead of the cmdline type character (with `replace_prompt = true`); a function may also return a highlight group
---@field symbol_hl? string Highlight group for `symbol` (default TinyCmdlineSymbol)

---@class TinyCmdlineTitleConfig
---@field enabled boolean
---@field pos "left"|"center"|"right"
---@field formats TinyCmdlineTitleFormat[] Evaluated in order; first match wins

---@class TinyCmdlineTitleOpts
---@field enabled? boolean
---@field pos? "left"|"center"|"right"
---@field formats? TinyCmdlineTitleFormat[] Evaluated in order; first match wins

---@class TinyCmdlineConfig
---@field width TinyCmdlineWidthConfig
---@field position TinyCmdlinePositionConfig
---@field border string|string[]|nil nil = inherit vim.o.winborder at setup() time
---@field menu_col_offset integer Completion menu offset from the window's left inner edge
---@field native_types string[] Types shown at the bottom instead of centered (e.g. "/", "?")
---@field native_dialogs boolean Keep dialog-backed prompts at the bottom
---@field stack_dialog boolean With native_dialogs = false, place ui2's dialog window directly above the cmdline
---@field title TinyCmdlineTitleConfig
---@field replace_prompt boolean Show the matching title format's `symbol` instead of the cmdline type character
---@field on_reposition? fun() Called after every reposition

---@class TinyCmdlineOpts
---@field width? TinyCmdlineWidthOpts
---@field position? TinyCmdlinePositionOpts
---@field border? string|string[] nil = inherit vim.o.winborder at setup() time
---@field menu_col_offset? integer Completion menu offset from the window's left inner edge
---@field native_types? string[] Types shown at the bottom instead of centered (e.g. "/", "?")
---@field native_dialogs? boolean Keep dialog-backed prompts at the bottom
---@field stack_dialog? boolean With native_dialogs = false, place ui2's dialog window directly above the cmdline
---@field title? TinyCmdlineTitleOpts
---@field replace_prompt? boolean Show the matching title format's `symbol` instead of the cmdline type character
---@field on_reposition? fun() Called after every reposition

---@type TinyCmdlineConfig
M.config = {
  width = {
    value = "60%",
    min = 40,
    max = 80,
  },
  position = {
    x = "50%",
    y = "50%",
  },
  border = nil,
  menu_col_offset = 3,
  native_types = { "/", "?" },
  native_dialogs = true,
  stack_dialog = false,
  title = {
    enabled = false,
    pos = "center",
    -- evaluated in order; first match wins. Last entry is the fallback.
    formats = {
      { type = ":", pattern = { "^%s*lua%s+", "^%s*lua%s*=", "^%s*=" }, title = " Lua " },
      { type = ":", pattern = "^%s*!",          title = " Shell " },
      { type = ":", pattern = "^%s*he?l?p?%s+", title = " Help " },
      { type = "/",                             title = " Search " },
      { type = "?",                             title = " Search " },
      { type = "=",                             title = " Expression " },
      { type = "@",                             title = " Input " },
      { type = ">",                             title = " Debug " },
      {                                         title = " CmdLine " },
    },
  },
  replace_prompt = false,
  on_reposition = nil,
}

-- "60%" -> fraction of available; integer -> absolute
---@param value string|integer
---@param available integer
---@return integer
local function parse_dimension(value, available)
  if type(value) == "string" then
    local pct = tonumber(value:match("^(%d+)%%$")) or 0
    return math.floor(available * pct / 100)
  end
  return math.floor(value)
end

---@param content_height integer
---@return integer width, integer row, integer col, integer b
local function geometry(content_height)
  local cols, lines = vim.o.columns, vim.o.lines
  local b = M.config.border == "none" and 0 or 1
  local width = math.max(
    M.config.width.min,
    math.min(M.config.width.max, parse_dimension(M.config.width.value, cols))
  )
  width = math.min(width, cols - b * 2)

  local row = math.max(0, parse_dimension(M.config.position.y, lines - content_height - b * 2))
  local col = math.max(0, parse_dimension(M.config.position.x, cols - width - b * 2))
  return width, row, col, b
end

---@class TinyCmdlineSavedWin
---@field win integer
---@field cfg vim.api.keyset.win_config
---@field winhighlight string

---@class TinyCmdlineUi2
---@field wins? { cmd?: integer, dialog?: integer, msg?: integer, pager?: integer }
---@field bufs? { cmd?: integer, dialog?: integer, msg?: integer, pager?: integer }

local original_ui_cmdline_pos = nil ---@type integer[]?
local cmd_win_saved = nil ---@type TinyCmdlineSavedWin?
local ui2 = nil ---@type TinyCmdlineUi2?
local applied_title = nil ---@type string?
local frame_win = nil ---@type integer?
local dialog_saved = nil ---@type TinyCmdlineSavedWin?
---@type { row: integer, col: integer, width: integer, h: integer, b: integer }?
local last_geometry = nil
---@type (fun(tgt?: string, ...: any): any)?
local orig_set_pos = nil

local WINHIGHLIGHT =
  "Normal:TinyCmdlineNormal,FloatBorder:TinyCmdlineBorder,FloatTitle:TinyCmdlineTitle"

---@return string
local function get_styled_winhighlight()
  -- appended to ui2's value (if any) so its Search/CurSearch/IncSearch hiding stays; later entries win
  local saved_hl = ""
  if cmd_win_saved and cmd_win_saved.winhighlight ~= "" then
    saved_hl = cmd_win_saved.winhighlight .. ","
  end
  return saved_hl .. WINHIGHLIGHT
end

--- Sets winhighlight like ui2 does.
---
---@param win integer
---@param value string
local function set_winhighlight(win, value)
  vim._with({ win = win, noautocmd = true }, function()
    vim.api.nvim_set_option_value("winhighlight", value, { scope = "local" })
  end)
end

---@param filter string|string[]|nil
---@param t string
---@return boolean
local function type_matches(filter, t)
  if filter == nil then
    return true
  end
  if type(filter) == "string" then
    return filter == t
  end
  return vim.tbl_contains(filter, t)
end

--- First title format matching the current cmdline type and text.
---@return TinyCmdlineTitleFormat|nil
local function match_format()
  local t = vim.fn.getcmdtype()
  if t == "" then
    return nil
  end
  local cmdline = vim.fn.getcmdline() or ""
  for _, fmt in ipairs(M.config.title and M.config.title.formats or {}) do
    if type_matches(fmt.type, t) then
      local patterns = fmt.pattern
      if patterns == nil then
        return fmt
      end
      if type(patterns) == "string" then
        patterns = { patterns }
      end
      for _, p in ipairs(patterns) do
        if cmdline:match(p) then
          return fmt
        end
      end
    end
  end
  return nil
end

---@return string|nil
local function compute_title()
  local cfg = M.config.title
  if not cfg or not cfg.enabled then
    return nil
  end
  local fmt = match_format()
  return fmt and fmt.title
end

---@return string|nil symbol, string|nil hl
local function compute_symbol()
  if not M.config.replace_prompt then
    return nil
  end
  local fmt = match_format()
  local symbol, hl = fmt and fmt.symbol, fmt and fmt.symbol_hl
  if type(symbol) == "function" then
    local ok, sym, h = pcall(symbol, vim.fn.getcmdline() or "", vim.fn.getcmdtype())
    if not ok then
      return nil
    end
    symbol, hl = sym, h or hl
  end
  if type(symbol) ~= "string" or symbol == "" then
    return nil
  end
  return symbol, hl or "TinyCmdlineSymbol"
end

-- Before nvim 0.13 (neovim#42960), ui2 raises 'cmdheight' to fit the cmdline.
local ui2_bumps_cmdheight = vim.fn.has("nvim-0.13") == 0

-- nvim 0.13+ keeps floats below zindex 200 above the cmd window's full height, wherever it is. The
-- border goes in a frame window so only the text rows count; both sit at 200+ so neither is pushed.
local FRAME_ZINDEX = 200
local CMD_ZINDEX = FRAME_ZINDEX + 1

local function set_cmdheight_0()
  vim._with({ noautocmd = true, o = { splitkeep = "screen" } }, function()
    vim.o.cmdheight = 0
  end)
end

---@return TinyCmdlineUi2?
local function get_ui2()
  if not ui2 then
    local ok, mod = pcall(require, "vim._core.ui2")
    if not ok then
      return nil
    end
    ui2 = mod
  end
  return ui2
end

---@return integer?
local function get_cmd_win()
  local mod = get_ui2()
  local win = mod and mod.wins and mod.wins.cmd
  return (win and vim.api.nvim_win_is_valid(win)) and win or nil
end

---@return integer?
local function get_dialog_win()
  local mod = get_ui2()
  local win = mod and mod.wins and mod.wins.dialog
  return (win and vim.api.nvim_win_is_valid(win)) and win or nil
end

local SYMBOL_NS = vim.api.nvim_create_namespace("tiny-cmdline.symbol")

--- Draws `symbol` over the first cell of the cmdline (nil clears it).
---@param symbol string|nil
---@param hl string|nil
local function set_symbol(symbol, hl)
  local mod = get_ui2()
  local buf = mod and mod.bufs and mod.bufs.cmd
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return
  end
  vim.api.nvim_buf_clear_namespace(buf, SYMBOL_NS, 0, -1)
  if symbol then
    local ok, cmdline = pcall(require, "vim._core.ui2.cmdline")
    pcall(vim.api.nvim_buf_set_extmark, buf, SYMBOL_NS, ok and cmdline.srow or 0, 0, {
      virt_text = { { symbol, hl } },
      virt_text_pos = "overlay",
      priority = 300,
    })
  end
end

--- Whether ui2's dialog window is currently visible (e.g. confirm prompt, expanded message, wildlist).
---
---@return boolean
local function is_dialog_open()
  local win = get_dialog_win()
  return win ~= nil and not vim.api.nvim_win_get_config(win).hide
end

--- Whether the tiny cmdline should be used.
---
---@return boolean
local function is_styled()
  local t = vim.fn.getcmdtype()
  if t == "" or vim.tbl_contains(M.config.native_types, t) then
    return false
  end
  -- "-" is confirm()/insert/append/substitute prompts paired with ui2's bottom dialog
  if M.config.native_dialogs and (t == "-" or is_dialog_open()) then
    return false
  end
  return true
end

--- Snapshots ui2's own window state once per styled cmdline so restore() can hand it back untouched.
---@param win integer
local function save(win)
  if cmd_win_saved and cmd_win_saved.win == win then
    return
  end
  local current = vim.api.nvim_win_get_config(win)
  cmd_win_saved = {
    win = win,
    cfg = {
      relative = current.relative,
      anchor = current.anchor,
      col = current.col,
      row = current.row,
      width = current.width,
      border = current.border,
      zindex = current.zindex,
    },
    winhighlight = vim.wo[win].winhighlight,
  }
end

---@param cfg vim.api.keyset.win_config
local function show_frame(cfg)
  if frame_win and vim.api.nvim_win_is_valid(frame_win) then
    vim.api.nvim_win_set_config(frame_win, cfg)
    return
  end
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  cfg = vim.tbl_extend("force", cfg, { focusable = false, style = "minimal", noautocmd = true })
  frame_win = vim.api.nvim_open_win(buf, false, cfg)
  set_winhighlight(frame_win, WINHIGHLIGHT)
end

local function close_frame()
  if frame_win and vim.api.nvim_win_is_valid(frame_win) then
    vim.api.nvim_win_close(frame_win, true)
  end
  frame_win = nil
end

local restore_dialog

--- Places ui2's dialog window (confirm() message, inputlist() items, ...) directly above the
--- cmdline frame (or below it when there's no room above), in the same style. No-op unless
--- stack_dialog is set and the dialog is shown.
local function place_dialog()
  if M.config.native_dialogs or not M.config.stack_dialog or not last_geometry then
    return
  end
  local win = get_dialog_win()
  if not win then
    return
  end
  local current = vim.api.nvim_win_get_config(win)
  if current.hide then
    return
  end
  local g = last_geometry
  -- the frame spans rows g.row .. g.row + g.h + 2b - 1; the dialog's border also takes 2b rows
  local room_above = g.row - g.b * 2
  local below_row = g.row + g.h + g.b * 2
  local room_below = vim.o.lines - vim.o.cmdheight - below_row - g.b * 2
  if room_above < 1 and room_below < 1 then
    if dialog_saved then
      restore_dialog() -- no room on either side; leave it where ui2 puts it
      if orig_set_pos then
        pcall(orig_set_pos, "dialog")
      end
    end
    return
  end
  if not (dialog_saved and dialog_saved.win == win) then
    dialog_saved = {
      win = win,
      cfg = {
        relative = current.relative,
        anchor = current.anchor,
        col = current.col,
        row = current.row,
        width = current.width,
        height = current.height,
        border = current.border or "none",
        zindex = current.zindex,
      },
      winhighlight = vim.wo[win].winhighlight,
    }
  end
  -- Width first, so the height is measured with lines wrapped at that width.
  pcall(vim.api.nvim_win_set_config, win, { width = g.width })
  local max_room = math.max(room_above, room_below)
  local text_ok, text = pcall(vim.api.nvim_win_text_height, win, { max_height = max_room })
  local height = text_ok and text.all or vim.api.nvim_win_get_height(win)
  -- Above unless the text only fits (or fits better) below, e.g. a long prompt in a short window.
  local above = room_above >= 1 and (room_above >= height or room_above >= room_below)
  local room = above and room_above or room_below
  -- above: the dialog (with its border) ends at the frame's top edge; below: it starts at the
  -- frame's bottom edge.
  pcall(vim.api.nvim_win_set_config, win, {
    relative = "editor",
    anchor = above and "SW" or "NW",
    row = above and g.row or below_row,
    col = g.col,
    width = g.width,
    height = math.max(1, math.min(height, room)),
    border = g.b > 0 and M.config.border or "none",
    zindex = FRAME_ZINDEX,
  })
  local hl = (dialog_saved.winhighlight ~= "" and dialog_saved.winhighlight .. "," or "")
    .. WINHIGHLIGHT
  if vim.wo[win].winhighlight ~= hl then
    pcall(set_winhighlight, win, hl)
  end
  -- confirm()/inputlist() block on input; nothing else would repaint the moved window
  pcall(vim.api.nvim__redraw, { win = win, valid = false, flush = true })
end

restore_dialog = function()
  local saved = dialog_saved
  if not saved then
    return
  end
  if get_dialog_win() ~= saved.win then
    dialog_saved = nil
    return -- ui2 replaced the window; a new one already has ui2's state
  end
  local cfg_ok = pcall(vim.api.nvim_win_set_config, saved.win, saved.cfg)
  local hl_ok = pcall(set_winhighlight, saved.win, saved.winhighlight)
  -- as in restore(): keep the snapshot on failure so the next restore_dialog() retries
  if cfg_ok and hl_ok then
    dialog_saved = nil
  end
end

-- Undoes everything reposition() changed, so native types and post-command messages get ui2's window.
local function restore()
  applied_title = nil
  set_symbol(nil)
  last_geometry = nil
  restore_dialog()
  close_frame()
  vim.g.ui_cmdline_pos = original_ui_cmdline_pos
  local saved = cmd_win_saved
  if not saved then
    return
  end
  -- ui2 may have replaced the window in the meantime; a new one already has ui2's state
  if get_cmd_win() ~= saved.win then
    cmd_win_saved = nil
    return
  end
  local cfg_ok = pcall(vim.api.nvim_win_set_config, saved.win, saved.cfg)
  local hl_ok = pcall(set_winhighlight, saved.win, saved.winhighlight)
  -- on failure the window is still styled; keep the snapshot so the next save() doesn't record
  -- that as ui2's state, and the next restore() retries
  if cfg_ok and hl_ok then
    cmd_win_saved = nil
  end
end

local function reposition()
  if not is_styled() then
    return
  end
  local win = get_cmd_win()
  if not win then
    return
  end

  save(win) -- no-op unless ui2 replaced the window since the last snapshot
  local winhighlight = get_styled_winhighlight()
  if vim.wo[win].winhighlight ~= winhighlight then
    set_winhighlight(win, winhighlight)
  end
  local current = vim.api.nvim_win_get_config(win)
  local content_height = math.max(1, vim.api.nvim_win_get_height(win))
  local width, row, col, b = geometry(content_height)
  local title = compute_title()
  local moved = current.relative ~= "editor"
    or current.row ~= row + b
    or current.col ~= col + b
    or current.width ~= width
  local frame_stale = b > 0
    and not (
      frame_win
      and vim.api.nvim_win_is_valid(frame_win)
      and vim.api.nvim_win_get_height(frame_win) == content_height
    )
  if moved or applied_title ~= title or frame_stale then
    pcall(vim.api.nvim_win_set_config, win, {
      relative = "editor",
      row = row + b,
      col = col + b,
      width = width,
      border = "none",
      zindex = CMD_ZINDEX,
    })
    if b > 0 then
      pcall(show_frame, {
        relative = "editor",
        row = row,
        col = col,
        width = width,
        height = content_height,
        border = M.config.border,
        zindex = FRAME_ZINDEX,
        title = title or "",
        title_pos = M.config.title and M.config.title.pos or "left",
      })
    end
    applied_title = title
  end
  last_geometry = { row = row, col = col, width = width, h = content_height, b = b }
  place_dialog()
  vim.g.ui_cmdline_pos = { row + content_height + b * 2, col + b + M.config.menu_col_offset } -- blink.cmp / nvim-cmp anchor
  if moved then
    vim.api.nvim_exec_autocmds("User", { pattern = "TinyCmdlineMoved" })
  end
end

--- Whether cmdline_* functions have been monkey patched.
---@type boolean
local wrapped = false
---@type fun(...: any): any
local orig_cmdline_hide = function(...) end
---@type fun(...: any): any
local orig_cmdline_show = function(...) end

--- Shows styled cmdline if requested and manage ui2/tiny state.
---@param content any
---@param pos integer
---@param firstc string
---@param ... any
---@return any
local function tiny_cmdline_show(content, pos, firstc, ...)
  if not is_styled() then
    -- Before orig_cmdline_show, so ui2 sizes the window at its own width; also covers a native
    -- cmdline nested in a styled one, which gets no cmdline_hide in between.
    restore()
    return orig_cmdline_show(content, pos, firstc, ...)
  end

  -- replace_prompt: keep the type character (ui2 only highlights a line starting with ":" as
  -- Vimscript), pad it with spaces to the symbol's display width (at least one), and draw the
  -- symbol over them; ui2 measures the prompt itself, so the cursor stays right for any width.
  local symbol, symbol_hl
  if #firstc == 1 then
    symbol, symbol_hl = compute_symbol()
  end
  local prompt = firstc
  if symbol then
    prompt = firstc .. (" "):rep(math.max(1, vim.fn.strdisplaywidth(symbol) - 1))
  end

  -- reposition() snapshots after orig_cmdline_show, so it sees ui2's update to this event (e.g.,
  -- border).
  local r = orig_cmdline_show(content, pos, prompt, ...)
  -- orig_cmdline_show can open ui2's dialog (e.g. expanded message before a prompt)
  if not is_styled() then
    restore()
    if symbol then
      -- restore() cleared the symbol; redraw with the plain type character so the padded prompt
      -- doesn't stay in the native cmdline.
      r = orig_cmdline_show(content, pos, firstc, ...)
    end
    return r
  end
  -- search types need cmdheight=1 for stable IncSearch rendering
  local t = vim.fn.getcmdtype()
  if ui2_bumps_cmdheight and t ~= "/" and t ~= "?" then
    set_cmdheight_0()
  end
  reposition()
  set_symbol(symbol, symbol_hl)
  return r
end

--- Restores ui2 state if needed and runs the ui2 cmdline_hide.
---@param ... any
---@return any
local function tiny_cmdline_hide(...)
  local cmdline = require("vim._core.ui2.cmdline")
  local r = orig_cmdline_hide(...)
  -- ui2 keeps the window (and its level) for nested cmdlines and blocks; restoring then
  -- would flash it at the bottom, and the next cmdline_show repositions anyway
  if cmdline.level == 0 then
    restore()
    -- defer so ui2's OptionSet doesn't re-bump cmdheight after leaving search/native types;
    -- only at level 0, as an outer search may still need cmdheight=1
    if ui2_bumps_cmdheight then
      vim.schedule(set_cmdheight_0)
    end
  end
  return r
end

local function wrap_cmdline_fns()
  if wrapped then
    return
  end
  local ok, cmdline = pcall(require, "vim._core.ui2.cmdline")
  if not ok then
    return
  end

  orig_cmdline_show = cmdline.cmdline_show
  orig_cmdline_hide = cmdline.cmdline_hide

  cmdline.cmdline_show = tiny_cmdline_show
  cmdline.cmdline_hide = tiny_cmdline_hide

  -- ui2 re-places the dialog whenever its content changes; put it back above the cmdline
  local msgs_ok, msgs = pcall(require, "vim._core.ui2.messages")
  if msgs_ok and type(msgs.set_pos) == "function" then
    local orig = msgs.set_pos
    orig_set_pos = orig
    msgs.set_pos = function(tgt, ...)
      local r = orig(tgt, ...)
      if (tgt == nil or tgt == "dialog") and cmd_win_saved then
        place_dialog()
      end
      return r
    end
  end
  wrapped = true
end

local function wrap_and_reposition()
  wrap_cmdline_fns()
  reposition()
end

---@param opts? TinyCmdlineOpts
function M.setup(opts)
  if M._initialized then
    return
  end
  M._initialized = true

  if vim.fn.has("nvim-0.12") == 0 then
    vim.notify("tiny-cmdline.nvim requires Neovim >= 0.12", vim.log.levels.WARN)
    return
  end

  vim.api.nvim_set_hl(0, "TinyCmdlineNormal", { link = "MsgArea", default = true })
  vim.api.nvim_set_hl(0, "TinyCmdlineBorder", { link = "FloatBorder", default = true })
  vim.api.nvim_set_hl(0, "TinyCmdlineTitle", { link = "FloatTitle", default = true })
  vim.api.nvim_set_hl(0, "TinyCmdlineSymbol", { link = "TinyCmdlineTitle", default = true })

  original_ui_cmdline_pos = vim.g.ui_cmdline_pos
  cmd_win_saved = nil
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
  if M.config.border == nil then
    local wb = vim.o.winborder
    M.config.border = wb ~= "" and wb or "rounded"
  end

  local group = vim.api.nvim_create_augroup("tiny-cmdline", { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "cmd",
    callback = function()
      vim.schedule(wrap_and_reposition)
    end,
  })

  vim.api.nvim_create_autocmd({ "VimResized", "TabEnter" }, {
    group = group,
    callback = function()
      vim.schedule(function()
        reposition()
        if M.config.on_reposition then
          M.config.on_reposition()
        end
      end)
    end,
  })

  -- from nvim 0.13 the wildmenu popup follows the moved cmd window by itself
  if vim.fn.has("nvim-0.13") == 0 then
    vim.api.nvim_create_autocmd("User", {
      group = group,
      pattern = "TinyCmdlineMoved",
      callback = function()
        vim.schedule(fix_pum)
      end,
    })
  end

  vim.schedule(wrap_and_reposition)
end

return M
