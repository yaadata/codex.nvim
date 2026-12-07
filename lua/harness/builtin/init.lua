local M = {}

--- Keymaps provides actions that can be executed within the agent harness
--- terminal buffer. Actions include
---   - Toggle
---   - Clear Input
---   - Teardown (quit)
---   - Buffer navigation keys
M.keymaps = require("harness.builtin.keymaps")

--- Sends a slash command to the agent harness. The behavior of this
--- function follows these steps:
---   - Saves in-progress inputs to the agent harness to a vim register
---   - Clears the input in the agent harness
---   - Sends the slash command
---
---```lua
---local builtin = require("harness.builtin")
---local err = builtin.execute_slash_command({
---                        command = "status",
---                     })
---if err == nil then
---   vim.notify("failed to execute slash command (error=" .. err .. ")")
---end
---```
---The above would submit the following input to the agent harness `/status`
---
---Its possible to add additional arguments to the slash command. In the example
---below we use a skill named "code-review" for illustrative purposes.
---
---
---```lua
---local builtin = require("harness.builtin")
---local err = builtin.execute_slash_command({
---                        command = "codex-review",
---                        args = "critical issues"
---                     })
---if err == nil then
---   vim.notify("failed to execute slash command (error=" .. err .. ")")
---end
---```
---The above would submit the following input to the agent harness
---
---```
---/code-review critical issues
---```
---
---@param opts harness.ExecuteSlashCommandOpts
---@return harness.Error err
M.execute_slash_command = function(opts)
  return require("harness.builtin.slash_command").execute(opts)
end

--- Formats an agent skill to the specification of the agent harness
--- Most agent harness use `/{skill_name}` for invoking {skill_name}.
---
--- For codex cli:
--- ```lua
---local builtin = require("harness.builtin")
---local enum = require("harness.enums.skill_style")
---local skill = builtin.format_skill({
---                 name = "review",
---              }, enum.SLASH)
--- ```
---
---
--- now skill = `$skill`
---
--- This can be passed into prompt_builder to be sent to the agent harness.
---
--- ```lua
--- local harness = require("harness")
--- harness.prompt_builder.add(skill)
--- harness.prompt_builder.send()
--- ```
---@param opts harness.AgentSkillOptions
---@param style? harness.AgentSkillStyle
---@return harness.Error error
M.format_skill = function(opts, style)
  return require("harness.builtin.skill").format(opts, style)
end

--- Sends the following to the agent terminal buffer.
---
--- `/mention path/to/file.extension`
---
--- if path is empty, the method fallbacks to `vim.fn.expand("%:p")`
---
--- This functionality is mainly exclusive to the openai codex harness
--- https://learn.chatgpt.com/docs/developer-commands?surface=cli#cli-highlight-files-with-mention
---@param path string?
---@return harness.Error err
M.mention_file = function(path)
  return require("harness.builtin.mention").file(path)
end

--- Sends the following to the agent terminal buffer.
---
--- `/mention path/to/directory`
---
--- if path is empty, the method fallbacks to `vim.fn.expand("%:p:h")`
---
--- This functionality is mainly exclusive to the openai codex harness
--- https://learn.chatgpt.com/docs/developer-commands?surface=cli#cli-highlight-files-with-mention
---@param path string?
---@return harness.Error err
M.mention_directory = function(path)
  return require("harness.builtin.mention").directory(path)
end

--- Resume the agent harness. Defaults to the configured launch.cmd (or claude).
---
--- ```
--- local builtin = require('harness.builtin')
--- local err = builtin.resume()
--- ```
---
--- Specify an agent harness with CLAUDE or PI.
---
--- ```
--- local enum = require('harness.enums.harness')
--- local builtin = require('harness.builtin')
--- local err = builtin.resume({
---   harness = enum.CLAUDE,
--- })
--- ````
---
--- if you want to resume the last session:
---
---
--- ```
--- local enum = require('harness.enums.harness')
--- local builtin = require('harness.builtin')
--- local err = builtin.resume({
---    last = true,
--- })
--- ````
---@param opts? harness.ResumeOpts
---@return harness.Error err
M.resume = function(opts)
  return require("harness.builtin.resume").resume(opts)
end

--- one_off runs a one_off function with the agent terminal harness in focus
--- Example: sending a feedkey
---
--- ```lua
--- local op = function()
---   require('harness').input.feedkey '<A-m>'
--- end
--- require('harness.builtin').one_off(op)
--- ```
---
--- is equivalent to
--- (1) Focusing on a terminal session if its not open or opening with focus if its not running
--- (2) Executing the feedkey
--- (3) Unfocusing on the terminal session if prior to the execution the terminal agent session
---     was not in focus.
---
---
---@param fn fun(): nil
---@return nil
M.one_off = function(fn)
  return require("harness.builtin.utility").one_off(fn)
end

return M
