--- Configuration handling.
-- Merges user-provided options (via `require('myradio').setup(opts)` or
-- `vim.g.myradio`) with the defaults below and validates them.

local M = {}

--- The default configuration table.
M.defaults = {
  -- Command prefix. Final commands: <cmd_prefix>Play / Pause / Stop /
  -- Toggle / List / Current. Default "Radio" gives RadioPlay, RadioPause,
  -- RadioStop, RadioToggle, RadioList, RadioCurrent.
  cmd_prefix = "Radio",

  -- Radio station list. May be a list of URL strings or a list of
  -- { name, url } maps. nil means "use the bundled default stations".
  stations = nil,

  -- Path to the mpv binary (resolved via PATH when nil).
  mpv_bin = "mpv",

  -- mpv arguments appended to the url. Useful for audio tweaks.
  -- Kept minimal: no video, quiet output.
  mpv_args = {
    "--no-video",
    "--really-quiet",
  },

  -- Where mpv's stdout/stderr go. "null" (default) -> /dev/null;
  -- "file" -> a log file under stdpath('data'), path exposed by get().log_file.
  log = "null",

  -- lualine integration (enabled only when lualine is present).
  lualine = {
    enabled = true,
    active_icon = "▶",    -- shown while playing
    paused_icon = "⏸",   -- shown while paused
    -- Whether to show the station name next to the icon.
    -- false shows only the ▶/⏸ icon.
    show_station_name = true,
    -- Where to place the indicator: "tabline" (default), "statusline", or
    -- "both".
    place = "tabline",
  },

  -- Radio station search via the radio-browser.info API.
  -- `:RadioSearch <keyword>` fetches matching stations and plays one through
  -- a picker. Requires `curl` in $PATH (or set `curl_bin`).
  search = {
    enabled = true,
    -- API prefix. The keyword (URL-encoded) and `?limit=N` are appended:
    --   <api_base>/<keyword>?limit=<limit>
    -- The radio-browser project recommends picking a mirror close to you.
    api_base = "https://de1.api.radio-browser.info/json/stations/byname",
    curl_bin = "curl",
    limit = 30,          -- max results returned per search
    timeout = 15,        -- curl --max-time (seconds)
    connect_timeout = 5, -- curl --connect-timeout (seconds)
  },
}

--- Merged configuration, populated lazily by `M.get()`/`M.setup()`.
M.config = nil

--- Deep-merge `src` into `dst` in place. Returns `dst`.
local function deep_merge(dst, src)
  for k, v in pairs(src) do
    if type(v) == "table" and type(dst[k]) == "table" then
      deep_merge(dst[k], v)
    else
      dst[k] = v
    end
  end
  return dst
end

--- Normalise the `stations` field into a list of `{ name, url }`.
local function normalize_stations(raw)
  local out = {}
  if raw == nil then
    return out
  end
  for i, s in ipairs(raw) do
    if type(s) == "string" then
      out[i] = { name = s, url = s }
    elseif type(s) == "table" and s.url then
      out[i] = { name = s.name or ("Station " .. i), url = s.url }
    end
  end
  return out
end

--- Compute the fixed path to the pidfile so a restart can still stop mpv.
local function default_pid_file()
  local dir = vim.fn.stdpath("data") .. "/myradio"
  vim.fn.mkdir(dir, "p")
  return dir .. "/myradio.pid"
end

--- Compute the log file path (used when log == "file").
local function default_log_file()
  local dir = vim.fn.stdpath("data") .. "/myradio"
  vim.fn.mkdir(dir, "p")
  return dir .. "/mpv.log"
end

--- Compute the fixed path to the state file so the current station survives a
-- restart (lualine can show the station name even after reloading nvim).
local function default_state_file()
  local dir = vim.fn.stdpath("data") .. "/myradio"
  vim.fn.mkdir(dir, "p")
  return dir .. "/myradio.state"
end

--- Setup the plugin.
-- @param opts table|nil partial user options; merged onto defaults.
-- @return table the resolved, fully-populated config.
function M.setup(opts)
  opts = opts or {}
  if type(vim.g.myradio) == "table" then
    deep_merge(opts, vim.g.myradio)
  end

  local resolved = vim.deepcopy(M.defaults)
  deep_merge(resolved, opts)

  -- stations: user-supplied > vim.g-supplied > bundled defaults.
  if resolved.stations == nil then
    resolved.stations = require("myradio.stations").default
  end
  resolved.stations = normalize_stations(resolved.stations)

  resolved.pid_file = resolved.pid_file or default_pid_file()
  resolved.state_file = resolved.state_file or default_state_file()
  if resolved.log == "file" then
    resolved.log_file = default_log_file()
  end

  M.config = resolved
  return resolved
end

--- Return the active config. Lazily runs `setup()` with no overrides the first
-- time it is called so a session that never calls setup() still gets a valid,
-- fully-populated config (with pid_file etc.).
function M.get()
  if M.config == nil then
    M.setup({})
  end
  return M.config
end

return M
