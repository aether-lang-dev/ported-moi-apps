;what tools/aether.ss needs to know of examples/palette that its Scheme
;leaves to its values.
(source "examples/palette/main.moi")
(module "palette")
(title "Palette")
(types)
;Copy, which says Copied; each of the other shades picked, which takes the
;word away again, and two of them copied; +15 degrees twenty-four times, all
;the way round and through 345 to 0, so that every hue the app has shows its
;five colours; -15 degrees twelve times, through 0 to 345; the middle shade
;again, copied, and the word gone when the hue is turned either way
(taps "copy" "shade-0" "copy" "shade-1" "shade-3" "shade-4" "copy" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "next" "prev" "prev" "prev" "prev" "prev" "prev" "prev" "prev" "prev" "prev" "prev" "prev" "shade-2" "copy" "next" "copy" "prev")
