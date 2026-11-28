-- Verify lualine integration using a minimal in-memory lualine stub.
local out = {}
local function log(s) out[#out + 1] = s; io.stdout:write(s .. "\n") end
local passed, failed = 0, 0
local function check(label, cond)
  if cond then passed = passed + 1; log("PASS " .. label)
  else failed = failed + 1; log("FAIL " .. label) end
end

local plugin_dir = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.cmd("set rtp+=" .. vim.fn.fnameescape(plugin_dir))

-- Install a lualine stub BEFORE requiring myradio.
local lu = {
  sections = {
    lualine_a = {}, lualine_b = {}, lualine_c = {},
    lualine_x = {}, lualine_y = {}, lualine_z = {},
  },
}
function lu.refresh() lu._refresh_count = (lu._refresh_count or 0) + 1 end
package.loaded["lualine"] = lu

local mr = require("myradio")
mr.setup({
  log = "null",
  stations = {
    { name = "Jazz", url = "http://127.0.0.1:1/jazz" },
  },
})

-- 1) Component inserted into lualine_x with func+cond.
local x = lu.sections.lualine_x
local found, entry = false, nil
for _, e in ipairs(x) do
  if type(e) == "table" and e._myradio then
    found, entry = true, e
    break
  end
end
check("lualine component auto-inserted into lualine_x", found)
check("component has func", entry and type(entry.func) == "function")
check("component has cond", entry and type(entry.cond) == "function")
check("cond() false when idle", entry and entry.cond() == false)
check("provider() empty when idle", entry and entry.func() == "")

-- 2) Play -> component shows icon + name, cond true.
local ok = mr.play()
check("play succeeded", ok)
local lu_mod = require("myradio.lualine")
local comp = lu_mod.component()
check("component text has station name while playing", comp.text:find("Jazz") ~= nil)
check("component text has icon while playing", comp.text:find("▶") ~= nil)
check("cond() true while playing", entry.cond() == true)
check("lualine.refresh called", lu._refresh_count > 0)

-- 3) Pause -> paused icon shown.
mr.pause()
comp = lu_mod.component()
check("component text has paused icon", comp.text:find("⏸") ~= nil)

-- 4) Stop -> empty component, cond false.
mr.stop()
comp = lu_mod.component()
check("component empty after stop", comp.text == "")
check("cond false after stop", entry.cond() == false)

io.stdout:write(string.format("\n%d passed, %d failed\n", passed, failed))
vim.cmd("cquit!")
