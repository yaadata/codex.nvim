---@class harness.Formatter
local M = {}

---@class harness.SelectionSpec
---@field filepath string
---@field start_line integer
---@field end_line integer
---@field filetype string
---@field lines string[]|string|nil nil when the caller requested a reference only

--- Return the length of the longest consecutive backtick run in a string.
---@param text string
---@return integer
local function longest_backtick_run(text)
  local longest = 0
  for run in text:gmatch("`+") do
    if #run > longest then
      longest = #run
    end
  end
  return longest
end

--- Convert a string, table of lines, or nil into a single string.
---@param lines string[]|string|nil
---@return string
local function normalize_lines(lines)
  if type(lines) == "string" then
    return lines
  end

  if type(lines) == "table" then
    return table.concat(lines, "\n")
  end

  return ""
end

--- Format a code selection as a `@path#L1-L2` reference, with a fenced Markdown
--- code block appended when `spec.lines` is present.
---@param spec? harness.SelectionSpec
---@return string payload
function M.format_selection(spec)
  spec = spec or {}

  local filepath = spec.filepath or ""
  local start_line = spec.start_line or 0
  local end_line = spec.end_line or 0
  local filetype = spec.filetype or ""

  local location
  if start_line == end_line then
    location = string.format("@%s#L%d", filepath, start_line)
  else
    location = string.format("@%s#L%d-%d", filepath, start_line, end_line)
  end

  if spec.lines == nil then
    return location .. "\n"
  end

  local content = normalize_lines(spec.lines)
  local fence_size = math.max(3, longest_backtick_run(content) + 1)
  local fence = string.rep("`", fence_size)
  local language = filetype ~= "" and filetype or "text"

  return string.format("%s\n\n%s%s\n%s\n%s\n", location, fence, language, content, fence)
end

--- Format an ACP file reference for the current buffer.
---@param filepath string
---@return string payload
function M.format_buffer_ref(filepath)
  return string.format("@%s ", filepath)
end

return M
