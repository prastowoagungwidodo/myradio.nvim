-- myradio.nvim — user commands.
--
-- Loaded automatically from plugin/ on every Neovim startup. Registers the
-- Radio* commands (prefix configurable via `myradio.cmd_prefix`). Commands
-- are idempotent (force-replace), so re-sourcing is safe.

local ok, commands = pcall(require, "myradio.commands")
if ok then
  commands.register()
end
