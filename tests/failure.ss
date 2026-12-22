;; Exercise the runtime's exception guard without crashing the native process.
(import (chezscheme) (moi))
(run #f (lambda (state event) state)
     (lambda (state) (error 'draw "draw probe failed")))
