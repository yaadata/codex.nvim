local helpers = require("tests.unit.helpers.init_spec_helpers")
local setup_with_deps = helpers.setup_with_deps
local run_deferred = helpers.run_deferred
local CTRL_V = string.char(22)

describe("harness.init public api prompt_builder.add_selection", function()
  before_each(function()
    package.loaded["harness"] = nil
  end)

  it("prompt_builder.add_selection buffers message and sends the visual payload", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()

    -- ========= [A]ct     =========
    local ok = env.harness.prompt_builder.add_selection()
    env.harness.prompt_builder.send()
    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.equal(1, #env.provider.open_calls)
    assert.is_false(env.provider.open_calls[1].focus)
    assert.equal(1, #env.selection.calls)
    assert.equal(env.fake_vim, env.selection.calls[1].vim_api)
    assert.equal(1, #env.formatter.selection_specs)
    assert.equal("test/current.lua", env.formatter.selection_specs[1].filepath)
    assert.equal(1, #env.provider.send_calls)
    assert.equal("\27[200~[selection]\n\27[201~", env.provider.send_calls[1].text)
    assert.equal(1, #env.provider.focus_calls)
    assert.equal(0, #env.fake_vim._input_calls)
  end)

  it("prompt_builder.add_selection exits visual mode before dispatching payload", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    env.fake_vim.fn.mode = function()
      return "v"
    end

    -- ========= [A]ct     =========
    local ok = env.harness.prompt_builder.add_selection()
    env.harness.prompt_builder.send()

    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.equal(1, #env.fake_vim._input_calls)
    assert.equal("<termcoded:<Esc>>", env.fake_vim._input_calls[1].keys)
  end)

  it("prompt_builder.send focuses the terminal after sending a selection", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps({
      profiles = {
        default = { auto_start = false },
      },
    })

    -- ========= [A]ct     =========
    local ok = env.harness.prompt_builder.add_selection()
    env.harness.prompt_builder.send()

    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.equal(1, #env.provider.focus_calls)
    assert.equal(0, #env.fake_vim._scheduled)
  end)

  it("prompt_builder.add_selection wraps real formatter output in bracketed paste", function()
    -- ========= [A]rrange =========
    local real_formatter = require("harness.internal.context.formatter")
    local env = setup_with_deps({
      _deps = {
        formatter = real_formatter,
      },
    })
    env.selection.result = {
      filepath = "justfile",
      start_line = 12,
      end_line = 14,
      filetype = "",
      lines = { "```", "test-unit:" },
    }

    -- ========= [A]ct     =========
    local ok = env.harness.prompt_builder.add_selection()
    env.harness.prompt_builder.send()
    local expected_payload = real_formatter.format_selection(env.selection.result)

    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.equal(1, #env.provider.send_calls)
    assert.equal("\27[200~" .. expected_payload .. "\27[201~", env.provider.send_calls[1].text)
  end)

  it("prompt_builder.add_selection waits for startup readiness before sending", function()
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
    local ok = env.harness.prompt_builder.add_selection()
    env.harness.prompt_builder.send()

    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.equal(1, #env.provider.open_calls)
    assert.is_false(env.provider.open_calls[1].focus)
    assert.equal(0, #env.provider.send_calls)
    assert.equal(1, #env.fake_vim._deferred)

    run_deferred(env.fake_vim, 2)
    assert.equal(1, #env.provider.send_calls)
    assert.equal("\27[200~[selection]\n\27[201~", env.provider.send_calls[1].text)
  end)

  it("prompt_builder.send focuses the terminal when a queued selection flushes", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps({
      profiles = {
        default = {
          auto_start = false,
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
    local ok = env.harness.prompt_builder.add_selection()
    env.harness.prompt_builder.send()

    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.equal(0, #env.fake_vim._scheduled)

    run_deferred(env.fake_vim, 2)
    assert.equal(1, #env.provider.send_calls)
    assert.equal(1, #env.provider.focus_calls)
    assert.equal(0, #env.fake_vim._scheduled)
    assert.equal(0, #env.fake_vim._input_calls)
  end)

  it("prompt_builder.add_selection drops queued payload after startup timeout", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps({
      profiles = {
        default = {
          terminal = {
            startup = { timeout_ms = 120, retry_interval_ms = 50 },
          },
        },
      },
    })
    env.provider.is_alive_fn = function()
      return false
    end

    -- ========= [A]ct     =========
    local ok = env.harness.prompt_builder.add_selection()
    env.harness.prompt_builder.send()

    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.equal(0, #env.provider.send_calls)
    run_deferred(env.fake_vim, 3)
    assert.equal(0, #env.provider.send_calls)
    assert.matches(
      "failed to send text: timed out waiting for terminal readiness",
      env.logger.errors[1]
    )
  end)

  it("prompt_builder.add_selection logs and returns false when selection fails", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    env.selection.err = "no visual selection range found"

    -- ========= [A]ct     =========
    local ok, err = env.harness.prompt_builder.add_selection()
    env.harness.prompt_builder.send()

    -- ========= [A]ssert  =========
    assert.is_false(ok)
    assert.equal("no visual selection range found", err)
    assert.equal(0, #env.provider.send_calls)
    assert.matches(
      "failed to collect selection: no visual selection range found",
      env.logger.errors[1]
    )
  end)

  it(
    "prompt_builder.add_selection logs warning and returns false for invalid selection path",
    function()
      -- ========= [A]rrange =========
      local env = setup_with_deps()
      env.selection.err = env.selection.errors.INVALID_FILEPATH

      -- ========= [A]ct     =========
      local ok, err = env.harness.prompt_builder.add_selection()
      env.harness.prompt_builder.send()

      -- ========= [A]ssert  =========
      assert.is_false(ok)
      assert.equal(env.selection.errors.INVALID_FILEPATH, err)
      assert.equal(0, #env.provider.send_calls)
      assert.matches(
        "failed to collect selection: current buffer path is not a regular file",
        env.logger.warns[1]
      )
      assert.equal(0, #env.logger.errors)
    end
  )

  it(
    "prompt_builder.add_selection forwards explicit range options to selection extractor",
    function()
      -- ========= [A]rrange =========
      local env = setup_with_deps()
      env.fake_vim.fn.mode = function()
        return "v"
      end
      env.fake_vim.fn.getpos = function()
        return { 0, 8, 6, 0 }
      end
      env.fake_vim._set_buf_cursor(1, 0, 10, 4)

      -- ========= [A]ct     =========
      env.harness.prompt_builder.add_selection({ line1 = 3, line2 = 5 })
      env.harness.prompt_builder.send()

      -- ========= [A]ssert  =========
      assert.same({ line1 = 3, line2 = 5 }, env.selection.calls[1].opts)
    end
  )

  it(
    "prompt_builder.add_selection derives visual range when called in visual mode without opts",
    function()
      -- ========= [A]rrange =========
      local env = setup_with_deps()
      env.fake_vim.fn.mode = function()
        return "v"
      end
      env.fake_vim.fn.getpos = function()
        return { 0, 4, 3, 0 }
      end
      env.fake_vim._set_buf_cursor(1, 0, 7, 9)

      -- ========= [A]ct     =========
      env.harness.prompt_builder.add_selection()
      env.harness.prompt_builder.send()

      -- ========= [A]ssert  =========
      assert.same({
        line1 = 4,
        line2 = 7,
        start_col = 2,
        end_col = 9,
        visual_mode = "v",
      }, env.selection.calls[1].opts)
    end
  )

  it("prompt_builder.add_selection derives blockwise mode for visual fallback", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()
    env.fake_vim.fn.mode = function()
      return CTRL_V
    end
    env.fake_vim.fn.getpos = function()
      return { 0, 6, 4, 0 }
    end
    env.fake_vim._set_buf_cursor(1, 0, 9, 12)

    -- ========= [A]ct     =========
    env.harness.prompt_builder.add_selection()
    env.harness.prompt_builder.send()

    -- ========= [A]ssert  =========
    assert.same({
      line1 = 6,
      line2 = 9,
      start_col = 3,
      end_col = 12,
      visual_mode = CTRL_V,
    }, env.selection.calls[1].opts)
  end)
end)
