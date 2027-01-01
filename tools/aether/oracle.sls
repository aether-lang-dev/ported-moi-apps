(library (aether oracle)
  (export run clock)
  (import
    (chezscheme)
    (prefix (moi test screen) screen:)
    (prefix (moi view tree) tree:)
    (prefix (moi layout) l:)
    (prefix (moi private timers) t:)
    (prefix (moi private workers) w:)
    (prefix (moi clipboard) clip:)
    (prefix (only (moi window) primary) win:)
    (aether host))

  ;; tools/aether/oracle.moi -- moi's own view of an app, laid out: what a
  ;; port's dump is held to. tools/aether.ss --oracle puts this beside a copy
  ;; of the app whose (view/run ...) is a call of run, and moi builds the two
  ;; into its own host, so the app has everything it has when it runs: the
  ;; screen's insets, the host's text measures, its packages.
  ;;
  ;; An effect his update asks for is run as his loop (moi/private/loop) runs
  ;; it: a timer is set, work is done by his workers and his channels, on
  ;; threads of their own. What they send waits for the step that asks for it.
  ;;
  ;; It writes a line an element: key, role, box, state, font size, corner
  ;; radius, text colour, name. Lengths are to a hundredth. MOI_ORACLE_SIZE
  ;; is the window, "360 640"; MOI_ORACLE_STEPS the steps taken first, with
  ;; spaces between:
  ;;   key, or above/key   a press and a release in the middle of the control.
  ;;                       A key may have a / in it: above is what is before
  ;;                       the last. ␣ in a name is a space and ″ a ". *end is
  ;;                       the key that ends so, as a file's does whatever
  ;;                       directory it is in
  ;;   key@f               the same, the fraction f of the way across it, and
  ;;                       key@f:g so far across and the fraction g down
  ;;   key~v               the wheel turned v steps over it
  ;;   key%hold            the same, held for a second
  ;;   key%dx:dy           a drag from the middle of it, that far; key@f:g%dx:dy
  ;;                       from there in it
  ;;   key%dx:dy:down      the same, not let go of; %up lets go, where it is
  ;;   key=text            a field tapped, and text typed, ␣ in it being a space
  ;;   key^enter           a key, to whatever has the keyboard
  ;;   !key                the timer key coming due, if it is set
  ;;   +seconds            so much later: what time it is, no timer going
  ;;   <key                all that the work or the source key sends, as it
  ;;                       comes, until it has given its result or his app has
  ;;                       stopped it
  ;;   |key                the work key waited for until it has its result, which
  ;;                       is not given to the app: what it then does about
  ;;                       work that is done is no matter of which was first
  ;;   >name               the dialog that is up answered with the file or the
  ;;                       folder of that name in the directory MOI_FILES; >
  ;;                       alone is the dialog cancelled. >*name is the file
  ;;                       of that name in the directory both sides read,
  ;;                       MOI_SHARED, >* that directory, and >a,*b two files
  ;;   <key:tag:1:2        the message (tag 1 2) of those it sends: two threads
  ;;                       send in no order of their own, so the step says which.
  ;;                       Work whose key is a list is known by the first of
  ;;                       it, and what work reports on its way is given too
  ;;   &pause, &stop       what his host tells the app: put aside, taken up again
  ;;                       (&resume) and ended; &open-url=moi-folio://note/2, a
  ;;                       link it is opened by; &open-file=*0.m4a, a file,
  ;;                       named as a dialog's answer is; &drop=*0.m4a,*1.m4a,
  ;;                       files dropped on its window; &window=maximized,
  ;;                       what became of its window; &media=next and
  ;;                       &media=seek:30, the system's player controls; and
  ;;                       &background, it is gone behind
  ;;   &player=fullscreen  a key pressed in the player's own window, which the
  ;;                       app has when next it asks (mpv.sls)
  ;;   &clipboard=text     text put on the clipboard, by somebody else
  ;;   &camera=ready       what has become of the stand-in camera's stream: ready,
  ;;                       denied or disconnected; &camera=frame, a picture from it
  ;;
  ;; After the elements it writes what each of them that has a painter of its
  ;; own paints: a line for each box, picture, label or shape, with where moi's
  ;; transforms put it (canvas.sls). The painters are told that motion is
  ;; reduced, as the port's are, and everything that moves has come to rest.
  ;; Then the dialog that is up, if one is, each other window with what is
  ;; painted in it, and what has been done with sounds (host.sls). Last, what
  ;; the stand-ins for a player, the system's media session, the app's window
  ;; and the network were asked to do, in the order they were, a line each;
  ;; and after those what was fetched.
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (define (words s)
    (let loop ([cs (string->list s)] [word '()] [acc '()])
      (define (flush) (if (null? word) acc (cons (list->string (reverse word)) acc)))
      (cond [(null? cs) (reverse (flush))]
            [(char=? (car cs) #\space) (loop (cdr cs) '() (flush))]
            [else (loop (cdr cs) (cons (car cs) word) acc)])))
  (define (cut spec c)
    (let find ([i 0])
      (cond [(= i (string-length spec)) #f] [(char=? c (string-ref spec i)) i] [else (find (+ i 1))])))
  (define (rest spec i) (substring spec (+ i 1) (string-length spec)))
  (define (join xs)
    (if (null? xs) "" (fold-left (lambda (a b) (string-append a " " b)) (car xs) (cdr xs))))

  ;; kind is how the app runs: run gives its view the model, run-viewport
  ;; the model, the screen and the part of it clear of bars (here the
  ;; same), run-sized the model and the window.
  ;;
  ;; document makes a handle of a path and whether it is a folder, where the
  ;; app has moi's documents, and is #f where it has not.
  ;;
  ;; It runs when his own loop would, once the program is all loaded:
  ;; a thread started before that never gets to run. Chez says hello on the
  ;; way there, unless it is told not to.
  (define (run kind document model update view)
    (suppress-greeting #t)
    (scheme-start (lambda args (show-steps kind document model update view))))
  (define (show-steps kind document model update view)
    (define size (map string->number (words (or (getenv "MOI_ORACLE_SIZE") "360 640"))))
    (define w (car size))
    (define h (cadr size))
    (define all (l:bounds 0 0 w h))
    (define (show m)
      (case kind
        [(run-viewport) (view m all all)]
        [(run-sized) (view m all)]
        [else (view m)]))
    (define alarms '())      ; the timers set, as his loop keeps them
    (define waiting '())     ; what work and sources have sent: (key . message), oldest first
    (define stopped '())     ; the keys whose work has been stopped or replaced
    (define page #f)
    (define (key n) (format "~a" (tree:node-key n)))
    (define (last-cut spec c)
      (let find ([i (- (string-length spec) 1)])
        (cond [(< i 0) #f] [(char=? c (string-ref spec i)) i] [else (find (- i 1))])))
    ;; a name as a step spells it, and whether a key is the one it names
    (define (spelt-out name)
      (list->string (map (lambda (c) (cond [(char=? c #\␣) #\space] [(char=? c #\″) #\"] [else c])) (string->list name))))
    (define (is? name key)
      (if (and (> (string-length name) 0) (char=? #\* (string-ref name 0)))
          (let ([n (- (string-length name) 1)] [k (string-length key)])
            (and (<= n k) (string=? (substring name 1 (+ n 1)) (substring key (- k n) k))))
          (string=? name key)))
    ;; "key", or "above/key" where a key is not the only one
    (define (named spec)
      (let* ([i (last-cut spec #\/)] [above (and i (spelt-out (substring spec 0 i)))] [name (spelt-out (if i (rest spec i) spec))])
        (or (let walk ([n (car (tree:nodes page))] [under? (not above)])
              (or (and under? (is? name (key n)) n)
                  (exists (lambda (c) (walk c (or under? (is? above (key n))))) (tree:node-children n))))
            (begin (display (string-append "no element " spec "\n")) (exit 1)))))
    ;; his loop's send!: the message, and the key of what sent it
    (define (send! message)
      (let ([owner (w:delivery-owner)])
        (set! waiting (append waiting (list (cons (and owner (car owner)) message))))
        #t))
    (define (discard! key)
      (set! stopped (cons key stopped))
      (set! waiting (remp (lambda (entry) (equal? key (car entry))) waiting)))
    (define (take! entry) (set! waiting (remq entry waiting)) (step! (cdr entry)))
    ;; his update gives the model, or the model and a list of the effects it
    ;; asks for. What it sends itself is next.
    (define (step! event)
      (when event
        (call-with-values (lambda () (update model event))
          (case-lambda
            [(next) (set! model next)]
            [(next effects)
             (set! model next)
             (for-each
               (lambda (effect)
                 (if (t:timer? effect) (set! alarms (t:schedule alarms 0 effect))
                     (parameterize ([w:discard-deliveries! discard!]) (effect send!))))
               effects)]))
        (let ([own (find (lambda (entry) (not (car entry))) waiting)]) (when own (take! own)))))
    ;; a timer goes just when it is due: once, or again and again
    (define (due! key)
      (let ([others (t:schedule alarms 0 (t:cancel key))])
        (unless (= (length others) (length alarms))
          (let go ([left alarms])
            (let-values ([(event left) (t:pop-due left (t:next-deadline left))])
              (if (eq? key (cadr event))
                  (begin
                    (when (= (length left) (length (t:schedule left 0 (t:cancel key)))) (set! alarms others))
                    (step! event))
                  (go left)))))))
    (define (spelt message)
      (fold-left (lambda (a b) (string-append a ":" (format "~a" b))) (format "~a" (car message)) (cdr message)))
    (define (await! spec)
      (let* ([i (cut spec #\:)] [key (string->symbol (if i (substring spec 0 i) spec))] [words (and i (rest spec i))]
             [limit (+ (real-time) 60000)]
             ;; the key itself, or a list that begins with it
             [its? (lambda (k) (or (equal? key k) (and (pair? k) (equal? key (car k)))))])
        (set! stopped '())
        (let wait ()
          (let ([entry (find (lambda (e) (and (its? (car e)) (or (not words) (string=? words (spelt (cdr e)))))) waiting)])
            (cond
              [entry
               (take! entry)
               ;; work has given its result when it says anything but how far it is
               (unless (or words (and (eq? 'worker (cadr entry)) (not (eq? 'progress (cadddr entry)))) (exists its? stopped)) (wait))]
              [(> (real-time) limit) (display (string-append "nothing came from " spec "\n")) (exit 1)]
              [else (sleep (make-time 'time-duration 1000000 0)) (w:poll-workers!) (wait)])))))
    ;; work let finish, its result left waiting
    (define (finished! spec)
      (let* ([key (string->symbol spec)] [limit (+ (real-time) 60000)]
             [its? (lambda (k) (or (equal? key k) (and (pair? k) (equal? key (car k)))))])
        (let wait ()
          (unless (exists (lambda (e) (and (its? (car e)) (eq? 'worker (cadr e)) (not (eq? 'progress (cadddr e))))) waiting)
            (when (> (real-time) limit) (display (string-append "nothing came from " spec "\n")) (exit 1))
            (sleep (make-time 'time-duration 1000000 0)) (w:poll-workers!) (wait)))))
    (define (choose! name)
      (cond [(not (asked)) (display "no dialog is up\n") (exit 1)]
            [(string=? name "") (answer! 'cancelled)]
            [else (let ([folder? (string=? (asked) "folder")])
                    (answer! (map (lambda (name) (document (place name) folder?)) (parts name))))]))
    ;; "a,b": the names between the commas
    (define (parts names)
      (let ([i (cut names #\,)])
        (if i (cons (substring names 0 i) (parts (rest names i))) (list names))))
    (define (point name across down k)
      (let ([b (tree:node-bounds (named name))])
        (k (+ (l:x b) (* (l:width b) across)) (+ (l:y b) (* (l:height b) down)))))
    (define (middle name k) (point name 1/2 1/2 k))
    (define (spaced text) (list->string (map (lambda (c) (if (char=? c #\␣) #\space c)) (string->list text))))
    ;; a long press, or a drag: what comes of each part of it. A drag that
    ;; ends :down is not let go of, until the step %up
    (define held #f)   ; where the pointer is down still
    (define (gesture! where what)
      (if (string=? what "up")
          (begin
            (unless held (display "nothing is held\n") (exit 1))
            (step! (screen:send! page (list 'up (car held) (cdr held) 1.0)))
            (set! held #f))
          (placed where
            (lambda (x y)
              (step! (screen:send! page (list 'down x y 0)))
              (if (string=? what "hold") (step! (screen:send! page (list 'up x y 1.0)))
                  (let* ([i (cut what #\:)] [far (rest what i)] [j (cut far #\:)]
                         [x (+ x (string->number (substring what 0 i)))] [y (+ y (string->number (if j (substring far 0 j) far)))])
                    (step! (screen:send! page (list 'move x y 0.5)))
                    (if j (set! held (cons x y))
                        (step! (screen:send! page (list 'up x y 1.0))))))))))
    ;; "key", its middle, or "key@f" or "key@f:g"
    (define (placed where k)
      (let* ([i (cut where #\@)] [at (and i (rest where i))] [j (and at (cut at #\:))])
        (point (if i (substring where 0 i) where)
               (if i (string->number (if j (substring at 0 j) at)) 1/2) (if j (string->number (rest at j)) 1/2) k)))
    (define (press where)
      (placed where (lambda (x y)
        (screen:send! page (list 'down x y 0))
        (screen:send! page (list 'up x y 0.08)))))
    (define (steps!)
     ;; his loop's first message, before the first view
     (step! '(start))
     (when (getenv "MOI_SETTLE") (finish-work!))
     (set! page (screen:mount (show model) w h))
     ;; what is open as the app starts has slid into its place
     (let settle ([n 0])
       (when (and (screen:advance! page 0.05) (< n 2000)) (settle (+ n 1))))
     (screen:render! page (show model) w h)
     (for-each
      (lambda (spec)
        (cond
          [(char=? #\+ (string-ref spec 0)) (later! (string->number (rest spec 0)))]
          [(char=? #\! (string-ref spec 0)) (due! (string->symbol (rest spec 0)))]
          [(char=? #\< (string-ref spec 0)) (await! (rest spec 0))]
          [(char=? #\> (string-ref spec 0)) (choose! (rest spec 0))]
          [(char=? #\| (string-ref spec 0)) (finished! (rest spec 0))]
          ;; what his host tells the app itself: &pause, &resume, &open-url=..., and
          ;; &stop, whose effects are run as his loop runs them while it closes
          [(char=? #\& (string-ref spec 0))
           (let* ([i (cut spec #\=)] [name (string->symbol (substring spec 1 (or i (string-length spec))))]
                  [told (and i (rest spec i))])
             (cond
               [(eq? name 'stop) (parameterize ([w:closing? #t]) (step! '(stop)))]
               ;; files dropped on the window: that some are coming, each, and that is all
               [(and told (eq? name 'drop))
                (let ([id (win:primary)])
                  (step! (list 'drop id 'begin #f))
                  (for-each (lambda (name) (step! (list 'drop id 'file (place name)))) (parts told))
                  (step! (list 'drop id 'complete #f)))]
               [(and told (eq? name 'open-file)) (step! (list 'open-file (place told)))]
               [(and told (eq? name 'window)) (step! (list 'window (win:primary) (string->symbol told) 0 0))]
               ;; &media=next, or &media=seek:30
               [(and told (eq? name 'media))
                (let ([j (cut told #\:)])
                  (step! (list 'media (string->symbol (if j (substring told 0 j) told)) (and j (string->number (rest told j))))))]
               [(and told (eq? name 'player)) (key-asked! (string->symbol told))]
               [(and told (eq? name 'clipboard)) (clip:write-text! (spaced told))]
               ;; &camera=ready: what has become of the stand-in camera's stream (camera.sls)
               [(and told (eq? name 'camera)) (camera-told! (string->symbol told))]
               [else (step! (if i (list name (rest spec i)) (list name)))]))]
          [(cut spec #\~)
           => (lambda (i)
                (middle (substring spec 0 i)
                  ;; a view scrolled says nothing; an app that takes the wheel itself has a message
                  (lambda (x y) (step! (screen:send! page (list 'wheel (string->number (rest spec i)) 0 x y))))))]
          [(cut spec #\=)
           => (lambda (i)
                (step! (press (substring spec 0 i)))
                (step! (screen:send! page (list 'text (spaced (rest spec i))))))]
          [(cut spec #\%) => (lambda (i) (gesture! (substring spec 0 i) (rest spec i)))]
          [(cut spec #\^) => (lambda (i) (step! (screen:send! page (list 'key (string->symbol (rest spec i))))))]
          [else (step! (press spec))])
        ;; MOI_SETTLE: what work a step has set going is let finish before the
        ;; next, its messages waiting to be asked for. Which of two saves in
        ;; one lane is done, when the second is asked for before the first has
        ;; begun, is else a matter of how fast the workers are.
        (when (getenv "MOI_SETTLE") (finish-work!))
        (screen:render! page (show model) w h)
        ;; where his motion ends: the port has none, and is there at once
        (let settle ([n 0])
          (when (and (screen:advance! page 0.05) (< n 2000)) (settle (+ n 1))))
        (screen:render! page (show model) w h))
      (words (or (getenv "MOI_ORACLE_STEPS") "")))
     (finish-work!))
    ;; Work begun is let finish, its message not given to the app: with-workers
    ;; would tell it to stop, and whether a file it was saving is there would
    ;; be a matter of which came first. The port does the same (finish_work).
    (define (finish-work!)
      (let ([limit (+ (real-time) 60000)])
        (let wait ()
          (when (w:workers-pending?)
            (when (> (real-time) limit) (display "work has not finished\n") (exit 1))
            (sleep (make-time 'time-duration 1000000 0))
            (w:poll-workers!)
            (wait)))))
    ;; what his accessibility bridges are told (view.sls snapshot), a line
    ;; each: "said", where it is in the list, what it is in, its role, name,
    ;; value, states, numbers, description and place, as much as shows
    (define (show-said!)
      (define focus (tree:focused page))
      ;; as much of one as is in the window: he tells of what is past its edge too
      (define (in-window n)
        (let* ([b (tree:node-visible-bounds n)] [x (max 0 (l:x b))] [y (max 0 (l:y b))])
          (l:bounds x y (max 0 (- (min w (+ (l:x b) (l:width b))) x)) (max 0 (- (min h (+ (l:y b) (l:height b))) y)))))
      (define (shows? entry)
        (let ([b (in-window (car entry))]) (and (positive? (l:width b)) (positive? (l:height b)))))
      (let loop ([items (filter shows? (tree:semantic-items page))] [i 0] [seen '()])
        (unless (null? items)
          (let* ([n (caar items)] [in (assv (cdar items) seen)] [b (in-window n)]
                 [role (tree:node-role n)] [range (tree:node-range n)]
                 [scrolls? (and (memq role '(scroll lazy-column)) (positive? (tree:scroll-limit n)))]
                 [secret? (eq? (tree:node-input-mode n) 'password)]
                 [wrong (tree:node-error n)] [about (tree:node-description n)])
            (define (state on? word) (if on? (string-append " " word) ""))
            (display
              (string-append "said " (number->string i) " " (number->string (if in (cdr in) -1)) " "
                (case role
                  [(label) "text"] [(button choice) "button"] [(checkbox) "checkbox"] [(field) "textbox"]
                  [(switch) "switch"] [(radio) "radio"] [(slider) "slider"] [(progress) "progressbar"]
                  [else (if (tree:node-group n) "group" "scroll")])
                " \"" (tree:node-accessible-name n) "\" \""
                (cond [range (fold-left (lambda (a b) (string-append a ":" (num b))) (num (tree:node-value n)) range)]
                      [scrolls? (string-append (num (tree:scroll-position n)) ":0:" (num (tree:scroll-limit n)) ":0")]
                      [secret? ""]
                      [(string? (tree:node-value n)) (tree:node-value n)]
                      [else ""])
                "\""
                (state (eq? n focus) "focused")
                (state (and (memq role '(button checkbox field switch radio slider choice)) (not (tree:node-enabled? n))) "disabled")
                (state (and (tree:node-selected? n) (not (eq? role 'choice))) "selected")
                (state (and (memq role '(checkbox switch radio)) (tree:node-value n)) "checked")
                (state (and (tree:node-selected? n) (eq? role 'choice)) "expanded")
                (state wrong "invalid")
                (state secret? "protected")
                " \"" (cond [(and about wrong) (string-append about ". " wrong)] [about] [wrong] [else ""]) "\" "
                (join (list (num (l:x b)) (num (l:y b)) (num (l:width b)) (num (l:height b))))))
            (newline)
            (loop (cdr items) (+ i 1) (cons (cons (tree:node-id n) i) seen))))))
    ;; the threads that send, if any are left, are stopped, and waited for
    (w:with-workers steps!)
    (for-each
      (lambda (n)
        (let* ([b (tree:node-bounds n)] [name (tree:node-name n)] [role (tree:node-role n)])
          (display
            (join (list (key n) (format "~a" role)
                        (num (l:x b)) (num (l:y b)) (num (l:width b)) (num (l:height b))
                        (string-append
                          (cond [(memq role '(checkbox switch radio)) (if (tree:node-value n) "on" "off")]
                                ;; a slider or a progress bar: value:low:high:step
                                [(memq role '(slider progress))
                                 (fold-left (lambda (a b) (string-append a ":" (num b)))
                                            (num (tree:node-value n)) (tree:node-range n))]
                                ;; a field: what is in it
                                [(eq? role 'field) (string-append "\"" (tree:node-value n) "\"")]
                                [(tree:node-selected? n) "selected"]
                                [else "-"])
                          (cond [(not (tree:node-enabled? n)) "/disabled"]
                                ;; slid away: enabled, and takes no input
                                [(not (tree:native-visible? page n)) "/inert"]
                                [else ""]))
                        (num (tree:node-font-size n)) (num (tree:node-radius n))
                        (number->string (tree:node-text-color n))
                        (if (string? name) name ""))))
          (newline)))
      (tree:nodes page))
    (tree:set-reduced-motion! page #t)
    (for-each
      (lambda (n)
        (let ([b (tree:node-visible-bounds n)] [painter (tree:node-painter n)])
          (when (and painter (positive? (l:width b)) (positive? (l:height b)) (< (l:x b) w) (< (l:y b) h)
                     (> (+ (l:x b) (l:width b)) 0) (> (+ (l:y b) (l:height b)) 0))
            (display (format "paint ~a\n" (key n)))
            (parameterize ([noting '()])
              ((tree:make-frame-painter) 0 #t (lambda () (painter page n)))
              (for-each (lambda (line) (display line) (newline)) (reverse (noting)))))))
      (tree:nodes page))
    (show-said!)
    (when (asked) (display (string-append "dialog " (asked) "\n")))
    ;; what the app has put on the clipboard, which under SDL's dummy driver is
    ;; SDL's own and not the system's
    (let ([text (clip:read-text)]) (when (and (string? text) (not (string=? text ""))) (display (string-append "clipboard " text "\n"))))
    (for-each
      (lambda (pane)
        (display (format "window ~a ~a ~a\n" (vector-ref pane 2) (vector-ref pane 3) (vector-ref pane 1)))
        (for-each
          (lambda (l)
            (display (if (string? l) l (format "~a ~a ~a ~a ~a ~a" (car l) (num (cadr l)) (num (caddr l)) (num (cadddr l)) (list-ref l 4) (list-ref l 5))))
            (newline))
          (vector-ref pane 4)))
      (panes))
    (for-each (lambda (line) (display (format "sound ~a\n" line))) (heard))
    (for-each (lambda (line) (display line) (newline)) (said))
    (for-each (lambda (line) (display line) (newline)) (fetched))
    (flush-output-port (current-output-port))
    (exit 0)))
