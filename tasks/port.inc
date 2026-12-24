;what tools/aether.ss needs to know of examples/tasks that its Scheme
;leaves to its values. A name the translator meets with no type here, and
;none it can see from how the app uses it, stops it, and it says which.
(source "examples/tasks/main.moi")
(module "tasks")
(title "Tasks")
(types)
;controls tapped in turn, by key, or by a key above and theirs where a key
;is not the only one: the port is held to moi after them. Sketch is
;completed, Read starred, the order reversed, and Walk's mark cleared.
(taps "2/checkbox#0" "3/icon-button#0" "button" "1/checkbox#0")
