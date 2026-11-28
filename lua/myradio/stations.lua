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
		{ name = "Mettaswara Soft Rock", url = "https://mettaswara.com:8700/slowrock" },
		{ name = "Mettaswara Top 40", url = "https://mettaswara.com:8700/theone" },
		{ name = "Mettaswara 80's", url = "https://mettaswara.com:8700/mettatrow" },
		{ name = "Mettaswara 2000", url = "https://mettaswara.com:8700/theonest" },
		{ name = "Mettaswara Indonesia", url = "https://mettaswara.com:8700/indo" },
		{ name = "Mettaswara Indonesia 2000", url = "https://mettaswara.com:8700/indo00" },
		{ name = "Mettaswara Java", url = "https://mettaswara.com:8700/java" },
	},
}
