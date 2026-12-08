vim.o.cmdheight = 0 -- Now you don't have to do it manually
vim.api.nvim_create_autocmd("UIEnter", {
  once = true,
  callback = function()
    local ok, m = pcall(require, "tiny-cmdline")
    if not ok or m._initialized then
      return
    end
    m.setup() -- moved `vim.g.tiny_cmdline` logic to `M.setup()`
  end,
})
