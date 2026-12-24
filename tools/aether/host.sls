(library (aether host)
  (export ask! asked answer! take-answer! clock later! today num
          opened! closed! painting painted! panes noting noted! heard! heard
          elapsed seconds chance truth said! said fetched! fetched quit!
          key-asked! key-asked place
          camera-opened! camera-told! camera-stream camera-frame!)
  (import (chezscheme))

  ;; tools/aether/host.sls -- what the check stands in for of moi's host. A
  ;; system dialog needs somebody to answer it, and a second window somewhere
  ;; to show it. The copy of an app that --oracle makes is given (aether
  ;; documents), (aether window) and (aether canvas) in place of moi's own
  ;; libraries of those names, and (aether sound) in place of his moi-sound.
  ;; Each is moi's, but that a dialog is answered by the step >name
  ;; (oracle.sls), and that what is painted, and what is played, is noted, to be
  ;; compared. Reading, writing and listing files, and the
  ;; windows themselves, are left to moi's.
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  ;; The dialog that is up, as his host is asked for it, or #f; and what the
  ;; last one came to. As with his, a second is refused until the first has
  ;; been answered and the answer taken.
  (define asked-for #f)
  (define done #f)
  (define (ask! what) (and (not asked-for) (not done) (begin (set! asked-for what) #t)))
  (define (asked) asked-for)
  (define (answer! what) (set! asked-for #f) (set! done what))
  (define (take-answer!) (let ([what done]) (set! done #f) what))

  ;; The time, which MOI_CLOCK fixes: seconds from 1970, and those that the
  ;; steps +seconds have let go by
  (define gone 0)
  (define (later! seconds) (set! gone (+ gone seconds)))
  (define (clock)
    (let ([told (getenv "MOI_CLOCK")])
      (if told (make-time 'time-utc 0 (+ gone (string->number told))) (current-time))))
  ;; (current-date), of that time: where this is, as his is
  (define (today) (time-utc->date (clock)))

  ;; The seconds the steps have let go by, which is all the time an app is told
  ;; of that asks his (moi/seconds), and all a player has to play by
  (define (elapsed) gone)
  (define (seconds) (inexact gone))
  ;; His (random n), for an app that shuffles: the same numbers every run
  (define seed 1)
  (define (chance n)
    (set! seed (mod (+ (* seed 1103515245) 12345) 2147483648))
    (mod seed n))

  ;; A length, to a hundredth
  (define (num v)
    (let* ([neg (< v 0)] [n (exact (floor (+ (* (abs (inexact v)) 100) 1/2)))]
           [whole (quotient n 100)] [frac (remainder n 100)])
      (string-append (if (and neg (> n 0)) "-" "") (number->string whole)
        (cond [(zero? frac) ""]
              [(zero? (remainder frac 10)) (format ".~a" (quotient frac 10))]
              [(< frac 10) (format ".0~a" frac)]
              [else (format ".~a" frac)]))))

  ;; What an element's painter draws, while it is asked to paint and nothing is
  ;; drawn: the lines so far, last first, or #f
  (define noting (make-parameter #f))
  (define (noted! line) (noting (cons line (noting))))

  ;; What has been done with sounds, oldest first
  (define sounds '())
  (define (heard! line) (set! sounds (append sounds (list line))))
  (define (heard) sounds)

  ;; The windows open, oldest first: id, title, width, height, and what is painted
  (define windows '())
  (define (opened! id title w h) (set! windows (append windows (list (vector id title w h '())))))
  (define (closed! id) (set! windows (remp (lambda (v) (eqv? id (vector-ref v 0))) windows)))
  (define (panes) windows)
  (define painting (make-parameter #f))
  (define (painted! id lines)
    (for-each (lambda (v) (when (eqv? id (vector-ref v 0)) (vector-set! v 4 lines))) windows))

  ;; What a stand-in has been asked to do that somebody outside the app would
  ;; see or hear: a line each, oldest first (playback.sls, mpv.sls,
  ;; media-session.sls, window.sls, canvas.sls). Those of what a worker fetches
  ;; are kept apart, since a worker goes at its own pace (http.sls).
  (define (truth v) (if v "true" "false"))
  (define notes '())
  (define (said! line) (set! notes (append notes (list line))))
  (define (said) notes)
  (define lock (make-mutex))
  (define fetches '())
  (define (fetched! line) (with-mutex lock (set! fetches (append fetches (list line)))))
  (define (fetched) (with-mutex lock fetches))
  ;; his (moi/request-quit!): the app is not ended, and that it asked is noted
  (define (quit!) (said! "quit") #t)

  ;; The key the step &player=name has pressed in the player's own window, which
  ;; the app is given when next it asks (mpv.sls)
  (define pressed #f)
  (define (key-asked! name) (set! pressed name))
  (define (key-asked) (let ([name pressed]) (set! pressed #f) name))

  ;; The camera the check stands in for (camera.sls): what its stream has come
  ;; to, as the system would say, pending until the user has answered; and the
  ;; pictures that have come from it and have not been taken. The step
  ;; &camera=ready, denied or disconnected says the one, &camera=frame the other.
  (define stream 'closed)
  (define waiting 0)
  (define (camera-opened! answer) (set! stream answer) (set! waiting 0))
  (define (camera-told! what)
    (if (eq? what 'frame) (set! waiting (+ waiting 1)) (set! stream what)))
  (define (camera-stream) stream)
  (define (camera-frame!) (and (> waiting 0) (begin (set! waiting (- waiting 1)) #t)))

  ;; A file a step names: *name in the directory both sides read, MOI_SHARED,
  ;; * alone that directory itself, and any other in MOI_FILES
  (define (place name)
    (cond [(string=? name "*") (getenv "MOI_SHARED")]
          [(and (> (string-length name) 0) (char=? #\* (string-ref name 0)))
           (string-append (getenv "MOI_SHARED") "/" (substring name 1 (string-length name)))]
          [else (string-append (getenv "MOI_FILES") "/" name)])))
