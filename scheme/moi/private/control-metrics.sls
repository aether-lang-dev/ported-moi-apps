(library (moi private control-metrics)
  (export measure-width label-width validation-lines validation-step)
  (import (chezscheme) (prefix (moi theme) t:) (only (moi text) grapheme-count))

  ;; The host supplies the same font metrics it paints with. Standalone
  ;; trees still work in tests without loading the native renderer.
  (define measure-width
    (make-parameter (lambda (text size font weight) (* 3/5 size (grapheme-count text)))))
  (define (label-width text theme size weight)
    (if (> (string-length text) 8192) +inf.0
        (ceiling ((measure-width) text size (t:font theme) weight))))

  (define (validation-step theme) (ceiling (* 1.6 (t:type-size theme 'caption))))
  ;; Bound work and the height of hostile server errors. Keep the original
  ;; message for accessibility. The painter fits any remaining long word.
  (define (validation-lines text theme width)
    (define size (t:type-size theme 'caption))
    (define available (- width (* 2 (t:space theme 'lg))))
    (define (fits? s) (<= (label-width s theme size 'normal) available))
    (define (split s)
      (let loop ([i 0] [space #f])
        (cond
          [(or (= i (string-length s)) (> i 512)) space]
          [(char-whitespace? (string-ref s i))
           (if (fits? (substring s 0 i)) (loop (+ i 1) i) (or space i))]
          [else (loop (+ i 1) space)])))
    (let lines ([s text] [left 3])
      (let ([at (and (> left 1) (positive? available) (not (fits? s)) (split s))])
        (if (and at (positive? at) (< (+ at 1) (string-length s)))
            (cons (substring s 0 at) (lines (substring s (+ at 1) (string-length s)) (- left 1)))
            (list s))))))
