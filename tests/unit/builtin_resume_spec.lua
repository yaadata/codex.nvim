local helpers = require("tests.unit.helpers.init_spec_helpers")
local builtin = require("harness.builtin")
local harness = require("harness.enums.harness")
local setup_with_deps = helpers.setup_with_deps
local run_deferred = helpers.run_deferred

describe("harness.builtin.resume", function()
  local original_async

  before_each(function()
    original_async = package.loaded["harness.internal.async"]
    package.loaded["harness"] = nil
  end)

  after_each(function()
    package.loaded["harness.internal.async"] = original_async
  end)

  local function setup_terminal(overrides)
    local env = setup_with_deps(overrides)
    package.loaded["harness.internal.async"] = env.fake_async
    env.harness.session.open(false)
    env.provider.get_bufnr_fn = function()
      return 77
    end
    env.fake_vim._set_buf_lines(77, { "> " })
    return env
  end

  it("launches Codex resume when explicitly selected and no session is running", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps({ profiles = { default = { launch = { cmd = harness.CODEX } } } })

    -- ========= [A]ct     =========
    local err = builtin.resume({ harness = harness.CODEX })

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.open_calls)
    assert.same({ "resume" }, env.provider.open_calls[1].args)
    assert.is_true(env.provider.open_calls[1].focus)
    assert.equal(0, #env.provider.send_calls)
  end)

  it("launches Codex resume --last when requested", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()

    -- ========= [A]ct     =========
    local err = builtin.resume({ harness = harness.CODEX, last = true })

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.open_calls)
    assert.same({ "resume", "--last" }, env.provider.open_calls[1].args)
  end)

  it("sends /resume to the active session instead of launching a process", function()
    -- ========= [A]rrange =========
    local env = setup_terminal()

    -- ========= [A]ct     =========
    local err = builtin.resume()
    run_deferred(env.fake_vim, 3)

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.open_calls)
    assert.equal(1, #env.provider.send_calls)
    assert.equal("\27[200~/resume\27[201~", env.provider.send_calls[1].text)
    assert.equal(1, #env.fake_vim._feedkeys_calls)
    assert.equal("<termcoded:<CR>>", env.fake_vim._feedkeys_calls[1].keys)
    assert.equal(0, #env.fake_vim._deferred)
  end)

  it("ignores last when sending /resume to an active session", function()
    -- ========= [A]rrange =========
    local env = setup_terminal()

    -- ========= [A]ct     =========
    local err = builtin.resume({ last = true })
    run_deferred(env.fake_vim, 3)

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.open_calls)
    assert.equal("\27[200~/resume\27[201~", env.provider.send_calls[1].text)
    assert.equal(1, #env.fake_vim._feedkeys_calls)
    assert.equal("<termcoded:<CR>>", env.fake_vim._feedkeys_calls[1].keys)
    assert.equal(0, #env.fake_vim._deferred)
  end)

  it("reattaches a restored session before sending /resume", function()
    -- ========= [A]rrange =========
    local discover_calls = 0
    local env = setup_with_deps({
      _provider = function(provider, fake_vim)
        provider.discover_restorable_fn = function()
          discover_calls = discover_calls + 1
          if discover_calls == 1 then
            return {}
          end
          fake_vim._set_buf_lines(77, { "> " })
          return {
            {
              handle = { id = "restored", alive = true, bufnr = 77, winid = 7 },
              cmd = "harness-test",
              cwd = "/restored",
              bufnr = 77,
              winid = 7,
            },
          }
        end
      end,
    })

    package.loaded["harness.internal.async"] = env.fake_async

    -- ========= [A]ct     =========
    local err, extra = builtin.resume({ harness = harness.OPENCODE })
    run_deferred(env.fake_vim, 3)

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.is_nil(extra)
    assert.equal(2, discover_calls)
    assert.equal(0, #env.provider.open_calls)
    assert.equal("restored", env.store.get_active().handle.id)
    assert.equal(1, #env.provider.send_calls)
    assert.equal("\27[200~/resume\27[201~", env.provider.send_calls[1].text)
    assert.equal("<termcoded:<CR>>", env.fake_vim._feedkeys_calls[1].keys)
    assert.equal(0, #env.fake_vim._deferred)
  end)

  it("infers non-last CLI resume arguments from the configured harness", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps({
      profiles = {
        default = {
          launch = { cmd = harness.CLAUDE },
        },
      },
    })

    -- ========= [A]ct     =========
    local err = builtin.resume()

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.open_calls)
    assert.same({ "--resume" }, env.provider.open_calls[1].args)
    assert.is_true(env.provider.open_calls[1].focus)
  end)

  it("infers last-resume CLI arguments from the configured harness", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps({
      profiles = {
        default = {
          launch = {
            cmd = harness.OPENCODE,
          },
        },
      },
    })

    -- ========= [A]ct     =========
    local err = builtin.resume({ last = true })

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.open_calls)
    assert.same({ "--continue" }, env.provider.open_calls[1].args)
    assert.is_true(env.provider.open_calls[1].focus)
  end)

  for _, cmd in ipairs({ harness.ANTIGRAVITY, harness.OPENCODE }) do
    it("starts " .. cmd .. " and sends /resume once ready for a non-last resume", function()
      -- ========= [A]rrange =========
      local env = setup_with_deps({
        profiles = {
          default = {
            auto_start = false,
            launch = { cmd = { cmd, "--flag" } },
          },
        },
      })
      package.loaded["harness.internal.async"] = env.fake_async
      local ready = false
      env.provider.is_ready_fn = function()
        return ready
      end

      -- ========= [A]ct     =========
      local err = builtin.resume({ harness = cmd, last = false })
      run_deferred(env.fake_vim, 2)

      -- ========= [A]ssert  =========
      assert.is_nil(err)
      assert.equal(1, #env.provider.open_calls)
      assert.equal(cmd, env.provider.open_calls[1].cmd)
      assert.same({ "--flag" }, env.provider.open_calls[1].args)
      assert.equal(0, #env.provider.send_calls)
      assert.equal(0, #env.fake_vim._feedkeys_calls)

      ready = true
      run_deferred(env.fake_vim, 3)

      assert.equal(1, #env.provider.open_calls)
      assert.equal(1, #env.provider.send_calls)
      assert.equal("\27[200~/resume\27[201~", env.provider.send_calls[1].text)
      assert.equal(1, #env.fake_vim._feedkeys_calls)
      assert.equal("<termcoded:<CR>>", env.fake_vim._feedkeys_calls[1].keys)
    end)
  end

  it("launches explicitly selected Claude with --resume", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps({ profiles = { default = { launch = { cmd = harness.CLAUDE } } } })

    -- ========= [A]ct     =========
    local err = builtin.resume({ harness = harness.CLAUDE, last = false })

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.open_calls)
    assert.equal(harness.CLAUDE, env.provider.open_calls[1].cmd)
    assert.same({ "--resume" }, env.provider.open_calls[1].args)
    assert.is_true(env.provider.open_calls[1].focus)
  end)

  it("launches CLAUDE with --continue", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()

    -- ========= [A]ct     =========
    local err = builtin.resume({ harness = harness.CLAUDE, last = true })

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.open_calls)
    assert.same({ "--continue" }, env.provider.open_calls[1].args)
    assert.is_true(env.provider.open_calls[1].focus)
  end)

  it("launches explicitly selected Pi with --resume", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps({ profiles = { default = { launch = { cmd = harness.PI } } } })

    -- ========= [A]ct     =========
    local err = builtin.resume({ harness = harness.PI, last = false })

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.open_calls)
    assert.equal(harness.PI, env.provider.open_calls[1].cmd)
    assert.same({ "--resume" }, env.provider.open_calls[1].args)
    assert.is_true(env.provider.open_calls[1].focus)
  end)

  it("launches PI with --continue", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()

    -- ========= [A]ct     =========
    local err = builtin.resume({ harness = harness.PI, last = true })

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.open_calls)
    assert.same({ "--continue" }, env.provider.open_calls[1].args)
    assert.is_true(env.provider.open_calls[1].focus)
  end)

  it("launches ANTIGRAVITY with --continue", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()

    -- ========= [A]ct     =========
    local err = builtin.resume({ harness = harness.ANTIGRAVITY, last = true })

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.open_calls)
    assert.same({ "--continue" }, env.provider.open_calls[1].args)
    assert.is_true(env.provider.open_calls[1].focus)
  end)

  it("launches OPENCODE with --continue", function()
    -- ========= [A]rrange =========
    local env = setup_with_deps()

    -- ========= [A]ct     =========
    local err = builtin.resume({ harness = harness.OPENCODE, last = true })

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(1, #env.provider.open_calls)
    assert.same({ "--continue" }, env.provider.open_calls[1].args)
    assert.is_true(env.provider.open_calls[1].focus)
  end)

  for _, cmd in ipairs({ harness.ANTIGRAVITY, harness.OPENCODE }) do
    it("sends /resume to an active " .. cmd .. " session", function()
      -- ========= [A]rrange =========
      local env = setup_terminal({ profiles = { default = { launch = { cmd = cmd } } } })

      -- ========= [A]ct     =========
      local err = builtin.resume({ harness = cmd, last = false })
      run_deferred(env.fake_vim, 3)

      -- ========= [A]ssert  =========
      assert.is_nil(err)
      assert.equal(1, #env.provider.open_calls)
      assert.equal(cmd, env.provider.open_calls[1].cmd)
      assert.equal(1, #env.provider.send_calls)
      assert.equal("\27[200~/resume\27[201~", env.provider.send_calls[1].text)
      assert.equal(1, #env.fake_vim._feedkeys_calls)
      assert.equal("<termcoded:<CR>>", env.fake_vim._feedkeys_calls[1].keys)
      assert.equal(0, #env.fake_vim._deferred)
    end)
  end

  it("closes a stale session before launching a resume process", function()
    -- ========= [A]rrange =========
    local env = setup_terminal()
    local stale_handle = env.store.get_active().handle
    stale_handle.alive = false

    -- ========= [A]ct     =========
    local err = builtin.resume({ harness = harness.CODEX })

    -- ========= [A]ssert  =========
    assert.is_nil(err)
    assert.equal(2, #env.provider.open_calls)
    assert.equal(1, #env.provider.close_calls)
    assert.same(stale_handle, env.provider.close_calls[1])
    assert.same({ "resume" }, env.provider.open_calls[2].args)
    assert.equal(0, #env.provider.send_calls)
  end)
end)
