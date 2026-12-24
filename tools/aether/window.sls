(library (aether window)
  (export open! close! paint! titlebar! minimum-size! watch! watch-drops! minimize! maximize! restore! on-top! state on-top?)
  (import (chezscheme) (prefix (only (moi window) open! close! paint! state on-top?) his:) (except (moi window) open! close! paint! titlebar! minimum-size! watch! watch-drops! minimize! maximize! restore! on-top! state on-top?) (aether host))

  ;; tools/aether/window.sls -- moi's windows, a second one opened, painted and
  ;; closed by his own host, and what is painted in it noted (host.sls)
  ;;
  ;;
  ;; What an app asks of its own window is noted and not done, there being no
  ;; window: a title bar of its own, which it is given; its smallest size;
  ;; being told of what becomes of it, and of files dropped on it; made small,
  ;; large, as it was, or kept on top. It is maximized from when the app asks
  ;; until it asks for it as it was, and on top as last asked.
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (export (import (except (moi window) open! close! paint! titlebar! minimum-size! watch! watch-drops! minimize! maximize! restore! on-top! state on-top?)))

  (define (open! title width height)
    (let ([id (his:open! title width height)])
      (when id (opened! id title width height))
      id))
  (define (close! id) (let ([closed? (his:close! id)]) (when closed? (closed! id)) closed?))
  (define (paint! id color draw)
    (parameterize ([painting (list (format "paint ~a" color))])
      (let ([ok (his:paint! id color draw)])
        (painted! id (reverse (painting)))
        ok)))

  (define large? #f)
  (define top? #f)
  (define titlebar!
    (case-lambda
      [(id height) (said! (format "window titlebar ~a" (or height "none"))) #t]
      [(id height left right) (said! (format "window titlebar ~a ~a ~a" height left right)) #t]))
  (define (minimum-size! id width height) (said! (format "window minimum-size ~a ~a" width height)) #t)
  (define (watch! on?) (said! (format "window watch ~a" (truth on?))))
  (define (watch-drops! on?) (said! (format "window watch-drops ~a" (truth on?))) #t)
  (define (minimize! id) (said! "window minimize") #t)
  (define (maximize! id) (said! "window maximize") (set! large? #t) #t)
  (define (restore! id) (said! "window restore") (set! large? #f) #t)
  (define (on-top! id on?) (said! (format "window on-top ~a" (truth on?))) (set! top? (and on? #t)) #t)
  (define (state id) (if large? 'maximized 'normal))
  (define (on-top? id) top?))
