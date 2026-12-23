(library (aether host)
  (export ask! asked answer! take-answer! clock
          opened! closed! painting painted! panes)
  (import (chezscheme))

  ;; tools/aether/host.sls -- what the check stands in for of moi's host. A
  ;; system dialog needs somebody to answer it, and a second window somewhere
  ;; to show it. The copy of an app that --oracle makes is given (aether
  ;; documents), (aether window) and (aether canvas) in place of moi's own
  ;; libraries of those names. Each is moi's, but that a dialog is answered by
  ;; the step >name (oracle.sls), and that what is painted in a second window
  ;; is noted too, to be compared. Reading, writing and listing files, and the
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

  ;; The time, which MOI_CLOCK fixes: seconds from 1970
  (define (clock)
    (let ([told (getenv "MOI_CLOCK")])
      (if told (make-time 'time-utc 0 (string->number told)) (current-time))))

  ;; The windows open, oldest first: id, title, width, height, and what is painted
  (define windows '())
  (define (opened! id title w h) (set! windows (append windows (list (vector id title w h '())))))
  (define (closed! id) (set! windows (remp (lambda (v) (eqv? id (vector-ref v 0))) windows)))
  (define (panes) windows)
  (define painting (make-parameter #f))
  (define (painted! id lines)
    (for-each (lambda (v) (when (eqv? id (vector-ref v 0)) (vector-set! v 4 lines))) windows)))
