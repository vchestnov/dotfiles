# Vim LSP Cheatsheet

This repo currently uses:

- `vim-lsp`
- `vim-lsp-settings`
- `SuperTab`
- `asyncomplete.vim` and `asyncomplete-lsp.vim`

The [Vim LSP config](vim/config/lsp.vim) configures or registers these servers:

- `clangd` for `c/cpp/objc/objcpp`
- `pylsp` for `python`
- `julia-lsp` for `julia`
- `wolfram-lsp` for `mma`

Vim starts with LSP off. Run `:LspOn` in a session that needs it and `:LspOff`
to stop it.

## Check Mathematica LSP

Shell-side checks:

```bash
command -v wolfram-lsp
command -v WolframKernel
command -v wolfram
command -v wolframscript
command -v math
WolframKernel -noinit -noprompt -nopaclet -nostartuppaclets -noicon -run 'Print[PacletFind["LSPServer"]]; Quit[]'
```

The [launcher](scripts/wolfram-lsp) starts `LSPServer` in a Wolfram kernel.
The basic invocation is:

```bash
WolframKernel -noinit -noprompt -nopaclet -nostartuppaclets -noicon -run 'Needs["LSPServer`"]; LSPServer`StartServer[]'
```

Vim-side checks:

1. Open a Mathematica file: `foo.wl` or `foo.m`
2. Confirm the filetype:

```vim
:set filetype?
```

Expected: `filetype=mma`

3. Enable LSP and check the Wolfram server directly:

```vim
:LspOn
:echo lsp#get_server_status('wolfram-lsp')
```

The expected status is `running`. Some versions of `:LspStatus` raise an
`E716` error for manually registered servers that lack `workspace_config`.

4. If needed, inspect diagnostics:

```vim
:LspDocumentDiagnostics
```

For package-style symbols where official Wolfram LSP does not provide `gd`,
use the repo's grep-based fallback:

```vim
:WolframGotoDefinition
```

or:

```vim
<leader>wd
```

It searches `*.m` and `*.wl` files under the Git root or the buffer's directory,
the cached Wolfram search directories, and the extra roots in
`g:wolfram_definition_search_paths`. The default extra root is
`~/.local/share/Wolfram/ApplicationData/Applications`.

### Complete paths in `Get["…"]`

In Vim, press Tab after the opening quote or a partial path. This also works
inside a Wolfram comment. Tab cycles through the menu and Enter accepts a match.
Accept a directory ending in `/` and press Tab again to see its contents.

Vim suggests files from its working directory, the buffer's directory, and
Wolfram's startup `$Path`. A buffer-only match gets an absolute path so it can
be loaded from another working directory. Use `./` or `../` for paths relative
to Vim's working directory.

The first completion can start a background kernel query to fill the cache.
Local matches are available immediately. Dismiss the menu and press Tab again
to include the cached `$Path` matches once the query finishes. Vim reads only
the directories that match the path you've typed. Run `:WolframRefreshGetPaths`
to refresh the startup snapshot on demand. Changes to `$Path` in a running REPL
stay in that session.

### Troubleshoot Mathematica LSP

If Mathematica LSP does not attach, the usual causes are:

- `wolfram-lsp` is not on `PATH`
- no Wolfram kernel executable is on `PATH`
- the official paclets are not installed: `CodeParser`, `CodeInspector`, `CodeFormatter`, `LSPServer`
- the buffer filetype is not `mma`
- the installed `LSPServer` paclet was built for a different Wolfram version

## Check Julia LSP

Shell-side checks:

```bash
command -v julia
command -v julia-lsp
julia --startup-file=no --history-file=no --project="${XDG_DATA_HOME:-$HOME/.local/share}/julia/environments/lsp" -e 'using LanguageServer'
```

The launcher used by Vim is [scripts/julia-lsp](scripts/julia-lsp). It starts `LanguageServer.jl` from a user-local Julia environment.

Vim-side checks:

1. Open a Julia file: `foo.jl`
2. Confirm the filetype:

```vim
:set filetype?
```

Expected: `filetype=julia`

3. Enable LSP and check the Julia server directly:

```vim
:LspOn
:echo lsp#get_server_status('julia-lsp')
```

If Julia LSP does not attach, the usual causes are:

- `julia` is not on `PATH`
- `julia-lsp` is not on `PATH`
- `LanguageServer.jl` was not installed in the local LSP environment
- the buffer filetype is not `julia`

## Main Keybindings

`<leader>` is space. LSP actions depend on the attached server's capabilities.
Press **Space ?** in Normal mode to browse topical keymaps, or run
`:KeyHints lsp` to open the LSP page directly. Enter opens the selected topic,
Backspace returns to the topic list, and Esc closes the popup.

- `gd`: definition
- `gD`: declaration
- `gi`: implementation
- `gr`: references
- `K`: hover docs
- `<leader>rn`: rename
- `<leader>ca`: code action
- `[d`: previous diagnostic
- `]d`: next diagnostic
- `<leader>ds`: document symbols
- `<leader>ws`: workspace symbols
- `<leader>wd`: Wolfram package definition fallback

## Completion

Use **Tab** in Insert mode. At indentation or after whitespace it inserts
indentation. In a word it uses Vim's keyword completion, including buffers,
tags, and recognized includes. In Mathematica buffers, the same popup includes
built-in and project Wolfram symbols, including qualified names such as
``System`RightComposition``. After `:LspOn`, an attached language server that
supports completion can also contribute to the popup.

Mathematica shows symbols used or defined in the current buffer first
(`[file]`), including unsaved edits. Saved project definitions (`[project]`) come
next, followed by LSP suggestions, built-ins, external Wolfram source files
(`[wolfram]`), and Vim's other keyword matches. Within the file, project,
built-in, and external Wolfram groups, shorter names come first. Names of
equal length are sorted alphabetically, with case-sensitive ordering.

Tab completes explicit paths beginning with `./`, `../`, `~/`, or `/`.
Inside a Mathematica `Get` string it also searches the buffer directory and
cached Wolfram `$Path`.

Tab cycles through the popup and Enter accepts the selected item. On a cold
Wolfram symbol cache, ordinary Vim matches are available while the kernel
query and ripgrep scan run in the background. To include the new cache
results, dismiss the menu with `Ctrl-E` and press Tab again.
`:WolframRefreshSymbols` rebuilds the project, external source, and built-in
symbol caches on demand.

## Useful Commands

- `:LspDefinition`
- `:LspDeclaration`
- `:LspImplementation`
- `:LspReferences`
- `:LspHover`
- `:LspRename`
- `:LspCodeAction`
- `:LspDocumentSymbol`
- `:LspWorkspaceSymbol`
- `:LspDocumentDiagnostics`
- `:LspStatus`
- `:LspStopServer`
- `:WolframGotoDefinition`

## Relevant Repo Files

- [vimrc](vimrc)
- [scripts/wolfram-lsp](scripts/wolfram-lsp)
- [LSP installer](bootstrap/installers/lsp.sh)
