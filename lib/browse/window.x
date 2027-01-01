; # x-browse -- a terminal browser on x-lang
;
; ## lib/browse/window.x -- a page in a window, or in a browser's tab
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A window shows one page and a status line: no tabs and no side panes.
; The page is laid out in pixels (browse/paint) as wide as the window less
; a margin, its text in the gfx library's faces and its PNG and GIF
; pictures as they are.  The status line is the last thing said, else the
; page's location, and how far down the page the window is.
;
; The keys are the terminal's for moving, for links, for going back, for
; loading again and for the styles: j k, Space f b, d u, g G, Tab p, Enter
; l, h Backspace, r, s, q, and the arrows.  The wheel scrolls, and a click
; on a link or a button is Enter on it: the page's scripts hear it
; (browse/script), then a link is followed, a box or a select changed, a
; form sent (browse/form).  A field that takes text takes the keys until
; Enter or Tab, what they type by the keyboard's own layout, its text on the
; status line as the terminal has it.
;
; (window-run FRONT ...) is the window itself, through Sdl or Web
; (window/sdl, window/web): the picture is kept the window's own size in its
; screen's pixels, asked again every second.  The rest of this file is the
; window's state, which takes events and draws frames with no front.

(module browse/window)

(import x/type/vector)
(import x/sys/posix)
(import x/sys/gc)
(import window/web)
(import x/codec/layout)
(import x/tui/style)
(import x/core/doors int/ int& char->int)
(import x/codec/utf8 utf8-seq-len)
(import gfx/canvas)
(import browse/doc doc-resolve doc-fragment doc-slug doc-load doc-at doc-blocks doc-unstyled doc-title doc-log
  doc-field-index doc-node doc-entry-of doc-form doc-hears? doc-event)
(import browse/form field-type field-name field-value field-form field-changes? form-press form-fill form-chop
  form-post? form-target form-body)
(import browse/paint paint-make paint-surface paint-draw! paint-clear! paint-line-height paint-bar! paint-bar-width)

; A page's margin in points: the body's in a browser's own sheet (HTML,
; 15.3.3 The page: body { margin: 8px }).
(def %margin-points 8)

; Lines a step of the wheel scrolls: the setting Windows and Qt start
; with (WheelScrollLines, QApplication::wheelScrollLines).
(def %wheel-lines 3)

; The window's size in points when it opens, before its own is known:
; SVGA's.
(def %open-width 800)
(def %open-height 600)

; How often the window's size is asked again and what waiting has made is
; collected, in milliseconds, and how
; long the window sleeps with nothing to do, in microseconds: x-chess's
; window's, which this one's loop follows.
(def %size-ms 1000)
(def %idle-us 8000)

(def %bar-style (Style make (lit (reverse)) () ()))

; What a key event says is held (SDL_Keymod): either shift, and caps lock.
(def %shift 3)
(def %caps 8192)

; --- the state ------------------------------------------------------------------

; A window is a vector: 0 its loader, 1 its painter, 2 its canvas, 3 the
; front's named keys, ((NAME . CODE) ...), 4 the page's location, 5 its
; document, 6 its layout, 7 how far down the page and its margins the
; window's top is, 8 the link selected or nil, 9 the last thing said, 10
; whether it was left, 11 whether a frame is owed, 12 whether pages are
; shown in their styles, 13 the pictures asked for, ((LOCATION . CANVAS)
; ...), a canvas nil for one that did not load, 14 the pages before this
; one, ((LOCATION DOCUMENT TOP) ...), 15 its scale, 16 the text being typed
; in the selected field, or nil, 17 whether what is typed next is that
; field's: the key that chose the field types nothing in it.
(def %loader 0) (def %painter 1) (def %canvas 2) (def %keys 3) (def %loc 4) (def %doc 5)
(def %layout 6) (def %top 7) (def %selected 8) (def %message 9) (def %quit 10) (def %dirty 11)
(def %styled 12) (def %pictures 13) (def %back 14) (def %scale 15) (def %typing 16)
(def %typed-in 17)
(def %slots 18)

(def %get (fn (_ w i) (Vector ref i w)))
(def %put! (fn (_ w i v) (Vector set! i v w)))
(def %say! (fn (_ w text) (%put! w %message text) (%put! w %dirty #t)))

(def %err-text
  (fn (_ e)
    (match ((Err err? e) (e msg))
           ((str? e) e)
           (#t (Err code-of e)))))

(def %width (fn (_ w) (first (%get w %canvas))))
(def %margin (fn (_ w) (* (%get w %scale) %margin-points)))
(def %line (fn (_ w) (paint-line-height (%get w %painter))))
; The page's part of the window: all but the status line.
(def %view (fn (_ w) (- (List ref 1 (%get w %canvas)) (%line w))))

; The picture at DESTINATION on the page: an image's own, else the PNG or
; GIF found there, loaded once a page.
(def %picture
  (fn (_ w destination)
    (if (eq? (first (%get w %doc)) (lit image)) (rest (%get w %doc))
      ((fn (_ at)
         ((fn (_ kept)
            (if (null? kept)
              ((fn (_ c) (%put! w %pictures (pair (pair at c) (%get w %pictures))) c)
               (guard (e ())
                 ((fn (_ doc) (if (eq? (first doc) (lit image)) (rest doc) ()))
                  (rest (doc-at at ((%get w %loader) at))))))
              (rest kept)))
          (List find (fn (_ e) (str=? (first e) at)) (%get w %pictures))))
       (doc-resolve (%get w %loc) destination)))))

; The page's blocks: text a code block, an image a paragraph of it, a
; document its own, without their styles when those are off.
(def %blocks
  (fn (_ w)
    (def doc (%get w %doc))
    (match ((eq? (first doc) (lit text)) (list (list (lit code-block) "" (rest doc))))
           ((eq? (first doc) (lit image))
             (list (list (lit paragraph)
                     (list (list (lit image) (%get w %loc) () (list (doc-title (%get w %loc) doc)))))))
           ((%get w %styled) (doc-blocks doc))
           (#t (doc-unstyled (doc-blocks doc))))))

; How far down the window can go: the page and its margins less the view.
(def %bottom
  (fn (_ w)
    ((fn (_ over) (if (< over 0) 0 over))
     (- (+ (Layout height (%get w %layout)) (* 2 (%margin w))) (%view w)))))

(def %go! (fn (_ w top) (%put! w %top (match ((< top 0) 0) ((< (%bottom w) top) (%bottom w)) (#t top))) (%put! w %dirty #t)))

(def %lay-out!
  (fn (_ w)
    (%put! w %layout (Layout make (%blocks w) (- (%width w) (* 2 (%margin w))) (paint-surface (%get w %painter))))
    (%go! w (%get w %top))))

; DOC, found at LOC, is the page, TOP down it.
(def %show!
  (fn (_ w loc doc top)
    (%put! w %loc loc)
    (%put! w %doc doc)
    (%put! w %pictures ())
    (%put! w %selected ())
    (%put! w %typing ())
    (%put! w %top top)
    (%lay-out! w)
    (Heap collect)))

; --- moving ---------------------------------------------------------------------

; The text of LINE, one of the layout's.
(def %line-text
  (fn (_ line)
    (Str8 trim (Str8 join "" (List map (fn (_ run) (if (str? (List ref 2 run)) (List ref 2 run) "")) (List ref 4 line))))))

; How far down the page the text whose slug is FRAG starts, or nil: a line
; of it, or a line and those after it, for a heading that wraps.
(def %heading-top
  (fn (_ w frag)
    ; whether LINES start with the rest of FRAG, TEXT gathered from those before
    (def spells?
      (fn (self text lines)
        (def so-far (Str8 append text (%line-text (first lines))))
        ((fn (_ s)
           (match ((str=? s frag) #t)
                  ((null? (rest lines)) #f)
                  ((if (str=? s "") #t (not (Str8 starts? (Str8 append s "-") frag))) #f)
                  (#t (self (Str8 append so-far " ") (rest lines)))))
         (doc-slug so-far))))
    ((fn (self lines)
       (match ((null? lines) ())
              ((spells? "" lines) (first (first lines)))
              (#t (self (rest lines)))))
     (Layout lines-in (%get w %layout) 0 (Layout height (%get w %layout))))))

; The window put at the heading LOC names after its #, if it names one.
(def %go-heading!
  (fn (_ w loc)
    (def frag (rest (doc-fragment loc)))
    (unless (null? frag)
      ((fn (_ y)
         (if (null? y) (%say! w (Str8 append "no heading #" frag)) (%go! w (+ y (%margin w)))))
       (%heading-top w frag)))))

; LOC opened, asked with MORE, a method and a body, when a form is sent;
; the page shown goes with those to go back to when KEEP is true.
(def %open!
  (fn (_ w loc keep . more)
    ((fn (_ got)
       (unless (null? got)
         (do (when (if keep (not (null? (%get w %doc))) #f)
               (%put! w %back (pair (list (%get w %loc) (%get w %doc) (%get w %top)) (%get w %back))))
             (%put! w %message ())
             (%show! w (first got) (rest got) 0)
             (%go-heading! w (first got)))))
     (guard (e (do (%say! w (Str8 append (%err-text e) ": " loc)) ()))
       (doc-at loc (if (null? more) ((%get w %loader) loc) ((%get w %loader) loc (first more) (List ref 1 more))))))))

(def %back!
  (fn (_ w)
    (if (null? (%get w %back)) (%say! w "nothing to go back to")
      ((fn (_ page)
         (%put! w %back (rest (%get w %back)))
         (%put! w %message ())
         (%show! w (first page) (List ref 1 page) (List ref 2 page)))
       (first (%get w %back))))))

; Link N selected, the window moved the least that shows its first box.
(def %select!
  (fn (_ w n)
    (def box (first (List ref 2 (List ref n (Layout links (%get w %layout))))))
    (def y (+ (List ref 1 box) (%margin w)))
    (%put! w %selected n)
    (match ((< y (%get w %top)) (%go! w y))
           ((< (+ (%get w %top) (%view w)) (+ y (List ref 3 box))) (%go! w (- (+ y (List ref 3 box)) (%view w))))
           (#t (%put! w %dirty #t)))))

; The next link, or with BY -1 the one before, round the page's.
(def %step-link!
  (fn (_ w by)
    (def n (List length (Layout links (%get w %layout))))
    (if (= n 0) (%say! w "no links on this page")
      (%select! w
        (if (null? (%get w %selected)) (if (< by 0) (- n 1) 0)
          ((fn (_ i) (match ((< i 0) (- n 1)) ((= i n) 0) (#t i))) (+ (%get w %selected) by)))))))

; The selected entry, (DESTINATION TITLE BOXES), or nil.
(def %entry
  (fn (_ w) (if (null? (%get w %selected)) () (List ref (%get w %selected) (Layout links (%get w %layout))))))

; The event TYPE at the element ND of the page, when a script hears it:
; the page laid out as the script leaves it, where it was, the selected
; element still selected if it is there, and the last thing logged said.
; Answers unheard when no script hears it, stopped when one answered #f,
; else allowed.
(def %event!
  (fn (_ w type nd)
    (def doc (%get w %doc))
    (if (not (doc-hears? doc type nd)) (lit unheard)
      (do
        (def kept (if (null? (%entry w)) () (doc-node doc (first (%entry w)))))
        ; the log is the page's, so it is counted before
        (def before (List length (doc-log doc)))
        (def got (doc-event doc type nd))
        (def logged (List drop before (doc-log (rest got))))
        (%put! w %doc (rest got))
        (%put! w %selected ())
        (%lay-out! w)
        (%put! w %selected (doc-entry-of (rest got) kept (Layout links (%get w %layout))))
        (unless (null? logged) (%say! w (List last logged)))
        (if (first got) (lit allowed) (lit stopped))))))

; The selected field's number among the document's, the hidden ones
; counted.
(def %field-number (fn (_ w) (doc-field-index (%get w %doc) (first (%entry w)))))

; The page made DOC, one of its fields changed (browse/form): laid out
; again where it was, the same entry selected.
(def %edited! (fn (_ w doc) (%put! w %doc doc) (%lay-out! w)))

; The form of the submit button X, field K, sent; a file it names that
; cannot be read is said, and nothing is sent.
(def %send!
  (fn (_ w x k)
    (def doc (%get w %doc))
    (def to (form-target (%get w %loc) doc x k))
    (if (not (form-post? x)) (%open! w to #t)
      ((fn (_ body) (unless (null? body) (%open! w to #t (lit post) body)))
       (guard (e (do (%say! w (%err-text e)) ())) (form-body doc x k))))))

; The submit button X pressed, HEARD what came of its click: its form sent
; once the form's own event is not stopped, read again from the page as
; that left it; one no longer there sends nothing.
(def %submit!
  (fn (_ w x heard)
    (if (null? (field-form x)) (when (eq? heard (lit unheard)) (%say! w "a button in no form"))
      (unless (eq? (%event! w "submit" (doc-form (%get w %doc) (field-form x))) (lit stopped))
        ((fn (_ l)
           (when (if (null? l) #f (if (str? (first l)) #f (not (null? (field-form (first l))))))
             (%send! w (first l) (%field-number w))))
         (%entry w))))))

; The field X pressed, HEARD what came of its click: a button does what it
; is for, and any other field takes what is typed next.
(def %field!
  (fn (_ w x heard)
    (match ((eq? (field-type x) (lit submit)) (%submit! w x heard))
           ((eq? (field-type x) (lit button))
             (when (eq? heard (lit unheard)) (%say! w "no script hears this button")))
           (#t (do (%put! w %typing (field-value x)) (%put! w %dirty #t))))))

; The selected entry pressed: its click, then what the window does, unless
; a script stopped it or took the entry off the page.  A box or a select
; changes first, so the click finds it changed, and it stays changed.
(def %follow!
  (fn (_ w)
    (match
      ((null? (%entry w)) (%say! w "no link selected: Tab selects one"))
      ((field-changes? (first (%entry w)))
        (do (%edited! w (form-press (%get w %doc) (%field-number w) (first (%entry w))))
            (%event! w "click" (doc-node (%get w %doc) (first (%entry w))))))
      (#t
        ((fn (_ heard)
           (def to (if (null? (%entry w)) () (first (%entry w))))
           (match ((eq? heard (lit stopped)) ())
                  ((null? to) ())
                  ((not (str? to)) (%field! w to heard))
                  ((Str8 starts? "#" to) (%go-heading! w to))
                  (#t (%open! w (doc-resolve (%get w %loc) to) #t))))
         (%event! w "click" (doc-node (%get w %doc) (first (%entry w)))))))))

(def %styles!
  (fn (_ w)
    (%put! w %styled (not (%get w %styled)))
    (%lay-out! w)
    (%say! w (if (%get w %styled) "page styles on" "page styles off"))))

; --- events ---------------------------------------------------------------------

; The key a key-down event E is: a named key's name, a letter's or a
; sign's character as a string, a capital with shift held, or nil.
(def %key-of
  (fn (_ w e)
    (def code (List ref 1 e))
    ; caps lock turns shift over for a letter
    (def shift (not (eq? (= 0 (int& (List ref 2 e) %shift)) (= 0 (int& (List ref 2 e) %caps)))))
    ((fn (_ named)
       (match ((not (null? named)) (first named))
              ((if (< 96 code) (< code 123) #f) (bytes->str (list (if shift (- code 32) code))))
              ((if (< 32 code) (< code 127) #f) (bytes->str (list code)))
              (#t ())))
     (List find (fn (_ p) (= (rest p) code)) (%get w %keys)))))

(def %is? (fn (_ key what) (if (str? what) (if (str? key) (str=? key what) #f) (eq? key what))))
(def %any? (fn (_ key whats) (List any? (fn (_ what) (%is? key what)) whats)))

; --- typing ---------------------------------------------------------------------

; What was typed put in the selected field.
(def %typed!
  (fn (_ w)
    (def text (%get w %typing))
    (%put! w %typing ())
    (%edited! w (form-fill (%get w %doc) (%field-number w) text))))

(def %type! (fn (_ w text) (%put! w %typing text) (%put! w %dirty #t)))

; The key-down event E while a field takes text: Enter keeps it, Tab
; keeps it and moves to the next entry, Escape leaves the field as it was,
; and what the keys type comes as text events.
(def %type-key!
  (fn (_ w e)
    (def key (%key-of w e))
    (def text (%get w %typing))
    (match
      ((%is? key (lit return)) (%typed! w))
      ((%is? key (lit tab)) (do (%typed! w) (%step-link! w 1)))
      ((%is? key (lit escape)) (%type! w ()))
      ((%is? key (lit backspace)) (%type! w (form-chop text)))
      (#t ()))))

; TEXT, typed by the last key or composed by several, put at the end of the
; field that takes it.
(def %text!
  (fn (_ w text)
    (unless (if (null? (%get w %typing)) #t (not (%get w %typed-in)))
      (%type! w (Str8 append (%get w %typing) text)))))

; The status line while a field takes text: its name and the end of the
; text, as much as is no wider than WIDTH.
(def %typing-line
  (fn (_ w width)
    (def name (field-name (first (%entry w))))
    (def p (%get w %painter))
    ((fn (self text)
       (if (if (str=? text "") #t (< (paint-bar-width p text %bar-style) width)) text
         ((fn (_ n) (self (Str8 sub n (- (Str8 length text) n) text)))
          (utf8-seq-len (char->int (Str8 ref 0 text))))))
     (Str8 append (if (null? name) "Text" name) ": " (%get w %typing) "_"))))

; --- the keys of a page ---------------------------------------------------------

(def %key!
  (fn (_ w key)
    (def page (- (%view w) (%line w)))
    (match
      ((%any? key (list "j" (lit down))) (%go! w (+ (%get w %top) (%line w))))
      ((%any? key (list "k" (lit up))) (%go! w (- (%get w %top) (%line w))))
      ((%any? key (list "f" (lit space))) (%go! w (+ (%get w %top) page)))
      ((%is? key "b") (%go! w (- (%get w %top) page)))
      ((%is? key "d") (%go! w (+ (%get w %top) (int/ page 2))))
      ((%is? key "u") (%go! w (- (%get w %top) (int/ page 2))))
      ((%is? key "g") (%go! w 0))
      ((%is? key "G") (%go! w (%bottom w)))
      ((%is? key (lit tab)) (%step-link! w 1))
      ((%is? key "p") (%step-link! w -1))
      ((%any? key (list "l" (lit return) (lit right))) (%follow! w))
      ((%any? key (list "h" (lit backspace) (lit left))) (%back! w))
      ((%is? key "r") (%open! w (%get w %loc) #f))
      ((%is? key "s") (%styles! w))
      ((%is? key "q") (%put! w %quit #t))
      (#t ()))))

; A press at X Y of the window: the link there followed.
(def %press!
  (fn (_ w x y)
    (when (< y (%view w))
      ((fn (_ n)
         ; a press keeps what was typed; that lays the page out again, and
         ; the entry keeps its number
         (unless (null? (%get w %typing)) (%typed! w))
         (unless (null? n) (do (%select! w n) (%follow! w))))
       (Layout link-at (%get w %layout) (- x (%margin w)) (- (+ y (%get w %top)) (%margin w)))))))

; --- what a front asks for ------------------------------------------------------

; A window W by H pixels at SCALE pixels a point, with no page.  LOADER
; answers a location's document, as (doc-load); KEYS are the front's
; named keys, ((NAME . CODE) ...).
(def window-make
  (fn (_ loader keys width height scale)
    (def w (Vector make %slots ()))
    (%put! w %loader loader)
    (%put! w %keys keys)
    (%put! w %scale scale)
    (%put! w %canvas (Canvas make width height))
    (%put! w %painter (paint-make scale (fn (_ destination) (%picture w destination))))
    (%put! w %styled #t)
    (%put! w %top 0)
    (%put! w %dirty #t)
    w))

; The page at LOC shown, the one shown kept to go back to; one that does
; not load is said, and the page stays.
(def window-open! (fn (_ w loc) (%open! w loc #t) w))

; The window made W by H pixels at SCALE pixels a point: the page laid
; out again when its width or the scale is another.
(def window-resize!
  (fn (_ w width height scale)
    (def again (if (= width (%width w)) (not (= scale (%get w %scale))) #t))
    (%put! w %canvas (Canvas make width height))
    (unless (= scale (%get w %scale))
      (do (%put! w %scale scale)
          (%put! w %painter (paint-make scale (fn (_ destination) (%picture w destination))))))
    (%put! w %dirty #t)
    (unless (null? (%get w %doc)) (if again (%lay-out! w) (%go! w (%get w %top))))
    w))

; Event E taken, as (Sdl poll) answers one: a key, a turn of the wheel, a
; press of the left button, the window closed.
(def window-event!
  (fn (_ w e)
    ; what was said stays until the next key or press
    (when (if (%any? (first e) (list (lit key-down) (lit mouse-down))) (not (null? (%get w %message))) #f)
      (%say! w ()))
    (match
      ((%any? (first e) (list (lit quit) (lit close))) (%put! w %quit #t))
      ((null? (%get w %doc)) ())
      ((eq? (first e) (lit key-down))
        (do (%put! w %typed-in (not (null? (%get w %typing))))
            (if (null? (%get w %typing)) (%key! w (%key-of w e)) (%type-key! w e))))
      ((eq? (first e) (lit text)) (%text! w (List ref 1 e)))
      ; a step away from the user is toward the page's top
      ((eq? (first e) (lit mouse-wheel)) (%go! w (- (%get w %top) (* (List ref 2 e) %wheel-lines (%line w)))))
      ((if (eq? (first e) (lit mouse-down)) (eq? (List ref 1 e) (lit left)) #f)
        (do (%put! w %typed-in #t) (%press! w (List ref 2 e) (List ref 3 e))))
      (#t ()))
    w))

(def window-quit? (fn (_ w) (%get w %quit)))
(def window-dirty? (fn (_ w) (%get w %dirty)))
(def window-location (fn (_ w) (%get w %loc)))
(def window-message (fn (_ w) (%get w %message)))
(def window-top (fn (_ w) (%get w %top)))
(def window-selected (fn (_ w) (%get w %selected)))
(def window-typing (fn (_ w) (%get w %typing)))

; How far down the page the window is: all of it, or a percentage.
(def %place
  (fn (_ w)
    (if (= (%bottom w) 0) "all"
      (Str8 append (%number->str (int/ (* 100 (%get w %top)) (%bottom w))) "%"))))

; The window drawn: its canvas, (WIDTH HEIGHT REGION).
(def window-frame!
  (fn (_ w)
    (def c (%get w %canvas))
    (def p (%get w %painter))
    (paint-clear! c)
    (unless (null? (%get w %doc))
      (paint-draw! p c (%get w %layout) (%margin w) 0 (- (%width w) (* 2 (%margin w))) (%view w)
                   (- (%get w %top) (%margin w)) (%get w %selected)))
    (paint-bar! p c 0 (%view w) (%width w)
                (match ((not (null? (%get w %message))) (%get w %message))
                       ((not (null? (%get w %typing))) (%typing-line w (- (%width w) (paint-bar-width p (Str8 append (%place w) "    ") %bar-style))))
                       ((null? (%get w %loc)) "")
                       (#t (%get w %loc)))
                %bar-style)
    (unless (null? (%get w %doc))
      ((fn (_ place)
         ((fn (_ wide) (paint-bar! p c (- (%width w) wide) (%view w) wide place %bar-style))
          (+ (paint-bar-width p place %bar-style) (* 2 (paint-bar-width p " " %bar-style)))))
       (%place w)))
    (%put! w %dirty #f)
    c))

; --- the window -----------------------------------------------------------------

(def %ms (fn (_) ((fn (_ t) (+ (* 1000 (first t)) (int/ (rest t) 1000))) (Sys time-of-day))))

; The front's window WIN in its screen's pixels: (WIDTH HEIGHT SCALE), or
; nil from a front that cannot say.
(def %fit
  (fn (_ front win)
    (guard (e ())
      ((fn (_ size scale) (list (* scale (first size)) (* scale (List ref 1 size)) scale))
       (front size win) (front density win)))))

; A front's next event: Web's mouse is in the picture's pixels already.
(def %poll (fn (_ front win) (if (eq? front Web) (Web poll) (front poll win))))

; The first of LOCS in a window through FRONT, Sdl or Web, until it is
; left: nil, or what went wrong.  LOADER answers a location's document.
(def window-run
  (fn (_ front locs loader)
    (def win (Vector of (front scaling! (front open "x-browse" %open-width %open-height 1) (lit fit))))
    (front text! (Vector ref 0 win) #t)
    (def w (window-make loader (front keys) %open-width %open-height 1))
    (def checked (Vector of 0))
    ; the picture made the window's size when that is another
    (def fit!
      (fn (_)
        (Vector set! 0 (%ms) checked)
        ((fn (_ s)
           (unless (if (null? s) #t (if (= (first s) (%width w)) (= (List ref 1 s) (List ref 1 (%get w %canvas))) #f))
             (do (Vector set! 0 (front picture! (Vector ref 0 win) (first s) (List ref 1 s)) win)
                 (window-resize! w (first s) (List ref 1 s) (List ref 2 s)))))
         (%fit front (Vector ref 0 win)))))
    (def events!
      (fn (self) ((fn (_ e) (unless (null? e) (do (window-event! w e) (self)))) (%poll front (Vector ref 0 win)))))
    (def failed
      (guard (e e)
        (do (fit!)
            (window-open! w (first locs))
            ((fn (self)
               (events!)
               ; x collects only when asked, and each wait makes some thousands of objects
               (when (< %size-ms (- (%ms) (Vector ref 0 checked))) (do (fit!) (Heap collect)))
               (unless (window-quit? w)
                 (do (if (window-dirty? w)
                       ; and after a frame, with nothing waiting
                       (do (front show! (Vector ref 0 win) (List ref 2 (window-frame! w))) (Heap collect))
                       (Sys usleep %idle-us))
                     (self))))))
            ())))
    (front close (Vector ref 0 win))
    failed))

(provide browse/window window-make window-open! window-resize! window-event! window-frame! window-quit?
  window-dirty? window-location window-message window-top window-selected window-typing window-run)
