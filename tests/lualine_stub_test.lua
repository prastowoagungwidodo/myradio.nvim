-- Verify lualine AUTO-ADD: myradio injects itself into lualine with zero user
-- lualine configuration. The stub mimics the real (old) lualine API surface
-- that our integration relies on: setup() + get_config().
local out = {}
local function log(s) out[#out + 1] = s; io.stdout:write(s .. "\n") end
local passed, failed = 0, 0
local function check(label, cond)
  if cond then passed = passed + 1; log("PASS " .. label)
  else failed = failed + 1; log("FAIL " .. label) end
end

local plugin_dir = "/Users/ag/Projects/neovim/myradio.nvim"
vim.cmd("set rtp+=" .. vim.fn.fnameescape(plugin_dir))

-- Stub lualine with real-old-lualine semantics:
--   setup(user_cfg)   merges user's sections/tabline groups over defaults
--   get_config()      returns the merged config table
--   refresh()         re-render hook
local stored = {
  sections = { lualine_a = { "mode" }, lualine_x = { "encoding" } },
  tabline = {},
}
local lu = {}
function lu.setup(user_cfg)
  user_cfg = user_cfg or {}
  -- User's sections/tabline replace the stored ones (old lualine merge semantics)
  if user_cfg.sections then
    for k, v in pairs(user_cfg.sections) do stored.sections[k] = v end
  end
  if user_cfg.tabline then
    for k, v in pairs(user_cfg.tabline) do stored.tabline[k] = v end
  end
end
function lu.get_config()
  return {
    sections = vim.deepcopy(stored.sections),
    tabline = vim.deepcopy(stored.tabline),
  }
end
function lu.refresh() lu._refresh_count = (lu._refresh_count or 0) + 1 end
package.loaded["lualine"] = lu

local function markers_in(cfg, group)
  local n = 0
  for _, e in ipairs(cfg[group] and cfg[group].lualine_x or {}) do
    if type(e) == "table" and e._myradio then
      n = n + 1
    end
  end
  return n
end

-- Scenario: user's lualine configured FIRST (typical lazy order), then myradio.
-- User has only configured tabline, not sections.
lu.setup({ tabline = { lualine_a = { function() return "AG" end }, lualine_x = {} } })

local mr = require("myradio")
mr.setup({
  log = "null",
  stations = { { name = "Jazz", url = "http://127.0.0.1:1/jazz" } },
})

-- Hermetic player stub: override the state machine AND the query functions
-- so nothing spawns a real mpv.
local player = require("myradio.player")
local stub_state = "stopped"
local stub_current = nil

function player.play(url, name)
  stub_state = "playing"
  stub_current = { name = name or "Jazz", url = url or "http://127.0.0.1:1/jazz" }
  require("myradio.lualine").refresh()
  return true
end
function player.pause()
  if stub_state == "playing" then stub_state = "paused" end
  require("myradio.lualine").refresh()
end
function player.stop()
  stub_state = "stopped"
  stub_current = nil
  require("myradio.lualine").refresh()
end
function player.state()
  return stub_state
end
function player.is_running()
  return stub_state ~= "stopped"
end
function player.is_playing()
  return stub_state == "playing"
end
function player.is_paused()
  return stub_state == "paused"
end
function player.current()
  return stub_current
end

local cfg = lu.get_config()
-- Default place="tabline" → marker only in tabline
check("auto-inserted into tabline.lualine_x", markers_in(cfg, "tabline") == 1)
check("sections.lualine_x has no marker (place=tabline)", markers_in(cfg, "sections") == 0)

local ml = require("myradio.lualine")
local xl = cfg.tabline.lualine_x
local entry
for _, e in ipairs(xl) do
  if type(e) == "table" and e._myradio then
    entry = e
    break
  end
end
check("component provider at position 1", type(entry[1]) == "function")
check("component has cond", type(entry.cond) == "function")
check("cond() false when idle", entry.cond() == false)

-- 2) Playing -> icon + name
player.play("http://127.0.0.1:1/jazz", "Jazz")
check("component text has icon while playing", ml.component().text:find("▶") ~= nil)
check("component text has name while playing", ml.component().text:find("Jazz") ~= nil)
check("cond() true while playing", entry.cond() == true)
check("lualine.refresh called", lu._refresh_count > 0)

-- 3) Paused -> pause icon
player.pause()
check("component text has paused icon", ml.component().text:find("⏸") ~= nil)

-- 4) Stopped -> empty
player.stop()
check("component empty after stop", ml.component().text == "")

-- 5) Idempotency: a later lualine.setup (theme swap / config reload) must
--    not duplicate the component.
lu.setup({ tabline = { lualine_x = {} } })
cfg = lu.get_config()
check("no duplicate after re-setup", markers_in(cfg, "tabline") == 1)
check("sections still no marker (place=tabline)", markers_in(cfg, "sections") == 0)

-- 6) Manual entry coexists without doubling: if the user adds the documented
--    manual form, auto-injection must back off.
ml.defer()
cfg = lu.get_config()
check("manual entry recognised (still one marker)", markers_in(cfg, "tabline") == 1)

-- 7) Test place="statusline" → marker in sections only
stored.sections = { lualine_a = { "mode" }, lualine_x = {} }
stored.tabline = {}
mr.setup({
  log = "null",
  stations = { { name = "Beta", url = "http://127.0.0.1:1/beta" } },
  lualine = { place = "statusline" },
})
cfg = lu.get_config()
check("place=statusline: marker in sections", markers_in(cfg, "sections") == 1)
check("place=statusline: no marker in tabline", markers_in(cfg, "tabline") == 0)

-- 8) Test place="both" → marker in both
stored.sections = { lualine_a = { "mode" }, lualine_x = {} }
stored.tabline = {}
mr.setup({
  log = "null",
  stations = { { name = "Gamma", url = "http://127.0.0.1:1/gamma" } },
  lualine = { place = "both" },
})
cfg = lu.get_config()
check("place=both: marker in sections", markers_in(cfg, "sections") == 1)
check("place=both: marker in tabline", markers_in(cfg, "tabline") == 1)

-- 9) Opt-out: lualine.enabled = false hides the indicator.
mr.setup({ lualine = { enabled = false } })
check("opt-out: cond false", entry.cond() == false)
check("opt-out: text empty", ml.component().text == "")

-- 10) show_station_name = false hides the name, keeps the icon.
mr.setup({
  log = "null",
  stations = { { name = "Delta", url = "http://127.0.0.1:1/delta" } },
  lualine = { place = "tabline", show_station_name = false },
})
player.play("http://127.0.0.1:1/delta", "Delta")
local no_name = ml.component()
check("show_station_name=false: icon still shown", no_name.text:find("▶") ~= nil)
check("show_station_name=false: name hidden", no_name.text:find("Delta") == nil)

io.stdout:write(string.format("\n%d passed, %d failed\n", passed, failed))
vim.cmd("cquit!")