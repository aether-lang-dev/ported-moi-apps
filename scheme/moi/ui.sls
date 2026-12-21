(library (moi ui)
  (export card inset row column stack each component scroll-view lazy-column canvas
          text spacer checkbox button text-button icon-button field text-area
          switch radio slider progress-bar choice search-field dropdown
          date-picker time-picker dialog bottom-sheet drawer
          wrap segmented chip list-tile selectable-list autocomplete combobox
          popover menu section accordion number-field stepper divider
          badge avatar status form)
  (import (chezscheme) (moi private instrument) (prefix (moi private element) el:) (prefix (moi view tree) u:)
          (prefix (moi controls) controls:) (for (moi private ui-properties) expand))

  ;; Keep property names contextual. Only the values enter the user's
  ;; expression environment. No dictionary or property parser at run time.
  ;; Suggest a single unambiguous edit, only among this control's keys.
  (meta define (unsupported key allowed)
    (define name (symbol->string key))
    (define (near? other)
      (let* ([s (symbol->string other)] [n (string-length name)] [m (string-length s)])
        (define (same? i j) (string=? (substring name i n) (substring s j m)))
        (and (<= (abs (- m n)) 1)
             (let loop ([i 0])
               (cond [(= i (min n m)) #t]
                     [(char=? (string-ref name i) (string-ref s i)) (loop (+ i 1))]
                     [(> m n) (same? i (+ i 1))]
                     [(< m n) (same? (+ i 1) i)]
                     [else (or (same? (+ i 1) (+ i 1))
                               (and (< (+ i 1) n)
                                    (char=? (string-ref name i) (string-ref s (+ i 1)))
                                    (char=? (string-ref name (+ i 1)) (string-ref s i))
                                    (same? (+ i 2) (+ i 2))))])))))
    (let ([matches (filter near? allowed)])
      (if (= (length matches) 1)
          (format "unsupported property ~a. Did you mean ~a?" key (car matches))
          "unsupported property")))
  (meta define (properties who form items)
    (define required (ui-required who))
    (define optional (ui-optional who))
    (let loop ([items items] [seen '()])
      (if (null? items)
          (begin
            (for-each (lambda (key)
              (unless (assq key seen)
                (syntax-violation who (format "missing required property ~a" key) form))) required)
            seen)
          (syntax-case (car items) ()
            [(name value ...)
             (identifier? #'name)
             (let* ([key (syntax->datum #'name)] [args (syntax->list #'(value ...))]
                    [arity (ui-arities key)]
                    [conflict (ui-conflicts key)])
               (unless (or (memq key required) (memq key optional))
                 (syntax-violation who (unsupported key (append required optional)) form #'name))
               (when (assq key seen)
                 (syntax-violation who "duplicate property" form #'name))
               (for-each (lambda (other)
                 (when (assq other seen)
                   (syntax-violation who (format "~a conflicts with ~a" key other) form #'name))) conflict)
               (unless (memv (length args) arity)
                 (syntax-violation who
                   (case key
                     [(at) "expected (at x y width height)"]
                     [(size) "expected (size width height)"]
                     [(offset) "expected (offset x y)"]
                     [(scroll-to scroll-by) "expected (scroll-to offset revision) or (scroll-by delta revision)"]
                     [(content-padding) "expected (content-padding all) or (content-padding start top end bottom)"]
                     [else "expected (property value)"]) form (car items)))
               (loop (cdr items) (cons (cons key args) seen)))]
            [_ (syntax-violation who "expected (property value)" form (car items))]))))
  (meta define (args who form)
    (syntax-case form ()
      [(_ arg ...) (syntax->list #'(arg ...))]
      [_ (syntax-violation who "expected a view expression" form)]))
  (meta define (options? stx)
    (syntax-case stx ()
      [(tag . _) (eq? 'options (syntax->datum #'tag))]
      [_ #f]))
  (meta define (split who form items)
    (case (ui-shape who)
      [(single)
       (when (null? items) (syntax-violation who "missing view argument" form))
       (values (list (car items)) (cdr items))]
      [(group)
       (if (and (pair? items) (options? (car items)))
           (values (cdr items) (args who (car items)))
           (values items '()))]
      [else (values '() items)]))

  ;; Keep the common literals on the macro side. Slot counts are per
  ;; expansion, never process state. A standalone root has its own scope
  ;; so a forwarded root cannot take the first direct child's slot.
  (meta define (literal tag index)
    (let* ([text (symbol->string tag)]
           [name (if index (string-append text "#" (number->string index)) text)]
           [uid (string-append (if index "moi.ui.slot/v1/" "moi.ui.root/v1/") name)])
      (datum->syntax #'literal (list 'quote (gensym name uid)))))
  ;; Bounded expansion-only cache of quoted constants. A miss produces
  ;; the very same symbol, regardless of compilation order or process.
  (meta define defaults
    (map (lambda (tag) (cons tag (make-vector 256 #f)))
         '(card inset row column stack scroll-view lazy-column text checkbox icon-button field
           text-area button text-button switch radio slider progress-bar choice canvas
           search-field dropdown date-picker time-picker dialog bottom-sheet drawer spacer
           wrap segmented chip list-tile selectable-list autocomplete combobox
           popover menu section accordion number-field stepper divider
           badge avatar status form)))
  (meta define (automatic tag index)
    (let* ([entry (assq tag defaults)] [offset (if index (+ index 1) 0)])
      (if (and entry (< offset (vector-length (cdr entry))))
          (or (vector-ref (cdr entry) offset)
              (let ([expr (literal tag index)])
                (vector-set! (cdr entry) offset expr)
                expr))
          (literal tag index))))

  ;; Resolve the binding, so a renamed text is still a label and an
  ;; unrelated procedure named text is never rewritten. Slots are local
  ;; to one group and count only unkeyed occurrences of the same kind.
  (meta define (children constructor key gap align parts lookup build)
    (define counters (make-eq-hashtable 4))
    (define dynamic? #f)
    (define (allocate tag)
      (let ([index (hashtable-ref counters tag 0)])
        (hashtable-set! counters tag (+ index 1))
        (automatic tag index)))
    (define (child part)
      (syntax-case part (if)
        [(if test yes no)
         (let* ([a (child #'yes)] [b (child #'no)])
           #`(if test #,a #,b))]
        [(op . args)
         (identifier? #'op)
         (let ([tag (lookup #'op #'u:define-component)])
           (cond
             [(not tag) part]
             [(pair? tag)
              (preserve-form part #`(#,(cdr tag) #,(allocate (car tag)) . args))]
             [else (build tag part lookup allocate child)]))]
        [_ part]))
    ;; Use a specified order for counters. An each is a splice rather
    ;; than one static child and consumes no slot, even for an empty list.
    (define items
      (let loop ([xs parts] [out '()])
        (if (null? xs) (reverse out)
            (let* ([part (car xs)]
                   [splice? (syntax-case part (each) [(each . _) #t] [_ #f])])
              (when splice? (set! dynamic? #t))
              (loop (cdr xs) (cons (if splice? part (child part)) out))))))
    (if dynamic?
        (let ([lists (map (lambda (item)
                            (syntax-case item (each) [(each . _) item] [_ #`(list #,item)]))
                          items)])
          #`(apply #,constructor #,key #,gap #,align (append #,@lists)))
        #`(#,constructor #,key #,gap #,align #,@items)))

  (define-syntax each
    (lambda (form)
      (syntax-case form ()
        [(_ [item source] (prop id) child)
         (and (identifier? #'item) (eq? 'key (syntax->datum #'prop)))
         #'(map (lambda (item) (u:keyed id child)) source)]
        [_ (syntax-violation 'each "expected [item list] (key id) child" form)])))

  (define (curve v) (if (eq? 'spring v) 'bounce v))
  (meta define (motion-value v)
    (syntax-case v (quote)
      [(quote token) (eq? 'spring (syntax->datum #'token)) #''bounce]
      [_ #`(curve #,v)]))
  (meta define modifiers
    (list
      (cons 'type-style #'u:type-style)
      (cons 'corner-radius #'u:corner-radius)
      (cons 'selected #'u:selected)
      (cons 'disabled #'u:disabled)
      (cons 'inert #'u:inert)
      (cons 'input-mode #'u:input-mode)
      (cons 'validation-error #'u:validation-error)
      (cons 'on-submit #'u:on-submit)
      (cons 'on-preview #'u:slider-preview)
      (cons 'scroll-indicators #'u:scroll-indicators)
      (cons 'content-padding #'u:content-padding)
      (cons 'scroll-to #'u:scroll-to)
      (cons 'scroll-by #'u:scroll-by)
      (cons 'accessible-name #'u:accessible-name)
      (cons 'accessible-description #'u:accessible-description)
      (cons 'semantic-group #'u:semantic-group)
      (cons 'decorative #'u:decorative)
      (cons 'live-region #'u:live-region)
      (cons 'tooltip #'u:tooltip)
      (cons 'direction #'u:direction)
      (cons 'theme #'u:themed)
      (cons 'paint #'u:paint)
      (cons 'gestures #'u:gestures)
      (cons 'on-back #'u:on-back)
      (cons 'on-wheel #'u:on-wheel)
      (cons 'autofocus #'u:autofocus)
      (cons 'clip-children #'u:clip-children)
      (cons 'size #'u:size)
      (cons 'at #'u:at)
      (cons 'offset #'u:offset)
      (cons 'shared #'u:shared)
      (cons 'animate #'u:transition)))

  (meta define (build who form lookup allocate child)
    (let-values ([(pos named) (split who form (args who form))])
      (define props (properties who form named))
      (define (get k . default)
        (cond [(assq k props) => cadr]
              [(pair? default) (car default)]
              [else (syntax-violation who (format "missing required property ~a" k) form)]))
      (define key (if (or (eq? who 'component) (assq 'key props))
                      (get 'key #f) (allocate who)))
      (define base
        (case who
          [(card) #`(u:surface #,key #,(get 'finish #''solid) #,(get 'padding #''lg) #,(car pos))]
          [(inset) #`(u:inset #,key #,(get 'padding) #,(car pos))]
          [(row column stack)
           (if (eq? who 'stack)
               (children #'u:stack key (get 'horizontal #''center) (get 'vertical #''center) pos lookup build)
               (children (if (eq? who 'row) #'u:row #'u:column)
                         key (get 'gap #''sm) (get 'align #''center) pos lookup build))]
          [(wrap)
           (let ([group (children #'u:wrap key (get 'gap #''sm) (get 'item-width #'112) pos lookup build)])
             (if (assq 'item-width props) group #`(el:with #,group 'fit-chips #t)))]
          [(segmented selectable-list)
           #`(#,(if (eq? who 'segmented) #'controls:segmented #'controls:selectable-list)
              #,key #,(car pos) #,(get 'value) #,(get 'on-change))]
          [(chip) #`(controls:chip #,key #,(car pos) #,(get 'selected #'#f) #,(get 'on-click))]
          [(list-tile) #`(u:list-tile #,key #,(car pos) #,(get 'detail #'#f) #,(get 'on-click))]
          [(autocomplete combobox)
           (let ([combo? (eq? who 'combobox)])
             #`(#,(if combo? #'controls:combobox #'controls:autocomplete)
                #,key #,(car pos) #,(get 'items) #,(get 'value) #,(get 'expanded)
                #,@(if combo? (list (get 'on-toggle)) '())
                #,(get 'on-change) #,(get 'on-select) #,(get 'on-dismiss)
                #,(get 'empty-text #'"No matches")))]
          [(popover)
           #`(u:popover #,key #,(car pos) #,(get 'anchor) #,(get 'content)
               #,(get 'on-dismiss) #,(get 'dismiss-on-outside #'#t))]
          [(menu)
           #`(controls:menu #,key #,(car pos) #,(get 'anchor) #,(get 'items) #,(get 'expanded)
               #,(get 'on-change) #,(get 'on-dismiss) #,(get 'dismiss-on-outside #'#t))]
          [(section)
           #`(controls:section #,key #,(car pos) #,(get 'expanded) #,(get 'on-toggle) #,(get 'content))]
          [(accordion)
           #`(controls:accordion #,key #,(car pos) #,(get 'value) #,(get 'render) #,(get 'on-change))]
          [(stepper)
           #`(controls:stepper #,key #,(car pos) #,(get 'value) #,(get 'min) #,(get 'max)
               #,(get 'step #'1) #,(get 'on-change))]
          [(divider) #`(u:divider #,key #,(get 'axis #''horizontal))]
          [(badge) #`(controls:badge #,key #,(car pos))]
          [(avatar) #`(controls:avatar #,key #,(car pos) #,(get 'name))]
          [(status) #`(controls:status #,key #,(get 'kind) #,(car pos) #,(get 'action #'#f))]
          [(form)
           #`(u:form #,key #,(car pos) #,(get 'errors #''()) #,(get 'attempt #'#f)
               #,(get 'pending #'#f) #,(get 'on-submit #'#f))]
          [(scroll-view) #`(u:scroll-view #,key #,(get 'axis #''vertical) #,(car pos))]
          [(lazy-column)
           #`(u:lazy-column #,key #,(car pos) #,(get 'item-key) #,(get 'render) #,(get 'row-height #'56))]
          [(checkbox)
           (if (assq 'label props)
               #`(u:checkbox #,key #,(get 'label) #,(get 'checked) #,(get 'on-change))
               #`(u:checkmark #,key #,(get 'name #'"Complete task") #,(get 'checked) #,(get 'on-change)))]
          [(text)
           (let ([label #`(u:label #,key #,(car pos))])
             (if (exists (lambda (k) (assq k props)) '(font-size font-weight color))
                 #`(u:typography #,(get 'font-size #'#f) #,(get 'font-weight #'#f)
                                 #,(get 'color #'#f) #,label)
                 label))]
          [(spacer) #`(u:spacer #,key)]
          [(canvas) #`(u:canvas #,key #,(car pos))]
          [(icon-button) #`(u:icon-button #,key #,(car pos) #,(get 'name #'#f) #,(get 'on-click))]
          [(button text-button)
           #`(#,(if (eq? who 'button) #'u:button #'u:text-button) #,key #,(car pos) #,(get 'on-click))]
          [(switch) #`(u:switch #,key #,(car pos) #,(get 'checked) #,(get 'on-change))]
          [(radio) #`(u:radio #,key #,(car pos) #,(get 'checked) #,(get 'on-change) #,(get 'group #'#f))]
          [(choice) #`(u:choice #,key #,(car pos) #,(get 'value) #,(get 'expanded) #,(get 'on-click))]
          [(slider)
           #`(u:slider #,key #,(car pos) #,(get 'value) #,(get 'min) #,(get 'max) #,(get 'step) #,(get 'on-change))]
          [(progress-bar) #`(u:progress-bar #,key #,(car pos) #,(get 'value))]
          [(search-field) #`(controls:search-field #,key #,(car pos) #,(get 'value) #,(get 'on-change))]
          [(dropdown)
           #`(controls:dropdown #,key #,(car pos) #,(get 'items) #,(get 'value)
                               #,(get 'expanded) #,(get 'on-toggle) #,(get 'on-change))]
          [(date-picker)
           #`(controls:date-picker #,key #,(car pos) #,(get 'value) #,(get 'on-change) #,(get 'week-start #'0))]
          [(time-picker) #`(controls:time-picker #,key #,(car pos) #,(get 'value) #,(get 'on-change))]
          [(field text-area number-field)
           (let* ([base #`(#,(if (eq? who 'text-area) #'u:text-area #'u:field)
                            #,key #,(car pos) #,(get 'value) #,(get 'on-change))]
                  [input (if (eq? who 'number-field) #`(u:input-mode 'number #,base) base)])
             (if (or (assq 'leading props) (assq 'trailing props))
                 #`(u:field-content #,(get 'leading #'#f) #,(get 'trailing #'#f) #,input)
                 input))]
          [(dialog bottom-sheet drawer)
           (let ([outside (get 'dismiss-on-outside #'#t)])
             (if (eq? who 'drawer)
                 #`(controls:drawer #,key #,(car pos) #,(get 'content) #,(get 'on-dismiss) #,(get 'side) #,outside)
                 #`(#,(if (eq? who 'dialog) #'controls:dialog #'controls:bottom-sheet)
                   #,key #,(car pos) #,(get 'content) #,(get 'on-dismiss) #,outside)))]
          [(component) (if (assq 'key props) #`(u:keyed #,key #,(car pos)) (child (car pos)))]))
      ;; Use a canonical order independent of the order of properties in source.
      ;; No run-time option map, rest list or traversal is needed.
      (define (flag op value el)
        (case (syntax->datum value)
          [(#t) #`(#,op #,el)] [(#f) el]
          [else #`(let ([element #,el]) (if #,value (#,op element) element))]))
      (define (modify el spec)
        (let* ([tag (car spec)] [op (cdr spec)] [args (assq tag props)])
          (cond [(or (not args) (and (eq? tag 'selected) (eq? who 'chip))
                     (and (eq? tag 'on-submit) (eq? who 'form))) el]
                [(memq tag '(autofocus clip-children)) (flag op (cadr args) el)]
                [(eq? tag 'animate) #`(u:transition #,(motion-value (cadr args)) #,el)]
                [else #`(#,op #,@(cdr args) #,el)])))
      (mark-control form (if (null? props) base (fold-left modify base modifiers)))))

  (meta define (transform tag)
    (lambda (form)
      (lambda (lookup)
        (build tag form lookup (lambda (kind) (automatic kind #f)) values))))
  (define-syntax wrap (transform 'wrap))
  (define-syntax segmented (transform 'segmented))
  (define-syntax chip (transform 'chip))
  (define-syntax list-tile (transform 'list-tile))
  (define-syntax selectable-list (transform 'selectable-list))
  (define-syntax autocomplete (transform 'autocomplete))
  (define-syntax combobox (transform 'combobox))
  (define-syntax popover (transform 'popover))
  (define-syntax menu (transform 'menu))
  (define-syntax section (transform 'section))
  (define-syntax accordion (transform 'accordion))
  (define-syntax number-field (transform 'number-field))
  (define-syntax stepper (transform 'stepper))
  (define-syntax divider (transform 'divider))
  (define-syntax badge (transform 'badge))
  (define-syntax avatar (transform 'avatar))
  (define-syntax status (transform 'status))
  (define-syntax form (transform 'form))
  (define-syntax card (transform 'card))
  (define-syntax inset (transform 'inset))
  (define-syntax row (transform 'row))
  (define-syntax column (transform 'column))
  (define-syntax stack (transform 'stack))
  (define-syntax scroll-view (transform 'scroll-view))
  (define-syntax lazy-column (transform 'lazy-column))
  (define-syntax text (transform 'text))
  (define-syntax checkbox (transform 'checkbox))
  (define-syntax icon-button (transform 'icon-button))
  (define-syntax search-field (transform 'search-field))
  (define-syntax dropdown (transform 'dropdown))
  (define-syntax date-picker (transform 'date-picker))
  (define-syntax time-picker (transform 'time-picker))
  (define-syntax field (transform 'field))
  (define-syntax text-area (transform 'text-area))
  (define-syntax button (transform 'button))
  (define-syntax text-button (transform 'text-button))
  (define-syntax switch (transform 'switch))
  (define-syntax radio (transform 'radio))
  (define-syntax slider (transform 'slider))
  (define-syntax progress-bar (transform 'progress-bar))
  (define-syntax choice (transform 'choice))
  (define-syntax canvas (transform 'canvas))
  (define-syntax dialog (transform 'dialog))
  (define-syntax bottom-sheet (transform 'bottom-sheet))
  (define-syntax drawer (transform 'drawer))
  (define-syntax spacer (transform 'spacer))
  (define-syntax component (transform 'component))

  ;; The same lexical property carries a built-in's kind or the
  ;; slot-aware entry point of a directly rooted defview.
  (define-syntax register
    (syntax-rules ()
      [(_ id ...) (begin (define-property id u:define-component 'id) ...)]))
  (register card inset row column stack scroll-view lazy-column canvas text spacer
            checkbox button text-button icon-button field text-area switch radio slider
            progress-bar choice search-field dropdown date-picker time-picker dialog bottom-sheet drawer component
            wrap segmented chip list-tile selectable-list autocomplete combobox
            popover menu section accordion number-field stepper divider
            badge avatar status form))
