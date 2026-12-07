local M = {}
local _DEFAULT_DELAY = 250
local _START_DELAY = 1050

--- one_off runs a one_off function with the agent terminal
--- harness in focus
---@param fn fun(): nil
---@return nil
function M.one_off(fn)
  if type(fn) ~= "function" then
    vim.notify("one_off command input `fn` must be a function", vim.log.levels.ERROR)
    return
  end
  ---@type harness.Api
  local harness = require("harness")
  local async = require("harness.internal.async")
  local is_running = harness.session.is_running()
  local is_focused = harness.session.is_focused()
  local should_unfocus = (not is_running) or not is_focused
  local restored = false

  local function restore_focus()
    if restored or not should_unfocus then
      return
    end
    restored = true
    harness.session.unfocus()
  end

  local initial_delay
  if not is_running then
    harness.session.open(true)
    initial_delay = _START_DELAY
  else
    initial_delay = is_focused and 0 or _DEFAULT_DELAY
    if not is_focused then
      harness.session.focus()
    end
  end

  local task = async.run(function()
    async.sleep(initial_delay)
    local ok, err = pcall(fn)
    if not ok then
      vim.notify("one_off command failed: " .. tostring(err), vim.log.levels.ERROR)
      restore_focus()
      return
    end
    async.sleep(_DEFAULT_DELAY)
    restore_focus()
  end)

  if type(task.detach) == "function" then
    task:detach()
  end

  task:on_complete(function()
    if not restored and should_unfocus then
      vim.schedule(restore_focus)
    end
  end)
end

return M
