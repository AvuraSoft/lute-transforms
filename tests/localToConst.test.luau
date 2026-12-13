--[[
	Tests for transforms/localToConst.luau. Run from the repository root:
		lute test tests/localToConst.test.luau
]]

const luau = require("@std/luau")
const test = require("@std/test")

const localToConst = require("../transforms/localToConst")

--- { name, input, expected output, expected number of conversions }
const cases: { { any } } = {
	{ "unchanged local", "local x = 1\nprint(x)\n", "const x = 1\nprint(x)\n", 1 },
	{ "assigned", "local x = 1\nx = 2\n", "local x = 1\nx = 2\n", 0 },
	{ "compound assigned", "local x = 1\nx += 1\n", "local x = 1\nx += 1\n", 0 },
	{ "multiple assignment", "local a, b = 1, 2\nb, a = a, b\n", "local a, b = 1, 2\nb, a = a, b\n", 0 },
	{ "one of several names assigned", "local a, b = 1, 2\na = 3\n", "local a, b = 1, 2\na = 3\n", 0 },
	{
		"assigned from a closure",
		"local n = 0\nlocal function inc()\n\tn += 1\nend\ninc()\n",
		"local n = 0\nconst function inc()\n\tn += 1\nend\ninc()\n",
		1,
	},
	{
		"inner shadow assigned",
		"local x = 1\ndo\n\tlocal x = 2\n\tx = 3\nend\nprint(x)\n",
		"const x = 1\ndo\n\tlocal x = 2\n\tx = 3\nend\nprint(x)\n",
		1,
	},
	{
		"outer assigned, inner shadow not",
		"local x = 1\nx = 5\ndo\n\tlocal x = 2\n\tprint(x)\nend\n",
		"local x = 1\nx = 5\ndo\n\tconst x = 2\n\tprint(x)\nend\n",
		1,
	},
	{ "no initializer", "local x\nx = 1\nlocal y\nprint(y)\n", "local x\nx = 1\nlocal y\nprint(y)\n", 0 },
	{ "fewer values than names", "local a, b = 1\nprint(a, b)\n", "local a, b = 1\nprint(a, b)\n", 0 },
	{
		"trailing call fills names",
		'local a, b = string.find("ab", "b")\n',
		'const a, b = string.find("ab", "b")\n',
		1,
	},
	{
		"trailing call after values",
		'local a, b, c = 1, string.find("ab", "b")\n',
		'const a, b, c = 1, string.find("ab", "b")\n',
		1,
	},
	{
		"varargs fill names",
		"local function f(...)\n\tlocal a, b = ...\n\treturn a, b\nend\n",
		"const function f(...)\n\tconst a, b = ...\n\treturn a, b\nend\n",
		2,
	},
	{
		"parenthesised call is one value",
		'local a, b = (string.find("ab", "b"))\n',
		'local a, b = (string.find("ab", "b"))\n',
		0,
	},
	{ "local function assigned", "local function f() end\nf = nil\n", "local function f() end\nf = nil\n", 0 },
	{
		"function statement assigns a local",
		"local f = nil\nfunction f() end\n",
		"local f = nil\nfunction f() end\n",
		0,
	},
	{
		"recursive local function",
		"local function fact(n: number): number\n\treturn if n <= 1 then 1 else n * fact(n - 1)\nend\n",
		"const function fact(n: number): number\n\treturn if n <= 1 then 1 else n * fact(n - 1)\nend\n",
		1,
	},
	{
		"attribute",
		"@native local function g()\n\treturn 1\nend\n",
		"@native const function g()\n\treturn 1\nend\n",
		1,
	},
	{ "trivia kept", "local --[[keep]] x = 1 -- trailing\n", "const --[[keep]] x = 1 -- trailing\n", 1 },
	{
		"comments and strings untouched",
		'-- local a = 1\nlocal s = "local b = 2"\n',
		'-- local a = 1\nconst s = "local b = 2"\n',
		1,
	},
	{
		"field mutation and loop variables",
		"local t = {}\nt.x = 1\nfor i = 1, 2 do\n\tlocal v = i\n\tt[v] = i\nend\n",
		"const t = {}\nt.x = 1\nfor i = 1, 2 do\n\tconst v = i\n\tt[v] = i\nend\n",
		2,
	},
	{
		"methods on a local table",
		"local M = {}\nfunction M.f() end\nfunction M:g() end\n",
		"const M = {}\nfunction M.f() end\nfunction M:g() end\n",
		1,
	},
	{ "already const", "const k = 1\n", "const k = 1\n", 0 },
	-- Shares the `localfunction` node with `local function`, so it must not be counted or rewritten again
	{ "already const function", "const function f() end\n", "const function f() end\n", 0 },
	-- `export function` shares the node too, and must keep its keyword
	{ "export function", "export function f() end\n", "export function f() end\n", 0 },
	{ "type annotations", 'local a: number, b: string = 1, "s"\n', 'const a: number, b: string = 1, "s"\n', 1 },
	{ "CRLF line endings", "local x = 1\r\nprint(x)\r\n", "const x = 1\r\nprint(x)\r\n", 1 },
}

test.suite("localToConst", function(suite)
	for _, case in cases do
		const name: string, input: string, expected: string, expectedCount: number = case[1], case[2], case[3], case[4]

		suite:case(name, function(assert)
			const output, count = localToConst.convertSource(input)
			assert.eq(output, expected, `got\n{output}\nwant\n{expected}`)
			assert.eq(count, expectedCount, `converted {count}, want {expectedCount}`)
			--- The result must still be valid Luau (const rules are enforced at compile time)
			const compiled, err = pcall(luau.compile, output)
			assert.that(compiled, `output doesn't compile: {err}`)
		end)

		-- Running it again changes nothing
		suite:case(`{name} (idempotent)`, function(assert)
			assert.eq(localToConst.convertSource(expected), expected)
		end)
	end
end)
