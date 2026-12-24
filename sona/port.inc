;what tools/aether.ss needs to know of examples/sona that its Scheme
;leaves to its values.
(source "examples/sona/main.moi")
(module "sona")
(title "Sona")
(types)
;it keeps its settings, its index and its subtitles in the user's preferences
;directory, by the name this says: the check gives it a home and the name check
(store "SONA_STORE")
;the window Sona asks for, and moi's own test media, read where they are: a
;step names one of those *0.m4a
(size 1040 762)
(shared "examples/sona/tests/media")
;files of the check's own that the dialogs answer with: songs that are no
;songs, one of no bytes, a clip with subtitles beside it, playlists, a folder
;of folders. With them both sides are run in one place, turn about, since
;Sona keeps a file's path
(documents "documents")
;what a step sets going, a save or a scan, is let finish before the next
;step, on both sides: Sona saves its settings one at a time, and one asked
;for again before it began is never done, which no step should hang on
(settled)
;The menu of playlists closed by its button, Escape and a tap outside it; the
;Library and the Queue with nothing in them; dialogs cancelled; moi's media
;chosen as the library, what the scan says on its way; artists, albums, a
;group opened and added, search, nothing found, the liked; the panel pinned;
;a track played, paused, sought, the next and the one before, which starts
;it again when it is over three seconds in; shuffle, by the check's numbers;
;repeat all, one and off as a track ends; liked and not; the queue, a track
;moved down, up and next, shown by artist and album, taken out, the one
;playing taken out; sorted three ways; a playlist that can not be saved,
;none chosen, one with nothing to play, one opened in place of the queue,
;one saved; only the current kept; a file of no bytes, which fails, and
;again; files added; a clip with subtitles beside it; its audio and subtitle
;tracks, a subtitle file that is none, one chosen, and again; OpenSubtitles
;with no key, a key pasted, a search, a download, Persian, the language
;turned; a video whose subtitles are fetched by themselves and one that has
;them kept; the key forgotten; speeds, mute, the volume and its settling;
;day; the panel let go and closed; fullscreen, taps on each side twice, in
;the middle twice, the wheel on each half, drags up and down and across, the
;controls hidden and shown, its audio tracks; the player's own keys, the
;place kept and gone back to; files dropped, a file opened by the system
;and one that is no media; the system's controls; put aside and taken up
;with music and with video; the library scanned again, another folder whose
;scan is stopped twice, then scanned, forgotten; and the app ended
(taps "theme" "theme" "welcome/playlists" "options/close" "welcome/playlists" "x^escape" "welcome/playlists" "scrim@0.5:0.05" "heading/library" "shelf/queue" "browse" "shelf/scan" ">" "!picker" "shelf/close" "heading/queue" "scrim@0.1:0.5" "welcome/open" ">" "!picker" "welcome/scan" ">*" "!picker" "<catalog:worker:catalog:progress:1" "<catalog" "artists" "ada/track" "return" "albums" "dawn/add" "!clock" "!settle" "all" "query=ada" "clear" "query=zzz" "reset" "video" "liked" "reset" "pin" "*2.m4a/track" "!clock" "+5" "!clock" "play" "!settle" "play" "seek@0.5" "+1" "!clock" "next" "!clock" "+4" "!clock" "previous" "+1" "!clock" "previous" "!clock" "shuffle" "next" "!clock" "next" "!clock" "previous" "!clock" "shuffle" "repeat" "+200" "!clock" "!clock" "repeat" "+200" "!clock" "!clock" "repeat" "next" "!clock" "+200" "!clock" "!settle" "play" "!clock" "like" "liked" "like" "reset" "like" "shelf/queue" "*0.m4a/more" "(move␣down)" "*0.m4a/more" "(move␣up)" "*0.m4a/more" "options/close" "*0.m4a/more" "(move␣next)" "*2.m4a/more" "(reveal␣artists)" "shelf/queue" "*2.m4a/more" "(reveal␣albums)" "return" "all" "shelf/queue" "*2.m4a/more" "x^escape" "*2.m4a/more" "scrim@0.5:0.05" "*2.m4a/more" "(remove-item)" "*1.m4a/more" "(remove-item)" "!clock" "shelf/library" "queue-all" "shelf/queue" "order" "(sort␣title)" "order" "(sort␣artists)" "order" "(sort␣albums)" "tools/playlists" "(pick␣save)" ">Playlist.m3u" "!picker" "<save-music" "(pick␣playlist)" ">" "!picker" "(pick␣playlist)" ">Empty.m3u" "!picker" "<load-music" "(pick␣playlist)" ">Mix.m3u" "!picker" "<load-music" "<tags" "<covers" "!clock" "*Drive.m4a/more" "(remove-item)" "tools/playlists" "(pick␣save)" ">Saved.m3u" "!picker" "<save-music" "options/close" "order" "(keep-current)" "like" "heading/open" ">empty.m4a,b.m4a" "!picker" "<tags" "<covers" "!clock" "play" "!clock" "next" "!clock" "add-files" ">*3.m4a" "!picker" "<tags" "<covers" "heading/open" ">clip.mp4" "!picker" "<tags" "<covers" "!clock" "<captions" "!refresh-tracks" "tracks" "(select-track␣audio␣2)" "!refresh-tracks" "(select-track␣subtitle␣-1)" "!refresh-tracks" "(select-track␣subtitle␣1)" "!refresh-tracks" "(pick␣subtitle)" ">notes.txt" "!picker" "<captions" "(pick␣subtitle)" ">sub.srt" "!picker" "<captions" "!refresh-tracks" "(pick␣subtitle)" ">sub.srt" "!picker" "<captions" "(online)" "(paste-key)" "&clipboard=abcdefghijklmnop-1234" "(paste-key)" "(search␣″en″)" "<captions" "(download␣101)" "<captions" "!refresh-tracks" "(online)" "(search␣″fa″)" "<captions" "(online)" "(language)" "(language)" "(language)" "(tracks)" "options/close" "shelf/library" "*4.mp4/track" "!clock" "<captions" "!refresh-tracks" "*5.mp4/track" "!clock" "<captions" "!refresh-tracks" "tracks" "(online)" "(forget-key)" "(tracks)" "x^escape" "speed" "speed" "speed" "speed" "speed" "mute" "mute" "volume-level@0" "mute" "volume-level@0.3" "!settings" "theme" "pin" "scrim@0.1:0.5" "expand" "+20" "!clock" "video@0.2:0.5" "video@0.2:0.5" "!hud" "!settle" "video@0.9:0.5" "video@0.9:0.5" "!hud" "video@0.5:0.5" "video@0.5:0.5" "expand" "play~1" "video~1" "video~-2" "video@0.8:0.5%0:-60" "video@0.2:0.5%0:40:down" "%up" "video@0.5:0.5%60:0" "!hud" "!hide" "video@0.5:0.2" "audio-tracks" "(select-track␣audio␣2)" "!refresh-tracks" "tracks" "options/close" "&player=controls" "!player-keys" "&player=controls" "!player-keys" "&player=sync" "!player-keys" "&player=ontop" "!player-keys" "+30" "!clock" "&player=remember" "!player-keys" "&player=previous" "!player-keys" "!clock" "&player=next" "!player-keys" "!clock" "&player=first" "!player-keys" "!clock" "&player=open" "!player-keys" ">" "!picker" "&player=queue" "!player-keys" "shelf/close" "&player=fullscreen" "!player-keys" "x^escape" "expand" "&player=leave" "!player-keys" "&player=quit" "!player-keys" "expand" "&player=last" "!player-keys" "!clock" "&drop=*0.m4a,notes.txt,*1.m4a" "<tags" "<covers" "&open-file=notes.txt" "&open-file=*2.m4a" "<tags" "<covers" "!clock" "&media=pause" "&media=play" "&media=seek:30" "&media=tick" "+1" "&media=tick" "&media=previous" "&media=previous" "!clock" "&media=next" "!clock" "&pause" "&resume" "&background" "x^escape" "&media=stop" "next" "!clock" "&media=play" "&pause" "&resume" "play" "heading/library" "folder" "(refresh)" "<catalog" "rescan" "<catalog" "folder" "(scan)" ">music" "!picker" "<catalog:worker:catalog:progress:1" "|catalog" "stop-index" "folder" "(scan)" ">music" "!picker" "|catalog" "folder" "(cancel-scan)" "folder" "(scan)" ">music" "!picker" "<catalog" "artists" "dusk␣band/track" "return" "albums" "folder" "(forget-folder)" "<forget-index" "folder" "options/close" "shelf/close" "&stop")
;Linux, where Sona draws the window's own buttons: small, large and as it
;was, closed, which asks to be ended; a song and a clip under that title bar
(from "fixtures-linux" "minimize" "zoom" "&window=maximized" "zoom" "&window=restored" "&window=scale" "&window=moved" "close-window" "welcome/open" ">a.m4a" "!picker" "<tags" "<covers" "!clock" "theme" "heading/open" ">clip.mp4" "!picker" "<tags" "<covers" "!clock" "|captions" "expand" "shrink")
;a narrow window: the Library is a sheet from below, its list turned by the
;wheel; pinned, it is under a strip of the player, or under the picture
(from "fixtures-compact" "heading/library" "shelf/scan" ">*" "!picker" "<catalog" "(all␣#f␣″″␣#f)~-2" "(all␣#f␣″″␣#f)~2" "pin" "*0.m4a/track" "!clock" "mini/next" "!clock" "*4.mp4/track" "!clock" "|captions" "(all␣#f␣″″␣#f)~-3" "shrink" "shrink" "pin" "scrim@0.5:0.02" "heading/queue" "shelf/close" "like")
;a low one: the player is a strip
(from "fixtures-small" "welcome/open" ">a.m4a,clip.mp4" "!picker" "<tags" "<covers" "!clock" "mini/play" "!settle" "mini/next" "!clock" "|captions" "heading/library" "shelf/close")
;one too small for anything
(from "fixtures-tiny" "x^escape")
;settings that are damaged, and the ones before them good
(from "fixtures-damaged" "theme" "welcome/open" ">a.m4a" "!picker" "<tags" "<covers" "!clock")
;both damaged: nothing is kept, and nothing written
(from "fixtures-lost" "theme" "heading/library" "pin" "shelf/close")
;settings kept, of a folder that is gone
(from "fixtures-kept" "<catalog" "theme" "folder" "(refresh)" "<catalog" "folder" "options/close" "pin" "shelf/close")
;settings as Sona's first versions wrote them
(from "fixtures-legacy" "theme" "heading/library" "pin")
