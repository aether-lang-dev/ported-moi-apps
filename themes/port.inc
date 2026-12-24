;what tools/aether.ss needs to know of examples/themes.moi that its Scheme
;leaves to its values.
(source "examples/themes.moi")
(module "themes")
(title "themes")
(types)
;Day and High contrast; a name typed, which the heading greets; square
;corners, larger type, and both in Day and in Night again; the palette by the
;arrow keys, on from Night to Day, back, and round the end to Contrast, and
;up and down; more typed, in the larger type; each box unticked by Enter on
;it, after a Tab back to it; Tab to the button and Enter there, which resets;
;and Escape, which nothing takes
(taps "day" "contrast" "name=Ada" "shape" "scale" "day" "night" "x^right" "x^left" "x^left" "x^down" "x^up" "name=␣L" "x^tab" "x^enter" "x^tab" "x^enter" "x^tab" "x^enter" "scale" "contrast" "shape" "reset" "x^escape")
;a window too narrow for the three palettes' names: they share what there is
(from "fixtures-narrow" "contrast" "scale" "name=Grace" "shape" "reset")
