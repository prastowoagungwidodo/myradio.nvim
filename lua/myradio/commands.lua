--- Command registration. Builds the user commands from the configured prefix.
--
-- Idempotent: safe to call at startup (plugin/) and again from setup() so a
-- custom cmd_prefix is honoured. Uses `force = true` to replace on re-register.

local config = require("myradio.config")
local player = require("myradio.player")
local picker = require("myradio.picker")

local M = {}

--- Interpret the free-text argument of `:RadioPlay` as either a 1-based station
-- index or a raw URL. Returns a { name, url } table.
local function resolve_arg(arg)
  local idx = tonumber(arg)
  if idx then
    local st = player.resolve_station(idx)
    if st then
      return st
    end
  end
  return { name = vim.fn.fnamemodify(arg, ":t"), url = arg }
end

--- Create a user command (or replace it) with the configured prefix.
local function define(name, desc, nargs, handler)
  local prefix = config.get().cmd_prefix or "Radio"
  local full = prefix .. name
  vim.api.nvim_create_user_command(full, handler, {
    desc = desc,
    nargs = nargs,
    force = true,
  })
end

--- (Re)register all commands. Called from plugin/ and from setup().
function M.register()
  define("Play", "Play a radio station (no arg = last/first; arg = index or URL)", "*",
    function(args)
      local ref = args.fargs[1]
      local ok, err
      if ref == nil or ref == "" then
        ok, err = player.play()
      else
        local st = resolve_arg(ref)
        ok, err = player.play(st.url, st.name)
      end
      if not ok then
        vim.api.nvim_notify("[myradio] " .. tostring(err), vim.log.levels.WARN)
      end
    end)

  define("Pause", "Pause the current radio stream", 0, function()
    player.pause()
  end)

  define("Resume", "Resume a paused radio stream", 0, function()
    player.resume()
  end)

  define("Stop", "Stop the radio (exits mpv)", 0, function()
    player.stop()
  end)

  define("Toggle", "Toggle play/pause; start last station if stopped", 0, function()
    player.toggle()
  end)

  define("List", "List radio stations (opens picker)", 0, function()
    local cur = player.current()
    local list = config.get().stations or {}
    picker.open(list, { title = "Radio - Local Stations" })
  end)

  define("Search", "Search radio stations via radio-browser.info", "?",
    function(args)
      local keyword = (args.fargs[1] or ""):gsub("^%s+", ""):gsub("%s+$", "")
      if keyword == "" then
        keyword = vim.fn.input("Radio search> ")
        keyword = tostring(keyword):gsub("^%s+", ""):gsub("%s+$", "")
      end
      if keyword == "" then
        return
      end
      print("[myradio] searching radio-browser.info for '" .. keyword .. "' …")
      require("myradio.search").search(keyword, function(stations, err)
        if stations then
          if #stations == 0 then
            vim.notify("[myradio] no stations found for '" .. keyword .. "'", vim.log.levels.WARN)
          else
            picker.open(stations, {
              title = "Radio - Search: " .. keyword,
              prompt = "Radio station> ",
            })
          end
        else
          vim.notify("[myradio] search failed: " .. tostring(err), vim.log.levels.ERROR)
        end
      end)
    end)

  define("Current", "Show the current radio station", 0, function()
    local cur = player.current()
    if not cur then
      print("myradio: nothing playing")
      return
    end
    print(string.format("myradio: [%s] %s\n      %s",
      player.state(), cur.name, cur.url))
  end)
end

return M
