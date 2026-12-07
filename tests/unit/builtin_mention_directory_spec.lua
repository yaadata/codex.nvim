local helpers = require("tests.unit.helpers.init_spec_helpers")
local builtin = require("harness.builtin")
local setup_with_deps = helpers.setup_with_deps
local run_deferred = helpers.run_deferred

describe("harness.builtin mention_directory", function()
  local original_async
  local original_expand
  local original_fnamemodify
  local original_setreg
  local original_notify

  before_each(function()
    original_async = package.loaded["harness.internal.async"]
    original_expand = vim.fn.expand
    original_fnamemodify = vim.fn.fnamemodify
    original_setreg = vim.fn.setreg
    original_notify = vim.notify
    package.loaded["harness"] = nil
  end)

  after_each(function()
    package.loaded["harness.internal.async"] = original_async
    vim.fn.expand = original_expand
    vim.fn.fnamemodify = original_fnamemodify
    vim.fn.setreg = original_setreg
    vim.notify = original_notify
  end)

  local function setup_terminal(lines, overrides)
    local env = setup_with_deps(overrides)
    package.loaded["harness.internal.async"] = env.fake_async
    vim.fn.expand = function(expr, ...)
      if expr == "%:p" or expr == "%:p:h" then
        return env.fake_vim.fn.expand(expr)
      end
      return original_expand(expr, ...)
    end
    vim.fn.fnamemodify = function(path, modifier)
      if modifier == ":." then
        return env.fake_vim.fn.fnamemodify(path, modifier)
      end
      return original_fnamemodify(path, modifier)
    end
    vim.fn.setreg = env.fake_vim.fn.setreg
    vim.notify = env.fake_vim.notify
    env.harness.session.open(false)
    env.provider.get_bufnr_fn = function()
      return 77
    end
    env.fake_vim._set_buf_lines(77, lines or { "> " })
    return env
  end

  it("sends the relative directory path with its trailing separator", function()
    -- ========= [A]rrange =========
    local env = setup_terminal()

    -- ========= [A]ct     =========
    local err = builtin.mention_directory("/tmp/")
    run_deferred(env.fake_vim, 3)

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.send_calls)
    assert.equal("\27[200~/mention ../../tmp/\27[201~", env.provider.send_calls[1].text)
    assert.equal(1, #env.fake_vim._feedkeys_calls)
    assert.equal("<termcoded:<CR>>", env.fake_vim._feedkeys_calls[1].keys)
    assert.equal(0, #env.fake_vim._deferred)
    assert.equal(0, #env.fake_vim._deferred)
  end)

  it("appends a missing trailing separator", function()
    -- ========= [A]rrange =========
    local env = setup_terminal()

    -- ========= [A]ct     =========
    local err = builtin.mention_directory("/tmp")
    run_deferred(env.fake_vim, 3)

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.send_calls)
    assert.equal("\27[200~/mention ../../tmp/\27[201~", env.provider.send_calls[1].text)
    assert.equal(1, #env.fake_vim._feedkeys_calls)
    assert.equal("<termcoded:<CR>>", env.fake_vim._feedkeys_calls[1].keys)
    assert.equal(0, #env.fake_vim._deferred)
    assert.equal(0, #env.fake_vim._deferred)
  end)

  it("uses the current buffer directory when no path is provided", function()
    -- ========= [A]rrange =========
    local env = setup_terminal()

    -- ========= [A]ct     =========
    local err = builtin.mention_directory(nil)
    run_deferred(env.fake_vim, 3)

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.send_calls)
    assert.equal("\27[200~/mention ../\27[201~", env.provider.send_calls[1].text)
    assert.equal(1, #env.fake_vim._feedkeys_calls)
    assert.equal("<termcoded:<CR>>", env.fake_vim._feedkeys_calls[1].keys)
    assert.equal(0, #env.fake_vim._deferred)
    assert.equal(0, #env.fake_vim._deferred)
  end)

  it("returns an error without dispatch when the directory path is unavailable", function()
    -- ========= [A]rrange =========
    local env = setup_terminal()
    vim.fn.expand = function(expr)
      assert.equal("%:p:h", expr)
      return ""
    end

    -- ========= [A]ct     =========
    local err = builtin.mention_directory(nil)

    -- ========= [A]ssert  =========
    assert.equal("current buffer has no directory path", err)
    assert.equal(0, #env.provider.send_calls)
    assert.equal(0, #env.fake_vim._deferred)
  end)
end)
