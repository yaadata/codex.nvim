# harness.nvim

<!-- panvimdoc-ignore-start -->

<p align="center">
    <img src="logo.svg" width="288" alt="harness.nvim logo" />
</p>

<div align="center" >

<i>Bringing Coding Harnesses to Neovim</i>

![any agent within neovim session](images/harness.png "harness.nvim")

| **Primary home:** [Codeberg](https://codeberg.org/yaadata/harness.nvim) | Mirrored on [GitHub](https://github.com/yaadata/harness.nvim) |
| :---------------------------------------------------------------------: | :-----------------------------------------------------------: |

</div>

<!-- panvimdoc-ignore-end -->

## Features

- Compose workflows directly in Lua with `session`, `profiles`,
  `prompt_builder`, `input`, and `logs` APIs.
- Switch between multiple coding agents (Claude Code, Codex, Pi, Antigravity,
  OpenCode, or any CLI) with named launch profiles.
- Use `harness.builtin` for terminal keymap helpers, slash commands, skill
  formatting, file/directory mentions, resume flows, and focus-preserving
  one-off actions.
- Run with the native terminal provider (`vsplit`, `hsplit`, `float`) or
  `snacks.terminal`.

## Requirements

- Neovim >= 0.12.0
- `claude` available on your `PATH` (or configure `launch.cmd`)

<!-- panvimdoc-ignore-start -->

> [!CAUTION]
> You are reading the `main` branch README. Install details may differ from
> tagged releases. The current v2 beta release tag is
> [`2.0.0-beta.7`](https://codeberg.org/yaadata/harness.nvim/src/tag/v2.0.0-beta.7).
> For version-accurate instructions, read the README for your target tag from
> [Codeberg releases](https://codeberg.org/yaadata/harness.nvim/releases).

<!-- panvimdoc-ignore-end -->

## Install

<details>
<summary>lazy.nvim</summary>

```lua
{
  url = "https://codeberg.org/yaadata/harness.nvim.git",
  version = "2.0.0-beta.7",
  lazy = false,
  opts = {},
  config = function(_, opts)
    require("harness").setup(opts)
  end,
}
```

This configuration supports `:Lazy reload harness.nvim`. Reload closes any
active harness terminal.

</details>

## Quickstart

`harness.nvim` does not register `:Harness*` user commands by default. Most of
the plugin's workflow comes from binding keymaps to `require("harness")` and
`require("harness.builtin")`.

```lua
local harness = require("harness")
harness.setup({})

-- Toggle the active agent terminal
vim.keymap.set({ "n", "v" }, "<C-\\>", harness.session.toggle, { desc = "Harness: Toggle" })

-- Send the current buffer path as an @path reference
vim.keymap.set("n", "<leader>as", function()
  harness.prompt_builder.add_file()
  harness.prompt_builder.send()
end, { desc = "Harness: Send file" })

-- Send the current visual selection range
vim.keymap.set("x", "<leader>as", function()
  harness.prompt_builder.add_selection()
  harness.prompt_builder.send()
end, { desc = "Harness: Send selection" })

-- Switch to another configured profile
vim.keymap.set("n", "<leader>ap", function()
  harness.profiles.set_active("codex")
end, { desc = "Harness: Switch to Codex" })
```

## Example Setups

These examples assume [lazy.nvim](https://github.com/folke/lazy.nvim).

<details>
<summary><b>Minimal</b></summary>

```lua
{
  url = "https://codeberg.org/yaadata/harness.nvim.git",
  version = "2.0.0-beta.7",
  lazy = false,
  keys = {
    {
      "<C-\\>",
      function()
        require("harness").session.toggle()
      end,
      mode = { "n", "v" },
      desc = "Harness: Toggle terminal",
    },
    {
      "<leader>as",
      function()
        local harness = require("harness")
        harness.prompt_builder.add_file()
        harness.prompt_builder.send()
      end,
      mode = "n",
      desc = "Harness: Send current file",
    },
    {
      "<leader>as",
      function()
        local harness = require("harness")
        harness.prompt_builder.add_selection()
        harness.prompt_builder.send()
      end,
      mode = "x",
      desc = "Harness: Send visual selection",
    },
    {
      "<leader>ax",
      function()
        require("harness").session.teardown()
      end,
      mode = { "n", "v" },
      desc = "Harness: Teardown session",
    },
  },
  config = function()
    local km = require("harness.builtin").keymaps
    require("harness").setup({
      profiles = {
        default = {
          launch = { cmd = "claude" },
          terminal = {
            keymaps = {
              ["<C-\\>"] = { mode = { "t", "n" }, action = km.toggle },
              ["<C-g>"] = { mode = { "t", "n" }, action = km.unfocus },
              ["<M-BS>"] = { mode = { "t", "n" }, action = km.clear_input },
              ["<C-x>"] = { mode = { "t", "n" }, action = km.teardown },
            },
          },
        },
      },
    })
  end,
}
```

</details>

<details>
<summary><b>Multi-Profile Setup</b></summary>

Configure multiple agents with shared terminal keymaps, per-profile global
keymaps, and different window layouts:

```lua
{
  url = "https://codeberg.org/yaadata/harness.nvim.git",
  version = "2.0.0-beta.7",
  lazy = false,
  keys = {
    {
      "<C-\\>",
      function()
        require("harness").session.toggle()
      end,
      mode = { "n", "v" },
      desc = "Harness: Toggle terminal",
    },
    {
      "<leader>ao",
      function()
        require("harness").session.open(true)
      end,
      mode = { "n", "v" },
      desc = "Harness: Open and focus",
    },
    {
      "<leader>af",
      function()
        require("harness").session.focus()
      end,
      mode = { "n", "v" },
      desc = "Harness: Focus terminal",
    },
    {
      "<leader>ar",
      function()
        require("harness").session.restore()
      end,
      mode = { "n", "v" },
      desc = "Harness: Restore terminal size",
    },
    {
      "<leader>ax",
      function()
        require("harness").session.teardown()
      end,
      mode = { "n", "v" },
      desc = "Harness: Teardown session",
    },
    {
      "<leader>aX",
      function()
        require("harness").session.teardown_all()
      end,
      mode = { "n", "v" },
      desc = "Harness: Teardown all sessions",
    },
    {
      "<leader>as",
      function()
        local harness = require("harness")
        harness.prompt_builder.add_file()
        harness.prompt_builder.send()
      end,
      mode = "n",
      desc = "Harness: Send current file",
    },
    {
      "<leader>as",
      function()
        local harness = require("harness")
        harness.prompt_builder.add_selection()
        harness.prompt_builder.send()
      end,
      mode = "x",
      desc = "Harness: Send selection range",
    },
    {
      "<leader>al",
      function()
        local harness = require("harness")
        harness.prompt_builder.add_selection({ include_lines = true })
        harness.prompt_builder.send()
      end,
      mode = { "n", "v" },
      desc = "Harness: Send selection with line contents",
    },
    {
      "<leader>aR",
      function()
        require("harness.builtin").resume({})
      end,
      mode = "n",
      desc = "Harness: Resume session",
    },
  },
  config = function()
    local harness = require("harness")
    local builtin = require("harness.builtin")
    local km = builtin.keymaps

    local default_terminal_keys = {
      ["<C-n>"] = {
        mode = { "t", "n" },
        action = function()
          vim.cmd("stopinsert")
        end,
        desc = "Normal mode",
      },
      ["<M-BS>"] = { mode = { "t", "n" }, action = km.clear_input },
      ["<C-g>"] = { mode = { "t", "n" }, action = km.unfocus },
      ["<C-\\>"] = { mode = { "t", "n" }, action = km.toggle },
      ["<C-x>"] = { mode = { "t", "n" }, action = km.teardown },
      ["<C-h>"] = { mode = { "t", "n" }, action = km.nav_left },
      ["<C-j>"] = { mode = { "t", "n" }, action = km.nav_down },
      ["<C-k>"] = { mode = { "t", "n" }, action = km.nav_up },
      ["<C-l>"] = { mode = { "t", "n" }, action = km.nav_right },
    }

    harness.setup({
      profiles = {
        default = {
          profile_name = "Pi",
          auto_start = false,
          launch = { cmd = { "pi" } },
          terminal = {
            provider = "auto",
            keymaps = default_terminal_keys,
            provider_opts = {
              native = {
                window = "vsplit",
                vsplit = { side = "right", size_pct = 33 },
              },
            },
          },
          keymaps = {
            ["<leader>a/"] = {
              mode = { "n", "v" },
              desc = "Harness: Toggle readonly",
              action = function()
                builtin.one_off(function()
                  harness.prompt_builder.clear()
                  harness.prompt_builder.add("/readonly")
                  harness.prompt_builder.submit()
                end)
              end,
            },
          },
        },
        research = {
          profile_name = "Pi (Research)",
          launch = { cmd = { "pi", "--model", "gpt-6.2-sol", "--thinking", "high" } },
          terminal = {
            provider_opts = {
              native = { window = "float" },
            },
          },
        },
        codex = {
          profile_name = "Codex",
          launch = { cmd = { "codex" } },
          keymaps = {
            ["<leader>ac"] = {
              mode = "n",
              desc = "Harness: Copy latest response",
              action = function()
                builtin.execute_slash_command({ command = "copy" })
              end,
            },
            ["<leader>am"] = {
              mode = "n",
              desc = "Harness: Mute voice mode",
              action = function()
                builtin.one_off(function()
                  harness.input.feedkey("<A-m>")
                end)
              end,
            },
          },
        },
      },
    })
  end,
}
```

</details>

## Configuration

```lua
require("harness").setup({
  profiles = {
    default = {},
    home = {
      profile_name = "Home",
      launch = { cwd = vim.fn.expand("~") },
    },
  },
  log = { level = "warn", verbose = false },
  hooks = {
    on_terminal_open = function(ctx)
      vim.bo[ctx.bufnr].spell = false
    end,
  },
})
```

- **Profile inheritance**: Named profiles inherit `auto_start`, `launch` (`cmd`,
  `cwd`, `env`), and `terminal` from `default` (`terminal.keymaps` replaces
  inherited bindings when supplied). Set `launch.cwd = false` to clear an
  inherited directory and use Neovim's `cwd`.
- **`profile_name`**: Optional display name per profile; defaults to the profile
  key and does not inherit from `default`.
- **Global `keymaps`**: Belong only to the profile that defines them and swap
  automatically when switching profiles.
- **`auto_start`**: Only the active profile auto-starts (without taking focus)
  if no restorable session is found.
- **Full defaults & types**: See
  [defaults.lua](lua/harness/internal/config/defaults.lua) and
  [types.lua](lua/harness/types.lua).

## Lua API

In general, the public API is split across two modules:

- **Core**: `require("harness").{namespace}.{method}(...)`
- **Builtins**: `require("harness.builtin").{method}(...)`

Functions that can fail return `(ok, err)` (`boolean, string|nil`), except
`harness.builtin` helpers which return `err` (`string|nil`, `nil` on success)
unless noted otherwise.

### Core API

<details>
<summary>Core API and Examples</summary>

#### `harness.setup`

Initialize configuration, profiles, lifecycle autocmds, and runtime state.

**API**: `require("harness").setup(opts)`

**`opts?`**: `harness.SetupOpts`

<details>
<summary><b>Examples</b></summary>

```lua
require("harness").setup({
  profiles = {
    default = { launch = { cmd = "claude" } },
  },
})
```

</details>

#### `harness.deactivate`

Stop active keymaps, close all tracked sessions, clear autocmds, and reset
runtime state. Called automatically by `lazy.nvim` on `:Lazy reload`.

**API**: `require("harness").deactivate()`

</details>

### Session API

<details>
<summary>Session API and Examples</summary>

#### `harness.session.open`

Open the active profile's agent terminal.

**API**: `require("harness").session.open(focus, args)`

**`focus?`**: `boolean` (default: `true`)

**`args?`**: `string[]` extra launch arguments overriding configured command
arguments

<details>
<summary><b>Examples</b></summary>

```lua
-- Open and focus
require("harness").session.open(true)

-- Open in background without stealing focus
require("harness").session.open(false)
```

</details>

#### `harness.session.toggle`

Toggle terminal visibility for the active profile, opening a session if none is
running.

**API**: `require("harness").session.toggle()`

#### `harness.session.focus`

Focus the active session, opening one if none is running.

**API**: `require("harness").session.focus()`

#### `harness.session.unfocus`

Return focus to the last remembered non-harness editor window.

**API**: `require("harness").session.unfocus()`

**`returns`**: `boolean` ok, `string?` err

#### `harness.session.teardown`

Close the active profile's terminal session and reset the send queue.

**API**: `require("harness").session.teardown()`

#### `harness.session.teardown_all`

Close all tracked sessions across all profiles without changing the active
profile.

**API**: `require("harness").session.teardown_all()`

#### `harness.session.is_running`

Return whether the active profile has a live terminal session.

**API**: `require("harness").session.is_running()`

**`returns`**: `boolean`

#### `harness.session.is_focused`

Return whether editor focus is currently inside the active profile's terminal.

**API**: `require("harness").session.is_focused()`

**`returns`**: `boolean`

#### `harness.session.is_visible`

Return whether a profile's terminal is displayed on the current tabpage.

**API**: `require("harness").session.is_visible(profile)`

**`profile?`**: `harness.ProfileConfig` (default: active profile)

**`returns`**: `boolean`

#### `harness.session.restore`

Restore a visible terminal to its configured split size or native float
geometry.

**API**: `require("harness").session.restore(profile)`

**`profile?`**: `harness.ProfileConfig` (default: active profile)

<details>
<summary><b>Examples</b></summary>

```lua
-- Restore the active profile's terminal size
require("harness").session.restore()

-- Restore a specific profile's terminal
local profiles = require("harness").profiles.get_profiles()
if require("harness").session.is_visible(profiles.codex) then
  require("harness").session.restore(profiles.codex)
end
```

</details>

</details>

### Profiles API

<details>
<summary>Profiles API and Examples</summary>

#### `harness.profiles.get_active`

Return a copy of the currently active profile configuration.

**API**: `require("harness").profiles.get_active()`

**`returns`**: `harness.ProfileConfig?`

<details>
<summary><b>Examples</b></summary>

```lua
local active = require("harness").profiles.get_active()
if active then
  vim.notify("Active profile: " .. active.profile_name)
end
```

</details>

#### `harness.profiles.set_active`

Switch the active profile without stopping existing sessions, swapping
per-profile global keymaps.

**API**: `require("harness").profiles.set_active(identifier, launch_overrides)`

**`identifier`**: `string` profile key from `setup({ profiles = ... })`

**`launch_overrides?`**: `harness.ProfileLaunch` (`{ cmd?, cwd?, env? }`)

**`returns`**: `boolean` ok, `string?` err

<details>
<summary><b>Examples</b></summary>

```lua
-- Switch to a named profile
local ok, err = require("harness").profiles.set_active("codex")
if not ok then
  vim.notify(err, vim.log.levels.ERROR)
end

-- Switch with a one-time working directory override
require("harness").profiles.set_active("default", {
  cwd = vim.fn.expand("~"),
})
```

</details>

#### `harness.profiles.get_profiles`

Return a map of all resolved profile configurations keyed by profile identifier.

**API**: `require("harness").profiles.get_profiles()`

**`returns`**: `table<string, harness.ProfileConfig>`

</details>

### Prompt Builder API

<details>
<summary>Prompt Builder API and Examples</summary>

#### `harness.prompt_builder.add`

Append a text fragment to the pending prompt buffer.

**API**: `require("harness").prompt_builder.add(text)`

**`text`**: `string`

**`returns`**: `boolean` ok, `string?` err

#### `harness.prompt_builder.add_file`

Format the current buffer (or an explicit buffer/path) as an `@path` reference
and append it to the prompt buffer.

**API**: `require("harness").prompt_builder.add_file(opts)`

**`opts?`**: `table`

- **`bufnr?`**: `integer` buffer number override
- **`path?`**: `string` explicit file path override

**`returns`**: `boolean` ok, `string?` err

<details>
<summary><b>Examples</b></summary>

```lua
local pb = require("harness").prompt_builder
pb.clear()
pb.add("Review this file: ")
local ok, err = pb.add_file()
if ok then
  pb.send()
end
```

</details>

#### `harness.prompt_builder.add_selection`

Format the current visual selection (or an explicit range) and append it to the
prompt buffer.

**API**: `require("harness").prompt_builder.add_selection(opts)`

**`opts?`**: `table`

- **`line1?`**: `integer` start line
- **`line2?`**: `integer` end line
- **`start_col?`**: `integer` start column
- **`end_col?`**: `integer` end column
- **`bufnr?`**: `integer` buffer number override
- **`visual_mode?`**: `string` visual mode override
- **`include_lines?`**: `boolean` include selected line contents when `true`
  (default: `false`, sends `@path#L1-L2` reference only)

**`returns`**: `boolean` ok, `string?` err

<details>
<summary><b>Examples</b></summary>

```lua
-- Send line-range reference only
local pb = require("harness").prompt_builder
pb.add_selection()
pb.send()

-- Include the selected source lines
pb.add_selection({ include_lines = true })
pb.send()
```

</details>

#### `harness.prompt_builder.clear`

Reset the pending prompt buffer.

**API**: `require("harness").prompt_builder.clear()`

**`returns`**: `boolean` ok

#### `harness.prompt_builder.peak`

Return the current list of buffered prompt fragments without clearing them.

**API**: `require("harness").prompt_builder.peak()`

**`returns`**: `string[]`

#### `harness.prompt_builder.join`

Append an array of prompt fragments to the prompt buffer.

**API**: `require("harness").prompt_builder.join(fragments)`

**`fragments`**: `string[]`

#### `harness.prompt_builder.send`

Paste the buffered prompt into the agent terminal using bracketed paste without
pressing Enter.

**API**: `require("harness").prompt_builder.send()`

**`returns`**: `boolean` ok, `string?` err

#### `harness.prompt_builder.submit`

Paste any buffered prompt and press Enter to submit it. If the prompt buffer is
empty, presses Enter on the active terminal input.

**API**: `require("harness").prompt_builder.submit()`

**`returns`**: `boolean` ok, `string?` err

<details>
<summary><b>Examples</b></summary>

```lua
local pb = require("harness").prompt_builder
pb.clear()
pb.add("/readonly")
pb.submit()
```

</details>

</details>

### Input API

<details>
<summary>Input API and Examples</summary>

#### `harness.input.clear`

Send `<C-c>` to clear the active terminal input line.

**API**: `require("harness").input.clear()`

**`returns`**: `boolean` ok, `string?` err

#### `harness.input.copy`

Copy the active terminal input prompt to the unnamed register (`"`).

**API**: `require("harness").input.copy()`

**`returns`**: `boolean` ok, `string?` err

#### `harness.input.get`

Capture and return the active terminal input text.

**API**: `require("harness").input.get()`

**`returns`**: `boolean` ok, `string?` input

#### `harness.input.feedkey`

Send a keystroke sequence directly to the agent terminal buffer, temporarily
focusing and unfocusing if needed.

**API**: `require("harness").input.feedkey(key)`

**`key`**: `string` Neovim key notation (for example `"<A-m>"`)

**`returns`**: `boolean` ok, `string?` err

<details>
<summary><b>Examples</b></summary>

```lua
require("harness").input.feedkey("<A-m>")
```

</details>

</details>

### Logs API

<details>
<summary>Logs API and Examples</summary>

#### `harness.logs.get`

Return a snapshot of captured in-memory log entries.

**API**: `require("harness").logs.get()`

**`returns`**: `harness.LogEntry[]`

#### `harness.logs.clear`

Clear all captured in-memory log entries.

**API**: `require("harness").logs.clear()`

</details>

### Builtin API

<details>
<summary>Builtin API and Examples</summary>

#### `harness.builtin.keymaps`

Ready-made callback table for `terminal.keymaps` inside `setup()`.

**API**: `require("harness.builtin").keymaps.{action}`

Available actions:

- `toggle`: toggle the terminal window
- `clear_input`: clear the terminal input (`<C-c>`)
- `unfocus`: return to the previous editor window
- `teardown`: close the active terminal session
- `nav_left`, `nav_down`, `nav_up`, `nav_right`: leave terminal mode and jump to
  adjacent splits

<details>
<summary><b>Examples</b></summary>

```lua
local km = require("harness.builtin").keymaps
require("harness").setup({
  profiles = {
    default = {
      terminal = {
        keymaps = {
          ["<C-\\>"] = { mode = { "t", "n" }, action = km.toggle },
          ["<C-g>"] = { mode = { "t", "n" }, action = km.unfocus },
          ["<M-BS>"] = { mode = { "t", "n" }, action = km.clear_input },
          ["<C-x>"] = { mode = { "t", "n" }, action = km.teardown },
          ["<C-h>"] = { mode = { "t", "n" }, action = km.nav_left },
          ["<C-j>"] = { mode = { "t", "n" }, action = km.nav_down },
          ["<C-k>"] = { mode = { "t", "n" }, action = km.nav_up },
          ["<C-l>"] = { mode = { "t", "n" }, action = km.nav_right },
        },
      },
    },
  },
})
```

</details>

#### `harness.builtin.execute_slash_command`

Save any in-progress terminal input to register `"e"`, clear the input, and
submit `/<command> [args]`.

**API**: `require("harness.builtin").execute_slash_command(opts)`

**`opts`**: `table`

- **`command`**: `string` slash command name (leading `/` optional)
- **`args?`**: `string` optional arguments string

**`returns`**: `string?` err

<details>
<summary><b>Examples</b></summary>

```lua
local err = require("harness.builtin").execute_slash_command({
  command = "review",
  args = "critical issues",
})
if err then
  vim.notify(err, vim.log.levels.ERROR)
end
```

</details>

#### `harness.builtin.format_skill`

Format an agent skill invocation string (`$name` / `$plugin:name` by default, or
`/name` / `/plugin:name` with `skill_style.SLASH`).

**API**: `require("harness.builtin").format_skill(opts, style)`

**`opts`**: `table`

- **`name`**: `string` skill name
- **`plugin?`**: `string` optional plugin prefix

**`style?`**: `harness.AgentSkillStyle`
(`require("harness.enums.skill_style").DEFAULT` or `.SLASH`)

**`returns`**: `string?` payload, `string?` err

<details>
<summary><b>Examples</b></summary>

```lua
local builtin = require("harness.builtin")
local style = require("harness.enums.skill_style")

local skill, err = builtin.format_skill({ name = "review" }, style.SLASH)
if skill then
  local pb = require("harness").prompt_builder
  pb.add(skill)
  pb.send()
end
```

</details>

#### `harness.builtin.mention_file`

Submit `/mention <relative-path>` for Codex CLI. Defaults to the current buffer
path (`%:p`).

**API**: `require("harness.builtin").mention_file(path)`

**`path?`**: `string`

**`returns`**: `string?` err

#### `harness.builtin.mention_directory`

Submit `/mention <relative-dir>/` for Codex CLI. Defaults to the current buffer
directory (`%:p:h`).

**API**: `require("harness.builtin").mention_directory(path)`

**`path?`**: `string`

**`returns`**: `string?` err

#### `harness.builtin.resume`

Resume an agent session (in-process `/resume` when running, or launching the
harness's resume flags when stopped). Auto-detects the harness from `launch.cmd`
(`claude`, `codex`, `pi`, `agy`, `opencode`).

**API**: `require("harness.builtin").resume(opts)`

**`opts?`**: `table`

- **`harness?`**: `harness.AgentHarness` (`require("harness.enums.harness")`:
  `ANTIGRAVITY`, `CLAUDE`, `CODEX`, `OPENCODE`, `PI`)
- **`last?`**: `boolean` resume the most recent session when launching a new
  process

**`returns`**: `string?` err

<details>
<summary><b>Examples</b></summary>

```lua
local builtin = require("harness.builtin")
local enum = require("harness.enums.harness")

-- Resume using the active profile's configured CLI
builtin.resume()

-- Resume the last Claude session
builtin.resume({ harness = enum.CLAUDE, last = true })
```

</details>

#### `harness.builtin.one_off`

Run a callback while the agent terminal is focused, opening or focusing it first
and automatically unfocusing afterward if it was not previously focused.

**API**: `require("harness.builtin").one_off(fn)`

**`fn`**: `fun(): nil`

<details>
<summary><b>Examples</b></summary>

```lua
require("harness.builtin").one_off(function()
  require("harness").input.feedkey("<A-m>")
end)
```

</details>

</details>

## Integrations

<details>
<summary><b>Statusline (lualine.nvim)</b></summary>

Display the active profile's display name in `lualine.nvim`:

```lua
function()
  local profile = require("harness").profiles.get_active()
  if not profile then
    return ""
  end
  return "Agent: " .. (profile.profile_name or profile.profile_identifier)
end
```

</details>

<details>
<summary><b>Profile Picker (fzf-lua)</b></summary>

Pick and switch profiles interactively with `fzf-lua`:

```lua
local function select_profile()
  local harness = require("harness")
  local all = harness.profiles.get_profiles()
  local active = harness.profiles.get_active()
  local active_id = active and active.profile_identifier

  local ids = vim.tbl_keys(all)
  table.sort(ids)

  local entries = {}
  for i, id in ipairs(ids) do
    local label = all[id].profile_name or id
    local suffix = id == active_id and " (active)" or ""
    entries[i] = string.format("%d. %s%s", i, label, suffix)
  end

  require("fzf-lua").fzf_exec(entries, {
    prompt = "Harness profile> ",
    actions = {
      ["enter"] = function(selected)
        local idx = tonumber((selected[1] or ""):match("^(%d+)%."))
        local id = idx and ids[idx]
        if not id or id == active_id then
          return
        end
        local ok, err = harness.profiles.set_active(id)
        if not ok then
          vim.notify(err, vim.log.levels.ERROR)
        end
      end,
    },
  })
end
```

</details>

<details>
<summary><b>Resize All Visible Terminals</b></summary>

Restore every visible profile terminal to its configured geometry:

```lua
local function restore_visible_terminals()
  local harness = require("harness")
  for _, profile in pairs(harness.profiles.get_profiles()) do
    if harness.session.is_visible(profile) then
      harness.session.restore(profile)
    end
  end
end
```

</details>

<details>
<summary><b>oil.nvim</b></summary>

Send the entry or directory under the cursor from an `oil.nvim` buffer:

```lua
-- Send file under cursor via prompt_builder
local oil = require("oil")
local entry = oil.get_cursor_entry()
local dir = oil.get_current_dir()
if entry and dir then
  local pb = require("harness").prompt_builder
  pb.clear()
  pb.add_file({ path = dir .. entry.name })
  pb.send()
end
```

For Codex `/mention` bindings and additional recipes (including custom
`:Harness*` user commands), see [doc/recipes.md](doc/recipes.md).

</details>

## Developer Docs

- [doc/recipes.md](doc/recipes.md)
- [doc/architecture.md](doc/architecture.md)
- [doc/contributing.md](doc/contributing.md)
- [doc/troubleshooting.md](doc/troubleshooting.md)
