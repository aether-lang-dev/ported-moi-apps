(library (moi private element)
  (export element? element-key element-kind element-options element-children element-dynamic?
          make-element option with compact root-viewport)
  (import (chezscheme))

  ;; Elements are values. Modifiers return a new description so a shared
  ;; subtree can be used in several places without sharing interaction state.
  (define-record-type (element new-element element?)
    (fields key kind options children dynamic?))
  (define (make-element key kind options children)
    (new-element key kind options children
      (or (eq? kind 'memo) (exists element-dynamic? children))))

  (define (option el key default)
    (let ([entry (assq key (element-options el))]) (if entry (cdr entry) default)))
  (define (with el key value)
    (make-element (element-key el) (element-kind el)
      (cons (cons key value) (element-options el)) (element-children el)))

  ;; Compound controls should take the height of their children, like a
  ;; single field or button. Generic containers still share surplus space.
  (define (compact el) (with el 'compact #t))

  ;; Only the host knows the physical viewport. A root memo can resolve
  ;; to a modal, so let its modifiers follow the resolved element.
  (define (root-viewport el screen)
    (if (or (option el 'modal #f) (eq? (element-kind el) 'memo))
        (with el 'root-viewport screen) el)))
