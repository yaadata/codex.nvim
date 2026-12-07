local function feed_terminal_keys(keys)
  local encoded = vim.api.nvim_replace_termcodes(keys, true, false, true)
  vim.api.nvim_feedkeys(encoded, "n", false)
end

return {
  toggle = function()
    ---@type harness.Api
    local harness = require("harness")
    harness.session.toggle()
  end,

  clear_input = function()
    ---@type harness.Api
    local harness = require("harness")
    harness.input.clear()
  end,

  unfocus = function()
    ---@type harness.Api
    local harness = require("harness")
    harness.session.unfocus()
  end,

  teardown = function(is_owner_selected)
    vim.schedule(function()
      if is_owner_selected and not is_owner_selected() then
        return
      end
      ---@type harness.Api
      local harness = require("harness")
      harness.session.teardown()
    end)
  end,

  nav_left = function()
    feed_terminal_keys("<C-\\><C-n><C-w>h")
  end,

  nav_down = function()
    feed_terminal_keys("<C-\\><C-n><C-w>j")
  end,

  nav_up = function()
    feed_terminal_keys("<C-\\><C-n><C-w>k")
  end,

  nav_right = function()
    feed_terminal_keys("<C-\\><C-n><C-w>l")
  end,
}
