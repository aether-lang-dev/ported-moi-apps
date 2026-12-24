;what tools/aether.ss needs to know of examples/characters that its Scheme
;leaves to its values.
(source "examples/characters/main.moi")
(module "characters")
(title "Characters")
(types)
;The settle timer the app sets as it starts, and what the worker says of the
;first text, which brings the panel in; a letter typed, which sends it away;
;two characters taken back, the second an emoji of two code points; the
;timer and the worker again; Clear, with no timer left to come due; a word
;typed, and another letter while the worker has it, whose result is dropped;
;a text too long for the preview; and a digit, a virama and a consonant,
;which are two graphemes and std.unicode took for one before Aether 0.1024.0
(taps "!settle" "<describe-text" "text=!" "text^backspace" "text^backspace" "!settle" "<describe-text" "clear" "!settle" "text=Zoë" "!settle" "text=s" "!settle" "<describe-text" "text=-ABCDEFGHIJKLMNOPQRSTUVWXYZ" "!settle" "<describe-text" "text=1্ক" "!settle" "<describe-text")
