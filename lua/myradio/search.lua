--- Radio station search via the radio-browser.info API.
--
-- Uses `curl` through `vim.fn.jobstart` (asynchronous). This Neovim build
-- has no usable `vim.fn.http_get`, so the HTTP call is delegated to `curl`,
-- which matches the rest of the plugin's POSIX approach (mpv, signals).
--
-- Search results are returned to the caller as a list of `{ name, url }`
-- entries, ready to hand to a picker or `player.play`.
--
-- Egress note: the request goes to a public radio-browser mirror. If your
-- network policy allowlists outbound hosts (e.g. Prismor), allow
-- `search.api_base`'s host (or run `prismor egress allow <host>`).

local config = require("myradio.config")

local M = {}

--- At most one search in flight; a new one is a no-op until it completes.
local in_flight = false

--- Percent-encode a UTF-8 string for inclusion in a URL path segment.
local function url_encode(s)
  local out = {}
  for i = 1, #s do
    local b = s:byte(i)
    if b >= 48 and b <= 57
      or b >= 65 and b <= 90
      or b >= 97 and b <= 122
      or b == 45 or b == 46 or b == 95 or b == 126 then
      out[#out + 1] = s:sub(i, i)
    else
      out[#out + 1] = string.format("%%%02X", b)
    end
  end
  return table.concat(out)
end

--- Map raw radio-browser station objects to `{ name, url }`, capped at `limit`.
local function map_entries(raw, limit)
  local out = {}
  for _, e in ipairs(raw or {}) do
    if #out < limit then
      local url = e.url_resolved or e.url or e.homepage
      if url and url ~= "" then
        out[#out + 1] = { name = e.name or "Station", url = url }
      end
    end
  end
  return out
end

--- Search radio-browser.info for stations whose name matches `keyword`.
-- @param keyword string the search term.
-- @param cb fun(stations: table|nil, err: string|nil) called on the main
--   thread when the request finishes. `stations` is a list of
--   `{ name, url }` (empty = no match); `err` is set on failure.
-- @return boolean true if a search request was started.
function M.search(keyword, cb)
  keyword = (keyword or ""):gsub("^%s+", ""):gsub("%s+$", "")
  local base = config.get().search or {}

  if keyword == "" then
    if cb then
      cb(nil, "empty search term")
    end
    return false
  end

  if base.enabled == false then
    if cb then
      cb(nil, "search is disabled (set search.enabled = true)")
    end
    return false
  end

  if in_flight then
    if cb then
      cb(nil, "a search is already in flight")
    end
    return false
  end

  in_flight = true
  local limit = base.limit or 30
  local out_path = vim.fn.tempname()
  local err

  -- `--fail` makes curl exit non-zero on any HTTP >= 400, so a single exit
  -- code tells us everything (0 = success, 22 = HTTP error, else network).
  -- The JSON body goes straight to a temp file; we never parse curl's stdout,
  -- which avoids a race between on_exit and on_stdout.
  local api_base = base.api_base or "https://de1.api.radio-browser.info/json/stations/byname"
  local url = api_base .. "/" .. url_encode(keyword) .. "?limit=" .. tostring(limit)
  local argv = {
    base.curl_bin or "curl",
    "-sS",
    "--fail",
    "--max-time",
    tostring(base.timeout or 15),
    "--connect-timeout",
    tostring(base.connect_timeout or 5),
    "-o",
    out_path,
    url,
  }

  local ok, jid = pcall(vim.fn.jobstart, argv, {
    on_exit = function(_, code)
      in_flight = false
      if code == 0 then
        local body = table.concat(vim.fn.readfile(out_path, true, -1), "\n")
        -- pcall returns (ok, result): the decoded table is the 2nd value.
        local okd, decoded = pcall(vim.json.decode, body)
        if okd and type(decoded) == "table" then
          local stations = map_entries(decoded, limit)
          if cb then
            cb(stations)
          end
        else
          err = "could not decode API response"
            .. (type(decoded) == "string" and (" : " .. string.sub(decoded, 1, 120)) or "")
        end
      else
        err = string.format("curl failed (exit %d)", code)
      end
      pcall(vim.fn.delete, out_path)
      if err and cb then
        cb(nil, err)
      end
    end,
  })

  if not ok then
    in_flight = false
    if cb then
      cb(nil, "failed to start search: " .. tostring(jid))
    end
    return false
  end

  if jid == -1 then
    in_flight = false
    if cb then
      cb(nil, "failed to start the curl process")
    end
    return false
  end

  return true
end

return M
