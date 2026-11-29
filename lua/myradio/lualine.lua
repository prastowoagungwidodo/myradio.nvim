--- lualine integration: a play/pause icon + station name while the radio is
-- active.
--
-- AUTO-ADD (no lualine configuration required):
--
--   require('myradio').setup()
--
-- The plugin wraps `lualine.setup`, so on every lualine (re-)configuration it
-- injects a lightweight component into `lualine_x` of BOTH the statusline
-- and the tabline. The component renders only while the radio is running or
-- paused (via `cond`), and it is tagged (`_myradio`) so it is never inserted
-- twice — even across theme swaps that call `lualine.setup` again.
--
-- The wrapper approach only depends on `lualine.setup` + `lualine.get_config`
-- (both present in old and new lualine builds), so it works regardless of the
-- specific lualine version or load order relative to myradio.
--
-- Opt out of auto-adding:
--
--   require('myradio').setup({ lualine = { enabled = false } })
--
-- Manual placement (if you prefer to own your sections yourself):
--
--   lualine_x = {
--     { require('myradio.lualine').provider,
--       cond = require('myradio.lualine').active,
--       separator = 'none' },
--   },
--
-- PLACEMENT CONTROL (`lualine.place`):
--
--   - "tabline"     (default): indicator appears only in the tabline
--   - "statusline": indicator appears only in the statusline
--   - "both":        indicator appears in both; useful when statusline is on
--                    a separate window and you want it visible there too

local player = require("myradio.player")
local config = require("myradio.config")

local M = { _wrapped = false }

--- Current component payload.
-- @return table { text = string, highlight = string }
function M.component()
  local lcfg = (config.get().lualine) or {}
  if not lcfg.enabled then
    return { text = "", highlight = "" }
  end

  local st = player.state()
  -- Station name is shown only when `show_station_name` is enabled.
  local name = lcfg.show_station_name ~= false
    and (player.current() or {}).name
    or nil

  if st == "playing" then
    return {
      text = " " .. (lcfg.active_icon or "▶") .. (name and " " .. name or ""),
      highlight = "StatusLineSpecial",
    }
  elseif st == "paused" then
    return {
      text = " " .. (lcfg.paused_icon or "⏸") .. (name and " " .. name or ""),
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
  local lcfg = (config.get().lualine) or {}
  if not lcfg.enabled then
    return false
  end
  return player.is_running()
end

--- Ask lualine (if installed) to re-render now; no-op otherwise.
function M.refresh()
  local ok, L = pcall(require, "lualine")
  if ok and type(L.refresh) == "function" then
    pcall(L.refresh)
  end
  pcall(vim.cmd, "redraw")
end

-- ---------------------------------------------------------------------------
-- Internal: auto-injection
-- ---------------------------------------------------------------------------

-- The component we inject. `_myradio` is our idempotency marker; lualine's
-- config deepcopy preserves table keys, so we can detect a prior injection.
local function make_component()
  return {
    M.provider,           -- position 1: works on old AND new lualine loaders
    cond = M.active,
    separator = "none",
    _myradio = true,
  }
end

local function entry_is_mine(e)
  if type(e) ~= "table" then
    return false
  end
  if e._myradio then
    return true
  end
  -- The documented manual form puts our own functions in the entry; treat it
  -- as already present so we never render the indicator twice.
  return rawequal(e[1], M.provider) or rawequal(e.cond, M.active)
end

local function has_marker(xl)
  for _, e in ipairs(xl or {}) do
    if entry_is_mine(e) then
      return true
    end
  end
  return false
end

--- Inject the component into `lualine_x` of `sections` and/or `tabline` based on
--- configuration. Returns true if anything was added.
local function inject_into(cfg)
  local changed = false
  local place = (config.get().lualine or {}).place or "tabline"
  local target_sections = {}
  if place == "both" then
    target_sections = { "sections", "tabline" }
  elseif place == "statusline" then
    target_sections = { "sections" }
  else -- default: "tabline"
    target_sections = { "tabline" }
  end
  for _, group in ipairs(target_sections) do
    local g = cfg[group]
    if type(g) ~= "table" then
      g = {}
      cfg[group] = g
    end
    local xl = g.lualine_x
    if type(xl) ~= "table" then
      xl = {}
      g.lualine_x = xl
    end
    if not has_marker(xl) then
      table.insert(xl, make_component())
      changed = true
    end
  end
  return changed
end

--- If the current lualine config lacks our marker, re-apply it (sections +
--- tabline only, so the user's options/theme are untouched). Idempotent.
local function reapply_if_needed(L)
  local merged = L.get_config and L.get_config() or nil
  if type(merged) ~= "table" then
    return
  end
  if inject_into(merged) then
    pcall(L.setup, {
      sections = merged.sections or {},
      tabline = merged.tabline or {},
    })
  end
end

--- Wrap `lualine.setup` and apply immediately. Returns true when lualine is
--- available and we took ownership of its setup.
local function apply_now()
  local ok, L = pcall(require, "lualine")
  if not ok or type(L) ~= "table" or type(L.setup) ~= "function" then
    return false
  end

  if not M._wrapped then
    M._wrapped = true
    local original = L.setup
    L.setup = function(user_cfg)
      local ret = { original(user_cfg) }
      reapply_if_needed(L)
      M.refresh()
      return unpack(ret)
    end
  end

  -- Handle "lualine was already set up before myradio loaded": re-apply now
  -- so our component shows up without the user re-running lualine.setup.
  reapply_if_needed(L)
  return true
end

--- Register auto-integration. If lualine is not loadable yet (e.g. this
--- plugin loads first under a lazy manager), retry in the background.
function M.defer()
  if apply_now() then
    return
  end

  local attempts = 0
  local function retry()
    if M._wrapped then
      return
    end
    attempts = attempts + 1
    if not apply_now() and attempts < 40 then -- ~20s window
      vim.defer_fn(retry, 500)
    end
  end
  retry()

  -- Bonus: also react to lualine builds that announce load via User events.
  local aug = vim.api.nvim_create_augroup("myradio-lualine-auto", { clear = true })
  for _, pattern in ipairs({ "LualinePostInit", "LualineLoad" }) do
    vim.api.nvim_create_autocmd("User", {
      pattern = pattern,
      callback = retry,
      group = aug,
    })
  end
end

--- Backwards-compatible alias for `defer` (also used by `init.lua`).
function M.setup()
  M.defer()
end

return M