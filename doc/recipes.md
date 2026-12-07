# Recipes

- [Context](#context)
- [Custom Neovim Commands](#custom-neovim-commands)
- [Lua API Recipes](#lua-api-recipes)
  - [Disable spellcheck in harness terminal buffers](#disable-spellcheck)
  - [Send arbitrary text from a normal-mode keymap](#send-arbitrary-text)
  - [Insert a skill invocation from a normal-mode keymap](#send-skill)
  - [Prompt for text, then send it to the harness](#prompt-and-send)
  - [Send a visual selection, then add a follow-up instruction](#send-selection-follow-up)
  - [Copy the current prompt input](#copy-prompt-input)
  - [Copy the latest harness response with `/copy`](#copy-latest-response)
- [Integrations](#integrations)
  - [`oil.nvim`](#oilnvim)

### Context

Most user-facing examples now live in `:help harness.nvim`, especially:

- `|harness-nvim-install|`
- `|harness-nvim-setup|`
- `|harness-nvim-keymaps|`
- `|harness-nvim-examples|`

Use the helpfile for the lazy.nvim setup example, terminal keymap examples, and
slash-command examples.

This Markdown page is kept for custom command patterns and integration-specific
examples that are easier to scan outside the helpfile.

<a id="custom-neovim-commands"></a>

## Custom Neovim Commands

`harness.nvim` does not register Neovim user commands (`:Harness*`) out of the box.
If you want ex-commands alongside (or instead of) keymaps, register your own
with `vim.api.nvim_create_user_command` on top of `require("harness")` and
`require("harness.builtin")`.

Define them in your Neovim config (for example inside your `lazy.nvim` `config`
function after `require("harness").setup(opts)`):

```lua
local harness = require("harness")
local builtin = require("harness.builtin")

-- Session lifecycle
vim.api.nvim_create_user_command("Harness", function(opts)
  if opts.bang then
    harness.session.open(true)
  else
    harness.session.toggle()
  end
end, {
  desc = "Toggle harness terminal (use ! to force open and focus)",
  bang = true,
  nargs = 0,
})

vim.api.nvim_create_user_command("HarnessFocus", function()
  harness.session.focus()
end, {
  desc = "Focus the harness terminal, starting it if needed",
  nargs = 0,
})

vim.api.nvim_create_user_command("HarnessTeardown", function()
  harness.session.teardown()
end, {
  desc = "Teardown the active harness terminal session",
  nargs = 0,
})

-- Terminal input and prompt builder
vim.api.nvim_create_user_command("HarnessClearInput", function()
  harness.input.clear()
end, {
  desc = "Clear the active harness terminal input line",
  nargs = 0,
})

vim.api.nvim_create_user_command("HarnessSendFile", function()
  harness.prompt_builder.clear()
  local ok, err = harness.prompt_builder.add_file()
  if not ok then
    vim.notify(err, vim.log.levels.ERROR)
    return
  end
  harness.prompt_builder.send()
end, {
  desc = "Send current buffer path to harness as an @path reference",
  nargs = 0,
})

vim.api.nvim_create_user_command("HarnessSendSelection", function(opts)
  if opts.range == 0 then
    vim.notify("HarnessSendSelection requires a visual range", vim.log.levels.ERROR)
    return
  end
  harness.prompt_builder.clear()
  local ok, err = harness.prompt_builder.add_selection({
    line1 = opts.line1,
    line2 = opts.line2,
  })
  if not ok then
    vim.notify(err, vim.log.levels.ERROR)
    return
  end
  harness.prompt_builder.send()
end, {
  desc = "Send visual selection range to harness",
  nargs = 0,
  range = true,
})

-- Agent-specific builtins (Codex CLI)
vim.api.nvim_create_user_command("CodexMentionFile", function(opts)
  local path = opts.args ~= "" and opts.args or nil
  builtin.mention_file(path)
end, {
  desc = "Mention a file in Codex via /mention",
  nargs = "?",
  complete = "file",
})

vim.api.nvim_create_user_command("CodexMentionDirectory", function(opts)
  local path = opts.args ~= "" and opts.args or nil
  builtin.mention_directory(path)
end, {
  desc = "Mention a directory in Codex via /mention",
  nargs = "?",
  complete = "dir",
})

-- Slash-command wrappers (Codex CLI — requires `launch.cmd = "codex"`)
vim.api.nvim_create_user_command("CodexReview", function(opts)
  builtin.execute_slash_command({
    command = "review",
    args = opts.args,
  })
end, {
  desc = "Run Codex /review (or /review <instructions>)",
  nargs = "*",
})
```

For more slash-command wrapper examples, see `|harness-nvim-examples|`.

## Lua API Recipes

These recipes build custom editor keymaps on top of the public Lua API
documented in `:help harness.nvim`, especially `|harness.prompt_builder.send|`,
`|harness.builtin.format_skill|`, `|harness.builtin.execute_slash_command|`,
`|harness.input.copy|`, and `|harness-nvim-keymaps|`.

<a id="disable-spellcheck"></a>

### Disable spellcheck in harness terminal buffers

Use lifecycle hooks when you want editor-local behavior applied whenever a harness
terminal is opened or restored.

```lua
local function disable_spell(ctx)
  if type(ctx.winid) == "number" and vim.api.nvim_win_is_valid(ctx.winid) then
    vim.wo[ctx.winid].spell = false
    return
  end

  if type(ctx.bufnr) ~= "number" then
    return
  end

  for _, winid in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_buf(winid) == ctx.bufnr then
      vim.wo[winid].spell = false
    end
  end
end
require("harness").setup({
  hooks = {
    on_terminal_open = disable_spell,
    on_terminal_restore = disable_spell,
  },
})
```

<a id="send-arbitrary-text"></a>

### Send arbitrary text from a normal-mode keymap

Use `require("harness").prompt_builder` when you want a keymap to write text
directly into the active harness prompt.

```lua
vim.keymap.set("n", "<leader>aw", function()
  local prompt = require("harness").prompt_builder
  prompt.clear()
  local ok, err = prompt.add("Write a failing test for the current buffer")
  if ok then
    ok, err = prompt.send()
  end
  if not ok then
    vim.notify(
      ("Harness: failed to send text%s"):format(err and (": " .. err) or ""),
      vim.log.levels.ERROR
    )
  end
end, { desc = "Harness: Write a test" })
```

<a id="send-skill"></a>

### Insert a skill invocation from a normal-mode keymap

Use `require("harness.builtin").format_skill()` with `prompt_builder` to insert
a skill invocation without submitting the prompt. Pass plugin-provided skills as
separate `plugin` and `name` fields; omit `plugin` for a standalone skill.

```lua
vim.keymap.set("n", "<leader>ac", function()
  local skill, err = require("harness.builtin").format_skill({
    plugin = "code",
    name = "comment",
  })
  if err then
    vim.notify("Harness: failed to format skill: " .. err, vim.log.levels.ERROR)
    return
  end

  local prompt = require("harness").prompt_builder
  prompt.clear()
  local ok, send_err = prompt.add(skill)
  if ok then
    ok, send_err = prompt.send()
  end
  if not ok then
    vim.notify(
      ("Harness: failed to insert skill%s"):format(send_err and (": " .. send_err) or ""),
      vim.log.levels.ERROR
    )
  end
end, { desc = "Harness: Insert comment skill" })
```

<a id="prompt-and-send"></a>

### Prompt for text, then send it to the harness

This pattern is useful when the prompt should be decided at runtime instead of
hardcoded into the keymap.

```lua
vim.keymap.set("n", "<leader>ap", function()
  vim.ui.input({ prompt = "Send to harness: " }, function(input)
    if not input or input == "" then
      return
    end
    local harness = require("harness")
    local ok, err = harness.prompt_builder.add(input)
    if not ok then
      vim.notify(
        ("Harness: failed to send text%s"):format(err and (": " .. err) or ""),
        vim.log.levels.ERROR
      )
    end
  end)
end, { desc = "Harness: Prompt and send" })
```

<a id="send-selection-follow-up"></a>

### Send a visual selection, then add a follow-up instruction

This mirrors the pattern from a real user config: send the selected code first,
append an instruction, then submit the prompt explicitly.

```lua
vim.keymap.set("x", "<leader>ar", function()
  local harness = require("harness")
  local ok, err = harness.prompt_builder.add_selection()
  if not ok then
    vim.notify(
      ("Harness: failed to collect selection%s"):format(err and (": " .. err) or ""),
      vim.log.levels.ERROR
    )
    return
  end

  ok, err = harness.prompt_builder.add("$code-review the current selection ")
  if not ok then
    vim.notify(
      ("Harness: failed to send follow-up text%s"):format(err and (": " .. err) or ""),
      vim.log.levels.ERROR
    )
    return
  end

  ok, err = harness.prompt_builder.submit()
  if not ok then
    vim.notify(
      ("Harness: failed to submit input%s"):format(err and (": " .. err) or ""),
      vim.log.levels.ERROR
    )
  end
end, { desc = "Harness: Review selection" })
```

<a id="copy-prompt-input"></a>

### Copy the current prompt input

`input.copy()` copies whatever is currently typed in the harness prompt into the
unnamed register.

```lua
vim.keymap.set("n", "<leader>ayi", function()
  local ok, err = require("harness").input.copy()
  if not ok then
    vim.notify(
      ("Harness: failed to copy prompt input%s"):format(err and (": " .. err) or ""),
      vim.log.levels.ERROR
    )
  end
end, { desc = "Harness: Copy prompt input" })
```

<a id="copy-latest-response"></a>

### Copy the latest harness response with `/copy`

Use the slash-command wrapper when you want the same flow as typing `/copy`
inside the terminal. On Neovim 0.13+ you can use native `vim.async`; on Neovim
0.12 install [`lewis6991/async.nvim`](https://github.com/lewis6991/async.nvim)
and fall back with `local async = vim.async or require("async")`.

```lua
vim.keymap.set("n", "<leader>ayr", function()
  local harness = require("harness")
  local builtin = require("harness.builtin")
  local async = vim.async or require("async")
  local err = builtin.execute_slash_command({ command = "copy" })
  if err then
    vim.notify(
      ("Harness: failed to copy latest response: %s"):format(err),
      vim.log.levels.ERROR
    )
    return
  end

  async.run(function()
    async.sleep(350)
    if harness.session.is_focused() then
      harness.session.unfocus()
    end
  end)
end, { desc = "Harness: Copy latest response" })
```

## Integrations

### `oil.nvim`

This example shows how to trigger `harness.nvim` actions from
[`oil.nvim`](https://github.com/stevearc/oil.nvim) keymaps while browsing files
inside Oil's floating window.

<details>
<summary>Config</summary>

```lua
return {
  "stevearc/oil.nvim",
  opts = {},
  dependencies = {
    "nvim-tree/nvim-web-devicons",
    { "echasnovski/mini.icons", opts = {} },
    "yaadata/harness.nvim",
  },
  config = function()
    local oil = require("oil")
    -- Uses native `vim.async` on Neovim 0.13+, or `lewis6991/async.nvim` on 0.12.
    local async = vim.async or require("async")
    local function warn(msg)
      vim.notify(msg, vim.log.levels.WARN)
    end

    oil.setup({
      keymaps = {
        -- Codex CLI `/mention` mappings (requires `launch.cmd = "codex"`)
        ["<A-m>"] = {
          desc = "Codex: Mention selected file",
          mode = "n",
          callback = function()
            local entry = oil.get_cursor_entry()
            local dir = oil.get_current_dir(0)
            if not entry or not dir then
              warn("Oil: unable to resolve selected file")
              return
            end
            if entry.type == "directory" then
              warn("Oil: selected entry is a directory; use Alt+Shift+M")
              return
            end

            local err = require("harness.builtin").mention_file(dir .. entry.name)
            if err ~= nil then
              warn(string.format("Oil: failed to mention file (%s)", err or "unknown error"))
              return
            end

            async.run(function()
              async.sleep(500)
              oil.toggle_float(dir)
            end)
          end,
        },
        ["<A-S-m>"] = {
          desc = "Codex: Mention current directory",
          mode = "n",
          callback = function()
            local dir = oil.get_current_dir(0)
            if not dir then
              warn("Oil: unable to resolve current directory")
              return
            end

            local err = require("harness.builtin").mention_directory(dir)
            if err ~= nil then
              warn(string.format("Oil: failed to mention directory (%s)", err or "unknown error"))
              return
            end

            async.run(function()
              async.sleep(500)
              oil.toggle_float(dir)
            end)
          end,
        },
        ["<A-s>"] = {
          desc = "Harness: send selected file @reference",
          mode = "n",
          callback = function()
            local entry = oil.get_cursor_entry()
            local dir = oil.get_current_dir(0)
            if not entry or not dir then
              warn("Oil: unable to resolve selected file")
              return
            end
            if entry.type == "directory" then
              warn("Oil: selected entry is a directory; use Alt+Shift+M")
              return
            end

            local fp = dir .. entry.name
            local harness = require("harness")
            local ok, err = harness.prompt_builder.add_file({
              path = fp,
            })
            if not ok then
              warn(string.format("Oil: failed to send file reference (%s)", err or "unknown error"))
              return
            end
            ok, err = harness.prompt_builder.send()
            if not ok then
              warn(string.format("Oil: failed to send file reference (%s)", err or "unknown error"))
              return
            end

            vim.notify(string.format("Sent @%s to harness.nvim", fp))
          end,
        },
      },
    })
  end,
}
```

</details>
