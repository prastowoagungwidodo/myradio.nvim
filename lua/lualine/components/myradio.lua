--- myradio's lualine component, exposed at the conventional lualine path so
--- that sections can reference it by name:
---
---   lualine_x = { "myradio" }
---
--- lualine's loader resolves string components via
--- `require('lualine.components.' .. name)`; because this file lives under the
--- plugin's `lua/` dir (on the runtimepath), the name `myradio` works.
---
--- Note: for this to resolve, myradio must already be on the runtimepath when
--- lualine sets up (true for a non-lazy `myradio` spec, or when the user's
--- lualine section uses the deferred closure form documented in the README).

return require("myradio.lualine").provider
