;; Exercise the release loop. A failed child frame must unwind the canvas
;; and release textures even when the child is closed before its first show.
(import (chezscheme) (only (moi test) expect expect-raises)
        (prefix (moi) m:) (prefix (moi async) a:)
        (prefix (moi window) w:) (prefix (moi canvas) c:)
        (prefix (moi layout) l:))
(define opened 0)
(define closed 0)
(define (watch wake!)
  (expect (= opened closed))
  (set! opened (+ opened 1))
  (values (lambda () #f) (lambda () (set! closed (+ closed 1)))))
(define (paint)
  (c:label 1 1 12 #xffffff "Preview")
  (c:image "art/robot.png" (l:bounds 8 20 48 48)))
(define (cycle n)
  (let* ([delta (mod n 13)] [width (+ 160 (* 7 delta))]
         [id (w:open! "Preview" 150 100)])
    (expect id)
    (expect (w:resize! id width (+ 100 delta)))
    (expect (w:resize! (w:primary) (+ 320 delta) (+ 420 delta)))
    (if (even? n)
        (expect (w:paint! id 0 paint))
        (expect-raises condition?
          (w:paint! id 0 (lambda () (paint) (error 'test "interrupted frame")))))
    (expect (w:close! id))
    (expect (not (w:close! id)))))
(define (update n event)
  (case (car event)
    [(start) (m:with-effects n (m:every 'turn .02))]
    [(timer)
     (expect (= n opened))
     (when (zero? (mod n 10)) (m:log-line (format "cycle ~a at ~a" n (m:seconds))))
     (when (memv n '(20 100 180))
       ;; Pause between batches, with one active subscription, so the
       ;; parent can sample like-for-like counts before the next cycle.
       (let ([tag (number->string n)])
         (call-with-output-file tag (lambda (p) (display "ready" p)))
         (let wait ([remaining 800])
           (unless (file-exists? (string-append tag ".go"))
             (expect (positive? remaining))
             (sleep (make-time 'time-duration 10000000 0))
             (wait (- remaining 1))))))
     (if (= n 180)
         (begin
           (expect (m:request-quit!))
           (m:with-effects n (m:cancel 'turn) (a:cancel 'page)))
         (begin
           (cycle n)
           (m:with-effects (+ n 1) (a:watch 'page watch))))]
    [(stop)
     (expect (= 180 n opened closed))
     (call-with-output-file "disposed" (lambda (p) (display closed p)))
     n]
    [else n]))
(c:responsive!)
(m:run 0 update (lambda (n) (m:clear #x202132) (paint)))
