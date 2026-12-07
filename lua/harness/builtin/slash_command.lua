local M = {}

local terminal_io = require("harness.internal.runtime.terminal_io")
---@type harness.AsyncTask|nil
local active_task = nil

---@param command_opts harness.ExecuteSlashCommandOpts
---@return string? command_text
---@return harness.Error err
local function normalize_command(command_opts)
  if type(command_opts) ~= "table" then
    return nil, "execute_slash_command requires an opts table"
  end

  if type(command_opts.command) ~= "string" then
    return nil, "execute_slash_command requires opts.command"
  end

  local command_name = vim.trim(command_opts.command:gsub("^/+", ""))
  if command_name == "" then
    return nil, "execute_slash_command requires a non-empty opts.command"
  end

  local args = command_opts.args
  if args == nil then
    return command_name, nil
  end

  if type(args) ~= "string" then
    return nil, "execute_slash_command expects opts.args to be a string"
  end

  local trimmed_args = vim.trim(args)
  if trimmed_args == "" then
    return command_name, nil
  end

  return command_name .. " " .. trimmed_args, nil
end

---@param opts harness.ExecuteSlashCommandOpts
---@return harness.Error err
function M.execute(opts)
  local command, normalize_err = normalize_command(opts)
  if normalize_err ~= nil then
    return normalize_err
  end
  if active_task ~= nil then
    return "a slash command is already in progress"
  end
  ---@type harness.Api
  local harness = require("harness")
  local current_input
  if harness.session.is_running() then
    local capture_ok
    capture_ok, current_input = harness.input.get()
    if not capture_ok then
      return "failed to capture current input"
    end
  end
  current_input = current_input or ""
  if current_input ~= "" then
    vim.fn.setreg("e", current_input)
  end
  ---@return harness.Error
  local function fallback(cause)
    -- fallback
    return "failed to construct command. input saved to vim register. error=" .. cause
  end

  local current_buffer = harness.prompt_builder.peak()
  harness.prompt_builder.clear()

  local added, add_err = harness.prompt_builder.add("/" .. command)
  if not added then
    return fallback(add_err)
  end
  ---@type integer
  local delay = terminal_io.get_submit_input_delay_ms()
  local command_fragment = "/" .. command
  local restored = false
  ---@type harness.AsyncTask|nil
  local task = nil

  ---@param remove_command boolean
  local function restore_buffer(remove_command)
    if restored then
      return
    end
    restored = true
    if remove_command then
      local pending = harness.prompt_builder.peak()
      local remainder = {}
      local start_idx = pending[1] == command_fragment and 2 or 1
      for i = start_idx, #pending do
        remainder[#remainder + 1] = pending[i]
      end
      harness.prompt_builder.clear()
      harness.prompt_builder.join(current_buffer)
      if #remainder > 0 then
        harness.prompt_builder.join(remainder)
      end
      return
    end
    harness.prompt_builder.join(current_buffer)
  end

  local async = require("harness.internal.async")
  task = async.run(function()
    async.sleep(delay)
    if current_input ~= "" then
      local clear_ok, clear_err = harness.input.clear()
      if not clear_ok then
        restore_buffer(false)
        vim.notify(fallback(clear_err), vim.log.levels.ERROR)
        return
      end
    end

    async.sleep(delay)
    local sent, send_err = harness.prompt_builder.submit()
    if not sent then
      restore_buffer(false)
      vim.notify(fallback(send_err), vim.log.levels.ERROR)
      return
    end
    restore_buffer(false)
  end)
  if type(task.detach) == "function" then
    task:detach()
  end
  active_task = task

  task:on_complete(function(task_err)
    if active_task == task then
      active_task = nil
    end
    if not restored then
      restore_buffer(true)
    end
    if task_err ~= nil then
      vim.schedule(function()
        vim.notify(fallback(tostring(task_err)), vim.log.levels.ERROR)
      end)
    end
  end)

  return add_err
end
return M
