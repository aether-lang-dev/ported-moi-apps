(library (aether canvas)
  (export label rounded-rect rectangle fill-path image shadow measure-text fit-text linear-gradient radial-gradient backdrop backdrop-layer backdrop-blur glass svg masked-image fitted-image make-bitmap bitmap? bitmap-rgba image-size display-scale texture-limit window-size!)
  (import (chezscheme) (prefix (moi canvas) his:)
          (except (moi canvas) label rounded-rect rectangle fill-path image shadow measure-text fit-text linear-gradient radial-gradient backdrop backdrop-layer backdrop-blur glass svg masked-image fitted-image make-bitmap bitmap? bitmap-rgba image-size display-scale texture-limit window-size!)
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
  ;;
  ;; What needs his renderer is noted too, and not done: a backdrop and what is
  ;; drawn in it, a layer over one, glass, a blur (which says it was not done, so
  ;; that an app draws what it draws without one), a picture cut to a mask or
  ;; fitted to a box, an SVG. A gradient of more than two colours is noted with
  ;; all its stops. A bitmap is kept as its bytes. The display's scale is 1 and
  ;; the largest texture 4096; a window size asked for is noted (host.sls).
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (export (import (except (moi canvas) label rounded-rect rectangle fill-path image shadow measure-text fit-text linear-gradient radial-gradient backdrop backdrop-layer backdrop-blur glass svg masked-image fitted-image make-bitmap bitmap? bitmap-rgba image-size display-scale texture-limit window-size!)))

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
    (cond [(ramp? color) (ramp-text color)]
          [(record? color)
           (let ([field (lambda (i) ((record-accessor (record-rtd color) i) color))])
             (format "gradient ~a ~a ~a" (field 0) (field 1) (field 2)))]
          [else color]))
  ;; One of stops, (offset colour) or (offset colour alpha) each: his, and how
  ;; it is noted: "linear vertical 0:16777215:0.64 0.48:16777215:0.22 ...", the
  ;; angle a number where it is neither way, or "radial x y radius stops"
  (define-record-type ramp (fields text his))
  (define (stops-text stops)
    (apply string-append
      (map (lambda (stop)
             (format " ~a:~a:~a" (num (car stop)) (cadr stop) (num (if (null? (cddr stop)) 1 (caddr stop)))))
           stops)))
  (define linear-gradient
    (case-lambda
      [(direction start end) (his:linear-gradient direction start end)]
      [(angle stops)
       (let ([his (his:linear-gradient angle stops)])
         (make-ramp (format "linear ~a~a" (if (symbol? angle) angle (num angle)) (stops-text stops)) his))]))
  (define (radial-gradient x y radius stops)
    (let ([his (his:radial-gradient x y radius stops)])
      (make-ramp (format "radial ~a ~a ~a~a" (num x) (num y) (num radius) (stops-text stops)) his)))
  (define (his-paint color) (if (ramp? color) (ramp-his color) color))
  (define (rounded-rect box radius color)
    (if (noting) (note! "rect" box (format "~a ~a" (num radius) (paint-of color))) (his:rounded-rect box radius (his-paint color))))
  (define (rectangle box color) (rounded-rect box 0 color))
  (define (fill-path points color)
    (if (noting)
        (noted! (format "path ~a~a ~a" (apply string-append (map (lambda (p) (string-append (point (car p) (cadr p)) " ")) points)) color (num (alpha))))
        (his:fill-path points (his-paint color))))
  ;; A bitmap of the app's own making: its size and its bytes, and no texture
  (define-record-type (bitmap new-bitmap bitmap?) (fields width height pixels))
  (define (make-bitmap width height rgba)
    (unless (and (fixnum? width) (positive? width) (fixnum? height) (positive? height)
                 (<= (* width height) 2097152) (bytevector? rgba) (= (* 4 width height) (bytevector-length rgba)))
      (error 'make-bitmap "expected up to two megapixels of packed RGBA8"))
    (new-bitmap width height (bytevector-copy rgba)))
  (define (bitmap-rgba b) (bytevector-copy (bitmap-pixels b)))
  (define (image-size path)
    (if (bitmap? path) (l:bounds 0 0 (bitmap-width path) (bitmap-height path)) (his:image-size path)))
  (define (pictured path) (if (string? path) path "bitmap"))
  (define (image path box) (if (noting) (note! "image" box (pictured path)) (his:image path box)))
  (define masked-image
    (case-lambda
      [(path mask box) (masked-image path mask box 'alpha)]
      [(path mask box channel)
       (if (noting) (note! "masked-image" box (format "~a ~a ~a" (pictured path) mask channel))
           (his:masked-image path mask box channel))]))
  (define (fitted-image path box fit)
    (if (noting) (note! "fitted-image" box (format "~a ~a" (pictured path) fit)) (his:fitted-image path box fit)))
  (define svg
    (case-lambda
      [(path box) (svg path box #xffffff)]
      [(path box tint) (if (noting) (note! "svg" box (format "~a ~a" path tint)) (his:svg path box tint))]))
  ;; A backdrop is its colour and then what is drawn in it; a layer over one,
  ;; which way it was asked for, and what is drawn in it where it is to be shown
  (define backdrop
    (case-lambda
      [(color thunk) (backdrop color #f thunk)]
      [(color key thunk)
       (if (noting) (begin (noted! (format "backdrop ~a" color)) (thunk) 'fallback) (his:backdrop color key thunk))]))
  (define backdrop-layer
    (case-lambda
      [(key draw) (backdrop-layer key 'draw draw)]
      [(key mode draw)
       (if (noting)
           (begin (noted! (format "backdrop-layer ~a" mode)) (when (eq? mode 'draw) (draw)) 'fallback)
           (his:backdrop-layer key mode draw))]))
  ;; no blur is done, and it says so: #f
  (define (backdrop-blur box corner blur)
    (if (noting) (begin (note! "backdrop-blur" box (format "~a ~a" (num corner) (num blur))) #f)
        (his:backdrop-blur box corner blur)))
  (define (glass box corner blur color amount)
    (if (noting) (begin (note! "glass-rect" box (format "~a ~a ~a ~a" (num corner) (num blur) color (num amount))) 'fallback)
        (his:glass box corner blur color amount)))
  (define (display-scale) 1)
  (define (texture-limit) 4096)
  (define (window-size! width height) (said! (format "window-size ~a ~a" width height)) #t)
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
