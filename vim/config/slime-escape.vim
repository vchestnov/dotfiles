function! s:WriteReplSource(suffix, lines) abort
    let l:file = tempname() . a:suffix
    call writefile(a:lines, l:file, 'b')
    return escape(l:file, '\"')
endfunction

function! _EscapeText_mma(text) abort
    let text = substitute(a:text, "\n*$", "", "")
    if count(text, "\n") >= 2
        let file = s:WriteReplSource('.m', split(text, "\n", 1))
        return ['Get["' . file . '"]' . "\n"]
    else
        return [text . "\n"]
    endif
endfunction

function! _EscapeText_mmaCodeInspect(text) abort
    let text = substitute(a:text, "\n*$", "", "")
    if count(text, "\n") >= 2
        let file = s:WriteReplSource('.m', split(text, "\n", 1))
        return ['ReadString["' . file . '"] // CodeInspect' . "\n"]
    else
        return ['"' . escape(text, '\"') . '" // CodeInspect' . "\n"]
    endif
endfunction

function! _EscapeText_asir(text) abort
    let text = substitute(a:text, "\n*$", "", "")
    if count(text, "\n") >= 2
        let file = s:WriteReplSource('.rr', add(split(text, "\n", 1), 'end$'))
        return ['load("' . file . '");' . "\n"]
    else
        return [text . "\n"]
    endif
endfunction
