" Run with Vim (-es) or Neovim (--headless), -u NONE -i NONE -S tests/tex_folds.vim.
let s:root = fnamemodify(resolve(expand('<sfile>:p')), ':h:h')
execute 'set runtimepath+=' . fnameescape(s:root . '/vim/after')
filetype plugin on

call setline(1, [
      \ '\documentclass{article}',
      \ '\begin{document}',
      \ '\section{Relative periods}',
      \ '\subsection{The Lee--Pomeransky integration limits}',
      \ '',
      \ 'The coefficient connection must extend regularly.',
      \ '\begin{equation}',
      \ '  x+y',
      \ '\end{equation}',
      \ '\newpage',
      \ '\subsection[Short]{\texorpdfstring{$x$}{The inner relative periods}}',
      \ 'Signed endpoint evaluation.',
      \ '\begin{itemize}',
      \ '  \item First',
      \ '  \begin{enumerate}',
      \ '    \item Nested',
      \ '  \end{enumerate}',
      \ '\end{itemize}',
      \ 'The outer master expressions follow.',
      \ '\subsection{The outer IBP}',
      \ 'Transport the inner relative cycles.',
      \ '\end{document}',
      \ ])
setfiletype tex

setlocal foldlevel=1
call assert_equal([4, 11, 20], map([4, 11, 20], {_, n -> foldclosed(n)}), 'each subsection folds from its heading')
call assert_equal([10, 19, 22], map([4, 11, 20], {_, n -> foldclosedend(n)}), 'sibling subsections end before the next heading')
call assert_equal('++ subsection: The Lee--Pomeransky integration limits (7 lines)', foldtextresult(4))
call assert_equal('++ subsection: The inner relative periods (9 lines)', foldtextresult(11))

setlocal foldlevel=2
call assert_equal([-1, -1], map([4, 5], {_, n -> foldclosed(n)}), 'an open subsection has no duplicate body fold')
call assert_equal(13, foldclosed(13), 'lists still fold independently inside subsections')
call assert_equal(18, foldclosedend(13), 'the outer list closes on its end line')
setlocal foldlevel=3
call assert_equal(15, foldclosed(15), 'nested lists still fold independently')
call assert_equal(17, foldclosedend(15))

call setline(20, '\subsubsection{The outer IBP}')
doautocmd InsertLeave
setlocal foldlevel=2
call assert_equal(3, foldlevel(20), 'heading edits refresh cached fold levels')
call assert_equal('++ subsubsection: The outer IBP (3 lines)', foldtextresult(20))

enew!
call setline(1, [
      \ '\documentclass{article}',
      \ '\begin{document}',
      \ '\section{One}', 'Body',
      \ '\subsubsection{A skipped heading level}', 'Body',
      \ '\section{Two}', 'Body',
      \ '\section{Three}', 'Body',
      \ '\section{Four}', 'Body',
      \ '\section{Five}', 'Body',
      \ '\section{Six}', 'Body',
      \ '\end{document}',
      \ ])
setfiletype tex
let s:sections = [3, 7, 9, 11, 13, 15]
call assert_equal(0, &l:foldlevel, 'show the top-level fold labels on open')
call assert_equal(s:sections, map(copy(s:sections), {_, n -> foldclosed(n)}), 'an article opens with six visible section folds')
call assert_equal([6, 8, 10, 12, 14, 17], map(copy(s:sections), {_, n -> foldclosedend(n)}))
call assert_equal(2, foldlevel(5), 'a subsubsection directly under a section has one parent')

if !empty(v:errors)
  for s:error in v:errors | echomsg s:error | endfor
  cquit
endif
echomsg 'LaTeX fold checks passed'
qa!
