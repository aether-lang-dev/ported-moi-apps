;; Independent stress fixture. No app content or user data.
(import (chezscheme) (prefix (moi) m:) (prefix (moi view) v:)
        (prefix (moi canvas) c:) (prefix (moi layout) l:) (moi private trace))
(define items (list->vector (iota 10000)))
(define mounted #f)
(define swipe! (foreign-procedure "bench_swipe" (double double) int))
(define (row art?)
  (lambda (id)
    (v:size #f 68
      (v:canvas 'content
        (lambda (tree node)
          (let ([b (v:node-bounds node)])
            (when art?
              (c:image (format "~a.png" (mod id 8))
                       (l:bounds (+ 8 (l:x b)) (+ 10 (l:y b)) 48 48)))
            (c:label (+ 70 (l:x b)) (+ 18 (l:y b)) 18 #x293749 (format "Item ~a" id))))))))
(define titles (v:lazy-column 'list items values (row #f) 68))
(define artwork (v:lazy-column 'art items values (row #t) 68))
(define (view n screen safe)
  (v:paint (lambda (tree node) (set! mounted tree))
    (cond [(< n 0)
           (v:stack 'overlay 'center 'end titles
             (v:size 300 (* 10 (- n)) (v:button 'panel "Close" '(close))))]
          [(< n 61) titles]
          [else artwork])))
(define (lane)
  (or (find (lambda (n) (eq? (v:node-role n) 'lazy-column)) (v:nodes mounted))
      (error 'gallery "Missing list")))
(define (step n tag)
  (m:with-effects n (m:after tag .001)))
(define before 0)
(define (update n event)
  (case (car event)
    [(start) (m:with-effects n (m:after 'rest .35))]
    [(timer)
     (case (cadr event)
       [(rest) (idle!) (m:with-effects n (m:after 'open 4.0))]
       [(open)
        (when (zero? n) (stage! 'open))
        (step (- n 1) (if (= n -23) 'dismiss 'open))]
       [(dismiss)
        (when (= n -24) (stage! 'dismiss))
        (step (+ n 1) (if (= n -1) 'scroll 'dismiss))]
       [(scroll)
        (when (zero? n) (stage! 'scroll))
        (when (> (length (v:nodes mounted)) 100) (error 'gallery "Unbounded list"))
        (v:scroll-by! mounted (lane) 38)
        (step (+ n 1) (if (= n 59) 'switch 'scroll))]
       [(switch)
        (unless (>= (v:scroll-position (lane)) 2200) (error 'gallery "No scroll"))
        (stage! 'artwork) (step 61 'artwork)]
       [(artwork)
        (v:scroll-by! mounted (lane) 38)
        (step (+ n 1) (if (= n 120) 'swipe 'artwork))]
       [(swipe)
        (set! before (v:scroll-position (lane)))
        (let ([box (v:node-bounds (lane))])
          (unless (and (>= before 2200)
                       (= 1 (swipe! (inexact (+ (l:x box) (* .5 (l:width box))))
                                    (inexact (+ (l:y box) (* .85 (l:height box)))))))
            (error 'gallery "Swipe setup failed")))
        (stage! 'swipe)
        (m:with-effects n (m:after 'done .9))]
       [(done)
        (let ([travel (- (v:scroll-position (lane)) before)])
          (note! (format "SWIPE ~a" (exact (round travel))))
          (unless (> travel 100) (error 'gallery "No flick" travel)))
        (finish!) n]
       [else n])]
    [else n]))
(v:run-viewport 0 update view)
