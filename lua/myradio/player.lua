--- Player: controls a detached mpv process via POSIX signals + a pidfile.
--
-- Why signals + pidfile instead of in-process libuv IPC:
--   * It survives a Neovim restart (mpv keeps playing; the pidfile lets a new
--     session take it back).
--   * It has no external dependencies (no `nc`/`socat`) and works on any
--     Neovim build, including ones without the convenience `uv` API.
--
-- State machine:
--   stopped  -> playing   (play)
--   playing  -> paused    (pause, SIGSTOP freezes the process)
--   paused   -> playing   (resume, SIGCONT)
--   *        -> stopped   (stop, SIGTERM; pidfile removed)
--
-- Liveness is always re-derived from the pidfile via `kill -0` so a freshly
-- loaded session can pick up a process started by a previous one.

local config = require("myradio.config")

local M = {}

-- ---------------------------------------------------------------------------
-- Plain-local helpers (must precede the public commands that use them)
-- ---------------------------------------------------------------------------

local function refresh_ui()
  pcall(function()
    require("myradio.lualine").refresh()
  end)
end

local function shescape(s)
  return vim.fn.shellescape(tostring(s))
end

local function argv_to_shell(argv)
  local parts = {}
  for _, a in ipairs(argv) do
    table.insert(parts, shescape(a))
  end
  return table.concat(parts, " ")
end

local function first_station(cfg)
  return (cfg.stations or {})[1]
end

-- ---------------------------------------------------------------------------
-- Internal state + queries
-- ---------------------------------------------------------------------------

M._state = "stopped"  -- "stopped" | "playing" | "paused"
M._current = nil      -- { name, url }
M._loaded = false     -- whether we have read the pidfile this session

local function read_pid()
  local cfg = config.get()
  if vim.fn.filereadable(cfg.pid_file) == 0 then
    return nil
  end
  local pid = vim.fn.readfile(cfg.pid_file, true, -1)[1]
  return pid and vim.fn.trim(pid) or nil
end

local function pid_alive(pid)
  pid = pid or read_pid()
  if not pid then
    return false
  end
  vim.fn.system("kill -0 " .. pid .. " 2>/dev/null")
  return vim.v.shell_error == 0
end

local function notify(msg)
  -- This build's nvim_notify requires the config table (3rd arg).
  pcall(vim.api.nvim_notify, "[myradio] " .. msg, vim.log.levels.INFO, {})
end

--- Block the main thread for `ms` milliseconds. A short shell `sleep` is the
-- most portable primitive available (Neovim has no blocking `vim.fn.pause`).
local function sleep_ms(ms)
  local secs = tostring(ms / 1000)
  vim.fn.system("sleep " .. secs)
end

--- Persist `{ name, url, paused }` so a new session can restore what's playing
-- (lualine shows the station name across Neovim restarts).
local function save_state()
  local cfg = config.get()
  if not cfg.state_file or cfg.state_file == "" then
    return
  end
  local payload = {
    name = M._current and M._current.name or nil,
    url = M._current and M._current.url or nil,
    paused = M._state == "paused",
  }
  pcall(vim.fn.writefile, { vim.json.encode(payload) }, cfg.state_file)
end

--- Read the persisted state back. @return table|nil { name, url, paused }
local function read_state()
  local cfg = config.get()
  if not cfg.state_file or cfg.state_file == "" then
    return nil
  end
  if vim.fn.filereadable(cfg.state_file) == 0 then
    return nil
  end
  local line = vim.fn.readfile(cfg.state_file, true, -1)[1]
  if not line then
    return nil
  end
  local ok, decoded = pcall(vim.json.decode, line)
  if not ok or type(decoded) ~= "table" then
    return nil
  end
  return decoded
end

--- Re-sync with any mpv process left over from a previous Neovim session.
function M.load()
  local cfg = config.get()
  local pid = read_pid()
  if pid and pid_alive(pid) then
    M._state = "playing"
    -- Restore which station was playing (and whether it was paused).
    local saved = read_state()
    if saved and saved.url then
      M._current = { name = saved.name or vim.fn.fnamemodify(saved.url, ":t"), url = saved.url }
      if saved.paused then
        M._state = "paused"
      end
    end
  else
    M._state = "stopped"
    M._current = nil
    if cfg.pid_file and #cfg.pid_file > 0 then
      pcall(vim.fn.delete, cfg.pid_file)
    end
    -- Drop a stale state file too.
    if cfg.state_file and #cfg.state_file > 0 then
      pcall(vim.fn.delete, cfg.state_file)
    end
  end
  M._loaded = true
end

--- @return "stopped"|"playing"|"paused"
--- @return "stopped"|"playing"|"paused"
function M.state()
  if not M._loaded then
    M.load()
  end
  -- A running process that has since died must be reported as stopped.
  if M._state ~= "stopped" and not pid_alive() then
    M._state = "stopped"
    -- Keep _current (the last played station) for "play the last station",
    -- but clear the on-disk state so a reload doesn't revive it.
    pcall(vim.fn.delete, config.get().state_file)
  end
  return M._state
end

--- @return boolean true while a live mpv process exists (playing OR paused).
function M.is_running()
  return M.state() ~= "stopped"
end

--- @return boolean true while actively playing (not paused).
function M.is_playing()
  return M.state() == "playing"
end

--- @return boolean true while paused.
function M.is_paused()
  return M.state() == "paused"
end

--- @return table|nil the current { name, url } station.
function M.current()
  return M._current
end

--- @return number|nil the mpv pid if running.
function M.pid()
  if not M._loaded then
    M.load()
  end
  return M._state == "stopped" and nil or read_pid()
end

-- ---------------------------------------------------------------------------
-- Public commands
-- ---------------------------------------------------------------------------

--- Play a station.
-- @param url string|nil stream URL; nil plays the last station or the first
--   configured one.
-- @param name string|nil human-readable name (for display).
-- @return boolean, string? success flag and an optional error message.
function M.play(url, name)
  local cfg = config.get()

  local target
  if url then
    target = { name = name or vim.fn.fnamemodify(url, ":t"), url = url }
  else
    target = M._current or first_station(cfg)
  end
  if not target then
    return false, "no station to play (none configured)"
  end

  -- Already running this exact station? Just resume if it was paused.
  if M._current and M._current.url == target.url and M.is_running() then
    if M._state == "paused" then
      M.resume()
    end
    return true, "already playing " .. tostring(target.name)
  end

  -- Stop any existing process first.
  M.stop()

  M._current = target

  local argv = { cfg.mpv_bin }
  for _, a in ipairs(cfg.mpv_args or {}) do
    table.insert(argv, a)
  end
  table.insert(argv, "--force-media-title=" .. tostring(target.name))
  -- `--idle` keeps mpv alive if the stream hiccups so the pid stays stable
  -- for pause/resume and the process outlives a bad connection.
  table.insert(argv, "--idle")
  table.insert(argv, target.url)

  local outfile = "/dev/null"
  if cfg.log == "file" and cfg.log_file then
    outfile = cfg.log_file
  end

  local launch = string.format(
    "%s </dev/null >%s 2>&1 & echo $! > %s",
    argv_to_shell(argv),
    shescape(outfile),
    shescape(cfg.pid_file)
  )
  vim.fn.system({ "sh", "-c", launch })

  local pid = read_pid()
  sleep_ms(80) -- let mpv start up
  if pid and pid_alive(pid) then
    M._state = "playing"
    save_state()
    notify("playing " .. tostring(target.name))
    refresh_ui()
    return true
  end

  M._state = "stopped"
  M._current = nil
  return false, "mpv failed to start (check mpv_bin and that it supports --idle)"
end

--- Pause the stream (SIGSTOP). No-op if not playing.
function M.pause()
  if not M.is_playing() then
    return
  end
  local pid = read_pid()
  if pid then
    vim.fn.system("kill -STOP " .. pid .. " 2>/dev/null")
    M._state = "paused"
    save_state()
    notify("paused")
    refresh_ui()
  end
end

--- Resume a paused stream (SIGCONT). No-op if not paused.
function M.resume()
  if not M.is_paused() then
    return
  end
  local pid = read_pid()
  if pid then
    vim.fn.system("kill -CONT " .. pid .. " 2>/dev/null")
    M._state = "playing"
    save_state()
    notify("resumed")
    refresh_ui()
  end
end

--- Toggle playing <-> paused; starts the last station if stopped.
function M.toggle()
  if M.is_playing() then
    M.pause()
  elseif M.is_paused() then
    M.resume()
  else
    M.play()
  end
end

--- Resolve a station reference to a { name, url } entry.
-- @param ref number|string|table a 1-based index, a URL, or { name, url }.
-- @return table|nil { name, url }
function M.resolve_station(ref)
  local list = config.get().stations or {}
  if type(ref) == "number" then
    local e = list[ref]
    if not e and #list > 0 then
      e = list[1]
    end
    return e and { name = e.name, url = e.url } or nil
  elseif type(ref) == "string" then
    return { name = vim.fn.fnamemodify(ref, ":t"), url = ref }
  elseif type(ref) == "table" and ref.url then
    return { name = ref.name or ref.url, url = ref.url }
  end
  return nil
end

--- Stop the radio: kill mpv and clear the pidfile.
function M.stop()
  local pid = read_pid()
  if pid and pid_alive(pid) then
    vim.fn.system("kill -TERM " .. pid .. " 2>/dev/null")
    for _ = 1, 10 do
      if not pid_alive(pid) then
        break
      end
      sleep_ms(50)
    end
  end
  local cfg = config.get()
  if cfg.pid_file and #cfg.pid_file > 0 then
    pcall(vim.fn.delete, cfg.pid_file)
  end
  if cfg.state_file and #cfg.state_file > 0 then
    pcall(vim.fn.delete, cfg.state_file)
  end
  local was_running = M._state ~= "stopped"
  M._state = "stopped"
  M._current = nil
  if was_running then
    notify("stopped")
    refresh_ui()
  end
end

return M
