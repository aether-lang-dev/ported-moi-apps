;what tools/aether.ss needs to know of examples/form.moi that its Scheme
;leaves to its values.
(source "examples/form.moi")
(module "form")
(title "form")
(types)
;Enter in the empty field, which the form refuses; a name typed, which
;clears that; the box ticked, and Enter there, which unticks it; Enter in
;the field, which saves; the save's timer coming due; and Reset
(taps "name=" "name^enter" "name=Ada" "excited" "name^enter" "name=" "name^enter" "!save" "button#0")
