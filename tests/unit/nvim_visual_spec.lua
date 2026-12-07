local helpers = require("tests.unit.helpers.init_spec_helpers")

describe("harness.internal.nvim.visual", function()
  local visual = require("harness.internal.nvim.visual")
  local CTRL_V = string.char(22)

  it("sends escape when mode is charwise visual", function()
    -- ========= [A]rrange =========
    local fake_vim = helpers.make_fake_vim()
    fake_vim.fn.mode = function()
      return "v"
    end

    -- ========= [A]ct     =========
    local ok = visual.exit_visual_mode_if_active(fake_vim)

    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.equal(1, #fake_vim._input_calls)
    assert.equal("<termcoded:<Esc>>", fake_vim._input_calls[1].keys)
  end)

  it("sends escape when mode is linewise visual", function()
    -- ========= [A]rrange =========
    local fake_vim = helpers.make_fake_vim()
    fake_vim.fn.mode = function()
      return "V"
    end

    -- ========= [A]ct     =========
    local ok = visual.exit_visual_mode_if_active(fake_vim)

    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.equal(1, #fake_vim._input_calls)
    assert.equal("<termcoded:<Esc>>", fake_vim._input_calls[1].keys)
  end)

  it("sends escape when mode is blockwise visual", function()
    -- ========= [A]rrange =========
    local fake_vim = helpers.make_fake_vim()
    fake_vim.fn.mode = function()
      return CTRL_V
    end

    -- ========= [A]ct     =========
    local ok = visual.exit_visual_mode_if_active(fake_vim)

    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.equal(1, #fake_vim._input_calls)
    assert.equal("<termcoded:<Esc>>", fake_vim._input_calls[1].keys)
  end)

  it("does nothing when mode is not visual", function()
    -- ========= [A]rrange =========
    local fake_vim = helpers.make_fake_vim()
    fake_vim.fn.mode = function()
      return "n"
    end

    -- ========= [A]ct     =========
    local ok = visual.exit_visual_mode_if_active(fake_vim)

    -- ========= [A]ssert  =========
    assert.is_false(ok)
    assert.equal(0, #fake_vim._input_calls)
  end)

  it("does nothing when mode probe fails", function()
    -- ========= [A]rrange =========
    local fake_vim = helpers.make_fake_vim()
    fake_vim.fn.mode = function()
      error("mode unavailable")
    end

    -- ========= [A]ct     =========
    local ok = visual.exit_visual_mode_if_active(fake_vim)

    -- ========= [A]ssert  =========
    assert.is_false(ok)
    assert.equal(0, #fake_vim._input_calls)
  end)
end)
