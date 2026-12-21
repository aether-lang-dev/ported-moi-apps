(library (moi private field)
  (export paint-field keyboard-area hit move action paint-menu)
  (import (chezscheme) (moi view tree) (moi private control-metrics)
          (prefix (moi private editor) e:) (prefix (moi private shaping) s:)
          (prefix (moi text) txt:) (prefix (moi theme) t:)
          (prefix (moi canvas) c:) (prefix (moi layout) l:))

  ;; Each row has visual caret stops and logical highlight spans. Run
  ;; boundaries can place adjacent characters on opposite sides of a word.
  (define-record-type line (fields start end text width height rtl? stops spans))
  ;; Native shapers resolve first-strong direction separately for each
  ;; string. Keep a wrapped continuation in its paragraph's direction.
  ;; Marks belong only to the shaped string, never to the user's offsets.
  (define (directed text direction)
    (if (or (eq? direction 'auto) (zero? (string-length text))
            (eq? (eq? direction 'rtl) (eq? 'rtl (txt:text-direction text))))
        text (string-append (if (eq? direction 'rtl) "\x200f;" "\x200e;") text)))
  (define (make-row offset text size direction shape)
    (define drawn (directed text direction))
    (define skip (- (string-length drawn) (string-length text)))
    (define rtl? (if (eq? direction 'auto) (eq? 'rtl (txt:text-direction text)) (eq? direction 'rtl)))
    (define (stop<? a b) (if (= (cdr a) (cdr b)) (< (car a) (car b)) (< (cdr a) (cdr b))))
    (let loop ([indices (txt:grapheme-breaks text)] [stops '()] [spans '()] [prior 0])
      (let* ([i (car indices)] [at (+ offset i)])
        (if (null? (cdr indices))
            ;; Both edges belong to the paragraph, even when a row
            ;; starts or ends with an embedded run in the other direction.
            (let* ([low (fold-left (lambda (x p) (min x (cadr p))) prior spans)]
                   [high (fold-left (lambda (x p) (max x (+ (cadr p) (caddr p)))) prior spans)]
                   [ends (cons (cons at (if rtl? low high)) stops)])
              (make-line offset at drawn (if shape (s:width shape) 0) (if shape (s:height shape) (* size 1.5))
                         rtl? (list-sort stop<? (if (= at offset) ends
                                                  (cons (cons offset (if rtl? high low)) ends))) spans))
            (let* ([j (cadr indices)] [x (s:leading shape (+ skip i))] [y (s:trailing shape (+ skip j -1))]
                   [edge (if (or (zero? i) (eq? rtl? (> x y))) x prior)])
              (loop (cdr indices) (if (zero? i) stops (cons (cons at edge) stops))
                    (cons (list at (min x y) (abs (- y x))) spans) y))))))

  ;; Bound native layout work for a long paragraph. Probe a run, fit the
  ;; last full grapheme by width, and prefer wrapping after whitespace.
  (define (wrap-lines text offset size font direction limit)
    (define breaks (list->vector (txt:grapheme-breaks text)))
    (define end (- (vector-length breaks) 1))
    (define (at i) (vector-ref breaks i))
    (define (segment i j) (substring text (at i) (at j)))
    (define (newline? i) (memv (string-ref text (at i)) '(#\newline #\return)))
    (define (paragraph i)
      (if (eq? direction 'auto)
          (let next ([j i])
            (if (or (= j end) (newline? j))
                (txt:text-direction (segment i j)) (next (+ j 1))))
          direction))
    (define dir (paragraph 0))
    (define (shape-part part)
      (let ([s (directed part dir)])
        (and (<= (string-length s) 8192) (s:shape-line s size font))))
    (define (fit i high)
      (let loop ([low (+ i 1)] [high high])
        (let* ([mid (div (+ high low 1) 2)] [part (segment i mid)]
               [shape (shape-part part)])
          (cond [(= high low) mid]
                [(and shape (<= (s:width shape) limit))
                 (if (= mid high) high (loop mid high))]
                [else (loop low (- mid 1))]))))
    (define (word i bound)
      (let loop ([j bound])
        (cond [(= j i) bound]
              [(char-whitespace? (string-ref text (- (at j) 1))) j]
              [else (loop (- j 1))])))
    (let loop ([i 0] [out '()])
      (let* ([a (at i)]
             [high (let scan ([j i])
                     (if (or (= j end) (= j (+ i 128)) (newline? j))
                         j (scan (+ j 1))))]
             [part (segment i high)]
             [shape (and (< i high) (shape-part part))]
             [j (if (or (= i high) (and shape (<= (s:width shape) limit))) high (word i (fit i high)))]
             [s (if (= high j) part (segment i j))]
             [s (if (> (string-length (directed s dir)) 8192) "\xFFFD;" s)]
             [row (make-row (+ offset a) s size dir
                           (cond [(= i j) #f] [(and (= high j) shape) shape]
                                 [else (shape-part s)]))]
             [rows (cons row out)])
        (cond [(= j end) (list->vector (reverse rows))]
              [(newline? j) (set! dir (paragraph (+ j 1))) (loop (+ j 1) rows)]
              [else (loop j rows)]))))

  ;; Only display strings (including the mask for secrets) enter the cache.
  (define cache '())
  (define (lines text at n size font width)
    (define scale (c:display-scale))
    (define multi? (node-multiline? n))
    (define dir (if (and (not multi?) (eq? (node-direction n) 'auto))
                    (txt:text-direction text) (node-direction n)))
    (define key (list text size font width scale multi? dir))
    (define (slice)
      ;; Very long single lines use a moving window below the texture limit.
      (let* ([breaks (txt:grapheme-breaks text)]
             [i (length (filter (lambda (k) (< k at)) breaks))]
             [len (- (length breaks) 1)])
        (let loop ([span 60])
          (let* ([a (list-ref breaks (max 0 (- i span)))] [b (list-ref breaks (min len (+ i span)))]
                 [part (substring text a b)]
                 [drawn (directed part dir)]
                 [shape (and (<= (string-length drawn) 8192) (s:shape-line drawn size font))])
            (cond [(and shape (< (* scale (s:width shape)) 8000)
                        (< (* scale scale (s:width shape) (s:height shape)) 2000000))
                   (vector (make-row a part size dir shape))]
                  [(> span 1) (loop (div span 2))]
                  [else (vector (make-row at "" size dir #f))])))))
    (let* ([item (assoc key cache)] [len (string-length text)])
      (cond [item (cdr item)]
            [(and (not multi?) (> len 120)) (slice)]
            [else
             (let* ([shape (and (not multi?) (> len 0) (s:shape-line (directed text dir) size font))]
                    [result (cond [multi? (wrap-lines text 0 size font dir (min (/ 8000 scale) width))]
                                  [(and shape (or (> (* scale (s:width shape)) 8000)
                                                  (> (* scale scale (s:width shape) (s:height shape)) 2000000))) #f]
                                  [else (vector (make-row 0 text size dir shape))])])
               (if (not result) (slice)
                   (begin
                     (when (>= (length cache) 8) (set! cache (reverse (cdr (reverse cache)))))
                     (set! cache (cons (cons key result) cache))
                     result)))])))

  (define-record-type view (fields box rows step top row left x at range composing))
  (define (row-index rows at)
    (let loop ([i 0])
      (if (or (= (+ i 1) (vector-length rows)) (> (line-start (vector-ref rows (+ i 1))) at))
          i (loop (+ i 1)))))
  (define (coord row at)
    (let ([entry (assv at (line-stops row))])
      (if entry (cdr entry) 0)))
  ;; Keep the visible lines steady while the caret stays in view.
  ;; A weak key lets the viewport go when the tree is unmounted.
  (define scrolls (make-weak-eq-hashtable))
  (define (scroll-top tree n index step count height)
    (let* ([previous (hashtable-ref scrolls tree #f)]
           [prior (if (and previous (= (car previous) (node-id n))) (cdr previous) 0)]
           [limit (max 0 (- (* step count) height))]
           [lo (max 0 (- (* step (+ index 1)) height))]
           [offset (min limit (* index step) (max prior lo))])
      (hashtable-set! scrolls tree (cons (node-id n) offset))
      offset))
  (define (layout tree n)
    (define theme (node-theme n))
    (define size (t:type-size theme (node-type n)))
    (define b (field-text-bounds n))
    (define ed (and (eq? n (focused tree)) (tree-editor tree)))
    (define text (if ed (e:display-text ed) (node-value n)))
    (define range (and ed (e:selection ed)))
    (define ime (and ed (e:preedit ed)))
    (define start (and ime (e:displayed-index ed (car range))))
    (define at (cond [(not ed) 0]
                     [(not ime) (e:displayed-index ed (cursor tree))]
                     [else (min (string-length text) (+ start (car ime)))]))
    (define rows (lines text at n size (t:font theme) (max 1 (- (l:width b) 3))))
    (define index
      (let ([i (row-index rows at)])
        (if (and ed (not ime) (e:upstream? ed) (> i 0) (= at (line-end (vector-ref rows (- i 1)))))
            (- i 1) i)))
    ;; Fallback glyphs can have taller metrics. A cursor move must not
    ;; change the baseline of every other row.
    (define step
      (let loop ([i 0] [h (* size 1.55)])
        (if (= i (vector-length rows)) h (loop (+ i 1) (max h (line-height (vector-ref rows i)))))))
    (define top (+ (l:y b) (if (node-multiline? n)
                               (if ed (- (scroll-top tree n index step (vector-length rows) (l:height b))) 0)
                               (/ (- (l:height b) step) 2))))
    (define (left row)
      (let* ([extra (- (l:width b) (line-width row) 2)]
             [align (if (line-rtl? row) extra 0)]
             [x (+ (coord row at) align)])
        (+ (l:x b) align
           (if ed (- (min (- (l:width b) 2) (max 0 x)) x) 0))))
    (let ([row (vector-ref rows index)])
      (make-view b rows step top index left (+ (left row) (coord row at)) at
        (and range (not ime) (< (car range) (cdr range))
             (cons (e:displayed-index ed (car range)) (e:displayed-index ed (cdr range))))
        (and ime (list start (+ start (string-length (composition tree))) (+ start (cdr ime)))))))
  (define (row-y v index) (+ (view-top v) (* index (view-step v))))
  (define (keyboard-area tree n)
    (let* ([v (layout tree n)] [b (view-box v)])
      (let ([h (min (view-step v) (l:height b))])
        (values (l:bounds (l:x b) (max (l:y b) (min (+ (l:y b) (l:height b) (- h))
                                                   (row-y v (view-row v))))
                          (l:width b) h)
                (- (view-x v) (l:x b))))))

  (define (nearest v row x)
    (define local (- x ((view-left v) row)))
    (define (dist p) (abs (- (cdr p) local)))
    (let ([xs (line-stops row)])
      (car (fold-left (lambda (a b) (if (< (dist b) (dist a)) b a)) (car xs) (cdr xs)))))
  (define (logical tree i)
    (let ([ed (tree-editor tree)])
      (let ([j (if (e:preedit ed)
                   (let* ([r (e:selection ed)] [a (e:displayed-index ed (car r))]
                          [b (e:displayed-index ed (cdr r))] [end (+ a (string-length (composition tree)))])
                     (cond [(<= i a) i] [(>= i end) (+ b (- i end))] [else a]))
                   i)])
        (if (e:secret? ed)
            (let ([xs (txt:grapheme-breaks (e:value ed))]) (list-ref xs (min j (- (length xs) 1))))
            (min j (string-length (e:value ed)))))))
  (define (position tree rows i at)
    (let ([pos (logical tree at)] [next (+ i 1)])
      (if (and (< next (vector-length rows)) (= at (line-end (vector-ref rows i)))
               (= at (line-start (vector-ref rows next))))
          (e:upstream pos) pos)))
  (define (handle v at proc)
    (let* ([rows (view-rows v)] [index (row-index rows at)]
           [i (if (and (> index 0) (= at (cdr (view-range v)))
                       (= at (line-end (vector-ref rows (- index 1))))) (- index 1) index)]
           [row (vector-ref rows i)]
           [y (row-y v i)] [bottom (+ (l:y (view-box v)) (l:height (view-box v)))])
      (and (<= (line-start row) at (line-end row)) (< y bottom) (>= y (l:y (view-box v)))
           (proc (+ ((view-left v) row) (coord row at)) (min (- bottom 5) (+ y (view-step v) -3))))))
  (define (hit tree n x y handles?)
    (define v (layout tree n))
    (define r (view-range v))
    (define rows (view-rows v))
    (define (grab a b)
      (handle v a (lambda (hx hy)
                    (and (<= (abs (- hx x)) 12) (<= (abs (- hy y)) 11)
                         (cons (logical tree a) (logical tree b))))))
    (let* ([i (min (- (vector-length rows) 1) (max 0 (exact (floor (/ (- y (view-top v)) (view-step v))))))]
           [at (nearest v (vector-ref rows i) x)])
      (or (and handles? r (or (grab (car r) (cdr r)) (grab (cdr r) (car r))))
          (position tree rows i at))))
  (define (move tree n key)
    (define v (layout tree n))
    (define i (view-row v))
    (define rows (view-rows v))
    (define row (vector-ref rows i))
    (define stops (line-stops row))
    (define (here at) (position tree rows i at))
    (define (collapse left?)
      (let ([r (view-range v)])
        (and r
          (if (<= (line-start row) (car r) (cdr r) (line-end row))
              (here (if (eq? left? (< (coord row (car r)) (coord row (cdr r)))) (car r) (cdr r)))
              (logical tree ((if (eq? left? (line-rtl? row)) cdr car) r))))))
    (define (horizontal left?)
      (let* ([xs (if left? (reverse stops) stops)] [at (view-at v)]
             [tail (memv at (map car xs))]
             [forward? (eq? left? (line-rtl? row))]
             [j (+ i (if forward? 1 -1))])
        (cond [(and tail (pair? (cdr tail))) (here (cadr tail))]
              [(<= 0 j (- (vector-length rows) 1))
               (let* ([adjacent (vector-ref rows j)] [xs (line-stops adjacent)]
                      [xs (if (eq? forward? (line-rtl? adjacent)) (reverse xs) xs)])
                 (position tree rows j (caar xs)))]
              ;; A moving slice can have more text outside its bounds.
              [(and (not (node-multiline? n))
                    (if forward? (< (cursor tree) (string-length (e:value (tree-editor tree))))
                        (> (cursor tree) 0))) #f]
              [else (here at)])))
    (and (not (e:preedit (tree-editor tree)))
         (case key
           [(up down)
            (let ([j (+ i (if (eq? key 'up) -1 1))])
              (if (<= 0 j (- (vector-length rows) 1))
                  (position tree rows j (nearest v (vector-ref rows j) (view-x v)))
                  (here (view-at v))))]
           [(collapse-left collapse-right) (collapse (eq? key 'collapse-left))]
           [(left right) (horizontal (eq? key 'left))]
           [(home) (if (node-multiline? n) (here (line-start row)) 0)]
           [(end) (if (node-multiline? n) (here (line-end row)) (string-length (e:value (tree-editor tree))))]
           [else #f])))

  ;; A touch menu uses the same edit commands as the keyboard. Never
  ;; inspect the clipboard to decide whether to offer Paste.
  (define (menu tree)
    (define n (focused tree))
    (define theme (node-theme n))
    (define v (layout tree n))
    (define safe (c:safe-area))
    (define left (l:x safe))
    (define top (l:y safe))
    (define row-top (row-y v (view-row v)))
    (define items
      (append (if (selected-text tree) '((copy "Copy") (cut "Cut")) '())
              '((paste "Paste") (select-all "Select all"))
              (if (eq? (node-input-mode n) 'password) '() '((undo "Undo") (redo "Redo")))))
    (define count (length items))
    (define cols (min count (max 1 (exact (floor (/ (l:width safe) 76))))))
    (define w (min 88 (/ (l:width safe) cols)))
    (define h (max 42 (* 2.5 (t:type-size theme 'caption))))
    (define height (* h (ceiling (/ count cols))))
    (define x (+ left (max 0 (min (- (l:width safe) (* cols w)) (- (view-x v) left (* cols w .5))))))
    (define y (if (>= (- row-top height 12) top) (- row-top height 12)
                  (max top (min (+ row-top (view-step v) 12) (+ top (l:height safe) (- height))))))
    (map (lambda (item i) (cons (l:bounds (+ x (* w (mod i cols))) (+ y (* h (div i cols))) w h) item))
         items (iota count)))
  (define (action tree x y)
    (let ([entry (find (lambda (entry) (l:contains? (car entry) x y)) (menu tree))])
      (and entry (cadr entry))))
  (define (paint-menu tree active)
    (define theme (node-theme (focused tree)))
    (define size (t:type-size theme 'caption))
    (define font (t:font theme))
    (for-each
      (lambda (entry)
        (let* ([b (car entry)] [s (caddr entry)] [m (c:measure-text size s font)])
          (c:rounded-rect b 6 (t:color theme 'outline))
          (c:rounded-rect (l:inset b 1) 5 (t:color theme (if (eq? (cadr entry) active) 'pressed 'surface)))
          (c:clip b
            (lambda ()
              (c:label (+ (l:x b) (/ (- (l:width b) (l:width m)) 2))
                       (+ (l:y b) (/ (- (l:height b) (l:height m)) 2))
                       size (t:color theme 'text) s font)))))
      (menu tree)))

  (define (paint-field tree n)
    (define theme (node-theme n))
    (define font (t:font theme))
    (define size (t:type-size theme (node-type n)))
    (define (color key) (t:color theme key))
    (define v (layout tree n))
    (define b (view-box v))
    (define rows (view-rows v))
    (define step (view-step v))
    (define r (view-range v))
    (define ime (view-composing v))
    (define (bar x y)
      (let ([h (min (l:height b) step (* 1.3 size))])
        (c:rectangle (l:bounds x (+ y (/ (- step h) 2)) 2 h) (color 'accent))))
    (define (knob x y)
      (c:rounded-rect (l:bounds (- x 5) (- y 5) 10 10) 5 (color 'accent)))
    (define (draw-row i)
      (let* ([row (vector-ref rows i)] [x ((view-left v) row)] [y (row-y v i)]
             [text (line-text row)] [empty? (= (string-length text) 0)])
        (when (and (< y (+ (l:y b) (l:height b))) (> (+ y step) (l:y b)))
          (when ime
            (for-each
              (lambda (span)
                (let ([at (car span)])
                  (when (and (<= (car ime) at) (< at (cadr ime)) (> (caddr span) 0))
                    (let ([h (if (and (<= (view-at v) at) (< at (caddr ime))) 3 1)])
                      (c:rectangle (l:bounds (+ x (cadr span)) (- (+ y step) h 1) (caddr span) h)
                                   (color 'accent))))))
              (line-spans row)))
          (when r
            (c:opacity .28
              (lambda ()
                (for-each
                  (lambda (span)
                    (when (and (<= (car r) (car span)) (< (car span) (cdr r)) (> (caddr span) 0))
                      (c:rectangle (l:bounds (+ x (cadr span)) y (caddr span) step) (color 'accent))))
                  (line-spans row)))))
          (cond
            [(not empty?) (c:label x (+ y (/ (- step (line-height row)) 2)) size (color 'text) text font)]
            [(and (= 1 (vector-length rows)) (positive? (string-length (node-name n))))
             (let* ([hint (c:fit-text (node-name n) size font (l:width b))]
                    [m (c:measure-text size hint font)])
               (c:label (if (line-rtl? row) (- x (l:width m)) x)
                        (+ y (/ (- step (l:height m)) 2)) size (color 'muted) hint font))]))))
    (c:clip b
      (lambda ()
        (do ([i 0 (+ i 1)]) ((= i (vector-length rows))) (draw-row i))
        (when (eq? n (focused tree))
          (bar (view-x v) (row-y v (view-row v))))))
    (when r
      (handle v (car r) knob)
      (handle v (cdr r) knob))
    (when (node-error n)
      (let* ([size (t:type-size theme 'caption)] [outer (node-bounds n)]
             [box (l:inset outer (t:space theme 'lg) 0 (t:space theme 'lg) 0)]
             [rows (validation-lines (node-error n) theme (l:width outer))])
        (let loop ([rows rows] [y (+ (l:y b) (l:height b))])
          (when (and (pair? rows) (<= (+ y size) (+ (l:y outer) (l:height outer))))
            (let* ([text (c:fit-text (car rows) size font (l:width box))]
                   [dx (if (eq? (node-direction n) 'rtl)
                           (- (l:width box) (l:width (c:measure-text size text font))) 0)])
              (c:label (+ (l:x box) dx) y size (color 'danger) text font)
              (loop (cdr rows) (+ y (validation-step theme))))))))))
