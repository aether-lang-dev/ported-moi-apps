(library (moi private ui-properties)
  (export ui-shape ui-required ui-optional ui-arities ui-conflicts)
  (import (chezscheme))

  ;; Shared by the expander, static defview slots and the language server.
  ;; A group has leading (options ...), a single takes one positional argument.
  ;; The names below are contextual, never new bindings in an application.
  (define shapes
    '((row group () (gap align semantic-group))
      (column group () (gap align semantic-group))
      (stack group () (horizontal vertical semantic-group))
      (wrap group () (gap item-width semantic-group))
      (segmented single (value on-change) (corner-radius))
      (chip single (on-click) (selected corner-radius type-style))
      (list-tile single (on-click) (detail selected corner-radius type-style))
      (selectable-list single (value on-change) ())
      (autocomplete single (items value expanded on-change on-select on-dismiss) (empty-text))
      (combobox single (items value expanded on-toggle on-change on-select on-dismiss) (empty-text))
      (popover single (anchor content on-dismiss) (dismiss-on-outside))
      (menu single (anchor items expanded on-change on-dismiss) (dismiss-on-outside))
      (section single (expanded content on-toggle) ())
      (accordion single (value render on-change) ())
      (number-field single (value on-change) (leading trailing validation-error on-submit corner-radius type-style))
      (stepper single (value min max on-change) (step))
      (divider empty () (axis))
      (badge single () (corner-radius))
      (avatar single (name) (corner-radius))
      (status single (kind) (action))
      (form single () (errors attempt pending on-submit content-padding scroll-indicators scroll-to scroll-by))
      (each splice (key) ())
      (inset single (padding) (semantic-group))
      (card single () (padding corner-radius finish semantic-group))
      (scroll-view single () (axis content-padding scroll-indicators scroll-to scroll-by))
      (lazy-column single (item-key render) (row-height content-padding scroll-indicators scroll-to scroll-by))
      (text single () (font-size font-weight color type-style decorative live-region))
      (spacer empty () ())
      (canvas single () ())
      (checkbox empty (checked on-change) (name label corner-radius))
      (button single (on-click) (selected corner-radius type-style))
      (text-button single (on-click) (selected corner-radius type-style))
      (icon-button single (on-click) (name selected corner-radius))
      (switch single (checked on-change) (corner-radius type-style))
      (radio single (checked on-change) (group type-style))
      (slider single (value min max step on-change) (on-preview))
      (progress-bar single (value) (decorative))
      (choice single (value expanded on-click) (corner-radius type-style))
      (search-field single (value on-change) (validation-error on-submit corner-radius type-style))
      (dropdown single (items value expanded on-toggle on-change) ())
      (date-picker single (value on-change) (week-start))
      (time-picker single (value on-change) ())
      (field single (value on-change) (leading trailing input-mode validation-error on-submit corner-radius type-style))
      (text-area single (value on-change) (leading trailing validation-error on-submit corner-radius type-style))
      (dialog single (content on-dismiss) (dismiss-on-outside))
      (bottom-sheet single (content on-dismiss) (dismiss-on-outside))
      (drawer single (content on-dismiss side) (dismiss-on-outside))
      (component single () (selected corner-radius type-style))))
  (define common
    '(key size offset at theme direction accessible-name accessible-description tooltip disabled inert clip-children
      gestures on-wheel shared animate))
  (define (ui-shape tag)
    (cond [(assq tag shapes) => cadr] [else #f]))
  (define (ui-required tag)
    (cond [(assq tag shapes) => caddr] [else '()]))
  (define optional
    (map (lambda (entry)
           (let ([tag (car entry)])
             (cons tag
               (if (eq? tag 'each) '()
                   (append (cadddr entry) common
                     (if (memq tag '(dialog bottom-sheet drawer popover menu)) '() '(on-back))
                     (if (eq? tag 'canvas) '() '(paint))
                     (if (memq tag '(component checkbox button text-button icon-button switch
                                       radio slider choice search-field field text-area chip list-tile number-field)) '(autofocus) '()))))))
         shapes))
  (define (ui-optional tag)
    (cond [(assq tag optional) => cdr] [else '()]))
  (define (ui-conflicts key)
    (case key
      [(size offset) '(at)] [(at) '(size offset)]
      [(scroll-by) '(scroll-to)] [(scroll-to) '(scroll-by)]
      [(label) '(name)] [(name) '(label)]
      [else '()]))
  (define (ui-arities key)
    (case key
      [(size offset scroll-to scroll-by) '(2)]
      [(at) '(4)]
      [(content-padding) '(1 4)]
      [else '(1)])))
