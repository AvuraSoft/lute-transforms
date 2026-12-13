# lute-transforms

Code transforms for `lute transform`, shared by AvuraSoft's Luau projects. Each one rewrites source through
Lute's `@std/syntax` parser and printer, which keep comments and whitespace exactly as they were.

| Transform | What it does |
| --- | --- |
| [`localToConst`](transforms/localToConst.luau) | Rewrites `local` declarations that are never reassigned as `const` |
| [`docComments`](transforms/docComments.luau) | Turns `--` docstrings above declarations into `---`, the style luau-lsp shows on hover. `--[[` blocks stay blocks |

Each file's header comment documents exactly what it changes and what it leaves alone.

## Usage

Check this repository out next to your project (`AvuraSoft/<project>` and `AvuraSoft/lute-transforms`), then run
from your project's root:

```sh
lute transform ../lute-transforms/transforms/localToConst.luau src tests -i   # confirm each file's changes
lute transform ../lute-transforms/transforms/localToConst.luau src tests      # apply them in place
```

Options go after `--`, e.g. `docComments` only converts module-level declarations with:

```sh
lute transform ../lute-transforms/transforms/docComments.luau src -- --nested false
```

`--dry-run` lists the files a transform would process but shows no changes (Lute 1.0.1), so review with `-i` or
`git diff` afterwards. `docComments` can't tell a docstring from a note explaining why a declaration is written as
it is: put a blank line under any note it shouldn't touch.

Each transform can also be required as a library: `convertSource(source)` returns the rewritten source and a count.

## Development

```sh
lute test tests                         # run every transform's tests
stylua transforms tests                 # format
lute lint transforms tests              # lint
```

Requires the tools in [rokit.toml](rokit.toml) (`rokit install`). Typedefs for `@std` and `@lute` come from
`~/.lute/typedefs/1.0.1`, aliased in [.config.luau](.config.luau).

## License

[MIT](LICENSE)
