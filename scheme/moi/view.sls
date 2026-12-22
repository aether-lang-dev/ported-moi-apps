(library (moi view)
  (export run run-sized run-viewport system-bars! autofocus on-submit on-back on-wheel
          scroll-view lazy-column estimated-height content-padding scroll-indicators scroll-to scroll-by scroll-position scroll-limit
          scroll-to! scroll-by! node-visible-bounds
          with for define-component memo
          semantic-group accessible-description decorative live-region node-group node-description node-live?
          switch radio slider slider-preview progress-bar choice node-range slider-track accessible-name node-accessible-name
          row column stack inset size label button text-button node-text-button? checkbox field canvas spacer
          field-content field-text-bounds focus-within?
          text-area input-mode validation-error direction selection selected-text
          node-input-mode node-error node-multiline? node-direction
          disabled inert selected paint gestures focus-visible? default-paint clip-children
          at paint-local interaction root-animation presence slide-in slide-out
          transition enter-from slide shared offset animate animated animation-time marquee advance! animating? reduced-motion? set-reduced-motion!
          reduce-motion? transparency?
          themed type-style surface node-theme node-type node-finish
          keyed typography corner-radius checkmark icon-button
          node-font-size node-font-weight node-text-color node-radius node-icon
          make-tree reconcile! nodes semantics focused hovered pressed composition cursor input!
          node-id node-key node-role node-name node-value node-bounds
          node-enabled? node-selected? node-painter native-view native-dock native-views?)
  (import (chezscheme) (only (moi private control-metrics) measure-width)
          (only (moi private element) root-viewport)
          (prefix (moi private insets) edge:) (moi view tree) (only (moi private preferences) glass-allowed?) (only (moi private instrument) with-paint-node) (only (moi private loop) run-ui)
          (prefix (moi private session) session:) (prefix (moi private trace) trace:)
          (prefix (moi private reactive) r:)
          (prefix (moi private embedded) embedded:)
          (only (moi private editor) reject-pending! preedit upstream?)
          (prefix (moi private field) f:) (prefix (moi clipboard) clip:)
          (only (moi private native) clear pointer-x pointer-y)
          (prefix (moi layout) l:) (prefix (moi canvas) c:) (prefix (moi theme) t:))

  (define-syntax paint-local
    (syntax-rules ()
      [(_ (tree node width height) element body0 body ...)
       (paint
         (lambda (tree node)
           (let ([box (node-bounds node)])
             (c:translate (l:x box) (l:y box)
               (lambda ()
                 (let ([width (l:width box)] [height (l:height box)])
                   body0 body ...)))))
         element)]))

  (define inset-revision (foreign-procedure "moi_inset_revision" () unsigned-32))
  (define frame-interval (foreign-procedure "moi_ui_interval" () double))
  (define bars (foreign-procedure "moi_ui_bars" (int) void))
  (define (system-bars! dark-status? dark-navigation?)
    (unless (and (boolean? dark-status?) (boolean? dark-navigation?))
      (error 'system-bars! "expected two boolean icon settings"))
    (bars (+ (if dark-status? 1 0) (if dark-navigation? 2 0))))
  (define system-reduced (foreign-procedure "moi_ui_reduced" () int))
  (define reduce-motion? (make-parameter #f
    (lambda (flag)
      (unless (boolean? flag) (error 'reduce-motion? "expected a boolean" flag))
      flag)))
  (define transparency? (make-parameter #t
    (lambda (flag)
      (unless (boolean? flag) (error 'transparency? "expected a boolean" flag))
      flag)))
  (define handle-back! (foreign-procedure "moi_ui_back" (int) void))
  (define enable! (foreign-procedure "moi_ui_enable" () void))
  (define kind (foreign-procedure "moi_ui_kind" () string))
  (define input-text (foreign-procedure "moi_ui_text" () string))
  (define edit-start (foreign-procedure "moi_ui_edit_start" () int))
  (define edit-length (foreign-procedure "moi_ui_edit_length" () int))
  (define clear-composition! (foreign-procedure "moi_ui_clear_composition" () void))
  (define px (foreign-procedure "moi_ui_x" () double))
  (define py (foreign-procedure "moi_ui_y" () double))
  (define wheel-x (foreign-procedure "moi_ui_wheel_x" () double))
  (define wheel-y (foreign-procedure "moi_ui_wheel_y" () double))
  (define input-seconds (foreign-procedure "moi_ui_input_seconds" () double))
  (define latest-drag! (foreign-procedure "moi_ui_latest_drag" () void))
  (define keyboard (foreign-procedure "moi_ui_keyboard" (double double double double double int int) void))
  (define shifted (foreign-procedure "moi_ui_shift" () int))
  (define target-id (foreign-procedure "moi_ui_target" () int))
  (define progress-value (foreign-procedure "moi_ui_progress" () double))
  (define (number-label value)
    (if (integer? value) (number->string (exact value)) (number->string (inexact value))))
  (define item! (foreign-procedure "moi_ui_item"
                  (int int int string string double double double double double double double
                       int string string int int double) void))
  (define publish! (foreign-procedure "moi_ui_publish" () void))
  (define (snapshot tree focus)
    (map (lambda (entry)
           (let* ([n (car entry)] [b (node-visible-bounds n)] [value (node-value n)]
                  [range (node-range n)]
                  [sel (and (eq? n focus) (eq? (node-role n) 'field)
                            (not (eq? (node-input-mode n) 'password)) (selection tree))]
                  [role (case (node-role n)
                          [(label) 0] [(button) 1] [(checkbox) 2] [(field) 3]
                          [(switch) 5] [(radio) 6] [(slider) 7] [(progress) 8]
                          [(choice) 9] [else (if (node-group n) 10 4)])]
                  [scroll? (= role 4)])
             (list (node-id n) role
                   (+ (if (node-enabled? n) 1 0) (if (eq? n focus) 2 0)
                      (if (node-selected? n) 4 0) (if (eq? value #t) 8 0)
                      (if (and (= role 4) (> (scroll-position n) 0)) 16 0)
                      (if (and (= role 4) (< (scroll-position n) (scroll-limit n))) 32 0)
                      (if (and (= role 7) (> value (car range))) 16 0)
                      (if (and (= role 7) (< value (cadr range))) 32 0)
                      (if (eq? (node-input-mode n) 'password) 64 0)
                      (if (node-multiline? n) 128 0) (if (node-error n) 256 0)
                      (if (node-live? n) 512 0) (if (and scroll? (horizontal? n)) 1024 0))
                   (let ([name (node-accessible-name n)])
                     (if (and scroll? (string=? name "")) "Scroll" name))
                   (cond [(string? value) value] [range (number-label value)] [else ""])
                   (inexact (l:x b)) (inexact (l:y b))
                   (inexact (l:width b)) (inexact (l:height b))
                   (if range (inexact (car range)) 0.0)
                   (cond [range (inexact (cadr range))] [scroll? (inexact (scroll-limit n))] [else 0.0])
                   (cond [range (inexact value)] [scroll? (inexact (scroll-position n))] [else 0.0])
                   (cdr entry) (or (node-description n) "") (or (node-error n) "")
                   (if sel (car sel) -1) (if sel (cdr sel) -1)
                   (cond [range (inexact (caddr range))]
                         [scroll? (inexact ((if (horizontal? n) l:width l:height) (node-bounds n)))]
                         [else 0.0]))))
         (semantic-items tree)))
  (define (read-event tracking?)
    (let ([tag (string->symbol (kind))])
      (case tag
        [(up-arrow down-arrow left right home end document-start document-end)
         (let ([key (case tag [(up-arrow) 'up] [(down-arrow) 'down] [else tag])])
           (if (positive? (shifted)) (list 'key key 'shift) (list 'key key)))]
        [(down touch-down move up)
         ;; Dispatch may trail the finger by several presented frames.
         (when (and tracking? (eq? tag 'move)) (latest-drag!))
         (list tag (px) (py) (input-seconds))]
        [(set-progress scroll-percent) (list tag (target-id) (progress-value))]
        [(set-text) (list tag (target-id) (input-text))]
        [(set-selection) (list tag (target-id) (edit-start) (+ (edit-start) (edit-length)) (input-text))]
        [(focus activate page-backward page-forward) (list tag (target-id))]
        [(hover) (list tag (px) (py))]
        [(wheel) (list tag (wheel-y) (wheel-x) (px) (py))]
        [(text) (list tag (input-text))]
        [(compose) (list tag (input-text) (edit-start) (edit-length))]
        [(cancel blur) (list tag)]
        [else (list 'key tag)])))

  (define (host-width text size font weight)
    (l:width (c:measure-text size text font weight)))
  (define (text-size n) (node-font-size n))
  (define (measure n text) (c:measure-text (text-size n) text (t:font (node-theme n)) (node-font-weight n)))
  (define (line n box left color text)
    (let ([metrics (measure n text)])
      (c:label (or left (+ (l:x box) (/ (- (l:width box) (l:width metrics)) 2)))
               (+ (l:y box) (/ (- (l:height box) (l:height metrics)) 2))
               (text-size n) color text (t:font (node-theme n)) (node-font-weight n))))

  ;; Keep single-line labels inside the face, including the round ends
  ;; of pills. Reuse the first measurement when the full string fits.
  (define (fitted-line text size font weight box center-y align color amount)
    (define width (l:width box))
    (define (metrics s) (c:measure-text size s font weight))
    (let* ([full (and (<= (string-length text) 8192) (metrics text))]
           [fits? (and full (<= (l:width full) width))]
           [shown
            (cond [fits? text]
                  ;; Preserve the stepper count even when the name is long.
                  [amount
                   (let* ([number (number->string amount)] [tail (string-append "  " number)]
                          [room (- width (l:width (metrics tail)))]
                          [name (substring text 0 (- (string-length text) (string-length tail)))]
                          [prefix (c:fit-text name size font room weight)])
                     (if (string=? prefix "")
                         (c:fit-text number size font width weight)
                         (string-append prefix tail)))]
                  [else (c:fit-text text size font width weight)])])
      (unless (string=? shown "")
        (let* ([m (if fits? full (metrics shown))] [extra (- width (l:width m))]
               [dx (case align [(left) 0] [(right) extra] [else (/ extra 2)])])
          (c:label (+ (l:x box) dx) (- center-y (/ (l:height m) 2))
                   size color shown font weight)))))
  (define (centered n b color)
    (define inset
      (if (eq? (node-role n) 'button)
          (+ (t:space (node-theme n) 'ring) (min 8 (/ (node-radius n) 2)))
          0))
    (fitted-line (node-name n) (text-size n) (t:font (node-theme n)) (node-font-weight n)
                 (if (zero? inset) b (l:inset b inset 0 inset 0))
                 (+ (l:y b) (/ (l:height b) 2)) 'center color
                 (and (eq? (node-role n) 'label) (node-value n))))

  (define (sync-keyboard tree)
    (let ([n (focused tree)])
      (if (and n (eq? 'field (node-role n)))
          (let-values ([(b caret) (f:keyboard-area tree n)])
            (keyboard (inexact (l:x b)) (inexact (l:y b))
                      (inexact (l:width b)) (inexact (l:height b)) (inexact caret)
                      (case (node-input-mode n)
                        [(password) 1] [(number) 2] [(email) 3]
                        [else (if (node-multiline? n) 4 0)]) (node-id n)))
          (keyboard 0.0 0.0 0.0 0.0 0.0 0 0))))

  (define (glass-alpha n)
    (if (eq? (node-finish n) 'glass)
        (t:glass-opacity (node-theme n) (c:accelerated?) (and (transparency?) (glass-allowed?))) 1))

  (define (paint-surface n)
    (let* ([theme (node-theme n)] [b (node-bounds n)] [r (node-radius n)]
           [alpha (glass-alpha n)])
      (when (< alpha 1)
        (c:backdrop-blur b r 7)
        (c:opacity .4 (lambda () (c:rounded-rect b r (t:color theme 'outline)))))
      (c:opacity alpha (lambda ()
        (let ([edge (if (< alpha 1) 1 0)])
          (c:rounded-rect (l:inset b edge) (max 0 (- r edge)) (t:color theme 'surface)))))))

  (define (paint-check n b)
    (define theme (node-theme n))
    (define side (max 18 (+ 3 (text-size n))))
    (define x (+ (l:x b) (if (node-icon n) (/ (- (l:width b) side) 2) (t:space theme 'lg))))
    (define y (+ (l:y b) (/ (- (l:height b) side) 2)))
    (define mark (l:bounds x y side side))
    (define r (t:radius theme 'mark))
    (c:rounded-rect mark r (t:color theme (if (node-value n) 'accent 'outline)))
    (if (node-value n)
        ;; Use a vector tick so a custom font may omit the checkmark glyph.
        (c:translate x y (lambda ()
          (c:scale side side (lambda ()
            (c:fill-path '((.17 .50) (.27 .40) (.43 .56) (.73 .24) (.83 .34) (.43 .77))
                         (t:color theme 'on-accent))))))
        (c:rounded-rect (l:inset mark 2) (max 0 (- r 2)) (t:color theme 'control)))
    (unless (node-icon n)
      (line n b (+ x side (t:space theme 'sm)) (t:color theme 'text) (node-name n))))

  (define (paint-icon icon b tint)
    (let* ([side (min 24 (* .54 (min (l:width b) (l:height b))))]
           [x (+ (l:x b) (/ (- (l:width b) side) 2))]
           [y (+ (l:y b) (/ (- (l:height b) side) 2))])
      (if (string? icon)
          (c:svg icon (l:bounds x y side side) tint)
          (c:translate x y (lambda ()
            (c:scale side side (lambda ()
              (case icon
                [(star)
                 (c:fill-path '((.5 0) (.65 .32) (1 .38) (.75 .63) (.81 .98)
                                (.5 .81) (.19 .98) (.25 .63) (0 .38) (.35 .32)) tint)]
                [(plus)
                 (c:rectangle (l:bounds 0 .44 1 .12) tint)
                 (c:rectangle (l:bounds .44 0 .12 1) tint)]
                [(close)
                 (c:fill-path '((.09 .18) (.18 .09) (.91 .82) (.82 .91)) tint)
                 (c:fill-path '((.09 .82) (.82 .09) (.91 .18) (.18 .91)) tint)]))))))))

  (define (paint-toggle n b)
    (define theme (node-theme n))
    (define (color k) (t:color theme k))
    (define rtl? (eq? (node-direction n) 'rtl))
    (let* ([switch? (eq? (node-role n) 'switch)]
           [w (if switch? 42 21)] [h (if switch? 24 21)]
           [x (+ (l:x b) (if rtl? (- (l:width b) 16 w) 16))]
           [y (+ (l:y b) (/ (- (l:height b) h) 2))]
           [box (l:bounds x y w h)] [on? (node-value n)])
      (c:rounded-rect box (/ h 2) (color (if on? 'accent 'outline)))
      (if switch?
          (let* ([v (animated n 'toggle)] [p (if rtl? (- 1 v) v)])
            (c:rounded-rect (l:bounds (+ x 3 (* p (- w h))) (+ y 3) 18 18)
                            9 (color (if on? 'on-accent 'surface))))
          (begin
            (c:rounded-rect (l:inset box 2) (/ h 2) (color 'control))
            (when on? (c:rounded-rect (l:inset box 5) (/ h 2) (color 'accent)))))
      (let ([label (l:bounds (+ (l:x b) (if rtl? 16 (+ w 26))) (l:y b)
                             (max 0 (- (l:width b) w 42)) (l:height b))])
        (c:clip label (lambda () (line n label (l:x label) (color 'text) (node-name n)))))))

  (define (paint-range n b)
    (define (color k) (t:color (node-theme n) k))
    (let* ([range (node-range n)] [value (node-value n)]
           [progress? (eq? (node-role n) 'progress)]
           [text (if progress? (format "~a%" (exact (round (* value 100)))) (number-label value))]
           [track (slider-track n)] [x (l:x track)] [width (l:width track)] [y (l:y track)]
           [p (/ (- value (car range)) (- (cadr range) (car range)))]
           [rtl? (eq? (node-direction n) 'rtl)] [fill (* width p)]
           [point (+ x (if rtl? (- width fill) fill))]
           [top (l:bounds x (l:y b) width (* (l:height b) .5))]
           [right (- (+ x width) (l:width (measure n text)))])
      (c:clip (l:bounds x (l:y b) (max 0 (- right x 6)) (l:height top))
        (lambda () (line n top x (color 'text) (node-name n))))
      (line n top right (color 'muted) text)
      (c:rounded-rect track 2 (color 'outline))
      (when (> fill 0) (c:rounded-rect (l:bounds (if rtl? point x) y fill 4) 2 (color 'accent)))
      (unless progress?
        (c:rounded-rect (l:bounds (- point 9) (- y 7) 18 18) 9 (color 'accent))
        (c:rounded-rect (l:bounds (- point 4) (- y 2) 8 8) 4 (color 'on-accent)))))

  (define (paint-choice n b)
    (define (color k) (t:color (node-theme n) k))
    (let* ([rtl? (eq? (node-direction n) 'rtl)]
           [x (+ (l:x b) (if rtl? 25 (- (l:width b) 25)))]
           [y (+ (l:y b) (/ (l:height b) 2))]
           [value (node-value n)]
           [text (if (string=? value "") (node-name n)
                     (string-append (node-name n) "   " value))])
      (fitted-line text (text-size n) (t:font (node-theme n)) (node-font-weight n)
                   (if rtl? (l:inset b 44 0 16 0) (l:inset b 16 0 44 0))
                   y (if rtl? 'right 'left) (color 'text) #f)
      (c:translate x y (lambda ()
        (c:rotate (if (node-selected? n) 3.141592653589793 0)
          (lambda () (c:fill-path '((-6 -3) (6 -3) (0 4)) (color 'accent))))))))

  (define (paint-tile n b tint)
    (define theme (node-theme n))
    (define detail (node-value n))
    (define inner (l:inset b (t:space theme 'lg) 0 (t:space theme 'lg) 0))
    (define (draw text size weight color y)
      (fitted-line text size (t:font theme) weight inner y
                   (if (eq? (node-direction n) 'rtl) 'right 'left) color #f))
    (let ([y (+ (l:y b) (/ (l:height b) 2))]
          [small (t:type-size theme 'caption)] [large (node-font-size n)])
      (c:clip inner
        (lambda ()
          (draw (node-name n) large (node-font-weight n) tint (if detail (- y (* .7 small)) y))
          (when detail
            (draw detail small 'normal (if (node-selected? n) tint (t:color theme 'muted))
                  (+ y (* .7 large))))))))

  (define (default-paint tree n)
    (define theme (node-theme n))
    (define (color key) (t:color theme key))
    (let* ([b (node-bounds n)] [name (node-name n)] [role (node-role n)]
           [focus? (if (eq? role 'field) (focus-within? tree n)
                       (and (focus-visible? tree) (eq? (focused tree) n)))]
           [active? (eq? (pressed tree) n)]
           [over? (eq? (hovered tree) n)]
           [primary? (and (eq? role 'button) (node-selected? n))])
      (case role
        [(surface) (paint-surface n)]
        [(divider) (c:rounded-rect b 0 (color 'outline))]
        [(skeleton) (c:rounded-rect b (t:radius theme 'mark) (color 'control))]
        [(backdrop)
         (if (node-value n)
             (c:opacity (* .42 (backdrop-level n)) (lambda () (c:rectangle b #x080d18)))
             (c:rectangle b (color 'background)))]
        [(label) (centered n b (node-text-color n))]
        [(progress) (paint-range n b)]
        [(button checkbox field switch radio slider choice)
         (let* ([ring (t:space theme 'ring)] [r (node-radius n)]
                [face (l:inset b ring)] [plain? (or (node-text-button? n) (node-icon n))]
                [border (if (or plain? primary?) 0 1)]
                [fill (if primary?
                          (cond [active? 'accent-pressed] [over? 'accent-hover] [else 'accent])
                          (cond [active? 'pressed] [over? 'hover] [else 'control]))])
           (when focus? (c:rounded-rect b (+ r ring) (color 'focus)))
           (when (and (not plain?) (not primary?) (node-enabled? n))
             (c:rounded-rect face r (color (if (node-error n) 'danger 'outline))))
           (when (or (not plain?) primary? focus? active? over?)
             (c:rounded-rect (l:inset face border) (max 0 (- r border)) (color fill))))
         (case role
           [(button)
            (let ([tint (color (if primary? 'on-accent 'text))])
              (cond [(node-icon n) (paint-icon (node-icon n) b tint)]
                    [(node-tile? n) (paint-tile n b tint)]
                    [else (centered n b tint)]))]
           [(checkbox) (paint-check n b)]
           [(switch radio) (paint-toggle n b)]
           [(slider) (paint-range n b)]
           [(choice) (paint-choice n b)]
           [(field) (f:paint-field tree n)])])))

  (define (draw-tooltip active)
    (let* ([n (car active)] [hint (cdr active)] [anchor (node-visible-bounds n)]
           [safe (l:inset (c:safe-area) 4)] [theme (node-theme n)]
           [size (t:type-size theme 'caption)] [font (t:font theme)]
           [text (c:measure-text size hint font)]
           [w (min (l:width safe) (+ 24 (l:width text)))]
           [h (min (l:height safe) (+ 16 (l:height text)))]
           [x (max (l:x safe) (min (+ (l:x anchor) (/ (- (l:width anchor) w) 2))
                                   (- (+ (l:x safe) (l:width safe)) w)))]
           [above (- (l:y anchor) 6 h)]
           [y (if (>= above (l:y safe)) above
                  (min (+ (l:y anchor) (l:height anchor) 6)
                       (- (+ (l:y safe) (l:height safe)) h)))]
           [box (l:bounds x y w h)])
      (c:rounded-rect box 8 (t:color theme 'text))
      (c:clip (l:inset box 8)
        (lambda () (c:label (+ x 12) (+ y 8) size (t:color theme 'surface) hint font)))))

  (define begin-dialog (foreign-procedure "moi_dialog_begin" (double) int))
  (define end-dialog (foreign-procedure "moi_dialog_end" () int))
  (define (fade-dialog level render)
    (unless (zero? level)
      (let ([mode #f])
        (dynamic-wind
          (lambda ()
            (set! mode (begin-dialog (inexact level)))
            (when (zero? mode) (error 'dialog "could not restore render target")))
          (lambda () (if (= mode 2) (render) (c:opacity level render)))
          (lambda ()
            (when (and (= mode 2) (zero? (end-dialog)))
              (error 'dialog "could not composite popup")))))))

  (define (draw tree screen)
    (define items (nodes tree))
    (define background (t:color (node-theme (car items)) 'background))
    (define indicators
      (make-indicator-painter tree
        (lambda (n box alpha)
          (c:opacity alpha
            (lambda ()
              (c:rounded-rect box (/ (min (l:width box) (l:height box)) 2)
                              (t:color (node-theme n) 'outline)))))))
    (define (paint n)
      (indicators n)
      ;; Containers still participate in the indicator pass above, but
      ;; without a painter they need no translated or clipped rectangle.
      (let* ([painter (node-painter n)]
             [box (and (or painter (memq (node-role n) '(label button field checkbox switch radio slider progress choice surface backdrop skeleton divider)))
                       (node-visible-bounds n))])
        (when (and box (positive? (l:width box)) (positive? (l:height box))
                   (< (l:x box) (l:width screen)) (< (l:y box) (l:height screen))
                   (> (+ (l:x box) (l:width box)) 0) (> (+ (l:y box) (l:height box)) 0)
                   (not (hidden-source? tree n)))
          (c:clip box (lambda ()
            (define (render) (with-paint-node n ((or painter default-paint) tree n)))
            (if (or (node-enabled? n) (eq? (node-role n) 'surface))
                (render) (c:opacity .5 render)))))))
    (define (fading? n)
      (and (eq? (node-role n) 'stack) (eq? (node-finish n) 'dialog)
           (< (backdrop-level n) 1)))
    ;; Nodes are in preorder. Only a transitioning popup needs a group.
    ;; Keep later siblings outside it, including their scroll indicators.
    (define (after-panel xs)
      (let last ([n (car xs)])
        (if (null? (node-children n)) (cdr (memq n xs))
            (last (car (last-pair (node-children n)))))))
    (define (render xs stop)
      (unless (eq? xs stop)
        (let ([n (car xs)])
          (paint n)
          (if (fading? n)
              (let ([after (after-panel xs)])
                (fade-dialog (backdrop-level n)
                  (lambda () (render (cdr xs) after) (indicators n)))
                (render after stop))
              (render (cdr xs) stop)))))
    ;; Never split a popup between backdrop capture and foreground paint.
    (define front
      (and (transparency?) (string=? (c:backend) "gpu")
           (let find ([xs items] [panel #f])
             (and (pair? xs)
                  (let ([n (car xs)])
                    (if (and (eq? (node-role n) 'surface) (not (node-painter n))
                             (< (glass-alpha n) 1) (not (hidden-source? tree n))
                             (let ([b (node-visible-bounds n)])
                               (and (positive? (l:width b)) (positive? (l:height b)))))
                        (or panel xs)
                        (find (cdr xs) (or panel (and (fading? n) xs)))))))))
    (if front
        (begin (c:backdrop background (lambda () (render items front)))
               (render front '()))
        (begin (clear background) (render items '())))
    (indicators #f)
    (cond [(active-tooltip tree) => draw-tooltip]))

  (define (native-views?) (foreign-entry? "moi_view_scene"))
  (define (mount initial update view on-error mode)
    (define tree (make-tree))
    (define platform
      (and (native-views?)
           (embedded:make-host (foreign-procedure "moi_view_scene" (u8* int) int))))
    (define current #f)
    (define view-cell #f)
    (define revision -1)
    (define area #f)
    (define previous #f)
    (define published-nodes #f)
    (define published-revision -1)
    (define published-focus #f)
    (define published-selection #f)
    (define page-back 0)
    (define published-back 0)
    (define last-frame #f)
    (define paint-frame (make-frame-painter))
    (define menu-owner #f)
    (define menu-press #f)
    (define touch-start #f)
    (define (field-id)
      (let ([n (focused tree)])
        (and n (eq? (node-role n) 'field) (node-id n))))
    (define (close-menu!)
      (set! menu-owner #f)
      (set! menu-press #f)
      (set! touch-start #f))
    (define (display-view model wall)
      (define now (session:motion-time wall))
      (set-reduced-motion! tree (or (reduce-motion?) (not (zero? (system-reduced)))))
      ;; Advance the previous targets first. A new transition must never
      ;; inherit the time spent idle before its initiating event.
      (when last-frame (advance! tree (- now last-frame)))
      (set! last-frame now)
      (edge:refresh! (inset-revision) (c:display-scale))
      (let* ([safe (c:safe-area)] [screen (c:viewport)]
             [dimensions (list (l:x safe) (l:y safe) (l:width safe) (l:height safe)
                               (l:width screen) (l:height screen))]
             [resized? (not (equal? area dimensions))]
             [reload? (session:refreshed?)]
             [changed? (or reload? (not view-cell) (not (eq? model current)))])
        (when reload? (forget-components! tree))
        (when (or changed? (and mode resized?))
          (set! view-cell
            (r:computed
              (trace:built 'view
                (lambda ()
                  (case mode
                    [(viewport) (view model screen safe)]
                    [(safe) (view model safe)]
                    [else (view model)])))
              'view))
          (set! current model))
        (cond [(or changed? resized? (not (= revision (r:epoch))))
          (let ([description (trace:measure 'view (r:peek view-cell))])
            (trace:measure 'layout
              (if (eq? mode 'viewport)
                  (reconcile! tree description screen)
                  (reconcile! tree (root-viewport description screen) safe))))
          (set! revision (r:epoch))
          (session:observe! tree view-cell)
          (set! area dimensions)]
          ;; A reducer can veto an edit by returning the identical model.
          ;; Settle it before keyboard sync and paint even on a cached frame.
          [else (reject-pending! (tree-editor tree))])
        ;; A focus group, composition or selection menu can claim Back
        ;; without rebuilding the tree. Retiring layers consume it silently.
        (session:sync-capture! close-menu!)
        (when (and menu-owner (not (eqv? menu-owner (field-id)))) (close-menu!))
        ;; Finding the focused group walks the tree. Do not repeat that
        ;; search for every animation frame or text selection change.
        (unless (and (eq? published-nodes (nodes tree)) (eq? published-focus (focused tree)))
          (set! page-back (cond [(modal-closing? tree) 2] [(back-message tree) 1] [else 0])))
        (let ([state (if (or (session:capture?) (preedit (tree-editor tree)) menu-owner) 1 page-back)])
          (unless (= published-back state)
            (handle-back! state)
            (set! published-back state)))
        (trace:measure 'semantics
          ;; Reconciliation replaces the node list. In between, only
          ;; scrolling, animated bounds, focus, selection and scale affect semantics.
          (let* ([scale (c:display-scale)] [focus (focused tree)]
                 [sel (and focus (eq? (node-role focus) 'field) (selection tree))])
            (unless (and (eq? published-nodes (nodes tree))
                         (= published-revision (tree-revision tree))
                         (eq? published-focus focus) (equal? sel published-selection) (= scale (car previous)))
              (let ([next (cons scale (snapshot tree focus))])
                (when platform (embedded:sync! platform tree scale))
                (unless (equal? previous next)
                  (for-each (lambda (entry) (apply item! entry)) (cdr next))
                  (publish!)
                  (set! previous next)))
              (set! published-nodes (nodes tree))
              (set! published-revision (tree-revision tree))
              (set! published-focus focus)
              (set! published-selection sel)))
          (sync-keyboard tree))
        (let ([continuous?
                (trace:measure 'draw
                  (session:paint! paint-frame now (reduced-motion? tree) draw tree screen))])
          (when menu-owner (f:paint-menu tree menu-press))
          (and (or continuous? (animating? tree)) (frame-interval)))))
    (define (interaction)
      (list menu-owner menu-press (tree-revision tree) (focused tree) (focus-visible? tree) (hovered tree) (pressed tree)
            (cursor tree) (selection tree) (composition tree)
            (preedit (tree-editor tree)) (upstream? (tree-editor tree))))
    (define (dispatch event)
      (let ([n (focused tree)])
        (if (and (eq? (car event) 'key) n (eq? (node-role n) 'field))
            (case (cadr event)
              [(copy cut)
               (let ([value (selected-text tree)])
                 (and value (clip:write-text! value) (eq? (cadr event) 'cut) (input! tree event)))]
              [(paste) (input! tree (list 'paste (clip:read-text)))]
              [else (input! tree event)])
            (input! tree event))))
    (define (pointer-action event)
      (define (hit-action)
        (and menu-owner (eqv? menu-owner (field-id))
             (f:action tree (cadr event) (caddr event))))
      (case (car event)
        [(down touch-down)
         (cond [(hit-action) => (lambda (item) (set! menu-press item) #f)]
               [else
                (close-menu!)
                (let ([result (dispatch event)])
                  (when (field-id) (set! touch-start (cadddr event)))
                  result)])]
        [(up)
         (cond
           [menu-press
            (let ([key (and (eq? (hit-action) menu-press) menu-press)] [owner menu-owner])
              (close-menu!)
              (when (eq? key 'select-all) (set! menu-owner owner))
              (and key (dispatch (list 'key key))))]
           [else
            (let* ([result (dispatch event)] [r (selection tree)])
              (when (and touch-start (field-id) (or (>= (- (cadddr event) touch-start) .5) (< (car r) (cdr r))))
                (set! menu-owner (field-id)))
              (set! touch-start #f)
              result)])]
        [(move hover) (and (not menu-press) (dispatch event))]
        [else
         (cond [(and menu-owner (equal? event '(key escape)))
                (if (preedit (tree-editor tree)) (dispatch event) (begin (close-menu!) #f))]
               [else (close-menu!) (dispatch event)])]))
    (define (route code now)
      (cond
        [(= code 10)
         (values #f (and platform (embedded:receive platform ((foreign-procedure "moi_view_event" () utf-8)))))]
        [(and (= code 6) (session:capture?))
         (session:pick-event! (read-event #f)) (values #t #f)]
        [else (route-input code now)]))
    (define (route-input code now)
      (let* ([before (interaction)] [composing? (preedit (tree-editor tree))]
             [message
              (parameterize ([field-hit f:hit] [field-move f:move])
               (case code
                [(2) ; synthetic taps used by --smoke
                 (input! tree (list 'down (pointer-x) (pointer-y) now))
                 (input! tree (list 'up (pointer-x) (pointer-y) now))]
                [(3) (close-menu!) (input! tree '(cancel))]
                [else
                 (let ([event (read-event (tracking-position? tree))])
                   ;; Exclude idle time from the first animated wheel step.
                   (when (and (eq? (car event) 'wheel) (not (animating? tree)))
                     (set! last-frame (session:motion-time now)))
                   (let ([result (pointer-action event)])
                     (when (and composing? (not (preedit (tree-editor tree)))
                                (not (memq (car event) '(compose text))))
                       (clear-composition!))
                     result))]))])
        (values (or (= code 2) message (not (equal? before (interaction)))) message)))
    (c:responsive!)
    (enable!)
    ;; run-ui installs a startup thunk. Scope host measurements to its
    ;; callbacks, including input that causes immediate re-layout.
    (run-ui initial update
      (lambda (model wall)
        (parameterize ([measure-width host-width]) (display-view model wall)))
      on-error
      (lambda (code now)
        (parameterize ([measure-width host-width]) (route code now)))))

  (define (start initial update view on-error mode)
    (session:attach mount initial update view on-error mode))
  (define run
    (case-lambda
      [(initial update view) (start initial update view #f #f)]
      [(initial update view on-error) (start initial update view on-error #f)]))
  (define run-sized
    (case-lambda
      [(initial update view) (start initial update view #f 'safe)]
      [(initial update view on-error) (start initial update view on-error 'safe)]))
  (define run-viewport
    (case-lambda
      [(initial update view) (start initial update view #f 'viewport)]
      [(initial update view on-error) (start initial update view on-error 'viewport)])))
