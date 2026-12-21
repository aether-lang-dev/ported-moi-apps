(import (chezscheme) (prefix (moi) m:) (prefix (moi view) view/)
        (only (moi view tree) node-children) (prefix (moi layout) layout/)
        (moi private trace) (folio model) (folio view))

(define notes-data
  (map (lambda (n) (vector (+ n 1) "Travel" (format "Notebook ~a" n)
                     (if (zero? (modulo n 10)) "A quiet walk around Yazd."
                         "A morning on the road through the mountains.")))
       (iota 500)))
(define queries '("y" "ya" "yaz" "yazd" "Yaz" "Y" "" "road" "walk" "Yazd"))
;; The timer changes only the harness counter. Use the mounted viewport so
;; scrolling leaves the notebook, navigation and memoized row source intact.
(define mounted #f)
(define (observe state screen safe)
  (view/paint (lambda (tree node) (set! mounted tree))
              (view (car state) screen safe)))
(define (notes-lane)
  (or (find (lambda (n) (and (eq? (view/node-role n) 'lazy-column)
                             (eq? (view/node-key n) 'notes)))
            (view/nodes mounted))
      (error 'folio "Notes list not mounted")))
;; The paint clip and the hit target must cover the title and preview.
;; Check the mounted rows between timed phases, including wrapped previews.
(define (check-cards lane)
  (define rows (node-children lane))
  (unless (pair? rows) (error 'folio "Missing note cards"))
  (for-each
    (lambda (row)
      (let* ([button (find (lambda (n) (eq? 'open (view/node-key n))) (node-children row))]
             [box (layout/inset (view/node-bounds row) 3)]
             [actual (and button (view/node-bounds button))])
        (unless (and actual (>= (layout/height box) 100)
                     (for-all (lambda (get) (< (abs (- (get box) (get actual))) .01))
                              (list layout/x layout/y layout/width layout/height)))
          (error 'folio "Note preview clipped" box actual))))
    rows))
(define (update state event)
  (define m (car state))
  (define steps (cdr state))
  (case (car event)
    [(start) (m:with-effects state (m:after 'scroll .40))]
    [(timer)
     (case (cadr event)
       [(scroll)
        (when (zero? steps) (stage! 'scroll))
        (view/scroll-by! mounted (notes-lane) 35)
        (m:with-effects (cons m (+ steps 1))
          (if (< steps 59) (m:after 'scroll .001) (m:after 'tab .02)))]
       [(tab)
        (let ([lane (notes-lane)])
          (check-cards lane)
          (unless (and (= steps 60) (> (view/scroll-limit lane) 40000)
                       (> (view/scroll-position lane) 1900))
            (error 'folio "Incomplete notes scroll"))
          (note! (format "SCROLL ~a ~a" steps (view/scroll-position lane))))
        (stage! 'tab)
        (m:with-effects (cons (change m '(navigation 1 tab search)) steps) (m:after 'type .5))]
       [(type)
        (stage! 'search)
        (let ([next (change m (list 'search (car queries)))])
          (when (eq? next m) (error 'folio "Search had no effect"))
          (set! queries (cdr queries))
          (m:with-effects (cons next steps)
            (if (pair? queries) (m:after 'type .09) (m:after 'done .35))))]
       [(done)
        (check-cards (notes-lane))
        (unless (equal? (map note-id (visible m (current m)))
                        (map (lambda (n) (+ 1 (* 10 n))) (iota 50)))
          (error 'folio "Incorrect final search results"))
        (finish!) state]
       [else state])]
    [else state]))
(view/run-viewport (cons (loaded notes-data #f) 0) update observe)
