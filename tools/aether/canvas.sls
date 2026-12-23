(library (aether canvas)
  (export label rounded-rect rectangle fill-path image shadow measure-text fit-text)
  (import (chezscheme) (prefix (moi canvas) his:)
          (except (moi canvas) label rounded-rect rectangle fill-path image shadow measure-text fit-text)
          (only (moi private paint-state) matrix alpha scissor) (only (moi text) grapheme-breaks grapheme-count)
          (prefix (moi layout) l:) (aether host))

  ;; tools/aether/canvas.sls -- moi's canvas, for the check. What an element's
  ;; own painter draws is noted instead of drawn (oracle.sls asks each of them
  ;; to paint), and the labels in a second window are noted as they are drawn
  ;; (host.sls). Where things are is worked out by moi's own transforms:
  ;; translate, scale, rotate, opacity, clip and region are his, and what is
  ;; noted is what they come to.
  ;;
  ;; Text measures here as it does in his headless tree, three fifths of its
  ;; size for each character and six fifths of it high, whatever the font: his
  ;; host's fonts are not the port's. fit-text is his, on that measure.
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (export (import (except (moi canvas) label rounded-rect rectangle fill-path image shadow measure-text fit-text)))

  (define (at x y)
    (apply (lambda (a b c d e f) (list (+ e (* a x) (* c y)) (+ f (* b x) (* d y)))) (matrix)))
  (define (point x y) (let ([p (at x y)]) (string-append (num (car p)) " " (num (cadr p)))))
  (define (shown) (if (< (caddr (scissor)) 0) "" (apply format " in ~a ~a ~a ~a" (map num (scissor)))))
  (define (note! what box rest)
    (let ([x (l:x box)] [y (l:y box)] [w (l:width box)] [h (l:height box)])
      (noted! (format "~a ~a ~a ~a ~a ~a~a" what (point x y) (point (+ x w) y) (point x (+ y h)) rest (num (alpha)) (shown)))))

  (define label
    (case-lambda
      [(x y size color text) (label x y size color text #f)]
      [(x y size color text font)
       (if (noting) (note! "label" (l:bounds x y size size) (format "~a ~a ~a" color (or font "-") text))
           (begin
             (when (painting) (painting (cons (list 'label x y size color text) (painting))))
             (his:label x y size color text font)))]))
  ;; A colour, or a gradient of his from one to another, whose record he keeps
  ;; to himself: which way it goes, 0 down and 1 across, and its two colours
  (define (paint-of color)
    (if (record? color)
        (let ([field (lambda (i) ((record-accessor (record-rtd color) i) color))])
          (format "gradient ~a ~a ~a" (field 0) (field 1) (field 2)))
        color))
  (define (rounded-rect box radius color)
    (if (noting) (note! "rect" box (format "~a ~a" (num radius) (paint-of color))) (his:rounded-rect box radius color)))
  (define (rectangle box color) (rounded-rect box 0 color))
  (define (fill-path points color)
    (if (noting)
        (noted! (format "path ~a~a ~a" (apply string-append (map (lambda (p) (string-append (point (car p) (cadr p)) " ")) points)) color (num (alpha))))
        (his:fill-path points color)))
  (define (image path box) (if (noting) (note! "image" box path) (his:image path box)))
  (define (shadow box corner blur color)
    (if (noting) (note! "shadow" box (format "~a ~a ~a" (num corner) (num blur) color)) (his:shadow box corner blur color)))

  (define measure-text
    (case-lambda
      [(size text) (measure-text size text #f)]
      [(size text font) (l:bounds 0 0 (* 3/5 size (grapheme-count text)) (* 6/5 size))]))
  (define (fit-text text size font width)
    (define (fits? s) (<= (l:width (measure-text size s font)) width))
    (cond
      [(or (<= width 0) (string=? text "")) ""]
      [(fits? text) text]
      [(not (fits? "…")) ""]
      [else
       (let ([ends (list->vector (grapheme-breaks text))])
         (let search ([lo 0] [hi (- (vector-length ends) 1)] [best "…"])
           (if (<= (- hi lo) 1) best
               (let* ([mid (div (+ lo hi) 2)] [s (string-append (substring text 0 (vector-ref ends mid)) "…")])
                 (if (fits? s) (search mid hi s) (search lo mid best))))))])))
