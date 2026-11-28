--- Built-in default radio stations.
-- Users normally override these via `require('myradio').setup({ stations = ... })`
-- or `vim.g.myradio = { stations = ... }`.
--
-- A station entry can be:
--   * a string  : the URL (used as both name and url)
--   * a map     : { name = "Jazz", url = "https://..." }
-- The values below are a small curated set of well-known, always-on public
-- streams (no auth, MP3/AAC, no playlist) that are safe defaults to ship with.

return {
  default = {
    { name = "SomaFM Groove Salad", url = "https://ice1.somafm.com/groovesalad-128-mp3" },
    { name = "SomaFM Drone Zone",   url = "https://ice1.somafm.com/dronezone-128-mp3" },
    { name = "SomaFM Secret Agent", url = "https://ice1.somafm.com/secretagent-128-mp3" },
    { name = "SomaFM DEF CON Radio",url = "https://ice1.somafm.com/defcon-128-mp3" },
    { name = "Lofi Girl",           url = "https://lofi.moe/lofi" },
  },
}
