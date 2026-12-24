(library (aether camera)
  (export devices device? device-id device-name device-position open! status update!
          close! width height preview png save!)
  (import (chezscheme) (prefix (moi files) fs:) (prefix (moi layout) l:) (aether host))

  ;; tools/aether/camera.sls -- moi's camera, for the check: no camera is
  ;; opened, none is looked for, and nobody is asked whether one may be. It is
  ;; written from moi/camera's words and what moi's docs say of them
  ;; (docs/services.md), and calls none of his native code, so that a check
  ;; run on a machine that has a camera does not touch it.
  ;;
  ;; With nothing said there is no camera, as under SDL's dummy driver, which
  ;; is how his own tests run where there is none. MOI_CAMERA=front,back is
  ;; the cameras there are taken to be, by where each faces. Opening one gives
  ;; what MOI_CAMERA_ANSWER says, pending where it says nothing: the user has
  ;; not answered yet. The steps &camera=ready, &camera=denied and
  ;; &camera=disconnected are what becomes of the stream after that, and
  ;; &camera=frame is a picture come from it, 48 by 64 and all of one green,
  ;; as his own test's is once it is turned upright. What the app asks is
  ;; noted, a line each (host.sls), and the port's runtime does the same.
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (define-record-type device (fields id name position))
  (define (words s)
    (let loop ([cs (string->list s)] [word '()] [acc '()])
      (define (flush) (if (null? word) acc (cons (list->string (reverse word)) acc)))
      (cond [(null? cs) (reverse (flush))]
            [(char=? (car cs) #\,) (loop (cdr cs) '() (flush))]
            [else (loop (cdr cs) (cons (car cs) word) acc)])))
  (define (devices)
    (let ([told (getenv "MOI_CAMERA")])
      (if (or (not told) (string=? told "")) '()
          (let each ([names (words told)] [id 1])
            (if (null? names) '()
                (cons (make-device id (format "Camera ~a" id)
                        (cond [(string=? (car names) "front") 'front] [(string=? (car names) "back") 'back] [else 'unknown]))
                      (each (cdr names) (+ id 1))))))))
  (define active #f)     ; the id of the camera that is open
  (define state 'closed)
  (define frame? #f)     ; whether a picture has come from it
  (define (close!)
    (said! "camera-close")
    (set! active #f) (set! frame? #f) (set! state 'closed))
  (define (status)
    (when active
      (let ([now (camera-stream)])
        (unless (memq now '(pending ready)) (set! active #f) (set! frame? #f))
        (set! state now)))
    state)
  (define open!
    (case-lambda
      [(device) (open! device 640 480)]
      [(device w h)
       (unless (and (fixnum? w) (fixnum? h) (<= 1 w 4096) (<= 1 h 4096))
         (error 'open! "invalid preview dimensions" w h))
       (let ([result
              (cond [active 'busy]
                    [else
                     (let* ([told (getenv "MOI_CAMERA_ANSWER")]
                            [answer (if (and told (not (string=? told ""))) (string->symbol told) 'pending)])
                       (camera-opened! answer)
                       (if (memq answer '(pending ready)) (set! active (device-id device)) (begin (set! active #f) (set! frame? #f)))
                       (set! state answer)
                       answer)])])
         (said! (format "camera-open ~a ~a ~a ~a" (device-id device) w h result))
         result)]))
  (define (update!)
    (and (eq? (status) 'ready) (camera-frame!) (begin (set! frame? #t) #t)))
  (define (width) (if frame? 48 0))
  (define (height) (if frame? 64 0))
  ;; from a painter: where the picture is put, noted and not drawn
  (define (preview box)
    (and frame?
         (begin
           (when (noting)
             (noted! (format "camera-preview ~a ~a ~a ~a" (num (l:x box)) (num (l:y box)) (num (l:width box)) (num (l:height box)))))
           #t)))
  ;; the picture as a PNG: these bytes, which the port's runtime has too
  (define picture '#vu8(137 80 78 71 13 10 26 10 0 0 0 13 73 72 68 82 0 0 0 48 0 0 0 64 8 6 0 0 0 92 32 244 70 0 0 0 80 73 68 65 84 120 218 237 207 65 17 0 0 4 0 48 145 228 145 83 63 34 120 187 219 99 1 22 217 53 159 133 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 128 192 101 1 55 123 221 135 244 90 192 247 0 0 0 0 73 69 78 68 174 66 96 130))
  (define (png)
    (unless frame? (error 'png "no frame or PNG encoding failed"))
    (bytevector-copy picture))
  (define (save! root name)
    (said! (format "camera-save ~a" name))
    (fs:write-bytes! root name (png))))
