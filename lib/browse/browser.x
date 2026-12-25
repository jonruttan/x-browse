; # x-browse -- a terminal browser on x-lang
;
; ## lib/browse/browser.x -- tabs of documents, the keys, and what is drawn
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A browser holds tabs (x/tui/tabs), each a window on a document, and
; beside each tab where its document is and the documents it came from.
; It takes keys as x/repl/term's (Term key) decodes them and draws on a
; screen (x/tui/screen): the tab bar on the first row, the current tab's
; window below it, and on the last row the selected link, the location,
; a message, or a question being typed: a location to open, text to
; search for, or a field's text.  Nothing here touches a terminal, so a
; spec drives it with keys and reads the screen back.
;
; A form's fields are selected as links are.  Enter on a text field asks
; for its text, on a file field for the path of the file to send, on a
; checkbox or radio button turns it on or off, on a select moves to its
; next option, and on a submit button sends the form: by GET as its
; action with the fields as the query, by POST through the loader with
; them as the body, a multipart one with its files when the form's
; encoding is multipart.  A field's value lives in the tab's
; document, whose field inline is rewritten, so going back finds the
; values as they were left.
;
; An image is a document as a page is, kept in the tab's history, its
; page empty: the screen's cells hold a style a cell, not 24-bit colour,
; so (browse-pictures B COLOURS) answers the image as lines of text and
; escapes, fitted to the window, for the terminal to be given after the
; screen.  An image linked from a page is opened by Enter on its link,
; and the back keys return from it.
;
; With images inline (i turns them on and off, for every tab), laying a
; page out loads each image it names, once a location, and below each
; one that is an image the page keeps empty lines, as many as its picture
; is tall: the picture fitted to the page's width and a row short of the
; window.  Its brackets stay a link to it.  (browse-pictures B COLOURS)
; answers the lines of those pictures that are in the window, each with
; its row.  An image that does not load stays its brackets alone.
;
; An HTML page is shown in its styles (see browse/doc): s turns them off
; and on, for every tab.  Off, its text is in the terminal's own colours
; and weight; what the styles hide stays hidden.
;
; Documents are loaded by the browser's loader, (doc-load LOC) unless
; one is given, and (LOADER LOC post BODY) for a form sent by POST, BODY
; a query or a multipart (RUN . CONTENT-TYPE): a
; spec loads from a list instead.

(module browse/browser)

(import x/type/vector)
(import x/codec/utf8 utf8-cp-at utf8-width)
(import x/tui/width char-width text-width)
(import x/tui/style)
(import x/tui/screen)
(import x/tui/page)
(import x/tui/window)
(import x/tui/tabs)
(import x/tui/picture)
(import x/type/path)
(import x/sys/file)
(import x/tui/panes)
(import tui/tile Tile)
(import tui/bar Bar)
(import browse/doc doc-resolve doc-fragment doc-slug doc-load doc-at doc-blocks doc-unstyled doc-title doc-query doc-multipart
  doc-map-fields doc-field-index doc-entry-of doc-node doc-form doc-hears? doc-event doc-log)
(import browse/side side-left side-right side-backlinks side-linking)

; A browser is a vector: 0 the tabs, 1 each tab's state in the tabs'
; order, 2 rows, 3 columns, 4 the message shown, 5 the question being
; asked, 6 whether to quit, 7 the loader, 8 whether the screen is to be
; drawn whole, 9 the text last searched for, 10 the line it was found
; on, or nil, 11 the pictures drawn so far, ((COLS COLOURS) . ((DOC
; ROWS LINES) ...)), 12 whether images are inline, 13 the images loaded
; for pages, ((LOCATION . DOCUMENT) ...), the document nil for one that
; did not load or is not an image, 14 the panes (x/tui/panes), 15 and
; 16 the left and right sides' windows, 17 the bookmarks, ((LOCATION .
; TITLE) ...), 18 the locations opened, newest first, 19 the links of the
; pages under the root as (side-backlinks) answers them, or #f before
; they are looked for, 20 the root, the directory the files are under,
; 21 its directories shown open, 22 the file the bookmarks are kept in,
; or nil, 23 and 24 what the left and right sides were made from, 25
; whether pages are shown in their styles.  A tab's state is a vector: 0 the location, 1 the
; document, 2 the history, newest first, each (LOCATION DOCUMENT TOP
; SELECTED).  A question is (WHAT . TEXT): WHAT here or tab for a
; location to open there, search, or field for the selected field's text.
(import x/core/doors int/ int&)
(def %min (fn (_ a b) (if (< a b) a b)))

(def %get (fn (_ b k) (Vector ref k b)))
(def %put! (fn (_ b k x) (Vector set! k x b)))
(def %tabs (fn (_ b) (%get b 0)))
(def %rows (fn (_ b) (%get b 2)))
(def %cols (fn (_ b) (%get b 3)))
(def %body-rows (fn (_ b) (if (< (%rows b) 3) 1 (- (%rows b) 2))))
(def %say! (fn (_ b text) (%put! b 4 text)))

(def %index (fn (_ b) (Tabs index (%tabs b))))
(def %window (fn (_ b) (Tabs current (%tabs b))))
(def %state (fn (_ b) (if (< (%index b) 0) () (List ref (%index b) (%get b 1)))))
(def %panes (fn (_ b) (%get b 14)))
; The main pane's first column and its width, as the panes divide the
; columns: what a page is laid out at.
(def %main-of
  (fn (_ b) (rest (List find (fn (_ c) (eq? (first c) (lit main))) (Panes columns (%panes b) (%cols b))))))
(def %main-col (fn (_ b) (first (%main-of b))))
(def %main-cols (fn (_ b) (List ref 1 (%main-of b))))

; --- pictures ----------------------------------------------------------------

; The rows an inline picture may take: a row short of the window.
(def %inline-rows (fn (_ b) (if (< (%body-rows b) 2) 1 (- (%body-rows b) 1))))

; The image at LOC for a page, loaded once: its document, or nil.
(def %inline-image
  (fn (_ b loc)
    (def known (Assoc find loc (%get b 13)))
    (if (not (null? known)) (rest known)
      ((fn (_ doc)
         (%put! b 13 (pair (pair loc doc) (%get b 13)))
         doc)
       (guard (e ())
         ((fn (_ got) (if (eq? (first (rest got)) (lit image)) (rest got) ()))
          (doc-at loc ((%get b 7) loc))))))))

; Image document DOC's picture ROWS rows at most, the window's width, in
; COLOURS: its lines, made once a size.
(def %picture
  (fn (_ b doc rows colours)
    (def key (list (%main-cols b) colours))
    (unless (if (null? (%get b 11)) #f (equal? (first (%get b 11)) key)) (%put! b 11 (pair key ())))
    (def made (List find (fn (_ e) (if (same? (first e) doc) (= (List ref 1 e) rows) #f)) (rest (%get b 11))))
    (if (not (null? made)) (List ref 2 made)
      ((fn (_ lines)
         (%put! b 11 (pair key (pair (list doc rows lines) (rest (%get b 11)))))
         lines)
       (Picture lines (rest doc) (%main-cols b) rows colours)))))

; The rows image document DOC takes inline.
(def %picture-height
  (fn (_ b doc)
    ((fn (_ size) (int/ (+ (List ref 1 size) 1) 2))
     (Picture fit (List ref 1 doc) (List ref 2 doc) (%main-cols b) (%inline-rows b)))))

; BLOCKS with each image, of LOC's page, that loads followed by empty
; lines for its picture, its title the mark that files it as a picture.
(def %with-pictures
  (fn (_ b loc blocks)
    (def inlines
      (fn (self xs)
        (List flat-map
          (fn (_ x)
            (match
              ((str? x) (list x))
              ((eq? (first x) (lit image))
                ((fn (_ doc)
                   (if (null? doc) (list x)
                     (pair (list (lit image) (List ref 1 x) (lit picture) (List ref 3 x))
                           (List map (fn (_ k) (list (lit hardbreak))) (List range 0 (+ (%picture-height b doc) 1))))))
                 (%inline-image b (doc-resolve loc (List ref 1 x)))))
              ((eq? (first x) (lit link)) (list (list (lit link) (List ref 1 x) (List ref 2 x) (self (List ref 3 x)))))
              ((eq? (first x) (lit styled)) (list (list (lit styled) (List ref 1 x) (self (List ref 2 x)))))
              ((match ((eq? (first x) (lit emph)) #t) ((eq? (first x) (lit strong)) #t) (#t #f))
                (list (list (first x) (self (List ref 1 x)))))
              (#t (list x))))
          xs)))
    ((fn (self bs)
       (List map
         (fn (_ blk)
           (match
             ((eq? (first blk) (lit heading)) (list (lit heading) (List ref 1 blk) (inlines (List ref 2 blk))))
             ((eq? (first blk) (lit paragraph)) (list (lit paragraph) (inlines (List ref 1 blk))))
             ((eq? (first blk) (lit block-quote)) (list (lit block-quote) (self (List ref 1 blk))))
             ((eq? (first blk) (lit list))
               (list (lit list) (List ref 1 blk) (List ref 2 blk) (List ref 3 blk)
                     (List map (fn (_ item) (self item)) (List ref 4 blk))))
             (#t blk)))
         bs))
     blocks)))

; DOC's blocks as B shows them: without their styles when those are off.
(def %shown-blocks
  (fn (_ b doc) (if (%get b 25) (doc-blocks doc) (doc-unstyled (doc-blocks doc)))))

; DOC, at LOC, laid out for B: an image's page empty, a page's images
; inline when they are on.
(def %page
  (fn (_ b loc doc)
    (match ((eq? (first doc) (lit text)) (Page text (rest doc) (%main-cols b)))
           ((eq? (first doc) (lit image)) (Page text "" (%main-cols b)))
           ((%get b 12) (Page markdown (%with-pictures b loc (%shown-blocks b doc)) (%main-cols b)))
           (#t (Page markdown (%shown-blocks b doc) (%main-cols b))))))

(def %err-text
  (fn (_ e)
    (match ((Err err? e) (e msg))
           ((str? e) e)
           (#t ((fn (_ c s) (if (str=? s "") c (Str8 append c ": " s))) (Err code-of e) (Err subject-of e))))))

; The line of the window's page whose text has the slug FRAG, or nil.
(def %anchor
  (fn (_ page frag)
    (def n (Page count page))
    ((fn (self i)
       (match ((= i n) ())
              ((str=? (doc-slug (Page line-text page i)) frag) i)
              (#t (self (+ i 1)))))
     0)))

(def %go-fragment!
  (fn (_ b w loc)
    (def frag (rest (doc-fragment loc)))
    (unless (null? frag)
      ((fn (_ line)
         (if (null? line) (%say! b (Str8 append "no heading #" frag))
           (Window go w line (%body-rows b))))
       (%anchor (Window page w) frag)))))

; LOC's document, asked with MORE (a method and a body, or nothing), as
; (LOCATION . DOCUMENT), the location where it came from; nil with the
; reason said.
(def %load
  (fn (_ b loc more)
    (guard (e (do (%say! b (Str8 append (%err-text e) ": " loc)) ()))
      (doc-at loc (if (null? more) ((%get b 7) loc) ((%get b 7) loc (first more) (List ref 1 more)))))))

(def %show!
  (fn (_ b w loc doc top selected)
    (Window show w (%page b loc doc) (%body-rows b))
    (Window retitle w (doc-title loc doc))
    (Window go w top (%body-rows b))
    (Window select w selected (%body-rows b))))

; LOC opened: WHERE here replaces the current tab's document, keeping
; the one it had in the tab's history; tab adds a tab for it.  MORE, a
; method and a body, sends a form.  Answers whether it opened.
(def browse-open!
  (fn (_ b asked where . more)
    (def got (%load b asked more))
    (unless (null? got)
      (do
        (def loc (first got))
        (def doc (rest got))
        (%put! b 18 (pair loc (List filter (fn (_ l) (not (str=? l loc))) (%get b 18))))
        (if (if (eq? where (lit tab)) #t (< (%index b) 0))
          (do (def w (Window make (doc-title loc doc) (%page b loc doc)))
              (Tabs add (%tabs b) w)
              (%put! b 1 (List append (%get b 1) (list (Vector of loc doc ()))))
              (%go-fragment! b w loc))
          (do (def s (%state b))
              (def w (%window b))
              (Vector set! 2 (pair (list (Vector ref 0 s) (Vector ref 1 s) (Window top w) (Window selected w))
                                   (Vector ref 2 s))
                      s)
              (Vector set! 0 loc s)
              (Vector set! 1 doc s)
              (%show! b w loc doc 0 ())
              (%go-fragment! b w loc)))))
    (not (null? got))))

(def %back!
  (fn (_ b)
    (def s (%state b))
    (if (null? (Vector ref 2 s)) (%say! b "nothing to go back to")
      ((fn (_ h)
         (Vector set! 2 (rest (Vector ref 2 s)) s)
         (Vector set! 0 (List ref 0 h) s)
         (Vector set! 1 (List ref 1 h) s)
         (%show! b (%window b) (List ref 0 h) (List ref 1 h) (List ref 2 h) (List ref 3 h)))
       (first (Vector ref 2 s))))))

(def %reload!
  (fn (_ b)
    (def s (%state b))
    (def got (%load b (Vector ref 0 s) ()))
    (unless (null? got)
      (do (Vector set! 0 (first got) s)
          (Vector set! 1 (rest got) s)
          ((fn (_ w) (%show! b w (first got) (rest got) (Window top w) (Window selected w))) (%window b))))))

; Every tab whose document is at LOC loaded again where it stands, its
; top line and selected link kept: for a document that grows as it is
; read, standard input's.  The history is left as it is.
(def browse-refresh!
  (fn (_ b loc)
    ((fn (self k states)
       (unless (null? states)
         (do (when (str=? (Vector ref 0 (first states)) loc)
               ((fn (_ got w)
                  (unless (null? got)
                    (do (Vector set! 1 (rest got) (first states))
                        (%show! b w loc (rest got) (Window top w) (Window selected w)))))
                (%load b loc ()) (Tabs window (%tabs b) k)))
             (self (+ k 1) (rest states)))))
     0 (%get b 1))))

; --- fields ------------------------------------------------------------------

; A field inline, (field TYPE NAME VALUE ON OPTIONS FORM) as x/codec/html
; answers one: its parts, and a copy with one changed.
(def %f-type (fn (_ f) (List ref 1 f)))
(def %f-name (fn (_ f) (List ref 2 f)))
(def %f-value (fn (_ f) (List ref 3 f)))
(def %f-on (fn (_ f) (List ref 4 f)))
(def %f-options (fn (_ f) (List ref 5 f)))
(def %f-form (fn (_ f) (List ref 6 f)))
(def %f-with-value
  (fn (_ f v) (list (lit field) (%f-type f) (%f-name f) v (%f-on f) (%f-options f) (%f-form f))))
(def %f-with-on
  (fn (_ f on) (list (lit field) (%f-type f) (%f-name f) (%f-value f) on (%f-options f) (%f-form f))))
(def %f-form-index (fn (_ f) (if (null? (%f-form f)) () (first (%f-form f)))))

; DOC with BLOCKS in place of its own.
(def %with-blocks
  (fn (_ doc blocks)
    (if (if (eq? (first doc) (lit html)) #t (eq? (first doc) (lit pdf)))
      (pair (first doc) (pair (first (rest doc)) blocks))
      (pair (lit markdown) blocks))))

; The selected field's number among the document's fields, the hidden ones
; counted: the page files no entry for one of those.
(def %field-ordinal
  (fn (_ b) (doc-field-index (Vector ref 1 (%state b)) (first (Window link (%window b))))))

; The current tab's document with its fields mapped through F, shown
; again where it was, the selection kept.
(def %edit-fields!
  (fn (_ b f)
    (def s (%state b))
    (def w (%window b))
    (def doc (%with-blocks (Vector ref 1 s) (doc-map-fields (doc-blocks (Vector ref 1 s)) f)))
    (Vector set! 1 doc s)
    (%show! b w (Vector ref 0 s) doc (Window top w) (Window selected w))))

; Whether Y is a radio button of X's group: the same name in the same form.
(def %same-group?
  (fn (_ x y)
    (match ((not (eq? (%f-type y) (lit radio))) #f)
           ((null? (%f-name x)) #f)
           ((null? (%f-name y)) #f)
           ((not (str=? (%f-name x) (%f-name y))) #f)
           (#t (eq? (%f-form-index x) (%f-form-index y))))))

; The value of the option after F's, the first after the last.
(def %next-option
  (fn (_ f)
    (def opts (%f-options f))
    (if (null? opts) (%f-value f)
      ((fn (self os)
         (match ((null? os) (first (first opts)))
                ((str=? (first (first os)) (%f-value f))
                  (if (null? (rest os)) (first (first opts)) (first (first (rest os)))))
                (#t (self (rest os)))))
       opts))))

; What the form numbered FORM sends from BLOCKS: its named fields in
; order, a checkbox or radio button only when on, a type=button never, a
; submit button only the
; one pressed, field PRESSED.  Each is (NAME . VALUE), but a file field is
; (NAME PATH) when the form is MULTIPART, its file sent whole, and else
; (NAME . FILE), the file's name alone, as a browser sends it.
(def %form-params
  (fn (_ blocks form pressed multipart)
    (def out (Vector of ()))
    (def add! (fn (_ p) (Vector set! 0 (pair p (Vector ref 0 out)) out)))
    (doc-map-fields blocks
      (fn (_ j y)
        (when (if (null? (%f-name y)) #f (eq? (%f-form-index y) form))
          ((fn (_ t)
             (match ((eq? t (lit button)) ())
                    ((eq? t (lit submit)) (when (= j pressed) (add! (pair (%f-name y) (%f-value y)))))
                    ((match ((eq? t (lit checkbox)) #t) (#t (eq? t (lit radio))))
                      (when (%f-on y) (add! (pair (%f-name y) (%f-value y)))))
                    ((eq? t (lit file))
                      (add! (if multipart (list (%f-name y) (%f-value y))
                              (pair (%f-name y) (if (str=? (%f-value y) "") "" (Path basename (%f-value y)))))))
                    (#t (add! (pair (%f-name y) (%f-value y))))))
           (%f-type y)))
        y))
    (List reverse (Vector ref 0 out))))

; Whether FORM, (INDEX ACTION METHOD ENCODING), is sent by POST as
; multipart, the encoding that carries files.
(def %multipart?
  (fn (_ form)
    (if (eq? (List ref 2 form) (lit post)) (eq? (List ref 3 form) (lit multipart)) #f)))

; URL with PARAMS as its query, in place of any it has.
(def %with-query
  (fn (_ url params)
    (def q (Str8 index-of "?" url))
    (Str8 append (if (null? q) url (Str8 sub 0 q url)) "?" (doc-query params))))

; Where the form of the submit button X, field PRESSED, sends: its
; action resolved against the document, with the query for GET.
(def %form-target
  (fn (_ b x pressed)
    (def form (%f-form x))
    (def action (first (doc-fragment (doc-resolve (Vector ref 0 (%state b)) (List ref 1 form)))))
    (if (eq? (List ref 2 form) (lit post)) action
      (%with-query action (%form-params (doc-blocks (Vector ref 1 (%state b))) (first form) pressed #f)))))

; The body the form of X sends by POST, button K pressed: a query, or a
; multipart body with its files; nil, said on the status line, when a
; file it names cannot be read.
(def %form-body
  (fn (_ b x k)
    (def form (%f-form x))
    (def multipart (%multipart? form))
    (def params (%form-params (doc-blocks (Vector ref 1 (%state b))) (first form) k multipart))
    (if (not multipart) (doc-query params)
      (guard (e (do (%say! b (%err-text e)) ()))
        (doc-multipart params)))))

; The form of the submit button X, field K, sent.
(def %send!
  (fn (_ b x k where)
    (def form (%f-form x))
    (match ((eq? (List ref 2 form) (lit post))
             ((fn (_ body) (unless (null? body) (browse-open! b (%form-target b x k) where (lit post) body)))
              (%form-body b x k)))
           (#t (browse-open! b (%form-target b x k) where)))))

; --- events ------------------------------------------------------------------

; The element of the selected entry, nil when no script ran.
(def %pressed
  (fn (_ b)
    (def l (Window link (%window b)))
    (if (null? l) () (doc-node (Vector ref 1 (%state b)) (first l)))))

; The event TYPE at the element ND of the current document, when a script
; hears it: the page shown as the script leaves it, where it was, the
; selected element still selected if it is there, and the last thing
; logged said.  Answers unheard when no script hears it, stopped when one
; answered #f, else allowed.
(def %event!
  (fn (_ b type nd)
    (def s (%state b))
    (def doc (Vector ref 1 s))
    (if (not (doc-hears? doc type nd)) (lit unheard)
      (do
        (def w (%window b))
        (def kept (%pressed b))
        ; the log is the page's, so it is counted before
        (def before (List length (doc-log doc)))
        (def got (doc-event doc type nd))
        (def after (rest got))
        (def logged (List drop before (doc-log after)))
        (Vector set! 1 after s)
        (%show! b w (Vector ref 0 s) after (Window top w) ())
        (Window select w (doc-entry-of after kept (Page links (Window page w))) (%body-rows b))
        (unless (null? logged) (%say! b (List last logged)))
        (if (first got) (lit allowed) (lit stopped))))))

; What the browser does with the selected entry, HEARD what came of its
; click: a form's button sends its form once the form's own event is not
; stopped, read again from the page as that left it; one no longer there
; sends nothing.
(def %submit!
  (fn (_ b x where heard)
    (def form (%f-form x))
    (if (null? form) (when (eq? heard (lit unheard)) (%say! b "a button in no form"))
      (unless (eq? (%event! b "submit" (doc-form (Vector ref 1 (%state b)) form)) (lit stopped))
        ((fn (_ l)
           (when (if (null? l) #f (if (str? (first l)) #f (not (null? (%f-form (first l))))))
             (%send! b (first l) (%field-ordinal b) where)))
         (Window link (%window b)))))))

; Enter on the selected field X, HEARD what came of its click.
(def %act-field!
  (fn (_ b x where heard)
    (def k (%field-ordinal b))
    (def t (%f-type x))
    (match
      ((eq? t (lit checkbox)) (%edit-fields! b (fn (_ j y) (if (= j k) (%f-with-on y (not (%f-on y))) y))))
      ((eq? t (lit radio))
        (%edit-fields! b (fn (_ j y) (match ((= j k) (%f-with-on y #t)) ((%same-group? x y) (%f-with-on y #f)) (#t y)))))
      ((eq? t (lit select)) (%edit-fields! b (fn (_ j y) (if (= j k) (%f-with-value y (%next-option y)) y))))
      ((eq? t (lit submit)) (%submit! b x where heard))
      ((eq? t (lit button)) (when (eq? heard (lit unheard)) (%say! b "no script hears this button")))
      (#t (%put! b 5 (pair (lit field) (%f-value x)))))))

; What the status line says of the selected field X: what it is and its
; name, or for a submit button where its form sends.
(def %describe
  (fn (_ b x)
    (def t (%f-type x))
    (def named (if (null? (%f-name x)) "" (Str8 append " \"" (%f-name x) "\"")))
    (match
      ((eq? t (lit submit))
        (if (null? (%f-form x))
          (if (doc-hears? (Vector ref 1 (%state b)) "click" (%pressed b)) "button" "a button in no form")
          (Str8 append (if (eq? (List ref 2 (%f-form x)) (lit post)) "POST " "") (%form-target b x (%field-ordinal b)))))
      ((eq? t (lit button)) (Str8 append "button" named))
      ((eq? t (lit checkbox)) (Str8 append "checkbox" named))
      ((eq? t (lit radio)) (Str8 append "radio button" named))
      ((eq? t (lit select)) (Str8 append "select" named))
      ((eq? t (lit textarea)) (Str8 append "text area" named))
      ((eq? t (lit password)) (Str8 append "password field" named))
      ((eq? t (lit file)) (Str8 append "file field" named))
      (#t (Str8 append "text field" named)))))

; Where the selected link goes, or what the selected field is; nil with
; none selected.
(def %target
  (fn (_ b)
    (def l (Window link (%window b)))
    (match ((null? l) ())
           ((str? (first l)) (doc-resolve (Vector ref 0 (%state b)) (first l)))
           (#t (%describe b (first l))))))

; Whether Enter changes the field X in place.
(def %changes? (fn (_ x) (if (str? x) #f (List includes? (%f-type x) (list (lit checkbox) (lit radio) (lit select))))))

; Enter on the selected entry: its click, then what the browser does,
; unless a script stopped it.  A box or a select changes first, so the
; click finds it changed, and it stays changed.
(def %follow!
  (fn (_ b where)
    (def l (Window link (%window b)))
    (match
      ((null? l) (%say! b "no link selected"))
      ((%changes? (first l)) (do (%act-field! b (first l) where (lit unheard)) (%event! b "click" (%pressed b))))
      (#t ((fn (_ heard) (unless (eq? heard (lit stopped)) (%go! b where heard))) (%event! b "click" (%pressed b)))))))

; Where the selected entry goes, once clicked; nothing when a script took
; it off the page.
(def %go!
  (fn (_ b where heard)
    (def l (Window link (%window b)))
    (match
      ((null? l) ())
      ((not (str? (first l))) (%act-field! b (first l) where heard))
      ((if (eq? where (lit here)) (Str8 starts? "#" (first l)) #f)
        (%go-fragment! b (%window b) (first l)))
      (#t (browse-open! b (doc-resolve (Vector ref 0 (%state b)) (first l)) where)))))

(def %close!
  (fn (_ b)
    (if (< (Tabs count (%tabs b)) 2) (%say! b "the last tab stays open: q quits")
      ((fn (_ k)
         (%put! b 1 (List append (List take k (%get b 1)) (List drop (+ k 1) (%get b 1))))
         (Tabs close (%tabs b) k))
       (%index b)))))

; Every tab laid out again.
(def %lay-out!
  (fn (_ b)
    (%put! b 8 #t)
    ((fn (self k states)
       (unless (null? states)
         (do (Window show (Tabs window (%tabs b) k)
               (%page b (Vector ref 0 (first states)) (Vector ref 1 (first states))) (%body-rows b))
             (self (+ k 1) (rest states)))))
     0 (%get b 1))))

; Every tab laid out again, ROWS by COLS.
(def browse-resize!
  (fn (_ b rows cols)
    (%put! b 2 rows)
    (%put! b 3 cols)
    (%lay-out! b)))

; Images inline turned on or off, every tab laid out again.
(def %inline!
  (fn (_ b)
    (%put! b 12 (not (%get b 12)))
    (%lay-out! b)
    (%say! b (if (%get b 12) "images inline" "images as links"))))

; The pages' styles turned on or off, every tab laid out again.
(def %styles!
  (fn (_ b)
    (%put! b 25 (not (%get b 25)))
    (%lay-out! b)
    (%say! b (if (%get b 25) "page styles on" "page styles off"))))

(def browse-make
  (fn (_ rows cols . loader)
    (def b (Vector make 26 ()))
    (%put! b 25 #t)
    (%put! b 0 (Tabs make))
    (%put! b 2 rows)
    (%put! b 3 cols)
    (%put! b 6 #f)
    (%put! b 12 #f)
    (%put! b 7 (if (null? loader) doc-load (first loader)))
    (%put! b 8 #t)
    (%put! b 14 (Panes make))
    (%put! b 15 (Window make "" (Page text "" 1)))
    (%put! b 16 (Window make "" (Page text "" 1)))
    (%put! b 19 #f)
    (%put! b 20 ".")
    b))

; --- the sides ---------------------------------------------------------------
;
; The left side organises and the right is about the page shown (see
; browse/side).  [ shows or hides the left and ] the right; a side shown
; takes the focus, and w moves it to the next pane shown.  With a side's
; focus its keys move in it and Enter follows its link; any other key is
; the page's.  A side is made again when what it shows has changed, its
; place in it kept.  The backlinks are looked for the first time the
; right side is drawn, and again on r.
;
; A side's first row is its title bar (tui/bar), reversed, and bold while
; the side has the focus.  The rest of its rows show its page.

(def %side-window (fn (_ b pane) (%get b (if (eq? pane (lit left)) 15 16))))
(def %side-rows (fn (_ b) (if (< (%body-rows b) 2) 1 (- (%body-rows b) 1))))
(def %side-title (fn (_ pane) (if (eq? pane (lit left)) "Index" "This page")))
(def %focused-title (Style make (lit (bold reverse)) () ()))
(def %title (Style make (lit (reverse)) () ()))
(def %draw-side!
  (fn (_ b pane sub)
    (Tile draw (Bar line (Screen cols sub) (%side-title pane) () ()
                 (if (eq? (Panes focus (%panes b)) pane) %focused-title %title))
      sub 0 0)
    (Window draw (%side-window b pane) sub 1 (%side-rows b))))
(def %tab-list
  (fn (_ b)
    (List map (fn (_ k) (pair (Window title (Tabs window (%tabs b) k)) (= k (%index b))))
      (List range 0 (Tabs count (%tabs b))))))
; What the side PANE, COLS wide, is made from: when it is the same as
; last time the side is not made again.  The right side's page is
; compared by being the same object.
(def %side-key
  (fn (_ b pane cols)
    (if (eq? pane (lit left))
      (list cols (%tab-list b) (%get b 17) (%get b 18) (%get b 20) (%get b 21))
      (list cols (browse-location b) (if (null? (%state b)) () (Vector ref 1 (%state b))) (%get b 19)))))
(def %same-key?
  (fn (_ pane a b)
    (match ((null? a) #f)
           ((eq? pane (lit left)) (equal? a b))
           (#t (if (= (first a) (first b))
                 (if (equal? (List ref 1 a) (List ref 1 b))
                   (if (same? (List ref 2 a) (List ref 2 b)) (same? (List ref 3 a) (List ref 3 b)) #f) #f) #f)))))
(def %side-blocks
  (fn (_ b pane)
    (if (eq? pane (lit left))
      (side-left (%tab-list b) (%get b 17) (%get b 18) (%get b 20) (%get b 21))
      (if (null? (%state b)) ()
        (do (when (not (%get b 19)) (%put! b 19 (side-backlinks (%get b 20) (%get b 7))))
            (side-right (browse-location b) (Vector ref 1 (%state b)) (side-linking (%get b 19) (browse-location b))))))))
(def %sync-side!
  (fn (_ b pane cols)
    (def k (%side-key b pane cols))
    (def slot (if (eq? pane (lit left)) 23 24))
    (unless (%same-key? pane (%get b slot) k)
      (do (Window show (%side-window b pane) (Page markdown (%side-blocks b pane) cols) (%side-rows b))
          (%put! b slot (%side-key b pane cols))))))

; The side PANE shown or hidden: shown it takes the focus.  The pages are
; laid out again at the main pane's new width.
(def %toggle-side!
  (fn (_ b pane)
    (when (Panes toggle! (%panes b) pane) (Panes focus! (%panes b) pane))
    (%lay-out! b)))

(def %to-int (fn (_ s) (guard (e ()) ((prim-ref (lit convert) (lit to)) s (Type named INTEGER) 10))))

; The directory PATH of the files shown open, or shut.
(def %toggle-dir!
  (fn (_ b path)
    (%put! b 21 (if (List includes? path (%get b 21))
                  (List filter (fn (_ d) (not (str=? d path))) (%get b 21))
                  (pair path (%get b 21))))))

; The link selected in side window W followed: a tab shown, a directory
; opened or shut, a heading of the page gone to, or a location opened
; WHERE, here or in a new tab.
(def %side-follow!
  (fn (_ b w where)
    (def l (Window link w))
    (match
      ((null? l) (%say! b "no link selected"))
      ((not (str? (first l))) ())
      (#t ((fn (_ dest)
             (match
               ((Str8 starts? "x-browse:tab/" dest)
                 ((fn (_ k) (unless (null? k) (Tabs select (%tabs b) (- k 1))))
                  (%to-int (Str8 sub 13 (- (Str8 length dest) 13) dest))))
               ((Str8 starts? "x-browse:dir/" dest) (%toggle-dir! b (Str8 sub 13 (- (Str8 length dest) 13) dest)))
               ((Str8 starts? "#" dest) (unless (null? (%window b)) (%go-fragment! b (%window b) dest)))
               (#t (browse-open! b dest where))))
           (first l))))))

; KEY in the side PANE: whether it was a side's key.
(def %side-key!
  (fn (_ b pane key)
    (def w (%side-window b pane))
    (def n (%side-rows b))
    (match
      ((%key? key (list "j" (lit down))) (do (Window scroll w 1 n) #t))
      ((%key? key (list "k" (lit up))) (do (Window scroll w -1 n) #t))
      ((%key? key (list " " "f" (lit page-down))) (do (Window scroll w n n) #t))
      ((%key? key (list "b" (lit page-up))) (do (Window scroll w (- 0 n) n) #t))
      ((%key? key (list "g" (lit home))) (do (Window go w 0 n) #t))
      ((%key? key (list "G" (lit end))) (do (Window go w (Page count (Window page w)) n) #t))
      ((%key? key (list (lit complete))) (do (when (null? (Window next-link w n)) (%say! b "no more links")) #t))
      ((%key? key (list "p")) (do (when (null? (Window prev-link w n)) (%say! b "no more links")) #t))
      ((%key? key (list "l" (lit enter) (lit right))) (do (%side-follow! b w (lit here)) #t))
      ((%key? key (list "t")) (do (%side-follow! b w (lit tab)) #t))
      ((%key? key (list (lit escape))) (do (Panes focus! (%panes b) (lit main)) #t))
      (#t #f))))

; --- bookmarks ---------------------------------------------------------------
;
; Kept in a file when the browser is given one (browse-bookmarks!), a
; line a bookmark, its location, a tab, and its title; else for this
; session only.  m keeps the page shown, and m on a page kept lets it go.

(def %tab-char "\t")
(def %read-marks
  (fn (_ path)
    (List filter (fn (_ m) (not (null? m)))
      (List map
        (fn (_ line)
          ((fn (_ at) (if (null? at) () (pair (Str8 sub 0 at line) (Str8 sub (+ at 1) (- (Str8 length line) (+ at 1)) line))))
           (Str8 index-of %tab-char line)))
        (guard (e ()) (File read-lines path))))))

; The directory DIR made, and each above it that is missing.
(def %make-dirs!
  (fn (self dir)
    (unless (eq? (File type dir) (lit dir))
      (do (self (Path dirname dir))
          (File mkdir dir)))))

(def %save-marks!
  (fn (_ b)
    (unless (null? (%get b 22))
      (guard (e (%say! b (Str8 append "bookmarks not saved: " (%err-text e))))
        (do (%make-dirs! (Path dirname (%get b 22)))
            (File write-all (%get b 22)
              (Str8 join "" (List map (fn (_ m) (Str8 append (first m) %tab-char (rest m) "\n")) (%get b 17)))))))))

; The directory DIR the files are under and the backlinks are looked for
; in, "." unless given.
(def browse-root!
  (fn (_ b dir)
    (%put! b 20 dir)
    (%put! b 21 ())
    (%put! b 19 #f)))

; The bookmarks kept in the file PATH, read and kept there from now on.
(def browse-bookmarks!
  (fn (_ b path)
    (%put! b 22 path)
    (%put! b 17 (%read-marks path))))

(def %mark!
  (fn (_ b)
    (def loc (browse-location b))
    (match
      ((null? loc) (%say! b "no page to keep"))
      ((not (null? (Assoc find loc (%get b 17))))
        (do (%put! b 17 (List filter (fn (_ m) (not (str=? (first m) loc))) (%get b 17)))
            (%save-marks! b)
            (%say! b (Str8 append "bookmark let go: " loc))))
      (#t (do (%put! b 17 (List append (%get b 17) (list (pair loc (Window title (%window b))))))
              (%save-marks! b)
              (%say! b (Str8 append "bookmarked: " loc)))))))

; --- keys --------------------------------------------------------------------

(def %key? (fn (_ key names) (List any? (fn (_ n) (if (str? n) (if (str? key) (str=? key n) #f) (eq? key n))) names)))

; TEXT without its last character.
(def %chop
  (fn (_ text)
    ((fn (self i)
       (if (< i 1) ""
         (if (= (int& (Char ->int (Str8 ref (- i 1) text)) 192) 128) (self (- i 1)) (Str8 sub 0 (- i 1) text))))
     (Str8 length text))))

; --- searching ---------------------------------------------------------------

; The line of PAGE, from I onwards in direction D (1 down, -1 up), whose
; text has TEXT in it, any case; nil with none.
(def %find
  (fn (self page text i d)
    (match ((< i 0) ())
           ((< (Page count page) (+ i 1)) ())
           ((Str8 includes? text (Str8 downcase (Page line-text page i))) i)
           (#t (self page text (+ i d) d)))))

; The next match (D 1) or the previous (D -1) of the text last searched
; for, put on the first row: past the last match while it is on the
; screen, else from the screen's top line.
(def %search-on!
  (fn (_ b d)
    (def w (%window b))
    (def n (%body-rows b))
    (def top (Window top w))
    (def m (%get b 10))
    (def shown? (if (null? m) #f (if (< m top) #f (< m (+ top n)))))
    (def line
      (%find (Window page w) (Str8 downcase (%get b 9)) (match (shown? (+ m d)) ((< d 0) (- top 1)) (#t top)) d))
    (if (null? line) (%say! b (Str8 append "not found " (if (< d 0) "above" "below") ": " (%get b 9)))
      (do (%put! b 10 line) (Window go w line n)))))

(def %search-next!
  (fn (_ b d)
    (if (null? (%get b 9)) (%say! b "nothing to search for") (%search-on! b d))))

; TEXT searched for from the screen's top line; an empty TEXT is the
; last one again.
(def %search!
  (fn (_ b text)
    (unless (str=? text "") (%put! b 9 text))
    (%put! b 10 ())
    (%search-next! b 1)))

(def %ask-key!
  (fn (_ b key)
    (def q (%get b 5))
    (match
      ((%key? key (list (lit enter)))
        (do (%put! b 5 ())
            (match ((eq? (first q) (lit search)) (%search! b (rest q)))
                   ((eq? (first q) (lit field))
                     ((fn (_ k) (%edit-fields! b (fn (_ j y) (if (= j k) (%f-with-value y (rest q)) y))))
                      (%field-ordinal b)))
                   ((str=? (rest q) "") ())
                   (#t (browse-open! b (rest q) (first q))))))
      ((%key? key (list (lit escape) (lit abort) (lit interrupt))) (%put! b 5 ()))
      ((%key? key (list (lit backspace))) (%put! b 5 (pair (first q) (%chop (rest q)))))
      ((str? key) (%put! b 5 (pair (first q) (Str8 append (rest q) key))))
      (#t ()))))

(def %scroll! (fn (_ b n) (Window scroll (%window b) n (%body-rows b))))

; KEY taken: a string of text typed, or a key's name, as (Term key)
; answers them.
(def browse-key!
  (fn (_ b key)
    (%say! b ())
    (if (null? (%get b 5))
      (do
        (def n (%body-rows b))
        (def focus (Panes focus (%panes b)))
        (unless (if (eq? focus (lit main)) #f (%side-key! b focus key))
        (match
          ((%key? key (list "q" (lit interrupt))) (%put! b 6 #t))
          ((%key? key (list "j" (lit down))) (%scroll! b 1))
          ((%key? key (list "k" (lit up))) (%scroll! b -1))
          ((%key? key (list " " "f" (lit page-down))) (%scroll! b n))
          ((%key? key (list "b" (lit page-up))) (%scroll! b (- 0 n)))
          ((%key? key (list "d")) (%scroll! b (int/ (+ n 1) 2)))
          ((%key? key (list "u")) (%scroll! b (- 0 (int/ (+ n 1) 2))))
          ((%key? key (list "g" (lit home))) (Window go (%window b) 0 n))
          ((%key? key (list "G" (lit end))) (Window go (%window b) (Page count (Window page (%window b))) n))
          ((%key? key (list (lit complete)))
            (when (null? (Window next-link (%window b) n)) (%say! b "no more links")))
          ((%key? key (list "p"))
            (when (null? (Window prev-link (%window b) n)) (%say! b "no more links")))
          ((%key? key (list "/" (lit search-forward))) (%put! b 5 (pair (lit search) "")))
          ((%key? key (list "n")) (%search-next! b 1))
          ((%key? key (list "N")) (%search-next! b -1))
          ((%key? key (list "l" (lit enter) (lit right))) (%follow! b (lit here)))
          ((%key? key (list "t")) (%follow! b (lit tab)))
          ((%key? key (list "h" (lit left) (lit backspace))) (%back! b))
          ((%key? key (list "o")) (%put! b 5 (pair (lit here) "")))
          ((%key? key (list "O")) (%put! b 5 (pair (lit tab) "")))
          ((%key? key (list "r")) (do (%put! b 19 #f) (%reload! b)))
          ((%key? key (list "i")) (%inline! b))
          ((%key? key (list "s")) (%styles! b))
          ((%key? key (list ">")) (Tabs next (%tabs b)))
          ((%key? key (list "<")) (Tabs prev (%tabs b)))
          ((%key? key (list "[")) (%toggle-side! b (lit left)))
          ((%key? key (list "]")) (%toggle-side! b (lit right)))
          ((%key? key (list "w")) (Panes focus-next! (%panes b)))
          ((%key? key (list "m")) (%mark! b))
          ((%key? key (list "1" "2" "3" "4" "5" "6" "7" "8" "9"))
            (Tabs select (%tabs b) (- (Char ->int (Str8 ref 0 key)) 49)))
          ((%key? key (list "x")) (%close! b))
          ((%key? key (list "?" (lit f1))) (browse-open! b "about:help" (lit tab)))
          ((%key? key (list (lit clear))) (%put! b 8 #t))
          (#t ()))))
      (%ask-key! b key))
    b))

(def browse-quit? (fn (_ b) (%get b 6)))
(def browse-tabs (fn (_ b) (%tabs b)))
(def browse-location (fn (_ b) (if (null? (%state b)) () (Vector ref 0 (%state b)))))
(def browse-message (fn (_ b) (%get b 4)))

; Whether the whole screen is to be drawn again, asked once.
(def browse-repaint?
  (fn (_ b)
    (def r (%get b 8))
    (%put! b 8 #f)
    r))

; --- drawing -----------------------------------------------------------------

; The bytes of S, from I, that fit in W columns: their end.
(def %fit
  (fn (self s i w)
    (match ((= i (Str8 length s)) i)
           ((< w (char-width (utf8-cp-at s i))) i)
           (#t (self s (+ i (utf8-width s i)) (- w (char-width (utf8-cp-at s i))))))))
(def %cut (fn (_ s w) (if (< w 1) "" (Str8 sub 0 (%fit s 0 w) s))))

; S's end that fits in W columns, led by an ellipsis when its start is
; left out: a location's end says the most.
(def %cut-start
  (fn (_ s w)
    (if (< (text-width s) (+ w 1)) s
      ((fn (self i)
         (match ((= i (Str8 length s)) "")
                ((= (int& (Char ->int (Str8 ref i s)) 192) 128) (self (+ i 1)))
                ((< (text-width (Str8 sub i (- (Str8 length s) i) s)) w)
                  (Str8 append "\xe2\x80\xa6" (Str8 sub i (- (Str8 length s) i) s)))
                (#t (self (+ i 1)))))
       0))))

(def %status-style (Style make (lit (bold)) () ()))

; The last row: on the left a question, a message, the selected link's
; target or the location; on the right the lines shown and how many.
(def %draw-status!
  (fn (_ b screen)
    (def row (- (%rows b) 1))
    (def cols (%cols b))
    (def q (%get b 5))
    (def w (%window b))
    (def right
      (if (null? w) ""
        ((fn (_ count)
           (Str8 append " " (%number->str (if (= count 0) 0 (+ (Window top w) 1))) "-"
                     (%number->str (%min count (+ (Window top w) (%body-rows b)))) "/" (%number->str count)))
         (Page count (Window page w)))))
    (def left
      (match ((not (null? q))
               (Str8 append (match ((eq? (first q) (lit tab)) "Open in a new tab: ")
                                   ((eq? (first q) (lit search)) "Search: ")
                                   ((eq? (first q) (lit field))
                                     ((fn (_ n) (if (null? n) "Text: " (Str8 append n ": ")))
                                      (%f-name (first (Window link w)))))
                                   (#t "Open: "))
                            (rest q)))
             ((not (null? (%get b 4))) (%get b 4))
             ((null? w) "")
             ((not (null? (Window selected w))) (%target b))
             (#t (browse-location b))))
    (Screen fill screen row 0 cols 0)
    (if (null? q)
      (do (Screen put screen row 0
            ((if (null? (%get b 4)) %cut-start %cut) left (- cols (+ (text-width right) 1)))
            (if (null? (%get b 4)) 0 %status-style))
          (Screen put screen row (- cols (text-width right)) right 0)
          (Screen cursor screen row (- cols 1)))
      ((fn (_ shown)
         (Screen put screen row 0 shown 0)
         (Screen cursor screen row (%min (text-width shown) (- cols 1))))
       ; the end of the question is what is being typed
       ((fn (_ over) (if (< 0 over) (Str8 sub over (- (Str8 length left) over) left) left))
        (- (Str8 length left) (- cols 1)))))))

(def browse-draw!
  (fn (_ b screen)
    (Tabs draw-bar (%tabs b) screen 0)
    (Panes draw (%panes b) screen 1 (%body-rows b)
      (fn (_ pane sub)
        (match ((not (eq? pane (lit main)))
                 (do (%sync-side! b pane (Screen cols sub))
                     (%draw-side! b pane sub)))
               ((null? (%window b)) (Screen clear sub))
               (#t (Window draw (%window b) sub 0 (%body-rows b))))))
    (%draw-status! b screen)
    screen))

; The column the main pane starts at: where a picture's lines are put.
(def browse-picture-column (fn (_ b) (%main-col b)))

; The pictures in the current tab's window, in COLOURS (rgb or indexed,
; as Picture lines takes them): ((ROW . TEXT) ...), each line of text and
; escapes with the screen row to write it on.  An image document is its
; picture fitted to the window; a page with images inline, the lines of
; their pictures that are in the window.
(def browse-pictures
  (fn (_ b colours)
    (def s (%state b))
    (def doc (if (null? s) () (Vector ref 1 s)))
    (def w (%window b))
    (def n (%body-rows b))
    (def rows-of
      (fn (_ lines line)
        (List filter (fn (_ r) (if (< 0 (first r)) (< (first r) (+ n 1)) #f))
          (List map (fn (_ k) (pair (+ (- (+ line k) (Window top w)) 1) (List ref k lines)))
            (List range 0 (List length lines))))))
    (match
      ((null? doc) ())
      ((eq? (first doc) (lit image)) (rows-of (%picture b doc n colours) (Window top w)))
      ((not (%get b 12)) ())
      (#t (List flat-map
            (fn (_ l)
              (if (if (eq? (List ref 1 l) (lit picture)) (not (null? (List ref 2 l))) #f)
                ((fn (_ image)
                   (if (null? image) ()
                     (rows-of (%picture b image (%inline-rows b) colours) (+ (first (List last (List ref 2 l))) 1))))
                 (%inline-image b (doc-resolve (Vector ref 0 s) (first l))))
                ()))
            (Page links (Window page w)))))))

(provide browse/browser browse-make browse-open! browse-refresh! browse-key! browse-resize! browse-draw! browse-quit?
  browse-repaint? browse-tabs browse-location browse-message browse-pictures browse-picture-column browse-bookmarks! browse-root!)
