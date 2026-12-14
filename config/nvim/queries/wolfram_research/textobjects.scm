(binary ["=" ":="] . (_) @assignment.inner) @assignment.outer
((binary "operator" @_assignment . (_) @assignment.inner) @assignment.outer
  (#any-of? @_assignment "^=" "^:="))

(call arguments: (_) @call.inner) @call.outer
(call !arguments) @call.outer
