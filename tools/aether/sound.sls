(library (aether sound)
  (export load play! unload!)
  (import (except (chezscheme) load) (prefix (moi-sound) his:) (except (moi-sound) load play! unload!) (aether host))

  ;; tools/aether/sound.sls -- moi-sound, and what is loaded, played and let
  ;; go of noted (host.sls). It is all still done, by his own mixer, for SDL's
  ;; dummy driver, which nobody hears.
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (export (import (except (moi-sound) load play! unload!)))

  (define names '())                ; a clip, and the asset it is of
  (define (name-of clip) (cdr (assq clip names)))
  (define (load asset)
    (let ([clip (his:load asset)])
      (when clip (set! names (cons (cons clip asset) names)) (heard! (format "load ~a" asset)))
      clip))
  (define (play! clip . options)
    (heard! (format "play ~a ~a" (name-of clip) (let ([v (memq 'volume options)]) (if v (cadr v) 1))))
    (apply his:play! clip options))
  (define (unload! clip) (heard! (format "unload ~a" (name-of clip))) (his:unload! clip)))
