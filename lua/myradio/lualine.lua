--- lualine integration: a small play/pause icon + station name while the radio
-- is active.
--
-- Auto-integration: when lualine loads, the plugin inserts a lightweight
-- component into the `lualine_x` section that shows an icon + station name
-- only while the radio is running or paused. No lualine config is required.
--
-- Manual integration (if you'd rather place it yourself):
--
--   require('lualine').setup {
--     sections = {
--       lualine_x = {
--         { func = require('myradio.lualine').provider,
--           cond = require('myradio.lualine').active },
--       },
--     },
--   }
--
-- The icon updates automatically on every state change (the player calls
-- `myradio.lualine.refresh()`), so there is no waiting for a lualine tick.

local player = require("myradio.player")
local config = require("myradio.config")

local M = { _inserted = false }

--- Current component payload.
-- @return table { text = string, highlight = string }
function M.component()
  local cfg = config.get()
  local lcfg = cfg.lualine or {}
  if not lcfg.enabled then
    return { text = "", highlight = "" }
  end

  local st = player.state()
  if st == "playing" then
    local cur = player.current()
    return {
      text = " " .. (lcfg.active_icon or "▶") .. " " .. (cur and cur.name or ""),
      highlight = "StatusLineSpecial",
    }
  elseif st == "paused" then
    local cur = player.current()
    return {
      text = " " .. (lcfg.paused_icon or "⏸") .. " " .. (cur and cur.name or ""),
      highlight = "StatusLineSpecial",
    }
  end
  return { text = "", highlight = "" }
end

--- Provider returning the display text (empty when idle).
function M.provider()
  return M.component().text
end

--- Condition for showing the component: true while playing or paused.
function M.active()
  return player.is_running()
end

--- Ask lualine (if installed) to re-render now; no-op otherwise.
function M.refresh()
  local ok, lualine = pcall(require, "lualine")
  if ok and type(lualine.refresh) == "function" then
    pcall(lualine.refresh)
  end
  pcall(vim.cmd, "redraw")
end

--- Insert the component into lualine's `lualine_x` section.
local function insert_into_section(lualine)
  local sec = lualine.sections and lualine.sections.lualine_x
  if type(sec) ~= "table" then
    return
  end
  -- Already present? (tagged so we don't rely on string comparison)
  for _, e in ipairs(sec) do
    if type(e) == "table" and e._myradio then
      return
    end
  end
  table.insert(sec, {
    func = M.provider,
    cond = M.active,
    separator = "none",
    _myradio = true,
  })
end

--- Register with lualine. Idempotent; no-ops when lualine is absent.
function M.setup()
  local ok, lualine = pcall(require, "lualine")
  if ok then
    insert_into_section(lualine)
    M._inserted = true
    M.refresh()
  end
end

return M
