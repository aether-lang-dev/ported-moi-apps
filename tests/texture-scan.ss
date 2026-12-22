(import (chezscheme) (prefix (moi) m:) (prefix (moi canvas) c:) (prefix (moi layout) l:))
(define uploads (foreign-procedure "moi_texture_uploads" () unsigned-64))
(define (scan ids count)
  (define before (uploads))
  (do ([i 0 (+ i 1)]) ((= i count) (- (uploads) before))
    (for-each
      (lambda (id)
        (let* ([name (format "~a.png" id)] [box (c:image-size name)])
          (unless (and (= 768 (l:width box)) (= 768 (l:height box)))
            (error 'scan "Unexpected test artwork"))
          (c:image name box)))
      ids)))
(define (thumbnails)
  (define small (l:bounds 0 0 48 48))
  (define before (uploads))
  (do ([pass 0 (+ pass 1)]) ((= pass 8))
    (do ([i 7 (+ i 1)]) ((= i 15))
      (let ([name (format "~a.png" i)])
        (if (odd? i) (c:image name small) (c:fitted-image name small 'contain))
        (unless (= 768 (l:width (c:image-size name)))
          (error 'scan "Thumbnail changed source size")))))
  (unless (= 8 (- (uploads) before)) (error 'scan "Thumbnail churn" (- (uploads) before)))
  ;; A transformed draw and a subregion both need the original texels.
  (c:scale 16 16 (lambda () (c:image "7.png" small)))
  (c:image-region "8.png" (l:bounds 720 720 48 48) small)
  (unless (= 10 (- (uploads) before)) (error 'scan "Texture promotion failed"))
  (c:image "7.png" small)
  (c:image "8.png" small)
  (unless (= 10 (- (uploads) before)) (error 'scan "Unexpected downgrade")))
(define tested? #f)
;; Smoke mode exits after three presents. Request each frame explicitly.
(m:run 0
  (lambda (frame event)
    (case (car event)
      [(start) (m:with-effects frame (m:every 'frame 0.01))]
      [(timer) (+ frame 1)]
      [else frame]))
  (lambda (state)
    (m:clear #xffffff)
    (unless tested?
      (thumbnails)
      ;; Three 768-square images fit. Four must evict at least once per pass.
      ;; Naive recency replacement would re-upload every one of the 32 images.
      (let ([count (scan '(0 1 2 3) 8)])
        (unless (<= 11 count 24) (error 'scan "No reuse under pressure" count)))
      ;; A smaller replacement scene must eventually displace stale images.
      (scan '(4 5 6) 12)
      (unless (zero? (scan '(4 5 6) 3)) (error 'scan "Stale images monopolized the cache"))
      (m:log-line "PNG scan passed")
      (set! tested? #t))
    (void)))
