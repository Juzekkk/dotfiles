--------------------------------------------------------------------------------
-- lua_ls — overrides only
--------------------------------------------------------------------------------
-- cmd, filetypes and root_markers come from nvim-lspconfig's own lsp/lua_ls.lua.
-- This file is in after/ so it wins over that one.
--
-- The file name must be the lspconfig server name (lua_ls), not the Mason
-- package name (lua-language-server): mason-lspconfig and lazydev both look
-- clients up by it.
--
-- Workspace library paths are not set here. lazydev adds them as you use them,
-- which keeps the server from indexing all of ~/.local/share/nvim.
return {
  settings = {
    Lua = {
      runtime = { version = "LuaJIT" },
      workspace = { checkThirdParty = false },
      telemetry = { enable = false },
      hint = { enable = true, arrayIndex = "Disable" },
      format = { enable = false }, -- stylua does this, through conform
    },
  },
}
