(import (chezscheme) (prefix (moi) m:) (prefix (moi canvas) c:) (prefix (moi layout) l:))
(define uploads (foreign-procedure "moi_texture_uploads" () unsigned-64))
(define (scan ids count)
  (define before (uploads))
  (do ([i 0 (+ i 1)]) ((= i count) (- (uploads) before))
    (for-each
      (lambda (id)
        (let ([box (c:image-size (format "~a.png" id))])
          (unless (and (= 768 (l:width box)) (= 768 (l:height box)))
            (error 'scan "Unexpected test artwork"))))
      ids)))
(define tested? #f)
(m:run-app
  (lambda (time)
    (m:clear #xffffff)
    (unless tested?
      ;; Three 768-square images fit. Four must evict at least once per pass.
      ;; Naive recency replacement would re-upload every one of the 32 images.
      (let ([count (scan '(0 1 2 3) 8)])
        (unless (<= 11 count 24) (error 'scan "No reuse under pressure" count)))
      ;; A smaller replacement scene must eventually displace stale images.
      (scan '(4 5 6) 12)
      (unless (zero? (scan '(4 5 6) 3)) (error 'scan "Stale images monopolized the cache"))
      (m:log-line "PNG scan passed")
      (set! tested? #t))
    0)
  (lambda (x y) (void)))
