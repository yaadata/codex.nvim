--- Internal async shim: prefers Neovim 0.13+ `vim.async`, falls back to vendored `async.nvim`.
local ok, native = pcall(function()
  local mod = vim.async
  if
    type(mod) == "table"
    and type(mod.run) == "function"
    and type(mod.sleep) == "function"
    and type(mod.await) == "function"
    and type(mod.pawait) == "function"
  then
    return mod
  end
  return nil
end)
if ok and native ~= nil then
  ---@type harness.Async
  return native
end

---@type harness.Async
return require("harness._vendor.async")
