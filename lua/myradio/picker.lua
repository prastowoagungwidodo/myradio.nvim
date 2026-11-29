--- Station picker: shows a list of `{ name, url }` stations and plays the
-- selected one. Prefers `snacks.picker` when installed, otherwise the built-in
-- `vim.ui.select`. Both are configured so the preview pane is off (radio items
-- have no `file`/`buf`) and Enter plays the selection instead of "jumping".
--
-- Shared by `:RadioList` (local stations) and `:RadioSearch` (API results).

local player = require("myradio.player")

local M = {}

local function notify(msg, level)
  pcall(vim.api.nvim_notify, "[myradio] " .. msg, level or vim.log.levels.WARN, {})
end

--- Prefix a station row with the current play/pause marker.
local function marker_for(station)
  local cur = player.current()
  if cur and cur.url == station.url then
    return player.is_paused() and "⏸ " or "▶ "
  end
  return "  "
end

--- Open the picker for a list of `{ name, url }` stations.
-- @param stations { name, url }[]
-- @param opts { title?: string, prompt?: string }
function M.open(stations, opts)
  opts = opts or {}
  if type(stations) ~= "table" or #stations == 0 then
    notify("no stations to show")
    return
  end

  local items = {}
  for i, s in ipairs(stations) do
    table.insert(items, {
      text = marker_for(s) .. i .. ". " .. s.name,
      s = s,
    })
  end

  local ok, snacks = pcall(require, "snacks.picker")
  if ok and type(snacks.pick) == "function" then
    snacks.pick({
      items = items,
      format = function(item)
        -- snacks wants a highlight array: a list of {text, hl?} entries.
        return { { item.text } }
      end,
      -- Radio items have no file/buf: hide the preview pane so the list takes
      -- the full height (avoids the "Item has no `file`" error).
      preview = false,
      layout = { preset = "vertical", hidden = { "preview" } },
      -- Enter plays the selection instead of trying to jump to a file.
      actions = {
        confirm = function(picker, item)
          picker:close()
          if item and item.s and item.s.url then
            player.play(item.s.url, item.s.name)
          end
        end,
      },
      kind = "radio",
      title = opts.title or "Radio - Select Station",
    })
    return
  end

  -- Fallback: built-in vim.ui.select (no preview pane involved).
  local choices = {}
  for _, it in ipairs(items) do
    table.insert(choices, { label = it.text, s = it.s })
  end
  vim.ui.select(choices, {
    prompt = opts.prompt or "Radio station> ",
    format = function(item)
      return item.label
    end,
  }, function(sel)
    if sel and sel.s and sel.s.url then
      player.play(sel.s.url, sel.s.name)
    end
  end)
end

return M
