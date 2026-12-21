;; Compiled into a disposable release app. Measure CPU work before rendering
;; starts and use the median of seven warmed samples on this host.
(import (chezscheme) (prefix (moi) m:) (prefix (moi reactive) r:)
        (prefix (moi view) v:) (prefix (moi view tree) u:)
        (prefix (moi layout) l:) (prefix (moi private editor) e:))

(define (micros)
  (let ([t (current-time 'time-monotonic)])
    (+ (* 1000000 (time-second t)) (quotient (time-nanosecond t) 1000))))
(define (make-sample n proc)
  ;; The same number of inputs per sample at both sizes.
  (define reps (max 1 (div 16000 n)))
  (define (sample)
    (collect)
    (let ([start (micros)])
      (do ([i 0 (+ i 1)]) ((= i reps)) (proc))
      (/ (- (micros) start) reps 1000.0)))
  (proc)
  sample)
(define (signals n)
  (define cells (map r:signal (iota n)))
  (define c (r:computed (lambda () (fold-left (lambda (k x) (+ k (r:get x))) 0 cells))))
  (make-sample n (lambda () (r:update! (car cells) add1) (r:get c))))
(define (layout n)
  (define t (u:make-tree))
  (define b (l:bounds 0 0 800 720))
  (define entries (map (lambda (i) (u:label i "x")) (iota n)))
  (make-sample n (lambda () (u:reconcile! t (apply u:stack 'main 'center 'center entries) b))))
(define (check-growth name run n)
  ;; Avoid measuring all small trees on a freshly boosted CPU and all large
  ;; trees later, or the reverse. Alternate which size runs first in each pair.
  (define a (run n))
  (define b (run (* n 8)))
  (define pairs
    (let loop ([i 0] [xs '()])
      (cond [(= i 7) xs]
            [(even? i) (let* ([x (a)] [y (b)]) (loop (+ i 1) (cons (cons x y) xs)))]
            [else (let* ([y (b)] [x (a)]) (loop (+ i 1) (cons (cons x y) xs)))])))
  (define (median select) (list-ref (list-sort < (map select pairs)) 3))
  (let ([small (median car)] [large (median cdr)])
    (m:log-line (format "core timing ~a ~d ~,4f ms, ~d ~,4f ms" name n small (* n 8) large))
    (unless (and (> small 0) (> large 0) (<= large (max 0.2 (* 24 small))))
      (error 'core-scaling "excessive growth or missing timing" name small large))))

;; Reject a focused edit with the identical model. Inspect the presentation
;; path itself, since reading the model alone cannot detect a stale editor.
(define tree #f)
(define rejected? #f)
(define (field t) (find (lambda (node) (eq? (u:node-role node) 'field)) (u:nodes t)))
(define (update x event)
  (case (car event)
    [(start)
     (check-growth 'computed signals 500)
     (check-growth 'stack layout 400)
     x]
    [(try)
     (u:input! tree (list 'focus (u:node-id (field tree))))
     (update x (u:input! tree '(text "x")))]
    [(edit)
     (unless (equal? event '(edit "123x")) (error 'edit "unexpected proposal" event))
     (set! rejected? #t)
     x]
    [else x]))
(define (inspect-frame t n)
  (set! tree t)
  (when rejected?
    (set! rejected? #f)
    (unless (and (eq? (u:focused t) (field t))
                 (equal? (u:node-value (field t)) "123")
                 (equal? (e:display-text (u:tree-editor t)) "123"))
      (error 'edit "rejected edit visible on cached frame"))
    (m:log-line "PASS controlled release frame")))
(define (view text)
  (v:stack 'box 'start 'start
    (v:at 10 5 230 60 (v:field 'value "Account digits" text (lambda (s) (list 'edit s))))
    (v:at 10 90 340 350 (v:button 'test "Try a non-digit" '(try)))
    (v:paint inspect-frame (v:spacer 'audit))))
(v:run "123" update view)
