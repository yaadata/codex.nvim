local enum = require("harness.enums.harness")
local config_mod = require("harness.config")
local M = {}

local supports_non_last_resume = {
  [enum.CLAUDE] = true,
  [enum.CODEX] = true,
  [enum.PI] = true,
}

local resume_args = {
  [enum.ANTIGRAVITY] = function(_)
    return { "--continue" }
  end,
  [enum.CODEX] = function(o)
    return o.last and { "resume", "--last" } or { "resume" }
  end,
  [enum.CLAUDE] = function(o)
    return { o.last and "--continue" or "--resume" }
  end,
  [enum.PI] = function(o)
    return { o.last and "--continue" or "--resume" }
  end,
  [enum.OPENCODE] = function(_)
    return { "--continue" }
  end,
}

---@param plugin harness.Api
---@param opts harness.ResumeOpts
---@return string?
local function detect_harness(plugin, opts)
  if opts.harness then
    return resume_args[opts.harness] and opts.harness or enum.CLAUDE
  end

  local config = plugin.profiles.get_active()
  local raw_cmd = config and config.launch and config.launch.cmd
  local cmd = config_mod.split_command(raw_cmd)
  if type(cmd) ~= "string" or cmd == "" then
    return enum.CLAUDE
  end
  local base = vim.fn.fnamemodify(cmd, ":t:r")
  return resume_args[base] and base or enum.CLAUDE
end

---Resumes context in-process when possible, otherwise launches the configured harness resume command.
---@param opts? harness.ResumeOpts
---@return harness.Error err
function M.resume(opts)
  ---@type harness.Api
  local plugin = require("harness")
  opts = opts or {}

  local detected = detect_harness(plugin, opts)
  if plugin.session.is_running() or (not opts.last and not supports_non_last_resume[detected]) then
    return require("harness.builtin.slash_command").execute({
      command = "resume",
    })
  end

  local build = resume_args[detected]
  return plugin.session.open(true, build(opts))
end
return M
