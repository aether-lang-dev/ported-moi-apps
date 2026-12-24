(library (aether media-session)
  (export available? acquire! publish! artwork! background! end!)
  (import (chezscheme) (aether host))

  ;; tools/aether/media-session.sls -- moi's media session, for the check:
  ;; there is one, it is always given, and what it is told is noted (host.sls)
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (define (available?) #t)
  (define (acquire!) (said! "media-session acquire") #t)
  (define (publish! key title artist album duration position speed)
    (said! (format "media-session publish ~a ~a ~a ~a|~a|~a|~a" (num duration) (num position) (num speed) key title artist album))
    #t)
  (define (artwork! side rgba) (said! (format "media-session artwork ~a" side)) #t)
  (define (background!) (said! "media-session background") #t)
  (define (end!) (said! "media-session end") #t))
