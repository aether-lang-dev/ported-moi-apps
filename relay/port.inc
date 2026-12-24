;what tools/aether.ss needs to know of examples/relay that its Scheme
;leaves to its values.
(source "examples/relay/main.moi")
(module "relay")
(title "Relay")
(types)
;The two threads started, and the first count of each arriving, one after the
;other; Cancel, with both still counting; Count again, a count of the second
;run arriving, and then all the rest of its 200, until it is Finished
(taps "count" "<primes:partial:1:669" "<primes:partial:1:560" "cancel" "count" "<primes:partial:2:525" "<primes")
