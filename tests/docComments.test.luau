--[[
	Tests for transforms/docComments.luau. Run from the repository root:
		lute test tests/docComments.test.luau
]]

const luau = require("@std/luau")
const test = require("@std/test")

const docComments = require("../transforms/docComments")

--- { name, input, expected output, expected number of comment lines converted }
const cases: { { any } } = {
	{ "const", "-- Doc\nconst a = 1\n", "--- Doc\nconst a = 1\n", 1 },
	{ "local", "-- Doc\nlocal a = 1\n", "--- Doc\nlocal a = 1\n", 1 },
	{ "several lines", "-- One\n-- Two\nconst a = 1\n", "--- One\n--- Two\nconst a = 1\n", 2 },
	{ "local function", "-- Doc\nlocal function f() end\n", "--- Doc\nlocal function f() end\n", 1 },
	{ "const function", "-- Doc\nconst function f() end\n", "--- Doc\nconst function f() end\n", 1 },
	{ "export function", "-- Doc\nexport function f() end\n", "--- Doc\nexport function f() end\n", 1 },
	{ "function statement", "-- Doc\nfunction M.f() end\n", "--- Doc\nfunction M.f() end\n", 1 },
	{ "attribute", "-- Doc\n@native\nlocal function f() end\n", "--- Doc\n@native\nlocal function f() end\n", 1 },
	{ "type", "-- Doc\ntype T = number\n", "--- Doc\ntype T = number\n", 1 },
	{ "export type", "-- Doc\nexport type T = number\n", "--- Doc\nexport type T = number\n", 1 },
	{ "type function", "-- Doc\ntype function f() end\n", "--- Doc\ntype function f() end\n", 1 },
	{
		"type properties",
		"type T = {\n\t-- Doc\n\tread a: number,\n\t-- Doc\n\tb: string,\n}\n",
		"type T = {\n\t--- Doc\n\tread a: number,\n\t--- Doc\n\tb: string,\n}\n",
		2,
	},
	{
		"table fields",
		'return {\n\t-- Doc\n\ta = 1,\n\t-- Doc\n\t["b"] = 2,\n}\n',
		'return {\n\t--- Doc\n\ta = 1,\n\t--- Doc\n\t["b"] = 2,\n}\n',
		2,
	},
	{
		"declaration in a function",
		"local function f()\n\t-- Doc\n\tlocal x = 1\n\treturn x\nend\n",
		"local function f()\n\t--- Doc\n\tlocal x = 1\n\treturn x\nend\n",
		1,
	},
	{ "blank line before the declaration", "-- Note\n\nconst a = 1\n", "-- Note\n\nconst a = 1\n", 0 },
	{ "statement that isn't a declaration", "-- Note\nprint(1)\n", "-- Note\nprint(1)\n", 0 },
	{ "trailing comment", "const a = 1 -- Note\nconst b = 2\n", "const a = 1 -- Note\nconst b = 2\n", 0 },
	{ "block comment", "--[[\n\tDoc\n]]\nconst a = 1\n", "--[[\n\tDoc\n]]\nconst a = 1\n", 0 },
	{
		"line comments above a block comment",
		"-- Note\n--[[ Doc ]]\nconst a = 1\n",
		"-- Note\n--[[ Doc ]]\nconst a = 1\n",
		0,
	},
	{ "already ---", "--- Doc\nconst a = 1\n", "--- Doc\nconst a = 1\n", 0 },
	{ "below ---", "--- Doc\n-- More\nconst a = 1\n", "--- Doc\n--- More\nconst a = 1\n", 1 },
	{ "directive", "--!native\nconst a = 1\n", "--!native\nconst a = 1\n", 0 },
	{ "section divider", "-- Options --\nconst a = 1\n", "-- Options --\nconst a = 1\n", 0 },
	{
		"lint pragma",
		"-- lute-lint-global-ignore(x)\nconst a = 1\n",
		"-- lute-lint-global-ignore(x)\nconst a = 1\n",
		0,
	},
	{ "below a divider", "-- Options --\n-- Doc\nconst a = 1\n", "-- Options --\n--- Doc\nconst a = 1\n", 1 },
	{ "CRLF line endings", "-- Doc\r\nconst a = 1\r\n", "--- Doc\r\nconst a = 1\r\n", 1 },
}

test.suite("docComments", function(suite)
	for _, case in cases do
		const name: string, input: string, expected: string, expectedCount: number = case[1], case[2], case[3], case[4]

		suite:case(name, function(assert)
			const output, count = docComments.convertSource(input)
			assert.eq(output, expected, `got\n{output}\nwant\n{expected}`)
			assert.eq(count, expectedCount, `converted {count}, want {expectedCount}`)
			const compiled, err = pcall(luau.compile, output)
			assert.that(compiled, `output doesn't compile: {err}`)
		end)

		-- Running it again changes nothing
		suite:case(`{name} (idempotent)`, function(assert)
			assert.eq(docComments.convertSource(expected), expected)
		end)
	end

	suite:case("nested false skips declarations in function bodies", function(assert)
		const input =
			"-- Doc\nlocal function f()\n\t-- Note\n\tlocal x = {\n\t\t-- Note\n\t\ta = 1,\n\t}\n\treturn x\nend\n"
		const output, count = docComments.convertSource(input, false)
		assert.eq(output, "--- Doc\n" .. string.sub(input, 8))
		assert.eq(count, 1)
	end)
end)
