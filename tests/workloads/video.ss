;; Measure app work alongside active decoding of a fixed two-second local clip.
(import (chezscheme) (prefix (moi) m:) (prefix (moi-playback) p:)
        (prefix (moi layout) l:) (moi private trace))
(define frames 0)
(define (tick state) (m:with-effects state (m:after 'poll .01)))
(define (update state event)
  (case (car event)
    [(start)
     (unless (p:load-asset! "playback.mp4") (error 'video "Load failed"))
     (tick 'loading)]
    [(timer)
     (cond [(eq? (p:status) 'failed) (error 'video "Decoder failed")]
           [(and (eq? state 'loading) (eq? (p:status) 'paused))
            (unless (and (= 128 (l:width (p:video-size))) (p:volume! 0) (p:play!))
              (error 'video "Playback failed"))
            (tick 'playing)]
           [(and (eq? state 'playing) (> (p:position) .1))
            (stage! 'decode) (tick 0)]
           [(and (integer? state) (> (p:position) 1.5))
            (unless (> frames 5) (error 'video "Missing frames"))
            (stop!) (p:close!) (finish!) 'done]
           [(integer? state) (tick (+ state 1))]
           [else (tick state)])]
    [else state]))
(m:run 'empty update
  (lambda (state)
    (m:clear #x202020)
    (when (and (integer? state) (p:video! (l:bounds 0 0 360 202)))
      (set! frames (+ frames 1)))))
