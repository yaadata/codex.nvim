describe("codex.internal.async", function()
  local original_vim_async
  local original_loaded

  before_each(function()
    original_vim_async = rawget(vim, "async")
    original_loaded = package.loaded["codex.internal.async"]
    package.loaded["codex.internal.async"] = nil
  end)

  after_each(function()
    rawset(vim, "async", original_vim_async)
    package.loaded["codex.internal.async"] = original_loaded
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
    local mod = require("codex.internal.async")

    -- ========= [A]ssert  =========
    assert.equal(stub_async, mod)
  end)

  it("selects native vim.async on Neovim 0.13+ and vendored async.nvim on 0.12", function()
    -- ========= [A]ct     =========
    local mod = require("codex.internal.async")

    -- ========= [A]ssert  =========
    if vim.fn.has("nvim-0.13") == 1 then
      assert.equal(vim.async, mod)
    else
      assert.equal(require("codex._vendor.async"), mod)
    end
  end)

  it("falls back to vendored async.nvim when vim.async is not a valid async table", function()
    -- ========= [A]rrange =========
    rawset(vim, "async", { not_run = true })
    local vendored = require("codex._vendor.async")

    -- ========= [A]ct     =========
    local mod = require("codex.internal.async")

    -- ========= [A]ssert  =========
    assert.equal(vendored, mod)
  end)

  it("falls back to vendored async.nvim when vim.async is missing required functions", function()
    -- ========= [A]rrange =========
    rawset(vim, "async", {
      run = function() end,
      sleep = function() end,
    })
    local vendored = require("codex._vendor.async")

    -- ========= [A]ct     =========
    local mod = require("codex.internal.async")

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
    local vendored = require("codex._vendor.async")

    -- ========= [A]ct     =========
    local mod = require("codex.internal.async")

    -- ========= [A]ssert  =========
    assert.equal(vendored, mod)
  end)

  it("runs async.run and async.sleep and resolves via task:wait()", function()
    -- ========= [A]rrange =========
    local async = require("codex.internal.async")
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
