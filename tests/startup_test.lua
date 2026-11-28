-- Simulate a real lazy.nvim-style install: plugin/ is auto-scanned on the
-- runtimepath. Verify commands register on startup WITHOUT an explicit
-- setup() call, and that a lazy-style setup also works.
local out = {}
local function log(s) out[#out + 1] = s; io.stdout:write(s .. "\n") end
local passed, failed = 0, 0
local function check(label, cond)
  if cond then passed = passed + 1; log("PASS " .. label)
  else failed = failed + 1; log("FAIL " .. label) end
end

local plugin_dir = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.cmd("set rtp+=" .. vim.fn.fnameescape(plugin_dir))

-- 1) Simulate startup plugin/ scan (this is what Neovim does at startup).
vim.cmd("source " .. plugin_dir .. "/plugin/myradio.lua")

check("RadioPlay auto-registered on plugin load", vim.fn.exists(":RadioPlay") == 2)
check("RadioPause auto-registered", vim.fn.exists(":RadioPause") == 2)
check("RadioStop auto-registered", vim.fn.exists(":RadioStop") == 2)
check("RadioToggle auto-registered", vim.fn.exists(":RadioToggle") == 2)
check("RadioList auto-registered", vim.fn.exists(":RadioList") == 2)
check("RadioCurrent auto-registered", vim.fn.exists(":RadioCurrent") == 2)

-- 2) A custom-prefix re-setup replaces commands cleanly (idempotent).
local mr = require("myradio")
mr.setup({ cmd_prefix = "Tune", stations = { "http://127.0.0.1:1/x" } })
check("TunePlay registered after custom-prefix setup", vim.fn.exists(":TunePlay") == 2)
check("TuneStop registered", vim.fn.exists(":TuneStop") == 2)

-- 3) RadioList / RadioCurrent are safe no-ops with no stations running.
local ok = pcall(vim.cmd, "RadioList")
check(":RadioList runs without error", ok)
local ok2 = pcall(vim.cmd, "RadioCurrent")
check(":RadioCurrent runs without error", ok2)

io.stdout:write(string.format("\n%d passed, %d failed\n", passed, failed))
vim.cmd("cquit!")
