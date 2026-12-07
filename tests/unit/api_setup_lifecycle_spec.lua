local helpers = require("tests.unit.helpers.init_spec_helpers")
local setup_with_deps = helpers.setup_with_deps
local run_deferred = helpers.run_deferred

describe("harness.init public api lifecycle", function()
  before_each(function()
    package.loaded["harness"] = nil
  end)

  local function send_prompt(env, text)
    env.harness.prompt_builder.add(text)
    env.harness.prompt_builder.send()
  end

  local function configure_focusable_terminal(env, opts)
    opts = opts or {}
    local source_win = opts.source_win or 1
    local source_buf = opts.source_buf or 11
    local term_win = opts.term_win or 2
    local term_buf = opts.term_buf or 200

    env.fake_vim._set_window_buf(source_win, source_buf)
    env.fake_vim._set_current_win(source_win)

    env.provider.open_fn = function(call, handle)
      handle.winid = term_win
      handle.bufnr = term_buf
      env.fake_vim._set_window_buf(term_win, term_buf)
      if call.focus then
        env.fake_vim._set_current_win(term_win)
      end
    end
    env.provider.focus_fn = function(handle)
      env.fake_vim._set_current_win(handle.winid)
      return true
    end
  end

  it("requires setup before open", function()
    -- ========= [A]rrange =========
    local harness = require("harness")

    -- ========= [A]ct     =========
    -- ========= [A]ssert  =========
    assert.has_error(function()
      harness.session.open()
    end, "harness.nvim: call require('harness').setup() first")
  end)

  it("requires setup before input.clear", function()
    -- ========= [A]rrange =========
    local harness = require("harness")
    -- ========= [A]ct     =========
    local ok, err = pcall(harness.input.clear)
    -- ========= [A]ssert  =========
    assert.is_false(ok)
    assert.matches("harness%.nvim: call require%('harness'%).setup%(%)" .. " first", err)
  end)

  it("requires setup before logs.get", function()
    -- ========= [A]rrange =========
    local harness = require("harness")

    -- ========= [A]ct     =========
    local ok, err = pcall(harness.logs.get)

    -- ========= [A]ssert  =========
    assert.is_false(ok)
    assert.matches("harness%.nvim: call require%('harness'%).setup%(%)" .. " first", err)
  end)

  it("requires setup before logs.clear", function()
    -- ========= [A]rrange =========
    local harness = require("harness")

    -- ========= [A]ct     =========
    local ok, err = pcall(harness.logs.clear)

    -- ========= [A]ssert  =========
    assert.is_false(ok)
    assert.matches("harness%.nvim: call require%('harness'%).setup%(%)" .. " first", err)
  end)

  it("setup uses injected dependencies and strips _deps from config", function()
    -- ========= [A]ct     =========
    local env = setup_with_deps({ log = { level = "info", verbose = true } })

    -- ========= [A]ssert  =========
    assert.equal("info", env.logger.set_levels[1])
    assert.is_true(env.logger.set_verboses[1])
    assert.equal(2, #env.fake_vim._autocmds)
    assert.same({ "WinEnter", "BufEnter" }, env.fake_vim._autocmds[1].event)
    assert.same({ "VimEnter", "SessionLoadPost" }, env.fake_vim._autocmds[2].event)

    local cfg = env.harness.profiles.get_active()
    assert.same({ "harness-test", "--flag" }, cfg.launch.cmd)
    assert.is_nil(cfg._deps)
  end)

  it("deactivate removes registered augroups and autocmds with injected dependencies", function()
    local env = setup_with_deps()
    assert.equal(2, #env.fake_vim._augroups)
    assert.equal(2, #env.fake_vim._autocmds)

    env.harness.deactivate()

    assert.same({}, env.fake_vim._augroups)
    assert.same({}, env.fake_vim._autocmds)
  end)

  it("fires on_setup after setup internals are ready and before restore or auto-start", function()
    -- ========= [A]rrange =========
    local seen = nil

    -- ========= [A]ct     =========
    local env = setup_with_deps({
      hooks = {
        on_setup = function(ctx)
          seen = {
            event = ctx.event,
            config = ctx.config,
            cmd = ctx.config.launch.cmd,
          }
        end,
      },
    })

    -- ========= [A]ssert  =========
    assert.equal(2, #env.fake_vim._autocmds)
    assert.is_not_nil(seen)
    assert.equal("on_setup", seen.event)
    assert.same({ "harness-test", "--flag" }, seen.cmd)
    assert.same(env.harness.profiles.get_active().launch.cmd, seen.config.launch.cmd)
    assert.equal(0, #env.provider.open_calls)
    assert.equal(1, #env.provider.discover_restorable_calls)
  end)

  it("warns and continues when a lifecycle hook fails", function()
    -- ========= [A]ct     =========
    local env = setup_with_deps({
      hooks = {
        on_setup = function()
          error("hook boom")
        end,
      },
    })

    -- ========= [A]ssert  =========
    assert.is_not_nil(env.harness.profiles.get_active())
    assert.equal(2, #env.fake_vim._autocmds)
    assert.matches("harness hook on_setup failed: .*hook boom", env.logger.warns[1])
  end)

  it("get_logs returns captured logs and clear_logs empties them", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    send_prompt(env, "hello")

    -- ========= [A]ct     =========
    local logs = env.harness.logs.get()

    -- ========= [A]ssert  =========
    assert.is_true(#logs > 0)

    env.harness.logs.clear()
    local cleared = env.harness.logs.get()
    assert.equal(0, #cleared)
  end)

  it("setup reattaches the first candidate without closing extras", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps({
      _provider = function(provider, fake_vim)
        fake_vim._set_window_buf(7, 71)
        provider.discover_restorable_fn = function()
          return {
            {
              handle = { id = "hidden", alive = true, bufnr = 41 },
              cmd = "harness-test resume",
              cwd = "/hidden",
              bufnr = 41,
            },
            {
              handle = { id = "visible", alive = true },
              cmd = "harness-test",
              cwd = "/visible",
              bufnr = 71,
              winid = 7,
            },
          }
        end
      end,
    })

    -- ========= [A]ct     =========
    local session = env.store.get_active()

    -- ========= [A]ssert  =========
    assert.is_not_nil(session)
    assert.equal("hidden", session.handle.id)
    assert.equal("harness-test resume", session.cmd)
    assert.equal("/hidden", session.cwd)
    assert.equal(0, #env.provider.close_calls)
    assert.equal(1, #env.provider.attach_restored_calls)
    assert.equal("hidden", env.provider.attach_restored_calls[1].handle.id)
  end)

  it("fires on_terminal_restore after a restored session is attached", function()
    -- ========= [A]rrange =========
    local seen = nil
    local env = setup_with_deps({
      hooks = {
        on_terminal_restore = function(ctx)
          seen = ctx
        end,
      },
      _provider = function(provider, fake_vim)
        fake_vim._set_window_buf(7, 71)
        provider.discover_restorable_fn = function()
          return {
            {
              handle = { id = "visible", alive = true, bufnr = 71, winid = 7 },
              cmd = "harness-test",
              cwd = "/visible",
              bufnr = 71,
              winid = 7,
            },
          }
        end
      end,
    })

    -- ========= [A]ct     =========
    local session = env.store.get_active()

    -- ========= [A]ssert  =========
    assert.is_not_nil(session)
    assert.is_not_nil(seen)
    assert.equal("on_terminal_restore", seen.event)
    assert.equal("native", seen.provider)
    assert.equal(71, seen.bufnr)
    assert.equal(7, seen.winid)
    assert.equal("harness-test", seen.cmd)
    assert.equal("/visible", seen.cwd)
    assert.same(env.harness.profiles.get_active().launch.cmd, seen.config.launch.cmd)
  end)

  it("startup selects the first matching named profile before auto-start", function()
    local restored = false
    local seen_identifier, seen_name
    local env = setup_with_deps({
      profiles = {
        default = { auto_start = true },
        zulu = {},
        alpha = { profile_name = "Alpha Agent" },
      },
      hooks = {
        on_terminal_restore = function(ctx)
          seen_identifier = ctx.profile_identifier
          seen_name = ctx.profile_name
        end,
      },
      _provider = function(provider)
        provider.discover_restorable_fn = function(config)
          if not restored then
            return {}
          end
          return {
            {
              handle = { id = config.profile_identifier, alive = true, bufnr = 41 },
              cmd = "harness-test",
              cwd = "/tmp",
              bufnr = 41,
            },
          }
        end
      end,
    })

    restored = true
    assert.equal(1, #env.fake_vim._scheduled)
    env.fake_vim._scheduled[1]()

    assert.equal("alpha", env.harness.profiles.get_active().profile_identifier)
    assert.equal("alpha", seen_identifier)
    assert.equal("Alpha Agent", seen_name)
    assert.matches(
      "reattached restored agent session %(profile=alpha, provider=native, bufnr=41%)",
      env.logger.infos[1]
    )
    assert.equal("alpha", env.store.get_active("alpha").handle.id)
    assert.equal(1, #env.provider.attach_restored_calls)
    assert.equal(0, #env.provider.open_calls)
  end)

  it("explicit profile switch probes with launch overrides and supersedes startup", function()
    local env = setup_with_deps({
      profiles = { default = { auto_start = true }, work = {} },
      _provider = function(provider)
        provider.discover_restorable_fn = function(config)
          if config.launch.cmd ~= "custom-agent" then
            return {}
          end
          return {
            {
              handle = { id = "hidden", alive = true, bufnr = 41 },
              cmd = "custom-agent",
              cwd = "/tmp",
              bufnr = 41,
            },
          }
        end
      end,
    })

    assert.is_true(env.harness.profiles.set_active("work", { cmd = "custom-agent" }))
    assert.equal("hidden", env.store.get_active("work").handle.id)

    env.fake_vim._fire_autocmd("VimEnter")
    assert.equal(1, #env.fake_vim._scheduled)
    env.fake_vim._scheduled[1]()
    assert.equal("work", env.harness.profiles.get_active().profile_identifier)
    assert.equal(0, #env.provider.open_calls)

    assert.is_true(env.harness.profiles.set_active("default"))
    assert.is_true(env.harness.profiles.set_active("work", { cmd = "custom-agent" }))
    assert.equal(1, #env.provider.attach_restored_calls)
  end)

  it("stops at a failed attach without switching profiles or starting a process", function()
    local env = setup_with_deps({
      profiles = { default = { auto_start = true }, work = {} },
      _provider = function(provider)
        provider.discover_restorable_fn = function(config)
          assert.equal("work", config.profile_identifier)
          return {
            {
              handle = { alive = true, bufnr = 41 },
              cmd = "harness-test",
              cwd = "/tmp",
              bufnr = 41,
            },
          }
        end
        provider.attach_restored_ok = false
        provider.attach_restored_err = "attach failed"
      end,
    })

    assert.equal("default", env.harness.profiles.get_active().profile_identifier)
    assert.is_nil(env.store.get_active("work"))
    assert.equal(1, #env.provider.attach_restored_calls)
    assert.equal(0, #env.provider.open_calls)
    assert.equal(0, #env.fake_vim._scheduled)
  end)

  it("SessionLoadPost schedules a restore after session buffers appear", function()
    -- ========= [A]rrange =========
    local restored = false
    local env = setup_with_deps({
      _provider = function(provider, fake_vim)
        provider.discover_restorable_fn = function()
          if not restored then
            return {}
          end
          return {
            {
              handle = { id = "restored", alive = true, bufnr = 71, winid = 7 },
              cmd = "harness-test",
              cwd = "/restored",
              bufnr = 71,
              winid = 7,
            },
          }
        end
        fake_vim._set_window_buf(7, 71)
      end,
    })

    -- ========= [A]ct     =========
    restored = true
    local scheduled_before = #env.fake_vim._scheduled
    env.fake_vim._fire_autocmd("SessionLoadPost")

    -- ========= [A]ssert  =========
    assert.is_nil(env.store.get_active())
    assert.equal(scheduled_before + 1, #env.fake_vim._scheduled)

    env.fake_vim._scheduled[#env.fake_vim._scheduled]()

    local session = env.store.get_active()
    assert.is_not_nil(session)
    assert.equal("restored", session.handle.id)
    assert.equal("harness-test", session.cmd)
    assert.equal("/restored", session.cwd)
  end)

  it("open creates a new session when none exists", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    env.harness.session.open(false)

    local session = env.store.get_active()
    -- ========= [A]ct     =========
    -- ========= [A]ssert  =========
    assert.is_not_nil(session)
    assert.equal("native", session.provider_name)
    assert.equal("harness-test", session.cmd)
    assert.equal("/test/cwd", session.cwd)
    assert.equal(1, #env.provider.open_calls)
    assert.is_false(env.provider.open_calls[1].focus)
  end)

  it("fires on_terminal_open after a new session starts", function()
    -- ========= [A]rrange =========
    local seen = nil
    local env = setup_with_deps({
      hooks = {
        on_terminal_open = function(ctx)
          seen = ctx
        end,
      },
      _provider = function(provider)
        provider.open_fn = function(_, handle)
          handle.bufnr = 211
          handle.winid = 21
        end
      end,
    })

    -- ========= [A]ct     =========
    env.harness.session.open(false)

    -- ========= [A]ssert  =========
    assert.is_not_nil(seen)
    assert.equal("on_terminal_open", seen.event)
    assert.equal("native", seen.provider)
    assert.equal(211, seen.bufnr)
    assert.equal(21, seen.winid)
    assert.equal("harness-test", seen.cmd)
    assert.equal("/test/cwd", seen.cwd)
    assert.same(env.harness.profiles.get_active().launch.cmd, seen.config.launch.cmd)
  end)

  it("includes Snacks terminal window fields in on_terminal_open context", function()
    -- ========= [A]rrange =========
    local seen = nil
    local env = setup_with_deps({
      hooks = {
        on_terminal_open = function(ctx)
          seen = ctx
        end,
      },
      _provider = function(provider)
        provider.next_open_handle = {
          id = "snacks_handle",
          alive = true,
          terminal = {
            buf = 212,
            win = 22,
          },
        }
      end,
    })

    -- ========= [A]ct     =========
    env.harness.session.open(false)

    -- ========= [A]ssert  =========
    assert.is_not_nil(seen)
    assert.equal(212, seen.bufnr)
    assert.equal(22, seen.winid)
  end)

  it("open reuses live session and focuses when requested", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    env.harness.session.open(false)
    local first_handle = env.store.get_active().handle
    -- ========= [A]ct     =========
    env.harness.session.open(true)
    -- ========= [A]ssert  =========
    assert.equal(1, #env.provider.open_calls)
    assert.equal(1, #env.provider.focus_calls)
    assert.equal(first_handle, env.provider.focus_calls[1])
  end)

  it("open closes and replaces stale session", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    env.harness.session.open(false)
    local stale_handle = env.store.get_active().handle
    stale_handle.alive = false
    -- ========= [A]ct     =========
    env.harness.session.open(false)
    -- ========= [A]ssert  =========
    assert.equal(2, #env.provider.open_calls)
    assert.equal(1, #env.provider.close_calls)
    assert.equal(stale_handle, env.provider.close_calls[1])
    assert.equal("handle_2", env.store.get_active().handle.id)
  end)

  it("toggle updates handle when provider returns replacement", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    env.harness.session.open(false)
    local replacement = { id = "replacement", alive = true }
    env.provider.toggle_return_new = replacement
    -- ========= [A]ct     =========
    env.harness.session.toggle()
    -- ========= [A]ssert  =========
    assert.equal(1, #env.provider.toggle_calls)
    assert.equal(replacement, env.store.get_active().handle)
  end)

  it("toggle resolves provider once when opening from no active session", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps({
      profiles = {
        default = {
          terminal = { provider = "auto" },
        },
      },
    })
    env.providers.resolve_calls = {}
    -- ========= [A]ct     =========
    env.harness.session.toggle()
    -- ========= [A]ssert  =========
    assert.equal(1, #env.providers.resolve_calls)
    assert.equal("auto", env.providers.resolve_calls[1])
    assert.equal(1, #env.provider.open_calls)
  end)

  it("toggle opens a fresh session when active handle is stale", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    env.harness.session.open(false)
    local stale_handle = env.store.get_active().handle
    stale_handle.alive = false
    -- ========= [A]ct     =========
    env.harness.session.toggle()
    -- ========= [A]ssert  =========
    assert.equal(2, #env.provider.open_calls)
    assert.equal(0, #env.provider.toggle_calls)
    assert.equal(1, #env.provider.close_calls)
    assert.same(stale_handle, env.provider.close_calls[1])
  end)

  it("focus opens a session when none exists", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    -- ========= [A]ct     =========
    env.harness.session.toggle()
    -- ========= [A]ssert  =========
    assert.equal(1, #env.provider.open_calls)
    assert.is_true(env.provider.open_calls[1].focus)
  end)

  it("is_focused returns false when there is no active session", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()

    -- ========= [A]ct     =========
    local focused = env.harness.session.is_focused()

    -- ========= [A]ssert  =========
    assert.is_false(focused)
  end)

  it("is_focused returns true only when the active harness buffer has focus", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    configure_focusable_terminal(env)
    -- ========= [A]ct     =========
    env.harness.session.open(false)
    -- ========= [A]ssert  =========
    assert.is_false(env.harness.session.is_focused())

    env.provider.focus(env.store.get_active().handle)
    assert.is_true(env.harness.session.is_focused())
  end)

  it("unfocus restores the last tracked non-harness buffer after focus", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    configure_focusable_terminal(env, {
      source_win = 3,
      source_buf = 31,
      term_win = 5,
      term_buf = 51,
    })

    -- ========= [A]ct     =========
    env.harness.session.focus()
    assert.is_true(env.harness.session.is_focused())
    local ok, err = env.harness.session.unfocus()

    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.is_nil(err)
    assert.equal(3, env.fake_vim._get_current_win())
    assert.equal(31, env.fake_vim._get_current_buf())
    assert.is_false(env.harness.session.is_focused())
  end)

  it("unfocus returns false when there is no tracked non-harness location", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    configure_focusable_terminal(env)

    -- ========= [A]ct     =========
    env.harness.session.open(false)
    env.provider.focus(env.store.get_active().handle)
    local ok, err = env.harness.session.unfocus()

    -- ========= [A]ssert  =========
    assert.is_false(ok)
    assert.equal("no previous non-harness location", err)
    assert.is_true(env.harness.session.is_focused())
  end)

  it(
    "unfocus restores to another window showing the tracked buffer when the original window is invalid",
    function()
      -- ========= [A]rrange =========
      local env = setup_with_deps()
      configure_focusable_terminal(env, {
        source_win = 4,
        source_buf = 41,
        term_win = 5,
        term_buf = 51,
      })
      env.fake_vim._set_window_buf(6, 41)

      -- ========= [A]ct     =========
      env.harness.session.focus()
      env.fake_vim._set_win_valid(4, false)
      local ok, err = env.harness.session.unfocus()

      -- ========= [A]ssert  =========
      assert.is_true(ok)
      assert.is_nil(err)
      assert.equal(6, env.fake_vim._get_current_win())
      assert.equal(41, env.fake_vim._get_current_buf())
    end
  )

  it(
    "unfocus tracks the latest non-harness window entered before returning from harness",
    function()
      -- ========= [A]rrange =========
      local env = setup_with_deps()
      configure_focusable_terminal(env, {
        source_win = 12,
        source_buf = 121,
        term_win = 13,
        term_buf = 131,
      })
      env.fake_vim._set_window_buf(14, 141)

      -- ========= [A]ct     =========
      env.fake_vim._set_current_win(14)
      env.harness.session.focus()
      local ok, err = env.harness.session.unfocus()

      -- ========= [A]ssert  =========
      assert.is_true(ok)
      assert.is_nil(err)
      assert.equal(14, env.fake_vim._get_current_win())
      assert.equal(141, env.fake_vim._get_current_buf())
    end
  )

  it("unfocus tracks same-window buffer switches via BufEnter", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    configure_focusable_terminal(env, {
      source_win = 15,
      source_buf = 151,
      term_win = 16,
      term_buf = 161,
    })

    -- ========= [A]ct     =========
    env.fake_vim._set_window_buf(15, 152)
    env.fake_vim._fire_autocmd("BufEnter")
    env.harness.session.focus()
    local ok, err = env.harness.session.unfocus()

    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.is_nil(err)
    assert.equal(15, env.fake_vim._get_current_win())
    assert.equal(152, env.fake_vim._get_current_buf())
  end)

  it("unfocus returns a distinct error when the tracked buffer is no longer visible", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    configure_focusable_terminal(env, {
      source_win = 17,
      source_buf = 171,
      term_win = 18,
      term_buf = 181,
    })

    -- ========= [A]ct     =========
    env.harness.session.focus()
    env.fake_vim._set_win_valid(17, false)
    local ok, err = env.harness.session.unfocus()

    -- ========= [A]ssert  =========
    assert.is_false(ok)
    assert.equal("tracked non-harness location is no longer available", err)
  end)

  it(
    "unfocus ignores repeated harness focus calls and keeps the latest tracked non-harness location",
    function()
      -- ========= [A]rrange =========
      local env = setup_with_deps()
      configure_focusable_terminal(env, {
        source_win = 7,
        source_buf = 71,
        term_win = 8,
        term_buf = 81,
      })
      env.fake_vim._set_window_buf(9, 91)

      -- ========= [A]ct     =========
      env.fake_vim._set_current_win(9)
      env.harness.session.focus()
      send_prompt(env, "hello")
      local ok, err = env.harness.session.unfocus()

      -- ========= [A]ssert  =========
      assert.is_true(ok)
      assert.is_nil(err)
      assert.equal(9, env.fake_vim._get_current_win())
      assert.equal(91, env.fake_vim._get_current_buf())
    end
  )

  it("unfocus returns false when harness is not currently focused", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    configure_focusable_terminal(env)

    -- ========= [A]ct     =========
    env.harness.session.focus()
    env.fake_vim._set_current_win(1)
    local ok, err = env.harness.session.unfocus()

    -- ========= [A]ssert  =========
    assert.is_false(ok)
    assert.equal("harness is not focused", err)
  end)

  it("close preserves tracked focus state across session reopen", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    configure_focusable_terminal(env, {
      source_win = 9,
      source_buf = 91,
      term_win = 10,
      term_buf = 101,
    })

    -- ========= [A]ct     =========
    env.harness.session.focus()
    env.harness.session.teardown()
    env.harness.session.open(false)
    env.provider.focus(env.store.get_active().handle)
    local ok, err = env.harness.session.unfocus()

    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.is_nil(err)
    assert.equal(9, env.fake_vim._get_current_win())
    assert.equal(91, env.fake_vim._get_current_buf())
  end)

  it("fires on_terminal_close once for explicit session teardown", function()
    -- ========= [A]rrange =========
    local events = {}
    local env = setup_with_deps({
      hooks = {
        on_terminal_close = function(ctx)
          table.insert(events, ctx)
        end,
      },
    })
    env.harness.session.open(false)

    -- ========= [A]ct     =========
    env.harness.session.teardown()

    -- ========= [A]ssert  =========
    assert.equal(1, #events)
    assert.equal("on_terminal_close", events[1].event)
    assert.equal("native", events[1].provider)
    assert.equal("harness-test", events[1].cmd)
    assert.equal("/test/cwd", events[1].cwd)
    assert.is_nil(env.store.get_active())
  end)

  it("captures terminal fields before explicit provider close mutates the handle", function()
    -- ========= [A]rrange =========
    local seen = nil
    local env = setup_with_deps({
      hooks = {
        on_terminal_close = function(ctx)
          seen = ctx
        end,
      },
      _provider = function(provider)
        provider.open_fn = function(_, handle)
          handle.bufnr = 213
          handle.winid = 23
        end
        provider.close_fn = function(handle)
          handle.bufnr = nil
          handle.winid = nil
          return true
        end
      end,
    })
    env.harness.session.open(false)

    -- ========= [A]ct     =========
    env.harness.session.teardown()

    -- ========= [A]ssert  =========
    assert.is_not_nil(seen)
    assert.equal(213, seen.bufnr)
    assert.equal(23, seen.winid)
  end)

  it("captures terminal fields before stale-session provider close mutates the handle", function()
    -- ========= [A]rrange =========
    local events = {}
    local env = setup_with_deps({
      hooks = {
        on_terminal_close = function(ctx)
          table.insert(events, ctx)
        end,
      },
      _provider = function(provider)
        provider.open_fn = function(_, handle)
          handle.bufnr = 214
          handle.winid = 24
        end
        provider.close_fn = function(handle)
          handle.bufnr = nil
          handle.winid = nil
          return true
        end
      end,
    })
    env.harness.session.open(false)
    env.store.get_active().handle.alive = false

    -- ========= [A]ct     =========
    env.harness.session.open(false)

    -- ========= [A]ssert  =========
    assert.equal(1, #events)
    assert.equal(214, events[1].bufnr)
    assert.equal(24, events[1].winid)
  end)

  it("deduplicates on_terminal_close when provider close also reports process exit", function()
    -- ========= [A]rrange =========
    local close_count = 0
    local env = setup_with_deps({
      hooks = {
        on_terminal_close = function()
          close_count = close_count + 1
        end,
      },
      _provider = function(provider)
        provider.close_fn = function(handle)
          handle.alive = false
          provider.on_exit_callbacks[1]()
          return true
        end
      end,
    })
    env.harness.session.open(false)

    -- ========= [A]ct     =========
    env.harness.session.teardown()

    -- ========= [A]ssert  =========
    assert.equal(1, close_count)
    assert.is_nil(env.store.get_active())
  end)

  it("send auto-opens when missing and logs provider errors", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    local test_prompt = "hello"
    env.provider.send_ok = false
    env.provider.send_err = "boom"

    -- ========= [A]ct     =========
    send_prompt(env, test_prompt)
    -- ========= [A]ssert  =========
    assert.equal(1, #env.provider.open_calls)
    assert.is_false(env.provider.open_calls[1].focus)
    assert.equal(1, #env.provider.send_calls)
    assert.same("\27[200~" .. test_prompt .. "\27[201~", env.provider.send_calls[1].text)
    assert.equal(0, #env.provider.focus_calls)
    assert.matches("failed to send text: boom", env.logger.errors[1])
  end)

  it("send focuses active terminal after successful send", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    local test_prompt = "hello"
    env.harness.session.open(false)
    local active_handle = env.store.get_active().handle
    -- ========= [A]ct     =========
    send_prompt(env, test_prompt)
    -- ========= [A]ssert  =========
    assert.equal(1, #env.provider.send_calls)
    assert.same("\27[200~" .. test_prompt .. "\27[201~", env.provider.send_calls[1].text)
    assert.equal(1, #env.provider.focus_calls)
    assert.same(active_handle, env.provider.focus_calls[1])
  end)

  it("send reopens session when active handle is stale", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    local test_prompt = "hello"
    env.harness.session.open(false)
    local stale_handle = env.store.get_active().handle
    stale_handle.alive = false
    -- ========= [A]ct     =========
    send_prompt(env, test_prompt)
    -- ========= [A]ssert  =========
    assert.equal(2, #env.provider.open_calls)
    assert.equal(1, #env.provider.close_calls)
    assert.same(stale_handle, env.provider.close_calls[1])
    assert.equal(1, #env.provider.send_calls)
    assert.same("\27[200~" .. test_prompt .. "\27[201~", env.provider.send_calls[1].text)
  end)

  it("send toggles and re-focuses when initial focus fails", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    local test_prompt = "hello"
    env.harness.session.open(false)
    local active_handle = env.store.get_active().handle
    local replacement_handle = { id = "replacement", alive = true }
    env.provider.focus_sequence = {
      { ok = false, err = "terminal window not found" },
      { ok = true },
    }
    env.provider.toggle_return_new = replacement_handle
    -- ========= [A]ct     =========
    send_prompt(env, test_prompt)
    -- ========= [A]ssert  =========
    assert.equal(1, #env.provider.send_calls)
    assert.equal(2, #env.provider.focus_calls)
    assert.same(active_handle, env.provider.focus_calls[1])
    assert.same(replacement_handle, env.provider.focus_calls[2])
    assert.equal(1, #env.provider.toggle_calls)
    assert.same(active_handle, env.provider.toggle_calls[1].handle)
    assert.same(replacement_handle, env.store.get_active().handle)
  end)

  it("input.clear sends a translated Ctrl-C sequence to the active session", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    local test_prompt = "hello"
    env.harness.session.open(false)
    local active_handle = env.store.get_active().handle
    -- ========= [A]ct     =========
    local ok, err = env.harness.input.clear()
    send_prompt(env, test_prompt)
    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.is_nil(err)
    assert.equal(1, #env.fake_vim._replace_termcodes_calls)
    assert.same({
      str = "<C-c>",
      from_part = true,
      do_lt = false,
      special = true,
    }, env.fake_vim._replace_termcodes_calls[1])
    assert.equal(2, #env.provider.send_calls)
    assert.same(active_handle, env.provider.send_calls[1].handle)
    assert.equal("<termcoded:<C-c>>", env.provider.send_calls[1].text)
  end)

  it("input.clear returns false when there is no active session", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()

    -- ========= [A]ct     =========
    local ok, err = env.harness.input.clear()

    -- ========= [A]ssert  =========
    assert.is_false(ok)
    assert.equal("no active harness session", err)
    assert.equal(0, #env.provider.send_calls)
    assert.equal(0, #env.fake_vim._replace_termcodes_calls)
  end)

  it("input.clear returns false when the active session handle is stale", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    env.harness.session.open(false)
    env.store.get_active().handle.alive = false

    -- ========= [A]ct     =========
    local ok, err = env.harness.input.clear()

    -- ========= [A]ssert  =========
    assert.is_false(ok)
    assert.equal("no active harness session", err)
    assert.equal(0, #env.provider.send_calls)
    assert.equal(0, #env.fake_vim._replace_termcodes_calls)
  end)

  it("input.clear returns provider send errors", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    env.harness.session.open(false)
    env.provider.send_ok = false
    env.provider.send_err = "boom"

    -- ========= [A]ct     =========
    local ok, err = env.harness.input.clear()

    -- ========= [A]ssert  =========
    assert.is_false(ok)
    assert.equal("boom", err)
    assert.equal(1, #env.provider.send_calls)
    assert.equal("<termcoded:<C-c>>", env.provider.send_calls[1].text)
  end)

  it("queued payloads flush in FIFO order once startup readiness is reached", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps({
      profiles = {
        default = {
          terminal = {
            startup = { timeout_ms = 200, retry_interval_ms = 50 },
          },
        },
      },
    })
    env.provider.is_alive_fn = function(handle)
      return handle and env.fake_vim._runtime.now >= 100
    end

    -- ========= [A]ct     =========
    send_prompt(env, "first")
    send_prompt(env, "second")
    -- ========= [A]ssert  =========
    assert.equal(0, #env.provider.send_calls)
    run_deferred(env.fake_vim, 2)
    assert.equal(2, #env.provider.send_calls)
    assert.same("\27[200~first\27[201~", env.provider.send_calls[1].text)
    assert.same("\27[200~second\27[201~", env.provider.send_calls[2].text)
  end)

  it("close removes session and is_running reflects alive state", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    env.harness.session.open(false)
    assert.is_true(env.harness.session.is_running())
    -- ========= [A]ct     =========
    env.harness.session.teardown()
    -- ========= [A]ssert  =========
    assert.equal(1, #env.provider.close_calls)
    assert.is_nil(env.store.get_active())
    assert.is_false(env.harness.session.is_running())
  end)

  it("is_running remains read-only and does not trigger restore", function()
    -- ========= [A]rrange =========
    local discover_calls = 0
    local env = setup_with_deps({
      _provider = function(provider)
        provider.discover_restorable_fn = function()
          discover_calls = discover_calls + 1
          if discover_calls == 1 then
            return {}
          end
          return {
            {
              handle = { id = "restored", alive = true, bufnr = 77 },
              cmd = "harness-test",
              cwd = "/restored",
              bufnr = 77,
            },
          }
        end
      end,
    })

    -- ========= [A]ct     =========
    local running = env.harness.session.is_running()

    -- ========= [A]ssert  =========
    assert.is_false(running)
    assert.equal(1, discover_calls)
    assert.is_nil(env.store.get_active())
  end)
end)
