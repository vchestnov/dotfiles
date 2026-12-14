if exists('g:dotfiles_completion_supertab_loaded')
    finish
endif
let g:dotfiles_completion_supertab_loaded = 1

" SuperTab provides native keyword completion when no async source is active.
let g:dotfiles_supertab_completion_type = get(g:, 'dotfiles_supertab_completion_type', '<c-n>')
let g:SuperTabDefaultCompletionType = g:dotfiles_supertab_completion_type
if exists('*SuperTabSetDefaultCompletionType')
    call SuperTabSetDefaultCompletionType(g:SuperTabDefaultCompletionType)
endif
