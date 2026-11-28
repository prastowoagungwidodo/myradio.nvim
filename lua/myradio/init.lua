--- myradio.nvim — play online radio in Neovim via mpv.
--
-- Minimal usage:
--
--   require('myradio').setup()
--
-- or with options (radio station URLs configured here):
--
--   require('myradio').setup({
--     stations = {
--       { name = "Jazz", url = "https://example.com/jazz.m3u8" },
--       "https://example.com/classical.mp3",
--     },
--   })
--
-- Commands: :RadioPlay [url|index]  :RadioPause  :RadioStop
--           :RadioToggle  :RadioList  :RadioCurrent
--
-- A play/pause icon appears in lualine while the radio is running.

local config = require("myradio.config")
local player = require("myradio.player")

local M = {}

M.setup = function(opts)
  config.setup(opts)
  -- Register the user commands (also done from plugin/ on startup; force
  -- replaces so calling both is safe and honours a custom cmd_prefix).
  require("myradio.commands").register()
  -- Re-sync with any mpv started by a previous session, then hook lualine.
  player.load()
  pcall(function()
    require("myradio.lualine").setup()
  end)
  -- Re-register with lualine if it loads later.
  vim.api.nvim_create_augroup("myradio-lualine", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    pattern = "LualinePostInit",
    callback = function()
      pcall(function()
        require("myradio.lualine").setup()
      end)
    end,
    group = "myradio-lualine",
  })
end

--- Expose the player for power users / other plugins.
M.play = player.play
M.pause = player.pause
M.resume = player.resume
M.stop = player.stop
M.toggle = player.toggle
M.state = player.state
M.is_playing = player.is_playing
M.is_paused = player.is_paused
M.current = player.current

return M
