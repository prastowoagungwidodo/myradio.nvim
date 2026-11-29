# myradio.nvim

Play online radio in Neovim, powered by `mpv`.

![Radio Menu](https://raw.githubusercontent.com/prastowoagungwidodo/myradio.nvim/refs/heads/main/screenshot/RadioList.png)

```vim
:RadioPlay          " start the first configured station
:RadioPlay 2        " start station #2
:RadioPlay <url>    " start an arbitrary stream URL
:RadioPause         " pause (audio position is retained)
:RadioStop          " stop and exit mpv
:RadioSearch <kw>   " search radio-browser.info, pick a result
```

A small `▶` / `⏸` icon + the station name appear in [lualine](https://github.com/lfredriksen/lualine)
while the radio is playing / paused — **automatically**, no lualine
configuration required. By default the indicator shows in the **tabline**;
point it at the statusline or both via `lualine.place` (see [Configure](#configure)).
The stream keeps playing when you quit Neovim and is picked up automatically by
the next session.

`:RadioList` opens a picker to choose a station. If [snacks.nvim](https://github.com/greg0ire/snacks.nvim)
is available it uses its picker, otherwise it falls back to the built-in
`vim.ui.select` menu.

`:RadioSearch <keyword>` looks up stations on [radio-browser.info](https://www.radio-browser.info)
and plays one through the same picker. It shells out to `curl` (see
[Configure](#configure) to switch mirrors or disable it).

To opt out of the lualine indicator:

```lua
require("myradio").setup({ lualine = { enabled = false } })
```

## Requirements

- Neovim **0.11+**
- [mpv](https://mpv.io/) in `$PATH`
- `curl` in `$PATH` (only for `:RadioSearch` — see [Search](#search))

No other plugins are required.

## Install

### LazyVim

Create `lua/plugins/myradio.lua` (or add the spec to `lua/config/plugins.lua`).
Spec modules are auto-loaded — just `return` a spec table, do **not** wrap it in
`require("lazy").setup(...)`:

```lua
return {
  {
    "prastowoagungwidodo/myradio.nvim",
    lazy = false,        -- register the Radio* commands at startup
    opts = {
      stations = {
        { name = "Jazz", url = "https://example.com/jazz.m3u8" },
        "https://example.com/classical.mp3",
      },
    },
  },
}
```

### Standalone lazy.nvim

In your main lazy bootstrap:

```lua
require("lazy").setup({
  {
    "prastowoagungwidodo/myradio.nvim",
    lazy = false,
    opts = {
      stations = {
        { name = "Jazz", url = "https://example.com/jazz.m3u8" },
      },
    },
  },
})
```

### vim-plug

```vim
call plug('#prastowoagungwidodo/myradio.nvim')
```

### Manually

Clone into a `packpath` and add to `:runtimepath`, then call
`require('myradio').setup({ ... })` in your config.

## Configure

Radio station URLs are configured in the plugin options (see `|myradio-config|`):

```lua
require("myradio").setup({
  stations = {
    { name = "Jazz", url = "https://example.com/jazz.m3u8" },
    "https://example.com/classical.mp3",
  },
  -- Optional:
  cmd_prefix = "Radio",       -- command prefix
  mpv_bin = "mpv",           -- mpv executable
  mpv_args = { "--no-video", "--really-quiet" },
  log = "null",               -- or "file" to capture mpv output
  lualine = {
    enabled = true,
    active_icon = "▶",
    paused_icon = "⏸",
    -- Show the station name next to the icon (false = icon only)
    show_station_name = true,
    -- Where to show the indicator:
    --   "tabline"   (default) — tabline only
    --   "statusline"          — statusline only
    --   "both"                — both tabline and statusline
    place = "tabline",
  },
  -- :RadioSearch options (see Search below):
  search = {
    enabled = true,
    api_base = "https://de1.api.radio-browser.info/json/stations/byname",
    curl_bin = "curl",
    limit = 30,
    timeout = 15,
    connect_timeout = 5,
  },
})
```

You can also set `vim.g.myradio = { stations = { … } }` instead of calling
`setup()`; both are merged.

## Search

`:RadioSearch <keyword>` queries the [radio-browser.info](https://www.radio-browser.info)
directory and plays a result through the station picker. The keyword may be
omitted: `:RadioSearch` with no argument prompts for it.

The request is made with `curl` through an async job, so the UI never blocks.
Behaviour is controlled by the `search` options (all optional):

| Option | Default | Meaning |
|---|---|---|
| `search.enabled` | `true` | set `false` to disable `:RadioSearch` |
| `search.api_base` | `…/json/stations/byname` | the directory mirror to query — the keyword and `?limit=N` are appended |
| `search.curl_bin` | `"curl"` | path to `curl` (resolved via `PATH` when `"curl"`) |
| `search.limit` | `30` | max results returned |
| `search.timeout` | `15` | curl `--max-time` in seconds |
| `search.connect_timeout` | `5` | curl `--connect-timeout` in seconds |

radio-browser.info is a user-run directory of public streams — it is a
community resource, not an official service. The mirror you point `api_base`
at must be reachable; if your network policy allowlists egress hosts, allow
the mirror host (e.g. `de1.api.radio-browser.info`).

## How it works

`myradio` launches `mpv --idle <url>` **detached** (it survives a Neovim
restart) and records the pid under `stdpath("data")/myradio/myradio.pid`.
Pause / resume / stop are done with POSIX signals:

| action | signal |
|---|---|
| pause  | `SIGSTOP`  |
| resume | `SIGCONT`  |
| stop   | `SIGTERM`  |

Liveness is checked with `kill -0`, so the plugin re-adopts a running stream
on startup.

## Docs

Run `:helptags ALL` after install, then `:h myradio`.

## License

MIT
