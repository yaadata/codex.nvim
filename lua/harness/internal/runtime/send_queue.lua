---@class harness.SendQueue
local M = {}

local async_mod = require("harness.internal.async")
local logger = require("harness.logger")
local result = require("harness.enums.send_result")

---@class harness.SendQueue
local Queue = {}
Queue.__index = Queue

--- Schedule a detached retry flush of the queue if one is not already pending.
---@param self harness.SendQueue
---@return nil
local function schedule_flush(self)
  if self._flush_scheduled then
    return
  end

  self._flush_scheduled = true
  local generation = self._generation
  local worker
  worker = self._async.run(function()
    self._async.sleep(self._retry_interval_ms)
    if self._generation ~= generation or self._flush_task ~= worker then
      return
    end
    self._flush_task = nil
    self._flush_scheduled = false
    self:_flush()
  end)
  if type(worker.detach) == "function" then
    worker:detach()
  end
  self._flush_task = worker
end

--- Drain queued items by calling the process callback; stop on retry and reschedule.
---@return nil
function Queue:_flush()
  if self._flush_active then
    return
  end

  self._flush_active = true
  local generation = self._generation
  while true do
    local item = self._items[1]
    if not item then
      break
    end

    local ok, outcome = pcall(self._process, item)
    if self._generation ~= generation then
      self._flush_active = false
      return
    end

    if not ok then
      logger.error("send queue processor failed: %s", tostring(outcome))
      if self._items[1] == item then
        table.remove(self._items, 1)
      end
    elseif outcome == result.RETRY then
      break
    elseif self._items[1] == item then
      table.remove(self._items, 1)
    end
  end

  self._flush_active = false
  if #self._items > 0 then
    schedule_flush(self)
  end
end

--- Attempt to send an item immediately; queue it for retry if the processor requests it.
---@param item table
---@return boolean ok
---@return string|nil err
function Queue:submit(item)
  local ok, outcome, err = pcall(self._process, item)
  if not ok then
    return false, tostring(outcome)
  end
  if outcome == result.SENT then
    return true
  end

  if outcome == result.DROP then
    return false, err
  end

  table.insert(self._items, item)
  schedule_flush(self)
  return true
end

--- Return the number of pending queued items.
---@return integer
function Queue:pending_count()
  return #self._items
end

--- Clear all queued items, cancel any pending flush worker, and reset flush state.
---@return nil
function Queue:reset()
  self._generation = self._generation + 1
  self._items = {}
  self._flush_scheduled = false
  self._flush_active = false
  local worker = self._flush_task
  self._flush_task = nil
  if worker and type(worker.close) == "function" then
    worker:close()
  end
end

--- Create a new send queue with the given options.
---@param opts harness.SendQueueOpts
---@return harness.SendQueue
function M.new(opts)
  return setmetatable({
    _async = opts.async or async_mod,
    _retry_interval_ms = opts.retry_interval_ms,
    _process = opts.process,
    _items = {},
    _flush_scheduled = false,
    _flush_active = false,
    _flush_task = nil,
    _generation = 0,
  }, Queue)
end

return M
