---@meta

---@alias harness.ProviderName
---| "auto"
---| "native"
---| "snacks"

---@alias harness.LogLevel
---| "debug"
---| "info"
---| "warn"
---| "error"

---@class harness.LogConfig
---@field level harness.LogLevel
---@field verbose boolean

---@class harness.LogEntry
---@field seq integer
---@field timestamp integer
---@field level harness.LogLevel
---@field message string
---@field verbose boolean

---@class harness.HookContext
---@field event string
---@field config harness.ProfileConfig
---@field profile_identifier? string
---@field profile_name? string
---@field provider? string
---@field bufnr? integer
---@field winid? integer
---@field cmd? string
---@field cwd? string

---@alias harness.LifecycleHook fun(ctx: harness.HookContext)

---@class harness.HooksConfig
---@field on_setup? harness.LifecycleHook
---@field on_terminal_open? harness.LifecycleHook
---@field on_terminal_restore? harness.LifecycleHook
---@field on_terminal_close? harness.LifecycleHook

---@alias harness.WindowType
---| "vsplit"
---| "hsplit"
---| "float"

---@class harness.VsplitConfig
---@field side "left"|"right"
---@field size_pct number

---@class harness.HsplitConfig
---@field side "top"|"bottom"
---@field size_pct number

---@class harness.FloatConfig
---@field width_pct number
---@field height_pct number
---@field border string
---@field title? string
---@field title_pos "left"|"center"|"right"

---@class harness.StartupConfig
---@field timeout_ms number
---@field retry_interval_ms number
---@field grace_ms number

---@class harness.TerminalKeymapBinding
---@field mode string|string[] Neovim mode or list of modes.
---@field action fun() Callback invoked by the mapping.
---@field desc? string Mapping description; required for custom callbacks.

---@alias harness.TerminalKeymapConfig table<string, harness.TerminalKeymapBinding>
---@alias harness.GlobalKeymapConfig table<string, harness.TerminalKeymapBinding>

---@class harness.TerminalConfig
---@field provider harness.ProviderName
---@field auto_close boolean
---@field startup harness.StartupConfig
---@field keymaps harness.TerminalKeymapConfig
---@field provider_opts harness.ProviderOptsConfig

---@class harness.NativeProviderOpts
---@field window harness.WindowType
---@field vsplit harness.VsplitConfig
---@field hsplit harness.HsplitConfig
---@field float harness.FloatConfig

---@class harness.ProviderOptsConfig
---@field native harness.NativeProviderOpts
---@diagnostic disable-next-line: undefined-doc-name
---@field snacks snacks.terminal.Opts|table<string, any>

---@class harness.ProfileLaunch
---@field cmd? string|string[] Executable or argv with executable first.
---@field cwd? string|false
---@field env? table<string, string>

---@class harness.ProfileOpts
---@field profile_name? string Optional display name; defaults to the profile identifier.
---@field auto_start? boolean
---@field launch? harness.ProfileLaunch
---@field terminal? table Partial harness.TerminalConfig.
---@field keymaps? harness.GlobalKeymapConfig

---@class harness.SetupOpts
---@field profiles? table<string, harness.ProfileOpts>
---@field log? table
---@field hooks? harness.HooksConfig

---@class harness.LaunchConfig
---@field cmd string|string[]
---@field env table<string, string>
---@field cwd string|nil

---@class harness.ProfileConfig
---@field profile_identifier string Profile key under `profiles` (e.g. `"default"`, `"work"`).
---@field profile_name string Display name for the profile (defaults to `profile_identifier`).
---@field snacks_count? integer Internal terminal identity for named profiles.
---@field auto_start boolean
---@field launch harness.LaunchConfig
---@field terminal harness.TerminalConfig
---@field log harness.LogConfig
---@field hooks harness.HooksConfig

---@class harness.SessionSpec
---@field handle harness.ProviderHandle
---@field cmd string
---@field cwd string
---@field provider_name string
---@field profile_identifier? string
---@field config? harness.ProfileConfig

---@class harness.SessionState: harness.SessionSpec
---@field id string
---@field alive boolean
---@field profile_identifier string

---@class harness.ResumeOpts
---@field harness? harness.AgentHarness
---@field last? boolean Resume the last session when launching a new process.

---@alias harness.ProviderHandle table

---@class harness.RestoredSessionSpec
---@field handle harness.ProviderHandle
---@field cmd string
---@field cwd string
---@field bufnr integer
---@field winid? integer

---@class harness.Provider
---@field is_available fun(): boolean
---@field open fun(cmd: string, args: string[], env: table<string, string>, config: harness.ProfileConfig, focus: boolean, on_exit?: fun(handle: harness.ProviderHandle): nil): harness.ProviderHandle|nil, harness.Error
---@field discover_restorable fun(config: harness.ProfileConfig): harness.RestoredSessionSpec[]
---@field attach_restored fun(handle: harness.ProviderHandle, config: harness.ProfileConfig, on_exit?: fun(handle: harness.ProviderHandle): nil): harness.Outcome, harness.Error
---@field close fun(handle: harness.ProviderHandle|nil): boolean, harness.Error
---@field send fun(handle: harness.ProviderHandle|nil, text: string): harness.Outcome, harness.Error
---@field focus fun(handle: harness.ProviderHandle|nil): boolean, harness.Error
---@field toggle fun(handle: harness.ProviderHandle|nil, cmd: string, args: string[], env: table<string, string>, config: harness.ProfileConfig): harness.ProviderHandle|nil, string|nil
---@field is_alive fun(handle: harness.ProviderHandle|nil): boolean
---@field is_ready fun(handle: harness.ProviderHandle|nil): boolean
---@field get_bufnr fun(handle: harness.ProviderHandle|nil): integer|nil

-- Sending skills

---@class harness.AgentSkillCreateOptions
---@field dispatch_send fun(text: string, opts?: harness.DispatchSendOpts): harness.Outcome, harness.Error

---@class harness.AgentSkill
---@field send fun(opts?: harness.AgentSkillOptions): harness.Outcome, harness.Error
---@field prompt_payload fun(opts?: harness.AgentSkillOptions): string, harness.Error

-- Wrapper commands

---@class harness.WrapperCommandCreateOpts
---@field get_deps fun(): table
---@field profiles harness.Profiles
---@field dispatch_send fun(text: string, opts: harness.DispatchSendOpts): harness.Outcome, string|nil

---@class harness.ExecuteSlashCommandOpts
---@field command string
---@field args? string

---@class harness.AddFileOpts
---@field bufnr? integer
---@field path? string

---@class harness.PromptBuffer
---@field add fun(self, fragment: string)
---@field is_empty fun(self): boolean
---@field join fun(self, fragment: harness.PromptBufferArray)
---@field peak fun(): harness.PromptBufferArray
---@field reset fun(self)
---@field take fun(self): string, table

---@class harness.PromptBuilder
---@field add fun(text: string): harness.Outcome, harness.Error
---@field add_file fun(opts?: harness.AddFileOpts): harness.Outcome, harness.Error
---@field add_selection fun(opts?: harness.SelectionOpts): harness.Outcome, harness.Error
---@field clear fun(): harness.Outcome, harness.Error
---@field join fun(arr: harness.PromptBufferArray)
---@field peak fun(): harness.PromptBufferArray
---@field submit fun(): harness.Outcome, harness.Error
---@field send fun(): harness.Outcome, harness.Error

---@class harness.Input
---@field get fun(): harness.Outcome, string?
---@field clear fun(): harness.Outcome, string?
---@field copy fun(): harness.Outcome, string?
---@field feedkey fun(key: string): harness.Outcome, harness.Error

---@class harness.Logs
---@field get fun(): harness.LogEntry[]
---@field clear fun()

---@class harness.SessionCommands
---@field open fun(focus?: boolean, args?: string[])
---@field teardown fun()
---@field teardown_all fun()
---@field toggle fun()
---@field focus fun()
---@field unfocus fun(): boolean, string?
---@field is_running fun(): boolean
---@field is_focused fun(): boolean
---@field is_visible fun(profile?: harness.ProfileConfig): boolean
---@field restore fun(profile?: harness.ProfileConfig)

---@class harness.Profiles
---@field get_active fun(): harness.ProfileConfig?
---@field set_active fun(identifier: string, launch_overrides?: harness.ProfileLaunch): boolean, string?
---@field get_profiles fun(): table<string, harness.ProfileConfig>

---@class harness.Api
---@field setup fun(opts?: harness.SetupOpts)
---@field deactivate fun()
---@field profiles harness.Profiles
---@field logs harness.Logs
---@field input harness.Input
---@field prompt_builder harness.PromptBuilder
---@field session harness.SessionCommands

-- Selection

---@class harness.SelectionAddCreateOpts
---@field get_deps fun(): table
---@field get_prompt_buffer fun(): harness.PromptBuffer

---@class harness.SelectionAdd
---@field buffer fun(opts?: harness.SelectionOpts): harness.Outcome, string|nil
---@field log_collection_failure fun(subject: "selection"|"buffer", err: string|nil): nil

---@class harness.SelectionOpts
---@field line1? integer
---@field line2? integer
---@field start_col? integer
---@field end_col? integer
---@field bufnr? integer
---@field visual_mode? string
---@field include_lines? boolean When not true (the default), skip reading buffer content and omit `lines`.

---@class harness.BufferPathOpts
---@field bufnr? integer
---@field path? string

---@class harness.Selection
---@field errors { BUFFER_NOT_FOUND: string, NO_FILEPATH: string, INVALID_FILEPATH: string, NO_SELECTION: string }
---@field get_current_buffer_filepath fun(vim_api?: table, opts?: harness.BufferPathOpts): string?, string?
---@field get_visual_selection fun(vim_api?: table, opts?: harness.SelectionOpts): harness.SelectionSpec?, string?

-- Formatter

---@class harness.Formatter
---@field format_selection fun(spec?: harness.SelectionSpec): string
---@field format_buffer_ref fun(filepath: string): string

-- Queue

---@class harness.SendQueueOpts
---@field async? harness.Async
---@field retry_interval_ms integer
---@field process fun(item: table): harness.SendResult, harness.Error

---@class harness.SendQueue
---@field _async harness.Async
---@field _retry_interval_ms integer
---@field _process fun(item: table): harness.SendResult, harness.Error
---@field _items table[]
---@field _flush_scheduled boolean
---@field _flush_active boolean
---@field _flush_task harness.AsyncTask|nil
---@field _generation integer

-- Send dispatch

---@class harness.SendDispatch
---@field dispatch_send fun(text: string, opts?: harness.DispatchSendOpts): harness.Outcome, harness.Error
---@field process_pending_send_item fun(item: harness.PendingSend): harness.SendResult, harness.Error

---@class harness.PendingSend
---@field text string
---@field open_focus boolean
---@field pre_focus boolean
---@field post_focus boolean
---@field command_path string|nil
---@field on_sent fun(session?: harness.SessionState)|nil
---@field activation integer|nil
---@field created_at integer
---@field opened_in_dispatch boolean
---@field reopen_attempted boolean
---@field has_attempted boolean

---@class harness.DispatchSendOpts
---@field open_focus? boolean
---@field pre_focus? boolean
---@field post_focus? boolean
---@field command_path? string
---@field on_sent? fun(session?: harness.SessionState)

---@class harness.SendDispatchOpts
---@field get_deps fun(): table
---@field profiles harness.Profiles
---@field get_activation? fun(): integer
---@field get_send_queue fun(): harness.SendQueue
---@field open_session fun(args: string[], focus: boolean)

---@alias harness.AsyncFn async fun(...: any): ...: any

---@class harness.AsyncTask
---@field wait fun(self: harness.AsyncTask, timeout?: integer): ...
---@field pwait fun(self: harness.AsyncTask, timeout?: integer): boolean, ...
---@field close fun(self: harness.AsyncTask, cb?: fun()): nil
---@field detach fun(self: harness.AsyncTask): harness.AsyncTask
---@field on_complete fun(self: harness.AsyncTask, cb: fun(err: any, ...: any)): fun()

---@class harness.Async
---@field run (fun(fn: harness.AsyncFn, ...: any): harness.AsyncTask)|(fun(name: string, fn: harness.AsyncFn, ...: any): harness.AsyncTask)
---@field sleep async fun(ms: integer): nil
---@field await (async fun(task: harness.AsyncTask): ...)|(async fun(fn: fun(cb: fun(...: any)): any): ...)|(async fun(argc: integer, fn: fun(...: any): any, ...: any): ...)
---@field pawait (async fun(task: harness.AsyncTask): boolean, ...)|(async fun(fn: fun(cb: fun(...: any)): any): boolean, ...)|(async fun(argc: integer, fn: fun(...: any): any, ...: any): boolean, ...)

---@alias harness.Error string|nil

return {}
