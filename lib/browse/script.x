; # x-browse -- a terminal browser on x-lang
;
; ## lib/browse/script.x -- a page's x-lang scripts
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A page's <script type="text/x-lang"> elements run once the page is
; read, in document order: the element's own text, or the text at its
; src, read as the page's sheets are.  A script of any other type, or of
; none, is not run.  The scripts of a page share one bounded base
; (x/type/bounded-base), the page's own, and reach nothing outside it but
; the words below; none of them reads a file, starts a process or uses
; the network.
;
;   document                 the page's document node
;   (log TEXT)               TEXT added to the page's log
;   (by-id ID)               the element whose id is ID, or nil
;   (by-tag NAME)            the elements named NAME, in document order
;   (text NODE)              the text in NODE
;   (attr NAME NODE)         NODE's attribute NAME, or nil
;   (children NODE)          NODE's children
;   (parent NODE)            NODE's parent, or nil
;   (element NAME)           a new element NAME, in no tree
;   (run TEXT)               a new run of text, in no tree
;   (text! TEXT NODE)        NODE's text made TEXT
;   (attr! NAME VALUE NODE)  NODE's attribute NAME set, nil taking it away
;   (append! CHILD NODE)     CHILD made NODE's last child
;   (remove! NODE)           NODE taken out of its tree
;   (on TYPE NODE FN)        FN called with the element pressed when NODE, or an
;                            element in it, has the event TYPE, click or submit
;
; Each takes the values x/codec/dom's word of the same name does; given
; anything else it raises "NAME: takes ...".  A node or a string a script
; holds is not a function, and calling one raises "bounded base: only a
; function can be called".  A script that raises stops
; there, its message added to the log as "script N: MESSAGE", and the next
; script runs.  The scripts of a page are allowed %steps calls of the
; functions they make between them, past which a call raises, and an
; event's functions as many again.
;
; An event goes from the element it happened to up through those it is
; in, the document last, and at each calls the functions (on) gave it, in
; the order given.  One that answers #f stops what the browser would have
; done, the link followed or the form sent; the rest are still called.  One
; that raises stops there, its message added to the log as "TYPE: MESSAGE".

(module browse/script)

(import x/type/bounded-base)
(import x/type/buf)
(import x/codec/dom)
(import x/core/doors type-of)

; The calls a page's scripts are allowed.  A script that calls itself
; without a tail call ends the process some thousands deep (x/type/bounded-
; base), and a call is a step, so the steps are kept below that depth:
; 3,000 ran on macOS arm64, 10,000 did not.
(def %steps 3000)

(def %vector (type-of (Dom element "p")))
(def %function (type-of (fn (_) ())))
(def %node? (fn (_ v) (eq? (type-of v) %vector)))
(def %parent-of? (fn (_ v) (if (%node? v) (List includes? (Dom kind v) (list (lit element) (lit document))) #f)))
(def %event? (fn (_ t) (if (str? t) (List includes? t (list "click" "submit")) #f)))
; Whether X is NODE or above it.
(def %above?
  (fn (self x nd) (match ((null? nd) #f) ((obj-same? x nd) #t) (#t (self x (Dom parent nd))))))

; A page's scripts, as (script-run) answers them: 0 whether any ran, 1
; their log, newest first, 2 what (on) was given, ((TYPE NODE . FN) ...),
; newest first, 3 their bounded base, nil when none ran.
(def script-ran? (fn (_ page) (Vector ref 0 page)))
; What the scripts and the events since have logged, oldest first.
(def script-log (fn (_ page) (List reverse (Vector ref 1 page))))
(def %log! (fn (_ page text) (Vector set! 1 (pair text (Vector ref 1 page)) page)))

; The words a page's scripts get, each (NAME . FN), RAISE raising in the
; page's base, DOC the document, PAGE the page's scripts (script-run),
; which hold the log and what (on) is given.
(def %words
  (fn (_ raise doc page)
    (def no (fn (_ who what) ((fn (_ m) (fn (_) (raise m))) (Str8 append who (Str8 append ": takes " what)))))
    (def a-string (no "log" "a string"))
    (def an-id (no "by-id" "a string"))
    (def a-name (no "by-tag" "a string"))
    (def a-node-text (no "text" "a node"))
    (def attr-args (no "attr" "a string and a node"))
    (def a-node-kids (no "children" "a node"))
    (def a-node-up (no "parent" "a node"))
    (def element-name (no "element" "a string"))
    (def run-text (no "run" "a string"))
    (def text!-args (no "text!" "a string and a node"))
    (def attr!-args (no "attr!" "a string, a string or nil, and an element"))
    (def append!-args (no "append!" "a node not above an element or the document, and that element or document"))
    (def remove!-arg (no "remove!" "a node"))
    (def on-args (no "on" "\"click\" or \"submit\", an element or the document, and a function"))
    (list
      (pair (lit document) doc)
      (pair (lit log) (fn (_ s) (if (str? s) (do (%log! page s) s) (a-string))))
      (pair (lit by-id) (fn (_ id) (if (str? id) (Dom by-id id doc) (an-id))))
      (pair (lit by-tag) (fn (_ n) (if (str? n) (Dom by-tag n doc) (a-name))))
      (pair (lit text) (fn (_ nd) (if (%node? nd) (Dom text nd) (a-node-text))))
      (pair (lit attr) (fn (_ n nd) (if (if (str? n) (%node? nd) #f) (Dom attr n nd) (attr-args))))
      (pair (lit children) (fn (_ nd) (if (%node? nd) (Dom children nd) (a-node-kids))))
      (pair (lit parent) (fn (_ nd) (if (%node? nd) (Dom parent nd) (a-node-up))))
      (pair (lit element) (fn (_ n) (if (str? n) (Dom element n) (element-name))))
      (pair (lit run) (fn (_ s) (if (str? s) (Dom run s) (run-text))))
      (pair (lit text!) (fn (_ s nd) (if (if (str? s) (%node? nd) #f) (Dom text! s nd) (text!-args))))
      (pair (lit attr!)
        (fn (_ n v nd)
          (if (if (str? n) (if (if (null? v) #t (str? v)) (if (%node? nd) (eq? (Dom kind nd) (lit element)) #f) #f) #f)
            ; a copy: an element is found by its own string (browse/doc)
            (Dom attr! n (if (null? v) v (Str8 sub 0 (Str8 length v) v)) nd)
            (attr!-args))))
      (pair (lit append!)
        (fn (_ c nd)
          (if (if (%node? c) (if (%parent-of? nd) (if (eq? (Dom kind c) (lit document)) #f (not (%above? c nd))) #f) #f)
            (Dom append! c nd)
            (append!-args))))
      (pair (lit remove!) (fn (_ nd) (if (%node? nd) (Dom remove! nd) (remove!-arg))))
      (pair (lit on)
        (fn (_ type nd f)
          (if (if (%event? type) (if (%parent-of? nd) (eq? (type-of f) %function) #f) #f)
            (do (Vector set! 2 (pair (pair type (pair nd f)) (Vector ref 2 page)) page) nd)
            (on-args)))))))

; Whether the script element X is one of x-lang's.
(def %x-lang?
  (fn (_ x) ((fn (_ t) (if (str? t) (str=? (Str8 downcase t) "text/x-lang") #f)) (Dom attr "type" x))))

; TEXT's forms, read by this base's reader.  A page's own base reads with
; no error a guard here can catch: text that ends inside a form ends the
; process.  This base's reader raises "Unterminated input" instead, and
; its literal readers only read: none evaluates what it reads.
(def %read (fn (_ text) (Tok read-str (%base) text)))

; A message for a value raised reading or running a script: a string, or
; an error's code, as the reader's "Unterminated input" may arrive.
(def %said
  (fn (_ e)
    (if (str? e) e
      ((fn (_ c) (if (str? c) c "raised a value that is not a string"))
       (guard (_ ()) (Err code-of e))))))

; Run the x-lang scripts of the page TREE, SOURCE answering the text at a
; script's src or nil, and answer the page's scripts, as above.  A script
; whose src does not load is said in the log and not run.  A bounded base
; needs x-lang's assembler lane, and on an engine without one making it
; raises: then no script runs, and the log says why.
(def script-run
  (fn (_ tree source)
    (def scripts (List filter %x-lang? (Dom by-tag "script" tree)))
    (def made (match ((null? scripts) ()) (#t (guard (e (%said e)) (BoundedBase make)))))
    (match
      ((null? scripts) (Vector of #f () () ()))
      ((str? made) (Vector of #f (list (Str8 append "scripts not run: " made)) () ()))
      (#t (do
        (def bb made)
        (def page (Vector of #t () () bb))
        (def raise (bb eval (lit error)))
        (List for-each (fn (_ w) (bb bind (first w) (rest w))) (%words raise tree page))
        (bb steps! %steps)
        (def said (fn (_ n m) (%log! page (Str8 append "script " (%number->str n) ": " m))))
        ((fn (self l n)
           (match
             ((null? l) ())
             (#t
               ((fn (_ src)
                  ((fn (_ text)
                     (match
                       ((null? text) (said n (Str8 append "no script at " src)))
                       (#t (guard (e (said n (%said e)))
                             (List for-each (fn (_ form) (bb eval form)) (%read text)))))
                     (Heap collect)
                     (self (rest l) (+ n 1)))
                   (if (null? src) (Dom text (first l)) (source src))))
                (Dom attr "src" (first l))))))
         scripts 1)
        page)))))

; What PAGE's scripts gave (on) for the event TYPE at ND or above it, in
; the order they are called: ND's first, then its parent's, each node's in
; the order given.
(def %heard
  (fn (_ page type nd)
    (def given (List reverse (List filter (fn (_ h) (str=? (first h) type)) (Vector ref 2 page))))
    (if (null? given) ()
      ((fn (self x)
         (if (null? x) ()
           (List append
             (List map (fn (_ h) (rest (rest h))) (List filter (fn (_ h) (obj-same? (first (rest h)) x)) given))
             (self (Dom parent x)))))
       nd))))

; Whether a script of PAGE hears the event TYPE at the element ND.
(def script-hears? (fn (_ page type nd) (not (null? (%heard page type nd)))))

; The event TYPE at the element ND: each function that hears it called
; with ND, in the page's base.  Answers whether what the browser does next
; is allowed: #f when one of them answered #f.
(def script-event!
  (fn (_ page type nd)
    (def bb (Vector ref 3 page))
    (def fns (%heard page type nd))
    (def allowed (Vector of #t))
    (unless (null? fns) (bb steps! %steps))
    (List for-each
      (fn (_ f)
        (when (eq? (guard (e (do (%log! page (Str8 append type ": " (%said e))) ())) (bb eval (list f nd))) #f)
          (Vector set! 0 #f allowed)))
      fns)
    (Vector ref 0 allowed)))

(provide browse/script script-run script-ran? script-log script-hears? script-event!)
