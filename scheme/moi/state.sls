(library (moi state)
  (export event-fn effects with-effects extend-effects dispatch attempt after every cancel)
  (import (chezscheme) (only (moi private timers) after every cancel))

  ;; This library has no SDL dependency. Tests can call update directly.
  (define (event-fn tag . prefix)
    (unless (symbol? tag) (assertion-violation 'event-fn "expected a symbol" tag))
    (if (null? prefix)
        (lambda (value) (list tag value))
        (lambda (value) (cons tag (append prefix (list value))))))
  (define (with-effects model . effects) (values model effects))
  ;; Bind before recursing so guards and enabled constructors run in
  ;; source order, independent of Scheme's argument evaluation order.
  (define-syntax collect-effects
    (syntax-rules ()
      [(_) '()]
      [(_ [guard effect] more ...)
       (let* ([take? guard] [value (and take? effect)]
              [tail (collect-effects more ...)])
         (if take? (cons value tail) tail))]))
  (define-syntax effects
    (syntax-rules ()
      [(_ model [guard effect] ...)
       (let ([next model]) (values next (collect-effects [guard effect] ...)))]))

  ;; Match both update protocols without making a reducer know whether its
  ;; caller also schedules work. Execute the combined list after one commit.
  (define (receive-update produce receive)
    (call-with-values produce
      (case-lambda
        [(model) (receive model '())]
        [(model commands) (receive model commands)])))

  (define-syntax extend-effects
    (lambda (form)
      (syntax-case form ()
        [(_ [next update] body more ...)
         (identifier? #'next)
         #'(receive-update (lambda () update)
             (lambda (next prior)
               (receive-update (lambda () body more ...)
                 (lambda (result extra)
                   (values result (if (null? extra) prior (append prior extra)))))))]
        [_ (syntax-violation 'extend-effects "expected [name update] followed by an update body" form)])))

  ;; Only the operation may fail recoverably. Programmer errors in the event
  ;; constructors or dispatcher still reach the runtime's effect guard.
  (define (attempt operation succeeded failed)
    (unless (and (procedure? operation) (procedure? succeeded) (procedure? failed))
      (error 'attempt "expected a thunk and two event constructors"))
    (lambda (send!)
      (let-values ([(event payload)
                    (guard (e [else (values failed e)])
                      (let ([value (operation)]) (values succeeded value)))])
        (send! (event payload)))))

  (define (dispatch message) (lambda (send!) (send! message))))
