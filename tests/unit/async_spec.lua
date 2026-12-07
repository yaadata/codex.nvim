describe("harness.internal.async", function()
  local original_vim_async
  local original_loaded

  before_each(function()
    original_vim_async = rawget(vim, "async")
    original_loaded = package.loaded["harness.internal.async"]
    package.loaded["harness.internal.async"] = nil
  end)

  after_each(function()
    rawset(vim, "async", original_vim_async)
    package.loaded["harness.internal.async"] = original_loaded
  end)

  it("prefers vim.async when available", function()
    -- ========= [A]rrange =========
    local stub_async = {
      run = function() end,
      sleep = function() end,
      await = function() end,
      pawait = function() end,
    }
    rawset(vim, "async", stub_async)

    -- ========= [A]ct     =========
    local mod = require("harness.internal.async")

    -- ========= [A]ssert  =========
    assert.equal(stub_async, mod)
  end)

  it("selects native vim.async on Neovim 0.13+ and vendored async.nvim on 0.12", function()
    -- ========= [A]ct     =========
    local mod = require("harness.internal.async")

    -- ========= [A]ssert  =========
    if vim.fn.has("nvim-0.13") == 1 then
      assert.equal(vim.async, mod)
    else
      assert.equal(require("harness._vendor.async"), mod)
    end
  end)

  it("falls back to vendored async.nvim when vim.async is not a valid async table", function()
    -- ========= [A]rrange =========
    rawset(vim, "async", { not_run = true })
    local vendored = require("harness._vendor.async")

    -- ========= [A]ct     =========
    local mod = require("harness.internal.async")

    -- ========= [A]ssert  =========
    assert.equal(vendored, mod)
  end)

  it("falls back to vendored async.nvim when vim.async is missing required functions", function()
    -- ========= [A]rrange =========
    rawset(vim, "async", {
      run = function() end,
      sleep = function() end,
    })
    local vendored = require("harness._vendor.async")

    -- ========= [A]ct     =========
    local mod = require("harness.internal.async")

    -- ========= [A]ssert  =========
    assert.equal(vendored, mod)
  end)

  it("falls back to vendored async.nvim when reading vim.async.run throws", function()
    -- ========= [A]rrange =========
    local throwing = setmetatable({}, {
      __index = function()
        error("broken __index")
      end,
    })
    rawset(vim, "async", throwing)
    local vendored = require("harness._vendor.async")

    -- ========= [A]ct     =========
    local mod = require("harness.internal.async")

    -- ========= [A]ssert  =========
    assert.equal(vendored, mod)
  end)

  it("runs async.run and async.sleep and resolves via task:wait()", function()
    -- ========= [A]rrange =========
    local async = require("harness.internal.async")
    local steps = {}

    -- ========= [A]ct     =========
    local task = async.run(function()
      table.insert(steps, "before")
      async.sleep(5)
      table.insert(steps, "after")
      return "done"
    end)
    local result = task:wait(1000)

    -- ========= [A]ssert  =========
    assert.equal("done", result)
    assert.same({ "before", "after" }, steps)
  end)
end)

describe("async runtime behavior", function()
  local helpers = require("tests.unit.helpers.init_spec_helpers")
  local builtin = require("harness.builtin")
  local send_queue_mod = require("harness.internal.runtime.send_queue")
  local original_notify
  local original_delay

  before_each(function()
    original_notify = vim.notify
    original_delay = vim.g.HARNESS_SUBMIT_INPUT_DELAY_MS
    package.loaded["harness"] = nil
  end)

  after_each(function()
    require("harness.logger").clear_logs()
    vim.notify = original_notify
    vim.g.HARNESS_SUBMIT_INPUT_DELAY_MS = original_delay
    package.loaded["harness"] = nil
  end)

  it("runs one_off with focus/unfocus and restores focus on error", function()
    local env = helpers.setup_with_deps({ _deps = { async = require("harness.internal.async") } })
    env.fake_vim._set_window_buf(1, 10)
    env.fake_vim._set_current_win(1)
    env.provider.get_bufnr_fn = function()
      return 77
    end
    env.provider.focus_fn = function()
      env.fake_vim._set_window_buf(2, 77)
      env.fake_vim._set_current_win(2)
      return true
    end
    env.harness.session.open(false)

    local notifications = {}
    vim.notify = function(msg)
      table.insert(notifications, msg)
    end

    assert.is_nil(builtin.one_off("bad"))
    assert.matches("must be a function", notifications[1], 1, true)

    assert.is_nil(builtin.one_off(function()
      error("one_off boom")
    end))
    assert.equal(2, env.fake_vim._get_current_win())
    assert.is_true(vim.wait(1000, function()
      return env.fake_vim._get_current_win() == 1 and #notifications == 2
    end, 5))
    assert.matches("one_off boom", notifications[2], 1, true)
  end)

  it("keeps SendQueue flushing when parent cancels and recovers from processor errors", function()
    local async = require("harness.internal.async")
    local ready, attempts, sent, logged = false, 0, {}, {}
    vim.notify = function(msg)
      table.insert(logged, msg)
    end
    local queue = send_queue_mod.new({
      async = async,
      retry_interval_ms = 5,
      process = function(item)
        attempts = attempts + 1
        if item.text == "bad" then
          if attempts == 1 then
            return "retry"
          end
          error("processor boom")
        end
        if not ready then
          return "retry"
        end
        table.insert(sent, item.text)
        return "sent"
      end,
    })

    local parent = async.run(function()
      queue:submit({ text = "bad" })
      queue:submit({ text = "good" })
      async.sleep(200)
    end)
    parent:close()
    ready = true

    assert.is_true(vim.wait(1000, function()
      return #sent == 1 and #logged >= 1
    end, 5))
    assert.same({ "good" }, sent)
    assert.matches("processor boom", logged[1], 1, true)
  end)

  it("rejects overlapping slash commands without mutating state until completion", function()
    vim.g.HARNESS_SUBMIT_INPUT_DELAY_MS = 25
    local env = helpers.setup_with_deps({ _deps = { async = require("harness.internal.async") } })
    env.harness.session.open(false)
    env.provider.get_bufnr_fn = function()
      return 77
    end
    env.fake_vim._set_buf_lines(77, { "> " })
    env.harness.prompt_builder.add("draft")

    assert.is_nil(builtin.execute_slash_command({ command = "review" }))
    assert.equal(
      "a slash command is already in progress",
      builtin.execute_slash_command({ command = "compact" })
    )
    assert.equal(0, #env.fake_vim._setreg_calls)

    assert.is_true(vim.wait(1000, function()
      return #env.fake_vim._feedkeys_calls == 1
    end, 5))
    assert.same({ "draft" }, env.harness.prompt_builder.peak())
    assert.is_true(vim.wait(500, function()
      return builtin.execute_slash_command({ command = "status" }) == nil
    end, 5))
    assert.is_true(vim.wait(1000, function()
      return #env.fake_vim._feedkeys_calls == 2
    end, 5))
  end)
end)
