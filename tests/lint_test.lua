-- Integration test for myradio.nvim — runs the full play/pause/resume/stop
-- lifecycle headlessly and prints PASS/FAIL lines.
local out = {}
local function log(s) out[#out + 1] = s; io.stdout:write(s .. "\n") end
local passed, failed = 0, 0
local function check(label, cond)
  if cond then
    passed = passed + 1
    log("PASS " .. label)
  else
    failed = failed + 1
    log("FAIL " .. label)
  end
end

-- tests/lint_test.lua lives at <root>/tests/, so the plugin root is the
-- parent of this file's directory. Derive it so the suite is portable.
local plugin_dir = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.cmd("set rtp+=" .. vim.fn.fnameescape(plugin_dir))

local mr = require("myradio")
mr.setup({
  log = "file",
  -- Use a dead local URL with --idle so mpv stays alive without needing a
  -- real network stream.
  stations = {
    { name = "TestA", url = "http://127.0.0.1:1/none-a" },
    { name = "TestB", url = "http://127.0.0.1:1/none-b" },
  },
})

-- 1) Commands registered.
check("cmd RadioPlay exists", vim.fn.exists(":RadioPlay") == 2)
check("cmd RadioPause exists", vim.fn.exists(":RadioPause") == 2)
check("cmd RadioStop exists", vim.fn.exists(":RadioStop") == 2)
check("cmd RadioToggle exists", vim.fn.exists(":RadioToggle") == 2)

local player = require("myradio.player")

-- 2) Initial state stopped.
check("initial state stopped", player.state() == "stopped")
check("initial not running", player.is_running() == false)

-- 3) Play (first station).
vim.cmd("RadioPlay")
check("state playing after RadioPlay", player.state() == "playing")
check("is_playing true", player.is_playing())
local pid = player.pid()
check("pid present", pid ~= nil)
check("current station TestA", player.current() and player.current().name == "TestA")

-- 4) Pause.
vim.cmd("RadioPause")
check("state paused after RadioPause", player.state() == "paused")
check("pid still alive when paused", player.is_running())
check("is_paused true", player.is_paused())

-- 5) Resume via command (verify it exists) then toggle back to paused.
check("cmd RadioResume exists", vim.fn.exists(":RadioResume") == 2)
vim.cmd("RadioResume")
check("state playing after RadioResume", player.state() == "playing")
vim.cmd("RadioToggle")
check("state paused after RadioToggle", player.state() == "paused")
vim.cmd("RadioToggle")
check("state playing after 2nd RadioToggle", player.state() == "playing")

-- 6) Switch station by index.
vim.cmd("RadioPlay 2")
check("current station TestB after RadioPlay 2",
  player.current() and player.current().name == "TestB")
check("state playing after station switch", player.state() == "playing")

-- 7) Simulate a restart: clear in-memory state, re-load from pidfile.
player._state = "stopped"
player._current = nil
player._loaded = false
player.load()
check("load() re-adopts running mpv", player.state() == "playing")
check("load() pid alive", player.pid() ~= nil and player.pid() ~= 0)

-- 8) Stop.
vim.cmd("RadioStop")
check("state stopped after RadioStop", player.state() == "stopped")
check("is_running false after stop", player.is_running() == false)
check("pid dead after stop",
  (function()
    local p = player.pid()
    return p == nil
  end)())
local cfg = require("myradio.config").get()
check("pidfile removed after stop", #vim.fn.glob(cfg.pid_file, false, true) == 0)

-- 9) Stop when already stopped is a clean no-op.
local ok = pcall(vim.cmd, "RadioStop")
check("RadioStop no-op when stopped", ok)

-- 10) Lualine component reflects state (stopped -> empty text).
local lu = require("myradio.lualine")
check("lualine component empty when stopped", lu.component().text == "")

-- 11) Log file mode produced a file.
check("mpv log file created", #vim.fn.glob(cfg.log_file, false, true) > 0)

io.stdout:write(string.format("\n%d passed, %d failed\n", passed, failed))
vim.cmd("cquit!")
