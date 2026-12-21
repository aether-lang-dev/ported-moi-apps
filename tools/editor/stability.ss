;; One explicit policy shared by both language clients and the freeze check.
;; A new public library must be reviewed before it can enter the baseline.
(define stable-libraries
  '("moi" "moi/android" "moi/async" "moi/build" "moi/camera" "moi/canvas"
    "moi/clipboard" "moi/controls" "moi/database" "moi/device" "moi/display"
    "moi/documents" "moi/draw" "moi/fields" "moi/files" "moi/gamepad"
    "moi/http" "moi/json" "moi/layout" "moi/menus" "moi/model" "moi/motion"
    "moi/navigation" "moi/navigation/ui" "moi/notifications" "moi/permissions"
    "moi/reactive" "moi/share" "moi/state" "moi/storage" "moi/system"
    "moi/test" "moi/test/screen" "moi/text" "moi/theme" "moi/ui"
    "moi/view" "moi/view/tree" "moi/websocket" "moi/window"))
(define experimental-libraries
  '("moi/diagnostics" "moi/media-session" "moi/syntax"))
(define (replacement lib)
  (if (equal? lib '(moi playback)) "moi-playback and moi-metadata"
      (cond [(assoc lib retired-imports) => cdr] [else #f])))
(define (library-tier module)
  (cond [(member module stable-libraries) 'stable]
        [(member module experimental-libraries) 'experimental]
        [(member module '("moi/playback" "moi/container" "moi/container/tree" "moi/ui/tree")) 'compatibility-only]
        [else #f]))
(define (stability-note file)
  (let ([prefix (string-append scheme-root "/")])
    (or (and file (starts? file prefix) (equal? (path-extension file) "sls")
             (let* ([lib (library-form (get-buffer file))]
                    [name (and lib (raw (nth (children lib) 1)))]
                    [module (and (list? name) (join (map symbol->string name) "/"))])
               (and module
                  (case (library-tier module)
                    [(stable) "\n\n**Stable SDK interface**"]
                    [(experimental) "\n\n**Experimental SDK interface** · Check the release notes before upgrading."]
                    [(compatibility-only)
                     (format "\n\n**Compatibility only** · Use `~a`." (replacement name))]
                    [else #f]))))
        "")))
