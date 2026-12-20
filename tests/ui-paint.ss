;; Run with an SDL host. identity-bench.ss measures these same definitions
;; without the window or renderer, using explicit keys for both variants.
(import (chezscheme) (prefix (moi) moi/) (prefix (moi view) view/)
        (prefix (moi view tree) tree/) (prefix (moi ui) ui/) (prefix (moi layout) layout/))

(define (positional s)
  (tree/stack 'frame 'center 'center
    (tree/scroll-view 'scroll 'vertical
      (tree/column 'settings 8 'center
        (tree/label 'title "Settings")
        (tree/on-submit '(save) (tree/field 'name "Name" s list))
        (tree/switch 'sound "Sound" #t '(toggle))
        (tree/slider 'gain "Volume" 5 0 10 1 list)
        (tree/checkbox 'alerts "Show notifications" #f '(alerts))
        (tree/selected #t (tree/button 'save "Save" '(save)))))))

(define (named s)
  (ui/stack (options (key 'frame))
    (ui/scroll-view
      (ui/column (options (key 'settings) (gap 8))
        (ui/text "Settings" (key 'title))
        (ui/field "Name" (key 'name) (value s) (on-change list) (on-submit '(save)))
        (ui/switch "Sound" (key 'sound) (checked #t) (on-change '(toggle)))
        (ui/slider "Volume" (key 'gain) (value 5) (min 0) (max 10) (step 1) (on-change list))
        (ui/checkbox (key 'alerts) (label "Show notifications") (checked #f) (on-change '(alerts)))
        (ui/button "Save" (key 'save) (selected #t) (on-click '(save))))
      (key 'scroll))))

;; Time paint command submission only. Exclude initialization, layout,
;; swap/present and final GPU execution. Alternate order to limit warmup bias.
(define (now)
  (let ([t (current-time 'time-monotonic)])
    (+ (* 1000000000 (time-second t)) (time-nanosecond t))))
(define (painter build)
  (let ([tree (tree/make-tree)])
    (tree/reconcile! tree (build "Hello") (layout/bounds 0 0 360 540))
    (lambda ()
      (let ([start (now)])
        (for-each (lambda (n) (view/default-paint tree n)) (tree/nodes tree))
        (- (now) start)))))
(define measured? #f)
(define (measure tree node)
  (unless measured?
    (set! measured? #t)
    (let ([a (painter positional)] [b (painter named)])
      (a) (b)
      (let loop ([i 0] [x '()] [y '()])
        (cond
          [(= i 31)
           (moi/log-line (format "Settings paint median: positional ~,2f us, named ~,2f us"
                            (/ (list-ref (sort < x) 15) 1000.0)
                            (/ (list-ref (sort < y) 15) 1000.0)))]
          [(even? i) (let* ([p (a)] [q (b)]) (loop (+ i 1) (cons p x) (cons q y)))]
          [else (let* ([q (b)] [p (a)]) (loop (+ i 1) (cons p x) (cons q y)))])))))
(view/run #f (lambda (model event) model)
  (lambda (model) (ui/canvas measure)))
