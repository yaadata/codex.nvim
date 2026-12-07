<p align="center">
    <img src="logo.svg" width="288" alt="harness.nvim logo" />
</p>

<div align="center" >

# HARNESS.NVIM

<i>Bringing Coding Harness' to Neovim </i>

![any agent within neovim session](images/harness.png "harness.nvim")

| **Primary home:** [Codeberg](https://codeberg.org/yaadata/harness.nvim) | Mirrored on [GitHub](https://github.com/yaadata/harness.nvim) |
| :---------------------------------------------------------------------: | :-----------------------------------------------------------: |

</div>

## ✨ Features

- 🧩 Compose workflows with session, input, prompt-builder, and log APIs.
- 🔌 Use `harness.builtin` for agent-specific mentions, slash commands, skills,
  and resume flows.
- 🌱 Use the native terminal provider or `snacks`, configure profiles, and set
  up global or terminal-local keymaps.
- 📚 Use `:help harness.nvim` for configuration, Lua API, and keymap examples.

## Requirements

- Neovim >= 0.12.0
- `claude` available on your `PATH` (or configure `launch.cmd`)

> [!CAUTION]
> You are reading the `main` branch README. Install details may differ from
> tagged releases. The current v2 beta release tag is
> [`2.0.0-beta.7`](https://codeberg.org/yaadata/harness.nvim/src/tag/v2.0.0-beta.7).
> For version-accurate instructions, read the README for your target tag from
> [Codeberg releases](https://codeberg.org/yaadata/harness.nvim/releases).

## Install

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

This configuration supports `:Lazy reload harness.nvim`. Reload closes any active
harness terminal.

## Configuration

See `:help harness-nvim-config` for defaults and terminal options.

```lua
local harness = require("harness")
harness.setup({
  profiles = {
    default = {},
    home = { launch = { cwd = vim.fn.expand("~") } },
  },
})
```

Later, call `require("harness").profiles.set_active("home")` to switch profiles
without stopping existing sessions.

Named profiles inherit `launch` (`cmd`, `cwd`, `env`), `auto_start`, and
`terminal` from `default`. Optional `profile_name` sets a display name per
profile (defaulting to the profile identifier without inheriting from
`default`). Global `keymaps` are per profile and do not inherit. Only the
selected profile auto-starts, without taking focus.

## Usage

Use [`require("harness")`](lua/harness/init.lua) for `session`, `input`,
`prompt_builder`, and `logs`. Use
[`require("harness.builtin")`](lua/harness/builtin/init.lua) for agent-specific
workflows.

`harness.nvim` does not register Neovim `:Harness*` user commands by default. Bind
keymaps directly to the Lua API, or define your own commands with
`vim.api.nvim_create_user_command` (see [doc/recipes.md](doc/recipes.md)).

Example:

```lua
local prompt = require("harness").prompt_builder
prompt.clear()
prompt.add("Review this file: ")
local ok, err = prompt.add_file()
if not ok then
  vim.notify(err, vim.log.levels.ERROR)
  return
end
prompt.send() -- paste the draft without pressing Enter
```

Open `:help harness.nvim` for configuration, Lua API, and keymaps. If help is
missing after a raw install, run `:helptags {path-to-harness.nvim}/doc`. Plugin
managers usually generate tags automatically.

## Developer Docs

- [doc/recipes.md](doc/recipes.md)
- [doc/architecture.md](doc/architecture.md)
- [doc/contributing.md](doc/contributing.md)
- [doc/troubleshooting.md](doc/troubleshooting.md)
