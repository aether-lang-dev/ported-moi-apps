(library (aether player)
  (export loaded? source status position duration rate level muted? video-width video-height
          load! close! play! pause! seek! speed! level! mute!
          audio-list sub-list audio sub choose-audio! choose-sub! attach! last-part)
  (import (chezscheme) (aether host))

  ;; tools/aether/player.sls -- the player the check gives an app in place of
  ;; moi-playback's and moi-mpv's, which need a decoder and a device. It plays
  ;; nothing: it keeps what it has been told, and its time is the check's own,
  ;; the seconds the steps +seconds have let go by (host.sls), so that it is
  ;; at the same place on every run and on both sides.
  ;;
  ;; A file that is there loads, paused at 0, at speed 1, its first audio
  ;; track chosen and no subtitles. It is as long as 60 seconds and 15 more
  ;; for each character of its name: 0.m4a is 135. One named .mp4, .mov,
  ;; .webm, .mkv, .avi, .m4v or .wmv is a picture of 640 by 360 with two audio
  ;; tracks; any other has no picture and one. A file of no bytes loads and
  ;; has failed. While it plays, it is where it was when it began and as much
  ;; further as the time gone by since, times its speed; at its end it has
  ;; ended.
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (define file #f)
  (define state 'empty)   ; empty, paused, playing, ended, failed
  (define from 0)         ; where it was when it began to play, or where it is
  (define since 0)        ; the time then
  (define speed 1)
  (define long 0)
  (define wide 0)
  (define high 0)
  (define loud 1)
  (define quiet? #f)
  (define voice -1)
  (define words -1)
  (define captions '())   ; the subtitle files attached, oldest first

  (define (last-part path)
    (let loop ([i (string-length path)])
      (cond [(zero? i) path]
            [(char=? #\/ (string-ref path (- i 1))) (substring path i (string-length path))]
            [else (loop (- i 1))])))
  (define (ending name)
    (let loop ([i (- (string-length name) 1)])
      (cond [(<= i 0) ""]
            [(char=? #\. (string-ref name i)) (string-downcase (substring name (+ i 1) (string-length name)))]
            [else (loop (- i 1))])))
  (define (picture? path) (and (member (ending (last-part path)) '("mp4" "mov" "webm" "mkv" "avi" "m4v" "wmv")) #t))
  (define (bytes path) (let* ([p (open-file-input-port path)] [n (file-length p)]) (close-port p) n))

  (define (now)
    (if (eq? state 'playing) (min long (+ from (* (- (elapsed) since) speed))) from))
  ;; what has become of it in the time gone by
  (define (settle!)
    (when (and (eq? state 'playing) (>= (now) long)) (set! from long) (set! state 'ended)))

  (define (loaded?) (and file #t))
  (define (source) file)
  (define (status) (settle!) state)
  (define (position) (settle!) (now))
  (define (duration) long)
  (define (rate) speed)
  (define (level) loud)
  (define (muted?) quiet?)
  (define (video-width) wide)
  (define (video-height) high)

  (define (load! path)
    (and (file-regular? path)
         (begin
           (set! file path) (set! from 0) (set! since (elapsed)) (set! speed 1)
           (set! long (+ 60 (* 15 (string-length (last-part path)))))
           (set! wide (if (picture? path) 640 0)) (set! high (if (picture? path) 360 0))
           (set! voice 1) (set! words -1) (set! captions '())
           (set! state (if (zero? (bytes path)) 'failed 'paused))
           #t)))
  (define (close!)
    (set! file #f) (set! state 'empty) (set! from 0) (set! long 0) (set! speed 1)
    (set! wide 0) (set! high 0) (set! voice -1) (set! words -1) (set! captions '()))
  (define (play!)
    (settle!)
    (when (eq? state 'paused) (set! since (elapsed)) (set! state 'playing)))
  (define (pause!)
    (settle!)
    (when (eq? state 'playing) (set! from (now)) (set! state 'paused)))
  (define (seek! to)
    (settle!)
    (when (memq state '(paused playing ended))
      (set! from (max 0 (min long to))) (set! since (elapsed))
      (when (eq? state 'ended) (set! state 'paused))))
  (define (speed! r)
    (settle!)
    (set! from (now)) (set! since (elapsed)) (set! speed r))
  ;; a level set is heard: it is no longer muted
  (define (level! v) (set! loud v) (set! quiet? #f))
  (define (mute! on?) (set! quiet? (and on? #t)))

  (define (audio-list)
    (cond [(not file) '()] [(positive? wide) (list (cons 1 "English") (cons 2 "Commentary"))] [else (list (cons 1 "Stereo"))]))
  (define (sub-list)
    (let loop ([left captions] [n 1])
      (if (null? left) '() (cons (cons n (last-part (car left))) (loop (cdr left) (+ n 1))))))
  (define (audio) voice)
  (define (sub) words)
  (define (choose-audio! id) (and (assv id (audio-list)) (begin (set! voice id) #t)))
  (define (choose-sub! id) (and (or (eqv? id -1) (assv id (sub-list))) (begin (set! words id) #t)))
  (define (attach! path)
    (and file (file-regular? path)
         (begin (set! captions (append captions (list path))) (set! words (length captions)) #t))))
