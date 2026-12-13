--[[
	`lute transform` migration: turns `--` docstrings into `---`, the style luau-lsp shows on hover.

	Usage, from the root of a project checked out next to this repository:
		lute transform ../lute-transforms/transforms/docComments.luau src tests -i  -- confirm each file's changes
		lute transform ../lute-transforms/transforms/docComments.luau src tests     -- apply, then check `git diff`
		lute transform ../lute-transforms/transforms/docComments.luau src -- --nested false  -- module level only

	It can also be required as a library: `docComments(parseResult, nested)` returns the replacements, and
	`convertSource(source, nested)` returns the rewritten source and the number of comment lines converted.

	A docstring is the run of `--` line comments directly above a declaration, with no blank line between them
	or before the declaration. Declarations are `local`, `const`, `local function`/`const function`/`export
	function`, `function name()`, `type`/`export type` and `type function`, plus the properties of table types
	(`read workers: number`) and the fields of table constructors (`start = function()`).

	Left as they are:
	- `--[[` block comments: multi-line docstrings stay blocks. A block between the line comments and the
	  declaration ends the run, so the comments above it are left too.
	- Comments already written `---`, directives (`--!native`), lint pragmas (`lute-lint-...`, `selene:`,
	  `stylua:`) and section dividers (`-- Options --`). Only the comments below the last of these convert.
	- Comments above anything that isn't a declaration: notes explaining an `if`, a call, a `return`.
	- Trailing comments at the end of a line.

	The parser can't tell a docstring from a note that explains *why* a declaration is written as it is ("Cast
	to `any`: ..."), so review the changes and put a blank line under any note it shouldn't touch.
	Declarations inside function bodies are included by default; pass `-- --nested false` to only convert
	module-level declarations, type properties and fields of module-level tables.
]]

const syntax = require("@std/syntax")
const printer = require("@std/syntax/printer")
const visitor = require("@std/syntax/visitor")
const transformTypes = require("@std/commands/transform/types")

type Replacements = { [syntax.CstNode]: string | { content: string, preserveTrivia: boolean? } }
type Token = syntax.CstToken

--- Whether a `--` line comment must keep its form wherever it is
const function isSpecial(text: string): boolean
	return string.sub(text, 1, 3) == "---"
		or string.sub(text, 1, 3) == "--!"
		or string.find(text, "^%-%-%s*lute%-lint") ~= nil
		or string.find(text, "^%-%-%s*selene:") ~= nil
		or string.find(text, "^%-%-%s*stylua:") ~= nil
		-- Section divider: `-- Title --`
		or string.find(text, "%s%-%-%s*$") ~= nil
end

--- Number of newlines in `text`
const function newlines(text: string): number
	return select(2, string.gsub(text, "\n", ""))
end

--[[
	Indices into `trivia` (a token's leading trivia) of the `--` comments forming its docstring, top to bottom.
	Empty when the comments directly above the token aren't a docstring to convert.
]]
const function docRun(trivia: { syntax.Trivia }): { number }
	const run: { number } = {}
	--- Newlines since the last comment (or the token): two or more mean a blank line ends the run
	local gap = 0
	for i = #trivia, 1, -1 do
		const t = trivia[i]
		if t.tag == "whitespace" then
			gap += newlines(t.text)
			if gap > 1 then
				break
			end
		elseif t.tag == "comment" and not isSpecial(t.text) then
			table.insert(run, 1, i)
			gap = 0
		else
			-- A block comment, `---` docstring, directive, pragma or divider
			break
		end
	end
	return run
end

--- Concatenated text of `trivia`
const function triviaText(trivia: { syntax.Trivia }): string
	const parts = table.create(#trivia)
	for i, t in trivia do
		parts[i] = t.text
	end
	return table.concat(parts)
end

--- The first token of a statement or table entry that can carry a docstring, if `node` is one
const function leadingToken(node: any): Token?
	if node.kind == "stat" then
		const tag = node.tag
		if tag == "local" then
			return node.exportKeyword or node.localKeyword
		elseif tag == "const" then
			return node.exportKeyword or node.constKeyword
		elseif tag == "localfunction" then
			const attributes = node.func.attributes
			return if #attributes > 0 then attributes[1].name else node.modifierKeyword
		elseif tag == "function" then
			const attributes = node.func.attributes
			return if #attributes > 0 then attributes[1].name else node.func.functionKeyword
		elseif tag == "typealias" or tag == "typefunction" then
			return node.export or node.typeToken or node.type
		end
	elseif node.kind == "property" or node.kind == "indexer" then
		return node.access or node.indexerOpen or node.key
	elseif node.kind == "record" then
		return node.key
	elseif node.kind == "general" then
		return node.indexerOpen
	end
	return nil
end

--[[
	Returns replacements that turn every `--` docstring into `---`, and how many comment lines they cover. With
	`nested` false, declarations inside function bodies are skipped.
]]
const function docComments(parseResult: syntax.CstParseResult, nested: boolean?): (Replacements, number)
	const includeNested = nested ~= false
	--- Statements and table entries, in source order
	const candidates: { any } = {}

	const v = visitor.create()
	v.visitStat = function(stat: syntax.CstStat): boolean
		table.insert(candidates, stat)
		return true
	end
	v.visitExprTable = function(tbl: syntax.CstExprTable): boolean
		for _, entry in tbl.entries do
			table.insert(candidates, entry)
		end
		return true
	end
	v.visitTypeTable = function(tbl: syntax.CstTypeTable): boolean
		for _, entry in tbl.entries do
			table.insert(candidates, entry)
		end
		return true
	end
	-- Without `nested`, function bodies aren't entered (the function's own declaration is already collected)
	v.visitExprFunction = function(_: syntax.CstExprFunction): boolean
		return includeNested
	end
	visitor.visitBlock(parseResult.root, v)

	const replacements: Replacements = {}
	const seen: { [Token]: boolean } = {}
	local count = 0
	for _, candidate in candidates do
		const token = leadingToken(candidate)
		if token == nil or seen[token] then
			continue
		end
		seen[token] = true
		const run = docRun(token.leadingTrivia)
		if #run == 0 then
			continue
		end
		const leading = table.clone(token.leadingTrivia) :: { any }
		for _, i in run do
			leading[i] = { text = "-" .. leading[i].text }
		end
		-- Replaced whole, trivia included, as the printer has no way to replace one trivia item
		replacements[token :: any] = {
			content = triviaText(leading) .. token.text .. triviaText(token.trailingTrivia),
			preserveTrivia = false,
		}
		count += #run
	end

	return replacements, count
end

--[[
	Rewrites `source`, returning the new source and the number of comment lines converted.
	Errors if `source` doesn't parse.
]]
const function convertSource(source: string, nested: boolean?): (string, number)
	const parseResult = syntax.parse(source)
	const replacements, count = docComments(parseResult, nested)
	if count == 0 then
		return source, 0
	end
	return printer.printFile(parseResult, replacements), count
end

const function transform(ctx: transformTypes.Context): Replacements
	return (docComments(ctx.parseresult, ctx.options.nested))
end

return table.freeze({
	options = {
		{ kind = "boolean", name = "nested", default = true },
	},
	transform = transform,
	docComments = docComments,
	convertSource = convertSource,
})
