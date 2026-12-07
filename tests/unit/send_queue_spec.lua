local helpers = require("tests.unit.helpers.init_spec_helpers")

local function make_nested_queue(send_queue, fake_async)
  local nested_ready = false
  local sent = {}
  local queue

  queue = send_queue.new({
    async = fake_async,
    retry_interval_ms = 25,
    process = function(item)
      if item.text == "first" and not item.retried then
        item.retried = true
        return "retry"
      end

      if item.text == "first" then
        queue:submit({ text = "nested" })
        table.insert(sent, "first")
        return "sent"
      end

      if item.text == "nested" and not nested_ready then
        return "retry"
      end

      table.insert(sent, item.text)
      return "sent"
    end,
  })

  return queue, sent, function(value)
    nested_ready = value
  end
end

describe("harness.internal.runtime.send_queue", function()
  before_each(function()
    package.loaded["harness.internal.runtime.send_queue"] = nil
  end)

  it("returns true without scheduling when process sends immediately", function()
    -- ========= [A]rrange =========
    local send_queue = require("harness.internal.runtime.send_queue")
    local fake_async = helpers.make_fake_async()
    local calls = 0
    local queue = send_queue.new({
      async = fake_async,
      retry_interval_ms = 25,
      process = function()
        calls = calls + 1
        return "sent"
      end,
    })

    -- ========= [A]ct     =========
    local ok, err = queue:submit({ text = "hello" })

    -- ========= [A]ssert  =========
    assert.is_true(ok)
    assert.is_nil(err)
    assert.equal(1, calls)
    assert.equal(0, #fake_async._pending)
  end)

  it("returns false with error when process drops immediately", function()
    -- ========= [A]rrange =========
    local send_queue = require("harness.internal.runtime.send_queue")
    local fake_async = helpers.make_fake_async()
    local queue = send_queue.new({
      async = fake_async,
      retry_interval_ms = 25,
      process = function()
        return "drop", "boom"
      end,
    })

    -- ========= [A]ct     =========
    local ok, err = queue:submit({ text = "hello" })

    -- ========= [A]ssert  =========
    assert.is_false(ok)
    assert.equal("boom", err)
    assert.equal(0, #fake_async._pending)
  end)

  it("schedules a single timer while retrying", function()
    -- ========= [A]rrange =========
    local send_queue = require("harness.internal.runtime.send_queue")
    local fake_async = helpers.make_fake_async()
    local queue = send_queue.new({
      async = fake_async,
      retry_interval_ms = 25,
      process = function()
        return "retry"
      end,
    })
    queue:submit({ text = "first" })

    -- ========= [A]ct     =========
    queue:submit({ text = "second" })

    -- ========= [A]ssert  =========
    assert.equal(1, #fake_async._pending)
    assert.equal(25, fake_async._pending[1].delay_ms)
  end)

  it("flushes queued items in FIFO order", function()
    -- ========= [A]rrange =========
    local send_queue = require("harness.internal.runtime.send_queue")
    local fake_async = helpers.make_fake_async()
    local ready = false
    local sent = {}
    local queue = send_queue.new({
      async = fake_async,
      retry_interval_ms = 25,
      process = function(item)
        if not ready then
          return "retry"
        end
        table.insert(sent, item.text)
        return "sent"
      end,
    })
    queue:submit({ text = "first" })
    queue:submit({ text = "second" })
    ready = true

    -- ========= [A]ct     =========
    local did_run = fake_async._run_next_sleep()

    -- ========= [A]ssert  =========
    assert.is_true(did_run)
    assert.same({ "first", "second" }, sent)
  end)

  it("queues nested submit for later retry during flush without re-entrant corruption", function()
    -- ========= [A]rrange =========
    local send_queue = require("harness.internal.runtime.send_queue")
    local fake_async = helpers.make_fake_async()
    local queue, sent = make_nested_queue(send_queue, fake_async)
    queue:submit({ text = "first" })

    -- ========= [A]ct     =========
    local did_run = fake_async._run_next_sleep()

    -- ========= [A]ssert  =========
    assert.is_true(did_run)
    assert.same({ "first" }, sent)
    assert.equal(1, #fake_async._pending)
  end)

  it("flushes nested submit on a later retry", function()
    -- ========= [A]rrange =========
    local send_queue = require("harness.internal.runtime.send_queue")
    local fake_async = helpers.make_fake_async()
    local queue, sent, set_nested_ready = make_nested_queue(send_queue, fake_async)
    queue:submit({ text = "first" })
    fake_async._run_next_sleep()
    set_nested_ready(true)

    -- ========= [A]ct     =========
    local did_run = fake_async._run_next_sleep()

    -- ========= [A]ssert  =========
    assert.is_true(did_run)
    assert.same({ "first", "nested" }, sent)
  end)

  it("reset clears queued items and flush flags", function()
    -- ========= [A]rrange =========
    local send_queue = require("harness.internal.runtime.send_queue")
    local fake_async = helpers.make_fake_async()
    local queue = send_queue.new({
      async = fake_async,
      retry_interval_ms = 25,
      process = function()
        return "retry"
      end,
    })
    queue:submit({ text = "first" })

    -- ========= [A]ct     =========
    queue:reset()

    -- ========= [A]ssert  =========
    assert.equal(0, #queue._items)
    assert.is_false(queue._flush_active)
    assert.is_false(queue._flush_scheduled)
    assert.is_nil(queue._flush_task)
  end)

  it("ignores stale deferred flush after reset", function()
    -- ========= [A]rrange =========
    local send_queue = require("harness.internal.runtime.send_queue")
    local fake_async = helpers.make_fake_async()
    local queue = send_queue.new({
      async = fake_async,
      retry_interval_ms = 25,
      process = function()
        return "retry"
      end,
    })
    queue:submit({ text = "first" })
    queue:reset()

    -- ========= [A]ct     =========
    local did_run = fake_async._run_next_sleep()

    -- ========= [A]ssert  =========
    assert.is_true(did_run)
    assert.equal(0, #queue._items)
    assert.equal(0, #fake_async._pending)
  end)
end)
