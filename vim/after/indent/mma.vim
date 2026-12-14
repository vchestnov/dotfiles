" Wolfram Language slots keep the indentation already computed on Enter.
setlocal indentkeys-=0#

let s:opening_patterns = {']': '\[', '}': '{'}

function! s:MathematicaDelimiterInStringOrComment() abort
    let l:groups = map(synstack(line('.'), col('.')), 'synIDattr(v:val, "name")')
    return match(l:groups, '^mma\%(String\|Comment\|FunctionComment\)$') >= 0
endfunction

function! s:MathematicaIndent() abort
    let l:current = getline(v:lnum)
    let l:previous = getline(v:lnum - 1)
    if l:current =~# '^\s*\*\%(\s\|)\|$\)'
        \ && l:previous =~# '^\s*\%((\*\|\*\%(\s\|$\)\)' && l:previous !~# '\*)'
        " Vim already aligned the comment leader when it opened the line.
        return -1
    endif

    let l:closing_column = match(l:current, '^\s*\zs[]}]') + 1
    if l:closing_column > 0
        " Search from this closer so an earlier closer cannot shift the match.
        let l:closing = l:current[l:closing_column - 1]
        let l:position = getpos('.')
        call cursor(v:lnum, l:closing_column)
        if !s:MathematicaDelimiterInStringOrComment()
            let l:opener = searchpair(s:opening_patterns[l:closing], '', l:closing, 'bnW',
                \ function('s:MathematicaDelimiterInStringOrComment'))
            if l:opener > 0
                return indent(l:opener)
            endif
        endif
        call setpos('.', l:position)
    endif
    return GetMmaIndent()
endfunction

setlocal indentexpr=<SID>MathematicaIndent()
