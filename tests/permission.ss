;; Test APK only. Ask the OS for a result without accessing activity data.
(import (chezscheme) (moi) (prefix (moi android) android:) (test-plugin))
(define (draw status)
  (clear #x111b25)
  (center 264 2 #x9bf1c9 "Permission test")
  (center 320 2 #xeff8f6 (symbol->string status)))
(define (request send!)
  (log-line "permission requested")
  (android:request-permission "android.permission.ACTIVITY_RECOGNITION"
    (lambda (answer)
      (log-line (format "permission result: ~a" answer))
      (send! (list 'permission answer)))))
(run 'ready
  (lambda (state event)
    (case (car event)
      [(tap) (with-effects 'pending request)]
      [(permission) (cadr event)]
      [else state]))
  draw)
