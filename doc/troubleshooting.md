# Troubleshooting

## Capture Logs

Add these fields to your existing setup options, then restart Neovim:

```lua
log = {
  level = "debug",
  verbose = true,
},
```

Clear old entries, reproduce once, and inspect the results:

```vim
:lua require("harness").logs.clear()
" Reproduce the issue.
:lua vim.print(require("harness").logs.get())
```

To copy the results, if a clipboard provider is available:

```vim
:lua vim.fn.setreg("+", vim.inspect(require("harness").logs.get()))
```

After debugging, restore `log.level = "warn"` and `log.verbose = false` in your
configuration.

## Common Checks

- If the terminal does not open, confirm the configured executable runs outside
  Neovim and inspect `require("harness").profiles.get_active()` for the selected profile
  (`profile_identifier`) and its resolved launch or provider options.
- If text appears but is not submitted, `prompt_builder.send()` pastes without
  Enter. Use `prompt_builder.submit()` when you want to submit it.
- If a builtin reports a capture failure, open and focus the terminal and retry.
- If help is missing, run `:helptags {path-to-harness.nvim}/doc`.

## Issue Reports

Include your Neovim version, plugin commit, agent version, terminal provider,
relevant configuration, reproduction steps, and captured logs.

For implementation details, browse [`lua/harness/`](../lua/harness/). For test
commands, see [contributing.md](contributing.md).
