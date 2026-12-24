(library (aether mpv)
  (export player-rate player-level player-muted? set-player-muted! audio-tracks subtitle-tracks
          audio-track subtitle-track select-audio! select-subtitle! attach-subtitle! movie-hash
          relative-document rounded-video! player-keys! player-action quit!)
  (import (chezscheme) (prefix (aether player) player:) (prefix (moi layout) l:) (except (aether host) quit!))

  ;; tools/aether/mpv.sls -- the words Sona has of moi-mpv, for the check,
  ;; written from how Sona calls them and from nothing else: said to the same
  ;; player that plays nothing (player.sls), and what it is told to do noted
  ;; (host.sls).
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (define (player-rate) (player:rate))
  (define (player-level) (player:level))
  (define (player-muted?) (player:muted?))
  (define (set-player-muted! on?) (said! (format "mpv set-player-muted ~a" (truth on?))) (player:mute! on?) #t)
  (define (audio-tracks) (player:audio-list))
  (define (subtitle-tracks) (player:sub-list))
  (define (audio-track) (player:audio))
  (define (subtitle-track) (player:sub))
  (define (select-audio! id)
    (let ([ok (player:choose-audio! id)]) (said! (format "mpv select-audio ~a ~a" id (truth ok))) ok))
  (define (select-subtitle! id)
    (let ([ok (player:choose-sub! id)]) (said! (format "mpv select-subtitle ~a ~a" id (truth ok))) ok))
  (define (attach-subtitle! path)
    (let ([ok (player:attach! path)]) (said! (format "mpv attach-subtitle ~a ~a" path (truth ok))) ok))
  ;; these two are asked by workers, and say nothing
  (define (movie-hash path) (and (file-regular? path) "0123456789abcdef"))
  (define (relative-document base name)
    (let ([path (string-append (path-parent base) "/" name)])
      (and (file-regular? path) path)))
  ;; told from a painter: a line of what it paints
  (define (rounded-video! box radius)
    (let ([line (format "mpv rounded-video ~a ~a ~a ~a ~a" (num (l:x box)) (num (l:y box)) (num (l:width box)) (num (l:height box)) (num radius))])
      (if (noting) (noted! line) (said! line))
      #t))
  (define (player-keys! mode) (said! (format "mpv player-keys ~a" (if (boolean? mode) (truth mode) mode))) #t)
  (define (player-action) (key-asked))
  (define (quit!) (said! "mpv quit") #t))
