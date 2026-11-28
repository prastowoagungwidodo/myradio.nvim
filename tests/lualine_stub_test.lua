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

local plugin_dir = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.cmd("set rtp+=" .. vim.fn.fnameescape(plugin_dir))

-- Stub lualine with real-old-lualine semantics:
--   setup(user_cfg)   merges user's sections/tabline groups over defaults
--   get_config()      returns the merged config table
--   refresh()         re-render hook
local internal = { sections = nil, tabline = nil, options = nil }
local lu = {}
function lu.setup(user_cfg)
  user_cfg = user_cfg or {}
  if user_cfg.sections ~= nil then
    internal.sections = vim.deepcopy(user_cfg.sections)
  end
  if user_cfg.tabline ~= nil then
    internal.tabline = vim.deepcopy(user_cfg.tabline)
  end
  if user_cfg.options ~= nil then
    internal.options = vim.deepcopy(user_cfg.options)
  end
end
function lu.get_config()
  return {
    sections = vim.tbl_extend("force", {
      lualine_a = { "mode" },
      lualine_x = { "encoding", "fileformat", "filetype" },
    }, internal.sections or {}),
    tabline = internal.tabline or {},
    options = internal.options or {},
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
lu.setup({ tabline = { lualine_a = { function() return "AG" end }, lualine_x = {} } })

local mr = require("myradio")
mr.setup({
  log = "null",
  stations = { { name = "Jazz", url = "http://127.0.0.1:1/jazz" } },
})

local cfg = lu.get_config()
check("auto-inserted into sections.lualine_x", markers_in(cfg, "sections") == 1)
check("auto-inserted into tabline.lualine_x", markers_in(cfg, "tabline") == 1)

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
mr.play()
check("component text has icon while playing", ml.component().text:find("▶") ~= nil)
check("component text has name while playing", ml.component().text:find("Jazz") ~= nil)
check("cond() true while playing", entry.cond() == true)
check("lualine.refresh called", lu._refresh_count > 0)

-- 3) Paused -> pause icon
mr.pause()
check("component text has paused icon", ml.component().text:find("⏸") ~= nil)

-- 4) Stopped -> empty
mr.stop()
check("component empty after stop", ml.component().text == "")

-- 5) Idempotency: a later lualine.setup (theme swap / config reload) must
--    not duplicate the component.
lu.setup({ tabline = { lualine_x = {} } })
cfg = lu.get_config()
check("no duplicate after re-setup", markers_in(cfg, "tabline") == 1)
check("sections still exactly one marker", markers_in(cfg, "sections") == 1)

-- 6) Manual entry coexists without doubling: if the user adds the documented
--    manual form, auto-injection must back off.
ml.defer()
cfg = lu.get_config()
check("manual entry recognised (still one marker)", markers_in(cfg, "sections") == 1)

-- 7) Opt-out: lualine.enabled = false hides the indicator.
mr.setup({ lualine = { enabled = false } })
check("opt-out: cond false", entry.cond() == false)
check("opt-out: text empty", ml.component().text == "")

io.stdout:write(string.format("\n%d passed, %d failed\n", passed, failed))
vim.cmd("cquit!")
