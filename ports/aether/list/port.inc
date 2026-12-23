;what tools/aether.ss needs to know of examples/list.moi that its Scheme
;leaves to its values.
(source "examples/list.moi")
(module "list")
(title "list")
(types)
;row 3 picked, the wheel turned five steps down the list, then a row there
;picked, and the wheel turned back two
(taps "3/button" "list~-5" "12/button" "list~2")
