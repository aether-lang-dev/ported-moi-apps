;what tools/aether.ss needs to know of examples/minimal.moi that its Scheme
;leaves to its values. A name the translator meets with no type here, and
;none it can see from its value, stops it, and it says which.
(source "examples/minimal.moi")
(module "minimal")
(title "minimal")
(types)
;controls, by key, tapped in turn: the port is held to moi after them
(taps "button#0" "button#0" "button#0")
