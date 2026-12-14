" Backtick pairs can span lines, within the same Wolfram comment.
syntax match mmaCommentCodeLeader /^\s*\*\ze\%(\s\|$\)/ contained
syntax match mmaCommentCode /`\%(\%((\*\|\*)\)\@!\_[^`]\)\+`/
    \ contained containedin=mmaComment,mmaFunctionComment,mmaFunctionTitle
    \ contains=mmaCommentCodeLeader,@NoSpell

highlight default link mmaCommentCode SpecialComment
highlight default link mmaCommentCodeLeader Comment
