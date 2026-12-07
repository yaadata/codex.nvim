if vim.fn.has("nvim-0.12.0") ~= 1 then
  vim.notify("harness.nvim requires Neovim >= 0.12.0", vim.log.levels.ERROR)
  return
end

if vim.g.loaded_harness then
  return
end
vim.g.loaded_harness = true
