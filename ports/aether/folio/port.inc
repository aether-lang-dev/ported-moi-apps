;what tools/aether.ss needs to know of examples/folio that its Scheme
;leaves to its values.
(source "examples/folio/main.moi")
(module "folio")
(title "Folio")
;a note is a vector of four, which its Scheme takes apart by these: what
;each of them gives
(types (note-id "int?") (folder "string") (title "string") (body "string"))
;it keeps its notebook in the user's preferences directory, by the name this
;says: the check gives each side a home of its own and the name check
(store "FOLIO_STORE")
;A link that comes while the notebook opens, and is followed when it has;
;one that comes while a note is open, and five that are no note's; each
;folder, All twice, the draft's timer and its checkpoint; Persian and back; a
;new note typed, with a new line, moved by the sheet, which is closed by
;its button, Escape and a tap outside it, and is shown in Persian, saved,
;what is done while it saves not taken; search, whatever the case, an accent
;that is not another letter, an emoji, Persian, nothing found, the field
;emptied, Escape back to the Library; a note changed and left, the dialog
;answered both ways, outside it and by Escape, in Persian too; the edge
;dragged and held, let go too soon, dragged down, far enough, and with
;something changed; the draft kept by its timer and when the app is put
;aside; a note saved from the keyboard, and one that has no title not; a
;folder left empty; a title too long for a card and a list too long for its
;room, the wheel, Persian while it is scrolled, a note opened from there;
;Tab, Enter and back a Tab; and the app ended while it is saving
(taps "&open-url=moi-folio://note/2" "<load" "&open-url=moi-folio://note/1" "back" "&open-url=moi-folio://note/9" "&open-url=moi-folio://note/x" "&open-url=other://note/2" "&open-url=moi-folio://note/2/3" "&open-url=moi-folio://note" "Studio" "Travel" "Home" "All" "All" "!draft" "<checkpoint" "language" "Travel" "new" "title=Café␣crème" "body=Crème␣brûlée,␣ÉCLAIR" "body^enter" "body=and␣a␣Straße␣☕️" "folder" "Home" "folder" "close" "folder" "x^escape" "folder" "scrim@0.5:0.1" "!draft" "save" "back" "title=ignored" "<save" "language" "All" "search" "query=CAFÉ" "clear" "query=cafe" "query^backspace" "query^backspace" "query^backspace" "query^backspace" "query=☕" "clear" "query=یزد" "language" "clear" "query=zzz" "language" "clear" "query=straSSe" "x^escape" "2/open" "title=!" "back" "keep" "back" "scrim@0.5:0.05" "x^escape" "x^escape" "back" "discard" "language" "2/open" "title=!" "back" "discard" "language" "4/open" "back-edge%100:0:down" "%up" "back-edge%30:60" "back-edge%200:0" "4/open" "body=!" "back-edge%200:10" "discard" "3/open" "title=␣(draft)" "!draft" "<checkpoint" "body=more" "&pause" "<checkpoint" "&resume" "body^submit" "<save" "new" "body=x" "body^submit" "title=␣" "body^submit" "save" "back" "discard" "3/open" "folder" "options/Home" "save" "<save" "Studio" "All" "new" "title=A␣title␣that␣runs␣on␣well␣past␣the␣eighty␣characters␣a␣card␣shows,␣and␣family␣👩‍👩‍👧␣right␣where␣it␣is␣cut" "body=First␣line" "body^enter" "body=second␣line" "save" "<save" "new" "title=Seven" "save" "<save" "notes~-1" "language" "notes~-3" "language" "notes~1" "1/open" "back" "search" "clear" "query=e" "notes~-1" "library" "x^tab" "x^enter" "x^enter" "x^tab" "x^backtab" "x^tab" "x^tab" "x^tab" "x^enter" "All" "1/open" "title=?" "save" "&stop")
;a notebook kept, with a note open and not saved: Persian, Back and the
;dialog, saved, the wheel to the end of ten notes, a search, a note changed
;and the app ended, which keeps the change
(from "fixtures-kept" "<load" "back" "keep" "save" "<save" "language" "notes~-2" "notes~-9" "language" "notes~2" "search" "query=é" "library" "notes~9" "10/open" "title=!" "&stop")
;one left on the Search tab
(from "fixtures-search" "<load" "library" "search" "clear" "&stop")
;a session with a note that is gone, and one that can not be read: the
;notebook opens at its start
(from "fixtures-stale" "<load" "&stop")
(from "fixtures-torn" "<load" "Home" "!draft" "&stop")
;a notebook of a later Folio, and a file that is no notebook: it says so,
;and that there is nowhere to save
(from "fixtures-newer" "<load" "ok" "new" "title=A" "save" "scrim@0.5:0.1" "back" "discard" "&pause" "!draft" "&stop")
(from "fixtures-broken" "<load" "x^escape" "language" "new" "title=A" "body=b" "body^submit" "ok")
