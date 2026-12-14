--------------------------------------------------------------------------------
-- basedpyright — types, hover, go to definition
--------------------------------------------------------------------------------
-- Installed by Mason (ensure_installed in lua/config/lsp.lua). Pairs with ruff,
-- which lints and formats and has its hover switched off in that same file.
--
-- Astral's `ty` reached 1.0 in December 2026 and is the other credible choice
-- if you already live in the uv/ruff stack. To try it: swap "basedpyright" for
-- "ty" in ensure_installed and rename this file.
return {
  settings = {
    basedpyright = {
      disableOrganizeImports = true, -- ruff owns imports
      analysis = {
        typeCheckingMode = "standard", -- off | basic | standard | strict | all
        inlayHints = { variableTypes = true, callArgumentNames = true },
        diagnosticSeverityOverrides = {
          reportUnusedImport = "none", -- ruff reports this as F401
          reportUnusedVariable = "none", -- ruff: F841
        },
      },
    },
  },
}
