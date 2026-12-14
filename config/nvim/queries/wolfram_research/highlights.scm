(comment) @comment
(shebang) @comment
(string) @string
(file_name) @string.special.path
[(integer) (rational)] @number
(real) @number.float
(named_character) @character.special
[(slot) (slot_sequence) (out)] @variable.builtin
(pattern name: (symbol) @variable.parameter)
(call head: (symbol) @function.call)
((symbol) @constant.builtin
  (#any-of? @constant.builtin "True" "False" "Null" "Infinity" "Indeterminate" "$Failed"))
((call head: (symbol) @keyword.control)
  (#any-of? @keyword.control "If" "Which" "Switch" "Do" "For" "While" "Module" "Block" "With"))
["operator" "=" ":=" "/:"] @operator
["[" "]" "{" "}" "(" ")"] @punctuation.bracket
(",") @punctuation.delimiter
