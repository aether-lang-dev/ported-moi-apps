(library (aether oracle)
  (export run)
  (import
    (chezscheme)
    (prefix (moi test screen) screen:)
    (prefix (moi view tree) tree:)
    (prefix (moi layout) l:))

  ;; tools/aether/oracle.moi -- moi's own view of an app, laid out: what a
  ;; port's dump is held to. tools/aether.ss --oracle puts this beside a copy
  ;; of the app whose (view/run ...) is a call of run, and moi builds the two
  ;; into its own host, so the app has everything it has when it runs: the
  ;; screen's insets, the host's text measures, its packages.
  ;;
  ;; It writes a line an element: key, role, box, state, font size, corner
  ;; radius, text colour, name. Lengths are to a hundredth. MOI_ORACLE_SIZE
  ;; is the window, "360 640"; MOI_ORACLE_STEPS the steps taken first, with
  ;; spaces between:
  ;;   key, or above/key   a press and a release in the middle of the control
  ;;   key@f               the same, the fraction f of the way across it
  ;;   key~v               the wheel turned v steps over it
  ;;   key=text            a field tapped, and text typed
  ;;   key^enter           a key, to whatever has the keyboard
  ;;   !key                the message the timer key sends
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (define (num v)
    (let* ([neg (< v 0)] [n (exact (floor (+ (* (abs (inexact v)) 100) 1/2)))]
           [whole (quotient n 100)] [frac (remainder n 100)])
      (string-append (if neg "-" "") (number->string whole)
        (cond [(zero? frac) ""]
              [(zero? (remainder frac 10)) (format ".~a" (quotient frac 10))]
              [(< frac 10) (format ".0~a" frac)]
              [else (format ".~a" frac)]))))
  (define (words s)
    (let loop ([cs (string->list s)] [word '()] [acc '()])
      (define (flush) (if (null? word) acc (cons (list->string (reverse word)) acc)))
      (cond [(null? cs) (reverse (flush))]
            [(char=? (car cs) #\space) (loop (cdr cs) '() (flush))]
            [else (loop (cdr cs) (cons (car cs) word) acc)])))
  (define (cut spec c)
    (let find ([i 0])
      (cond [(= i (string-length spec)) #f] [(char=? c (string-ref spec i)) i] [else (find (+ i 1))])))
  (define (rest spec i) (substring spec (+ i 1) (string-length spec)))
  (define (join xs)
    (if (null? xs) "" (fold-left (lambda (a b) (string-append a " " b)) (car xs) (cdr xs))))

  ;; kind is how the app runs: run gives its view the model, run-viewport
  ;; the model, the screen and the part of it clear of bars (here the
  ;; same), run-sized the model and the window.
  (define (run kind model update view)
    (define size (map string->number (words (or (getenv "MOI_ORACLE_SIZE") "360 640"))))
    (define w (car size))
    (define h (cadr size))
    (define all (l:bounds 0 0 w h))
    (define (show m)
      (case kind
        [(run-viewport) (view m all all)]
        [(run-sized) (view m all)]
        [else (view m)]))
    (define page (screen:mount (show model) w h))
    (define (key n) (format "~a" (tree:node-key n)))
    ;; "key", or "above/key" where a key is not the only one
    (define (named spec)
      (let* ([i (cut spec #\/)] [above (and i (substring spec 0 i))] [name (if i (rest spec i) spec)])
        (or (let walk ([n (car (tree:nodes page))] [under? (not above)])
              (or (and under? (string=? name (key n)) n)
                  (exists (lambda (c) (walk c (or under? (string=? above (key n))))) (tree:node-children n))))
            (begin (display (string-append "no element " spec "\n")) (exit 1)))))
    ;; his update gives the model, or the model and the effects it asks for
    (define (step! event)
      (when event
        (set! model (call-with-values (lambda () (update model event)) (lambda (m . effects) m)))))
    (define (point name across k)
      (let ([b (tree:node-bounds (named name))])
        (k (+ (l:x b) (* (l:width b) across)) (+ (l:y b) (/ (l:height b) 2)))))
    (define (middle name k) (point name 1/2 k))
    (define (press name across)
      (point name across (lambda (x y)
        (screen:send! page (list 'down x y 0))
        (screen:send! page (list 'up x y 0.08)))))
    (for-each
      (lambda (spec)
        (cond
          [(char=? #\! (string-ref spec 0)) (step! (list 'timer (string->symbol (rest spec 0)) 1))]
          [(cut spec #\~)
           => (lambda (i)
                (middle (substring spec 0 i)
                  (lambda (x y) (screen:send! page (list 'wheel (string->number (rest spec i)) 0 x y)))))]
          [(cut spec #\=)
           => (lambda (i)
                (step! (press (substring spec 0 i) 1/2))
                (step! (screen:send! page (list 'text (rest spec i)))))]
          [(cut spec #\^) => (lambda (i) (step! (screen:send! page (list 'key (string->symbol (rest spec i))))))]
          [(cut spec #\@)
           => (lambda (i) (step! (press (substring spec 0 i) (string->number (rest spec i)))))]
          [else (step! (press spec 1/2))])
        (screen:render! page (show model) w h)
        ;; where his motion ends: the port has none, and is there at once
        (let settle ([n 0])
          (when (and (screen:advance! page 0.05) (< n 2000)) (settle (+ n 1))))
        (screen:render! page (show model) w h))
      (words (or (getenv "MOI_ORACLE_STEPS") "")))
    (for-each
      (lambda (n)
        (let* ([b (tree:node-bounds n)] [name (tree:node-name n)] [role (tree:node-role n)])
          (display
            (join (list (key n) (format "~a" role)
                        (num (l:x b)) (num (l:y b)) (num (l:width b)) (num (l:height b))
                        (string-append
                          (cond [(memq role '(checkbox switch radio)) (if (tree:node-value n) "on" "off")]
                                ;; a slider or a progress bar: value:low:high:step
                                [(memq role '(slider progress))
                                 (fold-left (lambda (a b) (string-append a ":" (num b)))
                                            (num (tree:node-value n)) (tree:node-range n))]
                                [(tree:node-selected? n) "selected"]
                                [else "-"])
                          (if (tree:node-enabled? n) "" "/disabled"))
                        (num (tree:node-font-size n)) (num (tree:node-radius n))
                        (number->string (tree:node-text-color n))
                        (if (string? name) name ""))))
          (newline)))
      (tree:nodes page))
    (flush-output-port (current-output-port))
    (exit 0)))
