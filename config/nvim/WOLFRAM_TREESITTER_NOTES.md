# Wolfram editing in Neovim

The Neovim config registers `.m`, `.wl`, `.wls`, `.wlt`, and `.mt` as `mma`.
On first launch `nvim-treesitter` builds the pinned [Wolfram Research grammar](https://github.com/WolframResearch/tree-sitter-wolfram)
as `wolfram_research`. Open the buffer again after the build finishes. The
parser is also available through `:TSInstall wolfram_research` in this config.
Use `:InspectTree` to inspect a buffer's parse.

Tree-sitter supplies highlighting and structural selection. Use `va=` or `vi=`
for an assignment or its right-hand side and `vaF` or `viF` for a call or its
arguments. The [local queries](queries/wolfram_research/) match the pinned
parser's node names. Vim syntax stays enabled for the shared comment, indentation,
and completion helpers. The shared ftplugin supplies section folds and
`:MathematicaCleanup`. To isolate parser-related behavior, start a session with
`nvim --cmd 'let g:dotfiles_wolfram_treesitter = 0'`.

Tab opens or cycles completion and Enter accepts a selected item. In `Get["…"]`,
the path menu uses the working directory, the buffer's directory, and a cached
Wolfram `$Path`. Symbol completion searches the live buffer, saved project files,
system symbols, and external packages. The kernel and ripgrep cache queries run
in the background. Use `:WolframRefreshGetPaths` and `:WolframRefreshSymbols` to
refresh the caches. `Space w d` uses the package-definition fallback.

Run `:LspOn` to add language-server suggestions and navigation for the session.
`:LspOff` stops the configured servers. `:ReplV math-tui` opens a REPL and `F1`
sends the current paragraph or visual selection. See the [Vim LSP guide](../../LSP_CHEATSHEET.md)
for the shared Wolfram behaviors and stand-alone server setup.

The earlier [LumaKernel experiment](../../old/vim/wolfram-treesitter-lumakernel/)
records the multiline parsing problems that prompted the change.
