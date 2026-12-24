(library (aether playback)
  (export document-provider? load-file! load-asset! play! pause! close! seek! speed! volume! brightness!
          fullscreen! hide-video! video! status position duration video-size)
  (import (chezscheme) (prefix (aether player) player:) (prefix (moi layout) l:) (aether host))

  ;; tools/aether/playback.sls -- moi-playback, for the check: the words an app
  ;; has of it, said to a player that plays nothing (player.sls), and each
  ;; thing it is told to do noted, a line of the dump (host.sls). Where the
  ;; picture is put is told from a painter, and is a line of what it paints.
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (define (document-provider?) #f)
  (define (load! word path)
    (let ([ok (player:load! path)])
      (said! (format "playback ~a ~a ~a" word path (truth ok)))
      ok))
  (define (load-file! path) (load! "load-file" path))
  (define (load-asset! name) (load! "load-asset" name))
  (define (play!) (said! "playback play") (player:play!) #t)
  (define (pause!) (said! "playback pause") (player:pause!) #t)
  (define (close!) (said! "playback close") (player:close!) #t)
  (define (seek! to) (said! (format "playback seek ~a" (num to))) (player:seek! to) #t)
  (define (speed! r) (said! (format "playback speed ~a" (num r))) (player:speed! r) #t)
  (define (volume! v) (said! (format "playback volume ~a" (num v))) (player:level! v) #t)
  (define (brightness! v) (said! (format "playback brightness ~a" (num v))) #t)
  (define (fullscreen! on?) (said! (format "playback fullscreen ~a" (truth on?))) #t)
  (define (hide-video!) (said! "playback hide-video") #t)
  (define (video! box)
    (let ([line (format "playback video ~a ~a ~a ~a" (num (l:x box)) (num (l:y box)) (num (l:width box)) (num (l:height box)))])
      (if (noting) (noted! line) (said! line))
      #t))
  (define (status) (player:status))
  (define (position) (player:position))
  (define (duration) (player:duration))
  (define (video-size) (l:bounds 0 0 (player:video-width) (player:video-height))))
