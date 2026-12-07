local stub = require("luassert.stub")
local builtins = require("harness.builtin").keymaps

local function default_terminal_keymaps()
  return {
    ["<C-c>"] = { mode = "t", action = builtins.toggle },
    ["<M-BS>"] = { mode = "t", action = builtins.clear_input },
    ["<C-h>"] = { mode = "t", action = builtins.nav_left },
    ["<C-j>"] = { mode = "t", action = builtins.nav_down },
    ["<C-k>"] = { mode = "t", action = builtins.nav_up },
    ["<C-l>"] = { mode = "t", action = builtins.nav_right },
  }
end

local function find_keymap(calls, lhs)
  for _, call in ipairs(calls) do
    if call.lhs == lhs then
      return call
    end
  end
  return nil
end

local function make_config(overrides)
  local base = {
    launch = {
      cwd = nil,
    },
    terminal = {
      auto_close = false,
      startup = {
        timeout_ms = 2000,
        retry_interval_ms = 50,
        grace_ms = 700,
      },
      keymaps = {},
      provider_opts = {
        native = {
          window = "vsplit",
          vsplit = {
            side = "right",
            size_pct = 40,
          },
          hsplit = {
            side = "bottom",
            size_pct = 30,
          },
          float = {
            width_pct = 80,
            height_pct = 80,
            border = "rounded",
            title = " Harness ",
            title_pos = "center",
          },
        },
      },
    },
  }

  return vim.tbl_deep_extend("force", base, overrides or {})
end

local function with_stubbed_native_env(run)
  local original_bo = vim.bo
  local original_columns = vim.o.columns
  local original_lines = vim.o.lines
  local original_get_option_value = vim.api.nvim_get_option_value
  local original_set_option_value = vim.api.nvim_set_option_value

  local state = {
    next_buf = 2,
    next_win = 2,
    next_jobid = 100,
    current_win = 1,
    wins = { [1] = { bufnr = 1, valid = true } },
    buf_valid = { [1] = true },
    buf_names = {},
    buf_vars = {},
    buf_channels = {},
    autocmds = {},
    augroups = {},
    cmd_calls = {},
    win_width_calls = {},
    win_height_calls = {},
    open_win_calls = {},
    win_close_calls = {},
    set_current_win_calls = {},
    jobstart_calls = {},
    chansend_calls = {},
    jobstop_calls = {},
    keymap_set_calls = {},
    startinsert_calls = 0,
    set_current_win_error = nil,
  }

  local function create_split_window()
    local winid = state.next_win
    state.next_win = state.next_win + 1
    local current = state.wins[state.current_win]
    state.wins[winid] = {
      bufnr = current and current.bufnr or 1,
      valid = true,
    }
    state.current_win = winid
    return winid
  end

  local function nvim_list_wins()
    local wins = {}
    for winid, win in pairs(state.wins) do
      if win.valid then
        table.insert(wins, winid)
      end
    end
    table.sort(wins)
    return wins
  end

  local function nvim_list_bufs()
    local bufs = {}
    for bufnr, valid in pairs(state.buf_valid) do
      if valid then
        table.insert(bufs, bufnr)
      end
    end
    table.sort(bufs)
    return bufs
  end

  local function nvim_win_get_buf(winid)
    return state.wins[winid].bufnr
  end

  local function nvim_get_current_win()
    return state.current_win
  end

  local function nvim_get_current_buf()
    local win = state.wins[state.current_win]
    return win and win.bufnr or -1
  end

  local function nvim_create_buf()
    local bufnr = state.next_buf
    state.next_buf = state.next_buf + 1
    state.buf_valid[bufnr] = true
    return bufnr
  end

  local function nvim_win_set_buf(winid, bufnr)
    state.wins[winid].bufnr = bufnr
  end

  local function nvim_win_get_width(winid)
    return state.wins[winid].width or 0
  end

  local function nvim_win_set_width(winid, width)
    state.wins[winid].width = width
    table.insert(state.win_width_calls, { winid = winid, width = width })
  end

  local function nvim_win_get_height(winid)
    return state.wins[winid].height or 0
  end

  local function nvim_win_set_height(winid, height)
    state.wins[winid].height = height
    table.insert(state.win_height_calls, { winid = winid, height = height })
  end

  local function nvim_open_win(bufnr, enter, opts)
    local winid = state.next_win
    state.next_win = state.next_win + 1
    state.wins[winid] = { bufnr = bufnr, valid = true }
    table.insert(state.open_win_calls, { bufnr = bufnr, enter = enter, opts = opts, winid = winid })
    if enter then
      state.current_win = winid
    end
    return winid
  end

  local function nvim_win_is_valid(winid)
    return state.wins[winid] and state.wins[winid].valid or false
  end

  local function nvim_set_current_win(winid)
    if state.set_current_win_error then
      error(state.set_current_win_error)
    end
    state.current_win = winid
    table.insert(state.set_current_win_calls, winid)
  end

  local function nvim_win_close(winid, force)
    table.insert(state.win_close_calls, { winid = winid, force = force })
    if state.wins[winid] then
      state.wins[winid].valid = false
    end
  end

  local function nvim_buf_is_valid(bufnr)
    return state.buf_valid[bufnr] == true
  end

  local function nvim_buf_delete(bufnr)
    state.buf_valid[bufnr] = false
  end

  local function nvim_buf_get_name(bufnr)
    return state.buf_names[bufnr] or ""
  end

  local function nvim_buf_get_var(bufnr, name)
    local vars = state.buf_vars[bufnr] or {}
    local value = vars[name]
    if value == nil then
      error("missing buffer var")
    end
    return value
  end

  local function nvim_buf_set_var(bufnr, name, value)
    state.buf_vars[bufnr] = state.buf_vars[bufnr] or {}
    state.buf_vars[bufnr][name] = value
  end

  local function nvim_get_option_value(name, opts)
    if name ~= "channel" then
      return original_get_option_value(name, opts or {})
    end
    return state.buf_channels[opts and opts.buf] or 0
  end

  local function nvim_create_autocmd(event, spec)
    table.insert(state.autocmds, { event = event, spec = spec })
    return #state.autocmds
  end

  local function getcwd()
    return "/test/cwd"
  end

  local function jobstart(cmd, opts)
    table.insert(state.jobstart_calls, { cmd = cmd, opts = opts })
    local jobid = state.next_jobid
    state.next_jobid = state.next_jobid + 1
    return jobid
  end

  local function chansend(jobid, text)
    table.insert(state.chansend_calls, { jobid = jobid, text = text })
  end

  local function jobstop(jobid)
    table.insert(state.jobstop_calls, jobid)
  end

  local fake_bo = setmetatable({}, {
    __index = function(tbl, bufnr)
      local value = {}
      rawset(tbl, bufnr, value)
      return value
    end,
  })

  local function fake_cmd(cmd)
    table.insert(state.cmd_calls, cmd)
    if cmd == "startinsert" then
      state.startinsert_calls = state.startinsert_calls + 1
      return
    end

    if
      cmd == "topleft vsplit"
      or cmd == "botright vsplit"
      or cmd == "topleft split"
      or cmd == "botright split"
    then
      create_split_window()
    end
  end

  local function keymap_set(mode, lhs, rhs, opts)
    table.insert(state.keymap_set_calls, {
      mode = mode,
      lhs = lhs,
      rhs = rhs,
      opts = opts,
    })
  end

  stub(vim.api, "nvim_list_wins", nvim_list_wins)
  stub(vim.api, "nvim_list_bufs", nvim_list_bufs)
  stub(vim.api, "nvim_win_get_buf", nvim_win_get_buf)
  stub(vim.api, "nvim_get_current_win", nvim_get_current_win)
  stub(vim.api, "nvim_get_current_buf", nvim_get_current_buf)
  stub(vim.api, "nvim_create_buf", nvim_create_buf)
  stub(vim.api, "nvim_win_set_buf", nvim_win_set_buf)
  stub(vim.api, "nvim_win_get_width", nvim_win_get_width)
  stub(vim.api, "nvim_win_set_width", nvim_win_set_width)
  stub(vim.api, "nvim_win_get_height", nvim_win_get_height)
  stub(vim.api, "nvim_win_set_height", nvim_win_set_height)
  stub(vim.api, "nvim_open_win", nvim_open_win)
  stub(vim.api, "nvim_win_is_valid", nvim_win_is_valid)
  stub(vim.api, "nvim_set_current_win", nvim_set_current_win)
  stub(vim.api, "nvim_win_close", nvim_win_close)
  stub(vim.api, "nvim_buf_is_valid", nvim_buf_is_valid)
  stub(vim.api, "nvim_buf_delete", nvim_buf_delete)
  stub(vim.api, "nvim_buf_get_name", nvim_buf_get_name)
  stub(vim.api, "nvim_buf_get_var", nvim_buf_get_var)
  stub(vim.api, "nvim_buf_set_var", nvim_buf_set_var)
  stub(vim.api, "nvim_get_option_value", nvim_get_option_value)
  stub(vim.api, "nvim_set_option_value", function(name, value, opts)
    if (name == "winfixwidth" or name == "winfixheight") and opts and opts.win then
      state.wins[opts.win][name] = value
      return
    end
    return original_set_option_value(name, value, opts or {})
  end)
  stub(vim.api, "nvim_create_autocmd", nvim_create_autocmd)
  stub(vim.api, "nvim_create_augroup", function(name)
    state.augroups[name] = state.augroups[name] or vim.tbl_count(state.augroups) + 1
    return state.augroups[name]
  end)
  stub(vim.api, "nvim_del_augroup_by_id", function(group)
    for name, id in pairs(state.augroups) do
      if id == group then
        state.augroups[name] = nil
        break
      end
    end
  end)
  stub(vim.fn, "getcwd", getcwd)
  stub(vim.fn, "jobstart", jobstart)
  stub(vim.fn, "chansend", chansend)
  stub(vim.fn, "jobstop", jobstop)
  stub(vim.fn, "jobwait", function()
    return { -1 }
  end)
  stub(vim.api, "nvim_win_get_config", function()
    return { relative = "" }
  end)
  stub(vim.api, "nvim_win_get_tabpage", function()
    return vim.api.nvim_get_current_tabpage()
  end)
  stub(vim, "cmd", fake_cmd)
  stub(vim.keymap, "set", keymap_set)
  vim.bo = fake_bo
  vim.o.columns = 120
  vim.o.lines = 50

  local ok, err = pcall(run, state)

  vim.bo = original_bo
  vim.o.columns = original_columns
  vim.o.lines = original_lines

  if not ok then
    error(err)
  end
end

describe("harness.internal.providers.native", function()
  local stub_snapshot

  before_each(function()
    stub_snapshot = assert:snapshot()
    package.loaded["harness"] = nil
    package.loaded["harness.internal.providers.native"] = nil
  end)

  after_each(function()
    stub_snapshot:revert()
    package.loaded["harness"] = nil
  end)

  it("opens vsplit windows and restores previous window when focus=false", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          provider_opts = {
            native = {
              window = "vsplit",
              vsplit = { side = "right", size_pct = 40 },
            },
          },
        },
      })

      -- ========= [A]ct     =========
      local handle = provider.open("codex", {}, {}, cfg, false)

      -- ========= [A]ssert  =========
      assert.equal(2, handle.bufnr)
      assert.equal(2, handle.winid)
      assert.equal(1, state.current_win)
      assert.equal(48, state.win_width_calls[1].width)
      assert.equal(1, state.set_current_win_calls[1])
      assert.equal(0, state.startinsert_calls)
    end)
  end)

  it("omits termopen env when config env is empty", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config()

      -- ========= [A]ct     =========
      provider.open("codex", {}, {}, cfg, false)

      -- ========= [A]ssert  =========
      assert.is_nil(state.jobstart_calls[1].opts.env)
      assert.is_true(state.jobstart_calls[1].opts.term)
    end)
  end)

  it("passes termopen env when config env has values", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config()
      local env = { HARNESS_TEST = "1" }

      -- ========= [A]ct     =========
      local args = { "--model", "local model", "" }
      provider.open("/tmp/my tools/codex", args, env, cfg, false)

      -- ========= [A]ssert  =========
      assert.same(
        { "/tmp/my tools/codex", "--model", "local model", "" },
        state.jobstart_calls[1].cmd
      )
      assert.same(env, state.jobstart_calls[1].opts.env)
      assert.is_true(state.jobstart_calls[1].opts.term)
    end)
  end)

  it("does not register terminal keymaps by default", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")

      -- ========= [A]ct     =========
      provider.open("codex", {}, {}, make_config(), false)

      -- ========= [A]ssert  =========
      assert.equal(0, #state.keymap_set_calls)
    end)
  end)

  it("registers configured builtin terminal keymaps", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          keymaps = default_terminal_keymaps(),
        },
      })

      -- ========= [A]ct     =========
      provider.open("codex", {}, {}, cfg, false)

      -- ========= [A]ssert  =========
      assert.equal(6, #state.keymap_set_calls)
      local toggle_map = find_keymap(state.keymap_set_calls, "<C-c>")
      local clear_map = find_keymap(state.keymap_set_calls, "<M-BS>")
      local nav_left = find_keymap(state.keymap_set_calls, "<C-h>")

      assert.is_not_nil(toggle_map)
      assert.equal("t", toggle_map.mode)
      assert.is_function(toggle_map.rhs)
      assert.equal(2, toggle_map.opts.buffer)
      assert.is_true(toggle_map.opts.silent)
      assert.is_true(toggle_map.opts.nowait)
      assert.equal("Harness: Toggle terminal", toggle_map.opts.desc)

      assert.is_not_nil(clear_map)
      assert.equal("Harness: Clear input", clear_map.opts.desc)
      assert.is_not_nil(nav_left)
      assert.equal("Harness: Move to left window", nav_left.opts.desc)
    end)
  end)

  it("registers custom terminal keymap keys for builtin actions", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          keymaps = {
            ["<C-t>"] = { mode = "t", action = builtins.toggle },
            ["<C-x>"] = { mode = "t", action = builtins.close },
            ["<M-BS>"] = { mode = "t", action = builtins.clear_input },
          },
        },
      })

      -- ========= [A]ct     =========
      provider.open("codex", {}, {}, cfg, false)

      -- ========= [A]ssert  =========
      assert.equal(3, #state.keymap_set_calls)
      assert.is_not_nil(find_keymap(state.keymap_set_calls, "<C-t>"))
      assert.is_not_nil(find_keymap(state.keymap_set_calls, "<C-x>"))
      assert.is_not_nil(find_keymap(state.keymap_set_calls, "<M-BS>"))
    end)
  end)

  it("close keymap defers via vim.schedule", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local scheduled = {}
      stub(vim, "schedule", function(cb)
        table.insert(scheduled, cb)
      end)
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          keymaps = {
            ["<C-x>"] = { mode = "t", action = builtins.teardown },
          },
        },
      })
      provider.open("codex", {}, {}, cfg, false)
      local teardown_map = find_keymap(state.keymap_set_calls, "<C-x>")

      -- ========= [A]ct     =========
      teardown_map.rhs()

      -- ========= [A]ssert  =========
      assert.equal(1, #scheduled)
      assert.is_function(scheduled[1])
    end)
  end)

  it("clear input keymap calls harness.input.clear directly", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local scheduled = {}
      stub(vim, "schedule", function(cb)
        table.insert(scheduled, cb)
      end)
      local clear_input_calls = 0
      package.loaded["harness"] = {
        input = {
          clear = function()
            clear_input_calls = clear_input_calls + 1
          end,
        },
      }
      local provider = require("harness.internal.providers.native")
      provider.open(
        "codex",
        {},
        {},
        make_config({
          terminal = {
            keymaps = {
              ["<M-BS>"] = { mode = "t", action = builtins.clear_input },
            },
          },
        }),
        false
      )
      local clear_map = find_keymap(state.keymap_set_calls, "<M-BS>")

      -- ========= [A]ct     =========
      clear_map.rhs()

      -- ========= [A]ssert  =========
      assert.equal(1, clear_input_calls)
      assert.equal(0, #scheduled)
    end)
  end)

  it("registers directional navigation keymaps even for float windows", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          provider_opts = {
            native = {
              window = "float",
            },
          },
          keymaps = {
            ["<C-h>"] = { mode = "t", action = builtins.nav_left },
            ["<C-j>"] = { mode = "t", action = builtins.nav_down },
            ["<C-k>"] = { mode = "t", action = builtins.nav_up },
            ["<C-l>"] = { mode = "t", action = builtins.nav_right },
          },
        },
      })

      -- ========= [A]ct     =========
      provider.open("codex", {}, {}, cfg, false)

      -- ========= [A]ssert  =========
      assert.equal(4, #state.keymap_set_calls)
      assert.is_not_nil(find_keymap(state.keymap_set_calls, "<C-h>"))
      assert.is_not_nil(find_keymap(state.keymap_set_calls, "<C-j>"))
      assert.is_not_nil(find_keymap(state.keymap_set_calls, "<C-k>"))
      assert.is_not_nil(find_keymap(state.keymap_set_calls, "<C-l>"))
    end)
  end)

  it("opens hsplit windows and focuses insert mode when focus=true", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          provider_opts = {
            native = {
              window = "hsplit",
              hsplit = { side = "bottom", size_pct = 30 },
            },
          },
        },
      })

      -- ========= [A]ct     =========
      local handle = provider.open("codex", {}, {}, cfg, true)

      -- ========= [A]ssert  =========
      assert.equal(2, handle.winid)
      assert.equal(15, state.win_height_calls[1].height)
      assert.equal(2, state.current_win)
      assert.equal(1, state.startinsert_calls)
    end)
  end)

  it("opens float windows with configured options", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          provider_opts = {
            native = {
              window = "float",
              float = {
                width_pct = 80,
                height_pct = 60,
                border = "single",
                title = " Codex Test ",
                title_pos = "left",
              },
            },
          },
        },
      })

      -- ========= [A]ct     =========
      local handle = provider.open("codex", {}, {}, cfg, true)

      -- ========= [A]ssert  =========
      assert.equal(2, handle.winid)
      assert.equal(1, #state.open_win_calls)

      local open_call = state.open_win_calls[1]
      assert.equal(2, open_call.bufnr)
      assert.equal(96, open_call.opts.width)
      assert.equal(30, open_call.opts.height)
      assert.equal(10, open_call.opts.row)
      assert.equal(12, open_call.opts.col)
      assert.equal("single", open_call.opts.border)
      assert.equal(" Codex Test ", open_call.opts.title)
      assert.equal("left", open_call.opts.title_pos)
      assert.equal("minimal", open_call.opts.style)
    end)
  end)

  it("clamps split dimensions to at least one", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          provider_opts = {
            native = {
              window = "vsplit",
              vsplit = { side = "left", size_pct = 0 },
            },
          },
        },
      })

      -- ========= [A]ct     =========
      provider.open("codex", {}, {}, cfg, true)

      -- ========= [A]ssert  =========
      assert.equal(1, state.win_width_calls[1].width)
    end)
  end)

  it("clamps float dimensions to at least one", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          provider_opts = {
            native = {
              window = "float",
              float = {
                width_pct = 0,
                height_pct = 0,
                border = "rounded",
                title = " Harness ",
                title_pos = "center",
              },
            },
          },
        },
      })

      -- ========= [A]ct     =========
      provider.open("codex", {}, {}, cfg, true)

      -- ========= [A]ssert  =========
      local open_call = state.open_win_calls[1]
      assert.equal(1, open_call.opts.width)
      assert.equal(1, open_call.opts.height)
    end)
  end)

  it("does not auto-close native terminal window on exit when auto_close=false", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          auto_close = false,
        },
      })
      local handle = provider.open("codex", {}, {}, cfg, true)
      local bufnr = handle.bufnr

      -- ========= [A]ct     =========
      state.jobstart_calls[1].opts.on_exit(nil, 0)

      -- ========= [A]ssert  =========
      assert.equal(0, #state.win_close_calls)
      assert.is_true(state.buf_valid[bufnr])
      assert.is_nil(handle.jobid)
    end)
  end)

  it("auto-closes native terminal window on exit when auto_close=true", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          auto_close = true,
        },
      })
      local handle = provider.open("codex", {}, {}, cfg, true)
      local winid = handle.winid
      local bufnr = handle.bufnr

      -- ========= [A]ct     =========
      state.jobstart_calls[1].opts.on_exit(nil, 0)

      -- ========= [A]ssert  =========
      assert.equal(1, #state.win_close_calls)
      assert.equal(winid, state.win_close_calls[1].winid)
      assert.is_false(state.buf_valid[bufnr])
      assert.is_nil(handle.jobid)
      assert.is_nil(handle.winid)
      assert.is_nil(handle.bufnr)
    end)
  end)

  it("does not notify on non-zero exit and still runs on_exit callback", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          auto_close = true,
        },
      })
      local notify_calls = 0
      stub(vim, "notify", function()
        notify_calls = notify_calls + 1
      end)
      local exited_handle = nil
      local handle = provider.open("codex", {}, {}, cfg, true, function(cb_handle)
        exited_handle = cb_handle
      end)
      local winid = handle.winid

      -- ========= [A]ct     =========
      state.jobstart_calls[1].opts.on_exit(nil, -1)

      -- ========= [A]ssert  =========
      assert.same(handle, exited_handle)
      assert.equal(1, #state.win_close_calls)
      assert.equal(winid, state.win_close_calls[1].winid)
      assert.equal(0, notify_calls)
    end)
  end)

  it("focuses terminal window and enters insert mode", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config()
      local handle = provider.open("codex", {}, {}, cfg, true)
      state.current_win = 1
      state.startinsert_calls = 0

      -- ========= [A]ct     =========
      local ok, err = provider.focus(handle)

      -- ========= [A]ssert  =========
      assert.is_true(ok)
      assert.is_nil(err)
      assert.equal(handle.winid, state.current_win)
      assert.equal(1, state.startinsert_calls)
    end)
  end)

  it("focus recovers a stale window id by searching for the terminal buffer", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config()
      local handle = provider.open("codex", {}, {}, cfg, true)
      local expected_winid = handle.winid
      handle.winid = 999
      state.current_win = 1
      state.startinsert_calls = 0

      -- ========= [A]ct     =========
      local ok, err = provider.focus(handle)

      -- ========= [A]ssert  =========
      assert.is_true(ok)
      assert.is_nil(err)
      assert.equal(expected_winid, handle.winid)
      assert.equal(expected_winid, state.current_win)
      assert.equal(1, state.startinsert_calls)
    end)
  end)

  it("focus returns terminal window mismatch when selected window buffer is wrong", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config()
      local handle = provider.open("codex", {}, {}, cfg, true)
      state.wins[handle.winid].bufnr = 1
      state.current_win = 1
      state.startinsert_calls = 0

      -- ========= [A]ct     =========
      local ok, err = provider.focus(handle)

      -- ========= [A]ssert  =========
      assert.is_false(ok)
      assert.equal("terminal window mismatch", err)
      assert.equal(0, state.startinsert_calls)
    end)
  end)

  it("focus returns an error when setting the terminal window fails", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config()
      local handle = provider.open("codex", {}, {}, cfg, true)
      state.set_current_win_error = "boom"
      state.startinsert_calls = 0

      -- ========= [A]ct     =========
      local ok, err = provider.focus(handle)

      -- ========= [A]ssert  =========
      assert.is_false(ok)
      assert.matches("^failed to focus terminal window:", err)
      assert.equal(0, state.startinsert_calls)
    end)
  end)

  it("focus returns terminal window not found when no visible terminal window exists", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config()
      local handle = provider.open("codex", {}, {}, cfg, true)
      state.wins[handle.winid].valid = false
      handle.winid = nil
      state.startinsert_calls = 0

      -- ========= [A]ct     =========
      local ok, err = provider.focus(handle)

      -- ========= [A]ssert  =========
      assert.is_false(ok)
      assert.equal("terminal window not found", err)
      assert.equal(0, state.startinsert_calls)
    end)
  end)

  it("toggle closes the window when already focused", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config()
      local handle = provider.open("codex", {}, {}, cfg, true)
      state.startinsert_calls = 0

      -- ========= [A]ct     =========
      provider.toggle(handle, "codex", {}, {}, cfg)

      -- ========= [A]ssert  =========
      assert.equal(1, #state.win_close_calls)
      assert.equal(2, state.win_close_calls[1].winid)
      assert.is_false(state.win_close_calls[1].force)
      assert.is_nil(handle.winid)
      assert.equal(0, state.startinsert_calls)
    end)
  end)

  it("toggle closes the window when the terminal is visible in another window", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config()
      local handle = provider.open("codex", {}, {}, cfg, true)
      state.current_win = 1
      state.startinsert_calls = 0

      -- ========= [A]ct     =========
      provider.toggle(handle, "codex", {}, {}, cfg)

      -- ========= [A]ssert  =========
      assert.equal(1, state.current_win)
      assert.equal(1, #state.win_close_calls)
      assert.equal(2, state.win_close_calls[1].winid)
      assert.is_false(state.win_close_calls[1].force)
      assert.is_nil(handle.winid)
      assert.equal(0, state.startinsert_calls)
    end)
  end)

  it("toggle closes a visible terminal when handle.winid is stale", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config()
      local handle = provider.open("codex", {}, {}, cfg, true)
      local live_winid = handle.winid
      handle.winid = 999
      state.current_win = 1
      state.startinsert_calls = 0

      -- ========= [A]ct     =========
      provider.toggle(handle, "codex", {}, {}, cfg)

      -- ========= [A]ssert  =========
      assert.equal(1, state.current_win)
      assert.equal(1, #state.win_close_calls)
      assert.equal(live_winid, state.win_close_calls[1].winid)
      assert.is_false(state.win_close_calls[1].force)
      assert.is_nil(handle.winid)
      assert.equal(0, state.startinsert_calls)
    end)
  end)

  it("toggle re-shows buffer using current configured window type", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local initial_cfg = make_config({
        terminal = {
          provider_opts = {
            native = {
              window = "vsplit",
              vsplit = { side = "right", size_pct = 40 },
            },
          },
        },
      })
      local handle = provider.open("codex", {}, {}, initial_cfg, true)
      state.wins[handle.winid].valid = false
      handle.winid = nil
      state.current_win = 1
      state.startinsert_calls = 0
      local float_cfg = make_config({
        terminal = {
          provider_opts = {
            native = {
              window = "float",
              float = {
                width_pct = 80,
                height_pct = 80,
                border = "double",
                title = " Reopen ",
                title_pos = "right",
              },
            },
          },
        },
      })

      -- ========= [A]ct     =========
      provider.toggle(handle, "codex", {}, {}, float_cfg)

      -- ========= [A]ssert  =========
      assert.equal(1, #state.open_win_calls)
      assert.equal(handle.bufnr, state.open_win_calls[1].bufnr)
      assert.equal("double", state.open_win_calls[1].opts.border)
      assert.equal(" Reopen ", state.open_win_calls[1].opts.title)
      assert.equal("right", state.open_win_calls[1].opts.title_pos)
      assert.equal(state.open_win_calls[1].winid, handle.winid)
      assert.equal(handle.winid, state.current_win)
      assert.equal(1, state.startinsert_calls)
    end)
  end)

  it("handles missing terminal.startup without error", function()
    with_stubbed_native_env(function()
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config()
      cfg.terminal.startup = nil

      -- ========= [A]ct     =========
      local handle = provider.open("codex", {}, {}, cfg, false)

      -- ========= [A]ssert  =========
      assert.is_not_nil(handle)
      assert.is_number(handle.ready_at_ms)
      local uv = vim.uv or vim.loop
      local expected = (uv and type(uv.now) == "function") and uv.now() or 0
      assert.equal(expected, handle.ready_at_ms)
    end)
  end)

  it("uses default vsplit config when vsplit sub-table is nil", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          provider_opts = {
            native = {
              window = "vsplit",
              vsplit = vim.NIL,
            },
          },
        },
      })
      cfg.terminal.provider_opts.native.vsplit = nil

      -- ========= [A]ct     =========
      local handle = provider.open("codex", {}, {}, cfg, false)

      -- ========= [A]ssert  =========
      assert.equal(2, handle.bufnr)
      assert.equal(2, handle.winid)
      assert.equal("botright vsplit", state.cmd_calls[1])
      assert.equal(48, state.win_width_calls[1].width)
    end)
  end)

  it("uses default hsplit config when hsplit sub-table is nil", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          provider_opts = {
            native = {
              window = "hsplit",
              hsplit = vim.NIL,
            },
          },
        },
      })
      cfg.terminal.provider_opts.native.hsplit = nil

      -- ========= [A]ct     =========
      local handle = provider.open("codex", {}, {}, cfg, false)

      -- ========= [A]ssert  =========
      assert.equal(2, handle.bufnr)
      assert.equal(2, handle.winid)
      assert.equal("botright split", state.cmd_calls[1])
      assert.equal(15, state.win_height_calls[1].height)
    end)
  end)

  it("uses default float config when float sub-table is nil", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({
        terminal = {
          provider_opts = {
            native = {
              window = "float",
              float = vim.NIL,
            },
          },
        },
      })
      cfg.terminal.provider_opts.native.float = nil

      -- ========= [A]ct     =========
      provider.open("codex", {}, {}, cfg, true)

      -- ========= [A]ssert  =========
      assert.equal(1, #state.open_win_calls)
      local open_call = state.open_win_calls[1]
      assert.equal(96, open_call.opts.width)
      assert.equal(40, open_call.opts.height)
      assert.equal("rounded", open_call.opts.border)
      assert.equal(" Harness ", open_call.opts.title)
      assert.equal("center", open_call.opts.title_pos)
    end)
  end)

  it("discover_restorable matches terminal buffer names with extra harness args", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      state.buf_valid[21] = true
      state.buf_names[21] = "term:///tmp/project//123:codex --model o3"
      state.buf_channels[21] = 91
      state.wins[9] = { bufnr = 21, valid = true }
      local cfg = make_config()
      cfg.launch.cmd = "codex"

      -- ========= [A]ct     =========
      local restored = provider.discover_restorable(cfg)

      -- ========= [A]ssert  =========
      assert.equal(1, #restored)
      assert.equal(21, restored[1].bufnr)
      assert.equal(9, restored[1].winid)
      assert.equal("codex --model o3", restored[1].cmd)
      assert.equal("/tmp/project", restored[1].cwd)
      assert.equal(91, restored[1].handle.jobid)
      assert.equal(0, #state.autocmds)
      assert.equal(0, #state.keymap_set_calls)
    end)
  end)

  it("discovers unmarked default terminals by the PATH-resolved executable", function()
    with_stubbed_native_env(function(state)
      stub(vim.fn, "exepath", function(cmd)
        return cmd == "pi" and "/opt/mise/bin/pi" or ""
      end)
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({ profile_identifier = "default" })
      cfg.launch.cmd = { "pi" }

      for i, cmd in ipairs({
        "/opt/mise/bin/pi",
        "/opt/mise/bin/pi --flag",
        "/other/bin/pi",
        "/opt/mise/bin/pilot",
      }) do
        state.buf_valid[i] = true
        state.buf_names[i] = "term:///tmp/project//123:" .. cmd
        state.buf_channels[i] = 90 + i
      end

      local restored = provider.discover_restorable(cfg)
      assert.equal(2, #restored)
      assert.equal(1, restored[1].bufnr)
      assert.equal(2, restored[2].bufnr)

      cfg.profile_identifier = "work"
      cfg.launch.cwd = "/tmp/project"
      assert.equal(2, #provider.discover_restorable(cfg))
      cfg.launch.cwd = "/tmp/other"
      assert.same({}, provider.discover_restorable(cfg))
    end)
  end)

  it("matches live native terminal geometry unless ownership is known", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local cfg = make_config({ profile_identifier = "work" })
      cfg.launch.cmd = { "codex", "--model", "o3" }
      state.buf_valid[21] = true
      state.buf_names[21] = "term:///tmp//123:codex"
      state.buf_channels[21] = 91
      state.wins[9] = { bufnr = 21, valid = true }

      local win_config = { relative = "", split = "above" }
      stub(vim.api, "nvim_win_get_config", function()
        return win_config
      end)
      stub(vim.fn, "winlayout", function()
        return { "row", {} }
      end)

      -- ========= [A]ct & [A]ssert =========
      assert.same({}, provider.discover_restorable(cfg))

      win_config.split = "left"
      assert.same({}, provider.discover_restorable(cfg))

      cfg.terminal.provider_opts.native.vsplit.side = "left"
      assert.equal(21, provider.discover_restorable(cfg)[1].bufnr)
      cfg.terminal.provider_opts.native.vsplit.side = "right"

      cfg.terminal.provider_opts.native.window = "hsplit"
      win_config.split = "above"
      assert.same({}, provider.discover_restorable(cfg))
      cfg.terminal.provider_opts.native.window = "vsplit"

      win_config.split = "right"
      local restored = provider.discover_restorable(cfg)[1]
      assert.equal(21, restored.bufnr)

      win_config.relative = "editor"
      assert.same({}, provider.discover_restorable(cfg))

      assert.is_true(provider.attach_restored(restored.handle, cfg))
      assert.equal("work", state.buf_vars[21].harness_terminal.profile_identifier)
      assert.equal(21, provider.discover_restorable(cfg)[1].bufnr)

      stub(vim.fn, "jobwait", function()
        return { 0 }
      end)
      assert.same({}, provider.discover_restorable(cfg))
    end)
  end)

  it("attach_restored registers TermClose autocmd and terminal keymaps", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local provider = require("harness.internal.providers.native")
      local handle = {
        bufnr = 21,
        winid = 9,
        jobid = 91,
      }
      state.buf_valid[21] = true

      -- ========= [A]ct     =========
      local ok, err = provider.attach_restored(handle, {
        terminal = {
          auto_close = false,
          keymaps = default_terminal_keymaps(),
        },
      }, function() end)

      -- ========= [A]ssert  =========
      assert.is_true(ok)
      assert.is_nil(err)
      assert.equal(1, #state.autocmds)
      assert.equal("TermClose", state.autocmds[1].event)
      assert.equal(21, state.autocmds[1].spec.buffer)
      assert.equal(6, #state.keymap_set_calls)
      assert.is_not_nil(find_keymap(state.keymap_set_calls, "<C-c>"))
      assert.is_not_nil(find_keymap(state.keymap_set_calls, "<M-BS>"))
    end)
  end)

  it("attach_restored defers auto-close cleanup until after TermClose", function()
    with_stubbed_native_env(function(state)
      -- ========= [A]rrange =========
      local scheduled = {}
      stub(vim, "schedule", function(cb)
        table.insert(scheduled, cb)
      end)

      local provider = require("harness.internal.providers.native")
      local handle = {
        bufnr = 21,
        winid = 9,
        jobid = 91,
      }
      state.buf_valid[21] = true
      state.wins[9] = { bufnr = 21, valid = true }

      provider.attach_restored(handle, {
        terminal = {
          auto_close = true,
          keymaps = {},
        },
      }, function() end)

      -- ========= [A]ct     =========
      state.autocmds[1].spec.callback()

      -- ========= [A]ssert  =========
      assert.is_nil(handle.jobid)
      assert.equal(1, #scheduled)
      assert.equal(0, #state.win_close_calls)
      assert.is_true(state.buf_valid[21])

      scheduled[1]()

      assert.equal(1, #state.win_close_calls)
      assert.equal(9, state.win_close_calls[1].winid)
      assert.is_false(state.buf_valid[21])
      assert.is_nil(handle.winid)
      assert.is_nil(handle.bufnr)
    end)
  end)

  it(
    "isolates discover_restorable by explicit profile and provider markers across unmarked buffers",
    function()
      with_stubbed_native_env(function(state)
        -- ========= [A]rrange =========
        local provider = require("harness.internal.providers.native")
        local work_cfg = make_config({ profile_identifier = "work" })
        work_cfg.launch.cmd = { "codex", "--model", "o3" }

        local work_handle = provider.open("codex", { "--model", "o3" }, {}, work_cfg, false)
        state.buf_channels[work_handle.bufnr] = work_handle.jobid

        -- Unmarked legacy terminal buffer
        state.buf_valid[30] = true
        state.buf_names[30] = "term:///tmp/legacy//123:codex --legacy"
        state.buf_channels[30] = 300

        -- Snacks-owned terminal buffer
        state.buf_valid[31] = true
        state.buf_channels[31] = 301
        state.buf_vars[31] = {
          harness_terminal = {
            provider = "snacks",
            cmd = "codex",
            cwd = "/snacks",
            profile_identifier = "work",
          },
        }

        -- ========= [A]ct & [A]ssert =========
        -- Selected work profile recovers only its marked buffer even when launch.cmd changed
        local changed_work_cfg = make_config({ profile_identifier = "work" })
        changed_work_cfg.launch.cmd = "claude"
        local work_restored = provider.discover_restorable(changed_work_cfg)
        assert.equal(1, #work_restored)
        assert.equal(work_handle.bufnr, work_restored[1].bufnr)

        -- Default profile recovers only the unmarked legacy buffer, not work's buffer
        local default_cfg = make_config({ profile_identifier = "default" })
        default_cfg.launch.cmd = { "codex", "--legacy" }
        local default_restored = provider.discover_restorable(default_cfg)
        assert.equal(1, #default_restored)
        assert.equal(30, default_restored[1].bufnr)
      end)
    end
  )

  it("falls back to profile_name for float title when float.title is nil", function()
    with_stubbed_native_env(function(state)
      local provider = require("harness.internal.providers.native")

      -- Default unnamed profile falls back to " Harness "
      local default_cfg = make_config({
        profile_identifier = "default",
        profile_name = "default",
        terminal = { provider_opts = { native = { window = "float" } } },
      })
      default_cfg.terminal.provider_opts.native.float.title = nil
      provider.open("codex", {}, {}, default_cfg, true)
      assert.equal(" Harness ", state.open_win_calls[1].opts.title)

      -- Custom profile_name is used for both open and toggle (re-show)
      local work_cfg = make_config({
        profile_identifier = "work",
        profile_name = "Work Agent",
        terminal = { provider_opts = { native = { window = "float" } } },
      })
      work_cfg.terminal.provider_opts.native.float.title = nil
      local handle = provider.open("codex", {}, {}, work_cfg, true)
      assert.equal(" Work Agent ", state.open_win_calls[2].opts.title)

      -- Hide and re-show via toggle
      provider.toggle(handle, "codex", {}, {}, work_cfg)
      provider.toggle(handle, "codex", {}, {}, work_cfg)
      assert.equal(" Work Agent ", state.open_win_calls[3].opts.title)

      -- Explicit float.title takes precedence over profile_name
      local explicit_cfg = make_config({
        profile_identifier = "work",
        profile_name = "Work Agent",
        terminal = {
          provider_opts = {
            native = {
              window = "float",
              float = { title = " Custom Title " },
            },
          },
        },
      })
      provider.open("codex", {}, {}, explicit_cfg, true)
      assert.equal(" Custom Title ", state.open_win_calls[4].opts.title)
    end)
  end)
end)
