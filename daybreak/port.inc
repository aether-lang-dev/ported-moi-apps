;what tools/aether.ss needs to know of examples/daybreak that its Scheme
;leaves to its values.
(source "examples/daybreak/main.moi")
(module "daybreak")
(title "Daybreak")
(types)
;where it keeps its tasks: the check gives each side a directory of its own
(data "DAYBREAK_DATA")
(taps "!intro" "1/check" "!settled" "1/check" "2/star" "open" "3/check" "done" "all" "!rest" "!rest" "theme" "theme" "+86400" "!date" "add" "title^enter" "title=␣Walk␣the␣dog␣" "time=25:00" "save" "time=" "time^backspace" "time^backspace" "time^backspace" "time^backspace" "time^backspace" "time=7:05" "editor/2" "priority" "editor/date" "next" "dates/24" "save" "!settled" "agenda/date" "prev" "dates/19" "agenda/date" "today" "agenda/date" "dates/24" "1/edit" "title=!" "close" "1/edit" "remove" "add" "1/edit" "remove" "!timeout" "organize" "manage/1" "organize" "manage/2" "organize" "manage/3" "done" "all" "organize" "manage/3" "organize" "manage/4" "close" "2/check" "2/check" "organize" "manage/5" "add" "organize" "manage/6" "add" "organize" "manage/6" "!timeout" "add" "title=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx" "title=Later" "time=123456789" "close" "organize" "manage/4" "manage/4" "manage/4")
(from "fixtures-kept" "!intro" "tasks~-1" "tasks~-9" "later" "earlier" "tasks~3" "12/check" "7/edit" "save" "!settled" "7/edit%hold" "paper@0.3:0.05%0:30" "paper@0.3:0.05%0:60" "add" "dismiss@0.5:0.1" "organize" "x^escape" "x^tab" "x^tab" "x^enter" "x^backtab" "x^backtab" "open" "done" "all" "theme")
(from "fixtures-damaged" "!intro" "1/check" "add")
(from "fixtures-lost" "!intro" "add" "add" "title=Alone" "title^enter")
