;; tools/aether/project.ss -- the app as a project moi builds for the check.
;; Included by tools/aether.ss, whose read-all, library-files and fail it uses.
;;
;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

;; ---- moi's own view, laid out: what the port's dump is held to ----

;; The app, as a project moi builds into its own host: a copy of it whose
;; (view/run ...) is a call of tools/aether/oracle.sls's run, which mounts
;; his view in his headless tree and writes it out. Built by moi and run in
;; his host, the app has what it has when it runs: the screen's insets, the
;; host's text measures, its packages.
(define (closing text i)   ; where the form that opens at i closes
  (let loop ([j i] [depth 0] [in-string #f])
    (let ([c (string-ref text j)])
      (cond
        [in-string (loop (+ j 1) depth (not (and (char=? c #\") (not (char=? (string-ref text (- j 1)) #\\)))))]
        [(char=? c #\") (loop (+ j 1) depth #t)]
        [(memv c '(#\( #\[ #\{)) (loop (+ j 1) (+ depth 1) #f)]
        [(memv c '(#\) #\] #\})) (if (= depth 1) j (loop (+ j 1) (- depth 1) #f))]
        [else (loop (+ j 1) depth #f)]))))
(define (find-last text what)
  (let loop ([i (- (string-length text) (string-length what))])
    (cond [(< i 0) #f]
          [(string=? (substring text i (+ i (string-length what))) what) i]
          [else (loop (- i 1))])))
;; The copy's header, with the check's stand-ins for moi's libraries that need
;; a system dialog answered or a second window looked in (tools/aether/host.sls)
(define (replaced text pairs)
  (let loop ([i 0] [acc '()])
    (cond [(= i (string-length text)) (apply string-append (reverse acc))]
          [(find (lambda (p) (let ([n (string-length (car p))]) (and (<= (+ i n) (string-length text)) (string=? (substring text i (+ i n)) (car p))
                                                                     (or (= (+ i n) (string-length text)) (not (memv (string-ref text (+ i n)) (string->list "/-abcdefghijklmnopqrstuvwxyz"))))))) pairs)
           => (lambda (p) (loop (+ i (string-length (car p))) (cons (cdr p) acc)))]
          [else (loop (+ i 1) (cons (string (string-ref text i)) acc))])))
;; What the copy is given in place of moi's libraries, and of his packages,
;; that need a device, a decoder, a network or a window (tools/aether/*.sls)
(define stand-ins
  '(("moi/window" . "aether/window") ("moi/canvas" . "aether/canvas") ("moi-sound" . "aether/sound")
    ("moi/system" . "aether/system") ("moi/http" . "aether/http") ("moi/media-session" . "aether/media-session")
    ("moi-playback" . "aether/playback") ("moi-mpv" . "aether/mpv") ("moi-metadata" . "aether/metadata")
    ;; no camera is opened or looked for by the check
    ("moi/camera" . "aether/camera")))
;; What his Scheme asks the machine itself, which the check answers (host.sls):
;; the day, the time since it started, a number at random, to be ended
(define asked-of-host
  '(("(current-date)" . "(aether-host/today)") ("(moi/seconds)" . "(aether-host/seconds)")
    ("(random" . "(aether-host/chance") ("(moi/request-quit!)" . "(aether-host/quit!)")))
(define (oracle-project dir)
  (let* ([config (read-all (string-append dir "/port.inc"))]
         [source (cadr (assq 'source config))]
         [app (path-parent source)]
         [project? (file-exists? (string-append app "/moi.json"))]
         [out (string-append dir "/build/oracle")]
         [text (call-with-input-file source get-string-all)]
         ;; the import header, after whatever comments the file starts with
         [header (let skip ([i 0])
                   (cond [(>= (+ i 7) (string-length text)) (fail source ": no import header")]
                         [(char-whitespace? (string-ref text i)) (skip (+ i 1))]
                         [(char=? (string-ref text i) #\;) (let line ([j i]) (if (or (= j (string-length text)) (char=? (string-ref text j) #\newline)) (skip j) (line (+ j 1))))]
                         [(string=? (substring text i (+ i 7)) "(import") i]
                         [else (fail source ": no import header")]))]
         [header-end (closing text header)]
         [own (substring text 0 header-end)]
         [uses? (lambda (text name) (not (string=? text (replaced text (list (cons name ""))))))]
         ;; the app's own libraries, in the copy
         [libraries (map (lambda (file) (cons (string-append out (substring file (string-length app) (string-length file))) (call-with-input-file file get-string-all)))
                         (library-files source (cdr (call-with-input-file source read))))]
         ;; his loop is run from the app's own file, or from a library of its
         [run (find-last text "(view/run")]
         [runner (and (not run) (or (find (lambda (l) (find-last (cdr l) "(view/run")) libraries) (fail source ": no (view/run ...)")))]
         [any? (lambda (name) (or (uses? own name) (exists (lambda (l) (uses? (cdr l) name)) libraries)))]
         [documents? (any? "moi/documents")]
         [stood-in (filter (lambda (p) (any? (car p))) stand-ins)]
         [given (cons '("moi/documents" . "aether/documents") stood-in)]
         ;; view/run, view/run-viewport or view/run-sized: which, and what it is
         ;; given; in its place a call of the oracle's
         [with-oracle
          (lambda (text run)
            (let* ([run-end (closing text run)]
                   [head-end (let find ([i run]) (if (memv (string-ref text i) '(#\space #\newline)) i (find (+ i 1))))]
                   [kind (substring text (+ run 6) head-end)])
              (string-append "(aether-oracle/run '" kind (if documents? " aether-documents/from-path" " #f")
                             (substring text head-end (+ run-end 1)))))])
    (system (string-append "rm -rf " out " && mkdir -p " out "/aether"))
    (when project? (system (string-append "cp -R " app "/. " out "/")))
    (system (string-append "cp tools/aether/oracle.sls tools/aether/host.sls "
              (if documents? "tools/aether/documents.sls " "") (apply string-append (map (lambda (p) (string-append "tools/" (cdr p) ".sls ")) stood-in))
              ;; the one player that his playback and his mpv are both stood in for by
              (if (or (assoc "moi-playback" stood-in) (assoc "moi-mpv" stood-in) (assoc "moi-metadata" stood-in)) "tools/aether/player.sls " "")
              out "/aether/"))
    ;; what a library of the app's is given in place of moi's, and the day it is
    (for-each
      (lambda (l)
        (let* ([text (replaced (cdr l) given)]
               [dated (replaced text asked-of-host)]
               [hosted (if (string=? dated text) text (replaced dated '(("(import" . "(import aether/host:aether-host"))))]
               [run (and (eq? l runner) (find-last hosted "(view/run"))])
          ;; an app that is one file, with a library beside it, is no project to copy
          (system (string-append "mkdir -p " (path-parent (car l))))
          (call-with-output-file (car l)
            (lambda (p)
              (put-string p
                (if run
                    (replaced (string-append (substring hosted 0 run) (with-oracle hosted run)
                                             (substring hosted (+ (closing hosted run) 1) (string-length hosted)))
                              (list (cons "(import" (string-append "(import aether/oracle:aether-oracle"
                                                                    (if documents? " aether/documents:aether-documents" "")))))
                    hosted)))
            'replace)))
      libraries)
    (call-with-output-file (string-append out "/main.moi")
      (lambda (p)
        (put-string p (replaced own given))
        (when run
          (put-string p "\n  aether/oracle:aether-oracle")
          (when documents? (put-string p "\n  aether/documents:aether-documents"))
          ;; what time it is, the check says; and what day, where the app's own file asks
          (let* ([body (substring text header-end run)] [dated (replaced body asked-of-host)])
            (unless (string=? dated body) (put-string p "\n  aether/host:aether-host"))
            (put-string p (replaced dated '(("(current-time)" . "(aether-oracle/clock)")))))
          (put-string p (with-oracle text run)))
        (put-string p (substring text (if run (+ (closing text run) 1) header-end) (string-length text))))
      'replace)
    (display (string-append "aether: wrote " out "\n"))))
