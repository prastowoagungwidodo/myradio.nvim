--- Command registration. Builds the user commands from the configured prefix.
--
-- Idempotent: safe to call at startup (plugin/) and again from setup() so a
-- custom cmd_prefix is honoured. Uses `force = true` to replace on re-register.

local config = require("myradio.config")
local player = require("myradio.player")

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

    -- Build items for snacks picker (or generic vim.ui.select)
    -- snacks expects items with a `text` field for display
    local items = {}
    for i, s in ipairs(list) do
      local marker = ""
      if cur and cur.url == s.url then
        marker = player.is_paused() and "⏸ " or "▶ "
      else
        marker = "  "
      end
      table.insert(items, {
        text = marker .. i .. ". " .. s.name,
        s = s,  -- store original station for callback
      })
    end

    -- Prefer snacks.picker if available
    local ok, snacks = pcall(require, "snacks.picker")
    if ok and type(snacks.pick) == "function" then
      -- Use snacks.pick() with items source - it handles non-file items via
      -- on_pick, but we need to handle Enter ourselves since the default jump
      -- action requires item.file/buf. Use snacks.select wrapper which does.
      snacks.pick({
        items = items,
        format = function(item)
          -- snacks picker expects a highlight array: a list of entries, each a
          -- { text, hl_group? } table (see snacks.picker.Highlight).
          return { { item.text } }
        end,
        on_pick = function(picker)
          local sel = picker:selected()
          if sel and sel[1] and sel[1].s and sel[1].s.url then
            player.play(sel[1].s.url, sel[1].s.name)
          end
        end,
        -- Radio items have no file/buf, so disable the preview pane entirely
        -- and make the list take the full height.
        preview = false,
        layout = {
          preset = "vertical",
          hidden = { "preview" },
        },
        -- Override confirm so Enter doesn't try to "jump" (needs buf/file).
        actions = {
          confirm = function(picker, item)
            picker:close()
            if item and item.s and item.s.url then
              player.play(item.s.url, item.s.name)
            end
          end,
        },
        kind = "radio",
        title = "Radio - Select Station",
      })
      return
    end

    -- Fallback: vim.ui.select (works everywhere; no picker preview)
    local choices = {}
    for _, s in ipairs(list) do
      local marker = ""
      if cur and cur.url == s.url then
        marker = player.is_paused() and "⏸ " or "▶ "
      else
        marker = "  "
      end
      table.insert(choices, { label = marker .. s.name, s = s })
    end
    vim.ui.select(choices, {
      prompt = "Radio station> ",
      format = function(item)
        return item.label
      end,
    }, function(sel)
      if sel then
        player.play(sel.s.url, sel.s.name)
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
