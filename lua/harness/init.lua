local terminal_io = require("harness.internal.runtime.terminal_io")
local outcome = require("harness.enums.outcome")
local capture_input_prompt = require("harness.enums.input_prompt")
local prompt_buffer_mod = require("harness.internal.runtime.prompt_buffer")
local session_lifecycle = require("harness.internal.state.session_lifecycle")
local send_dispatch_mod = require("harness.internal.runtime.send_dispatch")
local agent_skill_mod = require("harness.internal.context.agent_skill")
local wrapper_command_mod = require("harness.internal.context.wrapper_command")
local prompt_ops = require("harness.internal.context.prompt_ops")
local terminal_restore = require("harness.internal.runtime.terminal_restore")
local hooks = require("harness.hooks")
local Profile = require("harness.internal.state.profile")
local config_mod = require("harness.config")
local config_validation = require("harness.internal.config.validation")
local profile_config = require("harness.internal.config.profiles")
local AUGROUP_NAMES = { "harness_focus_tracking", "harness_session_restore" }

local default_deps = {
  async = require("harness.internal.async"),
  logger = require("harness.logger"),
  providers = require("harness.internal.providers"),
  session_store = require("harness.internal.state.session_store"),
  send_queue = require("harness.internal.runtime.send_queue"),
  nvim_visual = require("harness.internal.nvim.visual"),
  formatter = require("harness.internal.context.formatter"),
  selection = require("harness.internal.context.selection"),
  selection_add = require("harness.internal.context.selection_add"),
  path = require("harness.internal.context.path"),
  vim = vim,
}

local state = {
  ---@type harness.ProfileConfig|nil
  config = nil,
  ---@type table<string, harness.Profile>|nil
  profiles = nil,
  ---@type harness.Profile|nil
  profile = nil,
  activation = 0,
  initialized = false,
  deps = nil,
  ---@type harness.AgentSkill|nil
  agent_skill = nil,
  prompt_buffer = nil,
  ---@type harness.SendQueue|nil
  send_queue = nil,
  ---@type harness.SendDispatch|nil
  send_dispatch = nil,
  ---@type harness.SelectionAdd|nil
  selection_add = nil,
  wrapper_command = nil,
  focus_state = {
    previous = nil,
    last_non_harness = nil,
  },
}

---Aborts when setup has not been called yet.
---@return nil
function state:ensure_ready()
  if not self.initialized then
    error("harness.nvim: call require('harness').setup() first")
  end
end

---Returns runtime dependencies, preferring injected deps from setup.
---@return table
local function get_deps()
  return state.deps or default_deps
end

---@type harness.Profiles
local profiles
---@type harness.Profiles
local runtime_profiles

---Resolve a caller-supplied profile, defaulting to the active one.
---@param profile? harness.ProfileConfig
---@return harness.ProfileConfig|nil
local function resolve_profile(profile)
  if not state.config then
    return nil
  end
  if type(profile) == "table" then
    return profile
  end
  return profiles.get_active()
end

---@type harness.SessionCommands
local session

---@param expected_activation integer
---@param config harness.ProfileConfig|nil
---@return nil
local function schedule_auto_start(expected_activation, config)
  if not config or not config.auto_start then
    return
  end

  local deps = get_deps()
  deps.vim.schedule(function()
    if not state.initialized or not state.config or state.activation ~= expected_activation then
      return
    end
    if session_lifecycle.is_running(get_deps(), state.config) then
      return
    end
    session.open(false)
  end)
end

---@param retry_interval_ms integer
---@return nil
local function reset_and_replace_send_queue(retry_interval_ms)
  local deps = get_deps()
  if state.send_queue then
    if type(state.send_queue.pending_count) == "function" then
      local discarded = state.send_queue:pending_count()
      if discarded > 0 then
        deps.logger.warn("discarded %d pending send(s) on profile switch", discarded)
      end
    end
    state.send_queue:reset()
  end

  state.send_queue = deps.send_queue.new({
    async = deps.async,
    retry_interval_ms = retry_interval_ms,
    process = function(item)
      return state.send_dispatch.process_pending_send_item(item)
    end,
  })
end

---@param old_profile harness.Profile|nil
---@param new_profile harness.Profile
---@return boolean ok
---@return string|nil err
local function switch_keymaps(old_profile, new_profile)
  if old_profile == new_profile then
    return true, nil
  end
  local rollback = old_profile and old_profile:stop_keymaps()
  local ok, err = new_profile:start_keymaps()
  if not ok and rollback then
    rollback()
  end
  return ok, err
end

local function activate_profile(profile, config)
  local ok, err = switch_keymaps(state.profile, profile)
  if not ok then
    return false, err
  end
  state.activation = state.activation + 1
  state.profile = profile
  state.config = config
  reset_and_replace_send_queue(config.terminal.startup.retry_interval_ms)
  return true
end

local function restore_profiles()
  local deps = get_deps()
  if deps.session_store.get_active(state.config.profile_identifier) then
    local ok, running = pcall(session_lifecycle.is_running, deps, state.config)
    if ok and running then
      return true
    end
  end

  local names = {}
  for name in pairs(state.profiles) do
    if name ~= "default" then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  names[#names + 1] = "default"
  for _, name in ipairs(names) do
    local profile = state.profiles[name]
    local config = profile == state.profile and state.config or profile:resolve()
    local _, matched = session_lifecycle.restore_session_if_needed(deps, config, function()
      if profile ~= state.profile then
        local activated, err = activate_profile(profile, config)
        if not activated then
          deps.logger.error("failed to activate restored profile %s: %s", name, err)
        end
      end
    end)
    if matched then
      return true
    end
  end
  return false
end

---Schedule recovery after Neovim has recreated any saved terminal buffers.
---@param startup? boolean Allow auto-start only during setup, after recovery.
local function schedule_restore_attempt(startup)
  if not state.initialized or not state.config then
    return
  end

  local expected_activation = state.activation
  get_deps().vim.schedule(function()
    if not state.initialized or not state.config or state.activation ~= expected_activation then
      return
    end
    if
      not restore_profiles()
      and startup
      and state.activation == expected_activation
      and state.config.auto_start
    then
      session.open(false)
    end
  end)
end

---Initializes harness.nvim state, queue, and lifecycle hooks.
---@param opts? harness.SetupOpts|table
---@return nil
local function setup(opts)
  config_validation.validate_setup_type(opts)
  opts = opts or {}

  local deps = {}
  for key, value in pairs(default_deps) do
    deps[key] = value
  end
  for key, value in pairs(opts._deps or {}) do
    deps[key] = value
  end

  local config_opts = deps.vim.deepcopy(opts)
  config_opts._deps = nil

  local profile_opts, base = config_mod.prepare_setup(config_opts)
  local resolved = profile_config.resolve_profiles(profile_opts, base)
  local next_profiles = {}
  for name, entry in pairs(resolved) do
    next_profiles[name] = Profile.new(name, entry.config, entry.keymaps)
  end
  local next_profile = next_profiles.default
  local next_config = next_profile:resolve()

  local prev_profile = state.profile
  local ok_maps, map_err = switch_keymaps(prev_profile, next_profile)
  if not ok_maps then
    error(map_err or "harness: failed to install default profile global keymaps")
  end

  if state.initialized then
    if state.send_queue then
      state.send_queue:reset()
    end
    if state.prompt_buffer then
      state.prompt_buffer:reset()
    end
    session_lifecycle.close_all_sessions(state.deps or deps)
  end

  state.focus_state.previous = nil
  state.focus_state.last_non_harness = nil
  deps.focus_state = state.focus_state
  state.deps = deps

  state.activation = state.activation + 1
  state.profiles = next_profiles
  state.profile = next_profile
  state.config = next_config

  state.send_dispatch = send_dispatch_mod.create({
    get_deps = get_deps,
    profiles = runtime_profiles,
    get_activation = function()
      return state.activation
    end,
    get_send_queue = function()
      return state.send_queue
    end,
    open_session = function(args, focus)
      session_lifecycle.open_session(get_deps(), state.config, args, focus)
    end,
  })

  state.prompt_buffer = prompt_buffer_mod.new()
  state.selection_add = deps.selection_add.create({
    get_deps = get_deps,
    get_prompt_buffer = function()
      return state.prompt_buffer
    end,
  })
  state.send_queue = deps.send_queue.new({
    async = deps.async,
    retry_interval_ms = state.config.terminal.startup.retry_interval_ms,
    process = function(item)
      return state.send_dispatch.process_pending_send_item(item)
    end,
  })

  state.agent_skill = agent_skill_mod.create({
    dispatch_send = function(text)
      return state.send_dispatch.dispatch_send(text)
    end,
  })

  state.wrapper_command = wrapper_command_mod.create({
    get_deps = get_deps,
    profiles = runtime_profiles,
    dispatch_send = function(text, send_opts)
      return state.send_dispatch.dispatch_send(text, send_opts)
    end,
  })

  deps.logger.set_level(state.config.log.level)
  if type(deps.logger.set_verbose) == "function" then
    deps.logger.set_verbose(state.config.log.verbose)
  end

  local focus_tracking_group = deps.vim.api.nvim_create_augroup("harness_focus_tracking", {
    clear = true,
  })
  deps.vim.api.nvim_create_autocmd({ "WinEnter", "BufEnter" }, {
    group = focus_tracking_group,
    callback = function()
      session_lifecycle.record_non_harness_focus(get_deps(), state.config)
    end,
  })

  local setup_activation = state.activation
  deps.vim.api.nvim_create_autocmd({ "VimEnter", "SessionLoadPost" }, {
    group = deps.vim.api.nvim_create_augroup("harness_session_restore", { clear = true }),
    callback = function(event)
      if event and event.event == "VimEnter" and state.activation ~= setup_activation then
        return
      end
      schedule_restore_attempt()
    end,
  })

  state.initialized = true
  deps.logger.debug("harness.nvim initialized")
  hooks.dispatch(deps, state.config, "on_setup", {
    event = "on_setup",
    profile_identifier = state.config.profile_identifier,
    profile_name = state.config.profile_name,
    config = state.config,
  })
  if
    state.activation == setup_activation
    and not restore_profiles()
    and state.config.auto_start
  then
    schedule_restore_attempt(true)
  end
end

---Selects a configured launch profile with optional per-activation launch overrides.
---@param name string
---@param launch_overrides? harness.ProfileLaunch
---@return boolean ok
---@return string|nil err
local function set_active(name, launch_overrides)
  state:ensure_ready()

  if type(name) ~= "string" or name == "" then
    return false, "harness: profile name must be a non-empty string"
  end

  local next_profile = state.profiles and state.profiles[name]
  if not next_profile then
    return false, string.format("harness: unknown profile %q", name)
  end

  local next_config, err = next_profile:resolve(launch_overrides)
  if not next_config then
    return false, err
  end

  local ok_maps, map_err = activate_profile(next_profile, next_config)
  if not ok_maps then
    return false, map_err
  end

  local activation = state.activation
  local restored, matched = session_lifecycle.restore_session_if_needed(get_deps(), next_config)
  if not restored and not matched then
    schedule_auto_start(activation, next_config)
  end
  return true, nil
end

---Deactivate harness.nvim before lazy.nvim unloads its Lua modules.
---@return nil
local function deactivate()
  local deps = state.deps

  state.initialized = false
  state.activation = state.activation + 1

  if state.profile then
    state.profile:stop_keymaps()
  end

  if state.send_queue then
    state.send_queue:reset()
  end

  if state.prompt_buffer then
    state.prompt_buffer:reset()
  end

  if deps then
    session_lifecycle.close_all_sessions(deps)

    local api = deps.vim.api
    for _, name in ipairs(AUGROUP_NAMES) do
      pcall(api.nvim_del_augroup_by_name, name)
    end
  end

  state.config = nil
  state.profiles = nil
  state.profile = nil
  state.deps = nil
  state.send_queue = nil
  state.send_dispatch = nil
  state.agent_skill = nil
  state.wrapper_command = nil
  state.focus_state.previous = nil
  state.focus_state.last_non_harness = nil
end

---@param on_sent? fun(session?: harness.SessionState)
---@return harness.Outcome ok True when payload is sent immediately or queued
---@return harness.Error err
local function deliver_prompt(on_sent)
  state:ensure_ready()
  if state.prompt_buffer:is_empty() then
    return outcome.FAILURE, "no queued message"
  end
  local text = state.prompt_buffer:take()
  text = terminal_io.encode_bracketed_paste(text)
  return state.send_dispatch.dispatch_send(text, {
    open_focus = false,
    post_focus = true,
    on_sent = on_sent,
  })
end

---@type harness.PromptBuilder
local prompt_builder = {
  ---Adds to a message buffer to be sent to the harness agent.
  ---To send the buffer, use [send] or [submit] lua commands
  ---@param text string
  add = function(text)
    state:ensure_ready()
    state.prompt_buffer:add(text)
    return outcome.SUCCESS
  end,

  ---Formats current buffer or explicit path reference and adds it a buffer to be sent by either .
  ---@param opts? harness.AddFileOpts File override via `opts.bufnr` or explicit `opts.path`; set `opts.focus=false` to keep editor focus.
  ---@return harness.Outcome ok
  ---@return string|nil err
  add_file = function(opts)
    state:ensure_ready()
    opts = opts or {}
    local deps = get_deps()
    local filepath, err = deps.selection.get_current_buffer_filepath(deps.vim, {
      bufnr = opts.bufnr,
      path = opts.path,
    })
    if not filepath then
      state.selection_add.log_collection_failure("buffer", err)
      return false, err
    end

    local payload = deps.formatter.format_buffer_ref(filepath)
    state.prompt_buffer:add(payload)
    return true, nil
  end,

  ---Formats visual selection and buffers the text to be sent by either
  --- [send] or [submit] apis.
  ---@param opts? harness.SelectionOpts Selection range override; falls back to visual marks when omitted.
  ---@return harness.Outcome ok True when selection payload is buffered.
  ---@return harness.Error err
  add_selection = function(opts)
    state:ensure_ready()
    return state.selection_add.buffer(opts)
  end,

  clear = function()
    state:ensure_ready()
    state.prompt_buffer:reset()
    return outcome.SUCCESS
  end,

  ---@return harness.PromptBufferArray
  peak = function()
    state:ensure_ready()
    return state.prompt_buffer:peak()
  end,

  ---Sends the built up message in the send buffer. This message is built from prompt_builder.add.
  ---@return harness.Outcome ok True when payload is sent immediately or queued.
  ---@return harness.Error err
  --TODO: On send failure, we should restore the prompt builder to its pre-send state
  send = function()
    return deliver_prompt()
  end,

  ---Sends Enter to submit the current prompt buffer.
  ---@return harness.Outcome ok
  ---@return harness.Error err
  submit = function()
    state:ensure_ready()
    local function press_enter(is_submit_still_valid)
      return prompt_ops.submit_with_enter_key(
        get_deps,
        runtime_profiles,
        "submit_prompt",
        is_submit_still_valid
      )
    end
    if state.prompt_buffer:is_empty() then
      return press_enter()
    end
    local deps = get_deps()
    local delay = terminal_io.get_submit_input_delay_ms()
    return deliver_prompt(function(sent_session)
      local expected_activation = state.activation
      local function is_submit_still_valid()
        if not state.initialized or not state.config or state.activation ~= expected_activation then
          return false
        end
        local current_session = deps.session_store.get_active(state.config.profile_identifier)
        return current_session ~= nil and current_session.alive and current_session == sent_session
      end
      deps.async.run(function()
        deps.async.sleep(delay)
        if not is_submit_still_valid() then
          return
        end
        local call_ok, enter_ok, enter_err = pcall(press_enter, is_submit_still_valid)
        if not call_ok then
          deps.logger.error("failed to submit prompt: %s", tostring(enter_ok))
        elseif not enter_ok then
          deps.logger.error("failed to submit prompt: %s", enter_err or "unknown error")
        end
      end)
    end)
  end,

  ---Combines the prompt builder buffer with the input
  ---@param current_buffer harness.PromptBufferArray
  ---@return nil
  join = function(current_buffer)
    state:ensure_ready()
    state.prompt_buffer:join(current_buffer)
  end,
}

session = {
  ---Opens harness terminal, optionally focused (defaults to true).
  ---@param focus? boolean
  ---@param args? string[] Overrides configured launch arguments
  ---@return nil
  open = function(focus, args)
    state:ensure_ready()
    if focus == nil then
      focus = true
    end
    session_lifecycle.open_session(get_deps(), state.config, args, focus)
  end,

  ---Closes the active terminal session and resets the send queue.
  ---@return nil
  teardown = function()
    if not state.config then
      return
    end
    session_lifecycle.close_session(get_deps(), state.config, state.send_queue)
  end,

  ---Closes all tracked sessions without changing the selected profile.
  teardown_all = function()
    if not state.initialized then
      return
    end
    state.activation = state.activation + 1
    if state.send_queue then
      state.send_queue:reset()
    end
    session_lifecycle.close_all_sessions(get_deps())
  end,

  ---Toggles terminal visibility for active session or opens a new one.
  ---@return nil
  toggle = function()
    state:ensure_ready()
    session_lifecycle.toggle_session(get_deps(), state.config)
  end,

  ---Focuses active session; opens one if none is running.
  ---@return nil
  focus = function()
    state:ensure_ready()
    if not session_lifecycle.focus_session(get_deps(), state.config) then
      session.open(true)
    end
  end,

  ---Returns focus to the remembered non-harness editor location.
  ---@return boolean ok
  ---@return string|nil err
  unfocus = function()
    state:ensure_ready()
    return session_lifecycle.unfocus_session(get_deps(), state.config)
  end,

  ---Returns whether an active harness session is currently alive.
  ---@return boolean
  is_running = function()
    if not state.config then
      return false
    end
    local deps = get_deps()
    return session_lifecycle.is_running(deps, state.config)
  end,

  ---Returns whether the current editor focus is on the active harness session.
  ---@return boolean
  is_focused = function()
    state:ensure_ready()
    return session_lifecycle.is_session_focused(get_deps(), state.config)
  end,

  ---Returns whether the agent terminal is displayed on the current tabpage.
  ---A displayed terminal whose process already exited is still visible; use
  ---`is_running` for liveness.
  ---@param profile? harness.ProfileConfig Defaults to the active profile.
  ---@return boolean
  is_visible = function(profile)
    local active = resolve_profile(profile)
    return active ~= nil and terminal_restore.is_visible(active)
  end,

  ---Restores the visible agent terminal to its configured size.
  ---Splits use `native.vsplit`/`native.hsplit` `size_pct`; floats are restored
  ---only for the `native` provider, which re-centers on `native.float`.
  ---@param profile? harness.ProfileConfig Defaults to the active profile.
  ---@return nil
  restore = function(profile)
    local active = resolve_profile(profile)
    if active then
      terminal_restore.restore(get_deps(), active)
    end
  end,
}

---@type harness.Input
local input = {
  ---Sends Ctrl-C to clear the current terminal input.
  ---@return harness.Outcome ok
  ---@return harness.Error err
  clear = function()
    state:ensure_ready()
    local deps = get_deps()
    local active_session, provider =
      session_lifecycle.get_or_restore_active_session_and_provider(deps, state.config)

    if not session_lifecycle.session_is_alive(active_session, provider) then
      return false, "no active harness session"
    end

    local clear_sequence = terminal_io.encode_termcode(deps, "<C-c>")
    return provider.send(active_session.handle, clear_sequence)
  end,

  ---Copies the current terminal input to the unnamed register.
  ---@return harness.Outcome ok
  ---@return harness.Error err
  copy = function()
    state:ensure_ready()
    return prompt_ops.copy_prompt_input(get_deps, runtime_profiles)
  end,

  ---Get the current terminal input
  ---@return harness.Outcome ok
  ---@return string? input
  get = function()
    state:ensure_ready()
    local captured_input, result, _ =
      prompt_ops.capture_active_prompt_input(get_deps, runtime_profiles)
    if result == capture_input_prompt.CAPTURED or result == capture_input_prompt.NO_INPUT then
      return outcome.SUCCESS, captured_input
    end
    return outcome.FAILURE
  end,

  ---Send keystrokes directly to the terminal buffer
  ---Example:
  ---
  ---```lua
  ---local api = require('harness')
  ---api.input.feedkey('<A-m>')
  ---```
  ---@param key string
  ---@return harness.Outcome ok
  ---@return harness.Error err
  feedkey = function(key)
    state:ensure_ready()
    local deps = get_deps()
    local toggle = false
    if not session.is_focused() then
      toggle = true
      session.focus()
    end
    local feed = terminal_io.encode_termcode(deps, key)
    deps.vim.api.nvim_feedkeys(feed, "n", true)
    if toggle then
      session.unfocus()
    end
    return true
  end,
}

---@type harness.Logs
local logs = {
  ---Returns a snapshot of captured in-memory log entries.
  ---@return harness.LogEntry[]
  get = function()
    state:ensure_ready()
    return get_deps().logger.get_logs()
  end,

  ---Clears captured in-memory log entries.
  ---@return nil
  clear = function()
    state:ensure_ready()
    get_deps().logger.clear_logs()
  end,
}

profiles = {
  get_active = function()
    local deps = get_deps()
    return state.config and deps.vim.deepcopy(state.config) or nil
  end,
  set_active = set_active,
  get_profiles = function()
    local result = {}
    for identifier, profile in pairs(state.profiles or {}) do
      result[identifier] = profile:resolve()
    end
    return result
  end,
}

-- Deferred runtime operations compare active configs by identity.
runtime_profiles = {
  get_active = function()
    return state.config
  end,
  set_active = profiles.set_active,
  get_profiles = profiles.get_profiles,
}

---@type harness.Api
return {
  profiles = profiles,
  setup = setup,
  deactivate = deactivate,
  prompt_builder = prompt_builder,
  input = input,
  session = session,
  logs = logs,
}
