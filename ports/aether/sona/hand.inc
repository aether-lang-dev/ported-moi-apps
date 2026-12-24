;what of examples/sona is written by hand, in hand.ae beside this, and not
;by tools/aether.ss: its name there, what it takes and what it gives
(hand "hand.ae"
  ;sona/index.moi and the scan of sona/catalog.moi: the library's index
  (scan "" () "void") (migrate! "" () "void") (cached "" () "void") (hydrate "" () "void") (clear! "" () "void") (store! "" () "void")
  (library-job "library_job" ("string" "string" "bool") "void")
  (forget-index "forget_index" ("string") "void")
  ;sona/settings.moi, and restore of sona/app.moi: what moi-settings keeps
  (Fields "" () "void") (preferences "" () "void") (settings-entries "" () "void") (decode-settings "" () "void")
  (settings "settings_of" ("Deck") "Prefs")
  (restore "restore" ("Deck") "Deck")
  ;sona/app.moi's selection: what the dialog came to, as the paths of what was chosen
  (selection "selection_paths" () "Part:string[]|string|false")
  ;sona/subtitles.moi and sona/matches.moi: OpenSubtitles, its key and what it answers
  (host "" () "void") (request "" () "void") (cache-name "" () "void") (substring-of? "" () "void")
  (encode "" () "void") (matches "" () "void") (search-path "" () "void") (subtitle-link? "" () "void")
  (valid-key? "" () "void") (trim-key "" () "void")
  (read-key "read_key" ("string") "string?")
  (store-key! "store_key" ("string" "string?") "bool")
  (forget-key! "forget_key" ("string") "bool")
  (preferred-language "preferred_language" ("string") "string")
  (set-language! "set_language" ("string" "string") "void")
  (movie-title "movie_title" ("string") "string")
  (find-online "find_online" ("string" "string" "string?" "string?") "Part:string|(int;string;bool;int)[]")
  (get-online "get_online" ("string" "string?" "string" "int" "fn") "Part:string|Msg|false")
  (local-subtitle "local_subtitle" ("string" "string") "Part:Msg|false")
  (discover "discover" ("string" "string" "bool" "fn") "Part:string|Msg|false")
  ;sona/documents.moi, and what it uses of sona/playlist.moi: an M3U playlist read and written
  (load-music "load_music" ("string" "fn") "Part:string[]|false")
  (save-music "save_music" ("string" "string[]") "bool")
  (read-m3u "" () "void") (write-m3u "" () "void") (trim "" () "void") (trim-blank "" () "void") (local-path? "" () "void")
  ;sona/background.moi: a cover made small and blurred, a byte at a time
  (downsample "" () "void") (blur-pass "" () "void") (blurred-cover "blurred_cover" ("byte[]") "byte[]")
  ;sona/model.moi's decode, of a content:// address
  (decode "percent_decoded" ("string") "string")
  ;sona/transport.moi's title, cut into parts short enough to draw and drawn going by
  (title-parts "" () "void")
  (paint-title "paint_title" ("Deck" "int" "Track" "float" "float" "float" "float") "void"))
;what a record's fields hold, where its Scheme starts them as #f or '()
(fields
  (Track (source "string") (title "string") (artist "string") (album "string") (art "int?") (seconds "float"))
  (Group (key "string") (name "string") (items "Track[]"))
  (Deck (catalog "Track[]") (folder "string?") (folder-label "string?") (summary "string?") (group "string?")
        (target "Track?") (browse "Entry[]") (items "Track[]") (id "string?") (likes "string[]") (rate "float")
        (position "float") (duration "float") (notice "string?") (hud "string?") (tap "Pair<string,float>?") (drag "float?")
        (audio-list "Pair<int,string>[]") (sub-list "Pair<int,string>[]") (results "(int;string;bool;int)[]")
        (attached "string?") (picker "string?") (panel "string?") (message "string?") (history "string[]")
        (remaining "string[]?") (sleeve "int[]?") (scrub "float?") (seek-until "float") (frame "string?")))
;a row of the library is a track or a group of them
(alias Entry "Part:Track|Group")
;what moi-settings keeps
(opaque (Prefs "moi_settings.Entry[]" "moi_settings.same_entries"))
;what the library's work gives: how many files so far, and then its name, its folder, its tracks and a note
(gives (catalog "Part:int|(string;string;Track[];string?)") (forget-index "bool")
       (load-music "Part:string[]|false") (save-music "bool") (settings "bool")
       (covers "Pair<string,int?>[]") (captions "Part:string|Msg|false") (tags "Track[]") (sleeve "Part:(string;int;int)|false"))
;what the host's own messages carry: files dropped on a window, and the system's media keys
(carries (drop "int" "string" "string") (media "string" "float?")
          (seek "float") (gain "float") (preview-seek "float")
          (select "Track") (inspect "Track") (append "Track[]"))
;the app's own names that only what is written by hand gives a value
(types (root "string?") (requested "Prefs?"))
;what tagged takes: folders' names, the tags read of a file, and its cover if it has one
(params (entries "symbol" "Pair<int,string>[]" "int")
        (icon-button "string" "string" "Msg" "string" "float" "int" "bool")
        (tagged "string" "string?" "string[]" "Part:(string;string;string;float)|false" "int?"))
