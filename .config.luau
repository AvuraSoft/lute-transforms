--[[
	Project configuration for Luau (luau-lsp, Lute's require resolution) and Lute's tools.
	It replaces .luaurc: Luau refuses to resolve aliases when a folder has both files ("ambiguous configuration file").

	Keys under `luau` are .luaurc's, but luau-lsp only reads `languagemode` in lowercase here (checked with
	luau-lsp 1.70.1: `languageMode` is silently ignored).
]]

return {
	luau = {
		languagemode = "strict",
		aliases = {
			std = "~/.lute/typedefs/1.0.1/std",
			lute = "~/.lute/typedefs/1.0.1/lute",
		},
	},
}
