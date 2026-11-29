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
--           :RadioToggle  :RadioList  :RadioCurrent  :RadioSearch <kw>
--
-- A play/pause icon appears in lualine while the radio is running.
-- :RadioSearch looks up stations on radio-browser.info (via curl).

local config = require("myradio.config")
local player = require("myradio.player")
local search = require("myradio.search")
local picker = require("myradio.picker")

local M = {}

M.setup = function(opts)
  config.setup(opts)
  -- Register the user commands (also done from plugin/ on startup; force
  -- replaces so calling both is safe and honours a custom cmd_prefix).
  require("myradio.commands").register()
  -- Re-sync with any mpv started by a previous session.
  player.load()
  -- Auto-integrate with lualine if it is / will be installed.
  -- This handles three cases:
  -- 1. lualine already loaded: setup() inserts immediately.
  -- 2. lualine loading after this: LualinePostInit/LualineLoad autocmd.
  -- 3. setup() called first: defer() catches the later load.
  require("myradio.lualine").defer()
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

--- Expose the search / picker modules.
M.search = search.search
M.pick = picker.open

return M
