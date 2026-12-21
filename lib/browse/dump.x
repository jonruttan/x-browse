; # x-browse -- a terminal browser on x-lang
;
; ## lib/browse/dump.x -- --dump and --to: a document as text, or in a format
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; As lynx -dump writes one: the document laid out as the browser shows
; it, each link's text led by its number in brackets, and after it a
; list of where the links go, by number, and after that what the page's
; scripts logged, a line each.  In another format it is the
; document's blocks, written by the platform's writer for it.  The
; document is loaded by (doc-load LOC) unless a loader is given.
;
; --tree writes an HTML page as its elements instead, a line each, each
; with the computed properties it has that are not their initial values.

(module browse/dump)

(import x/type/vector)
(import x/tui/page)
(import x/tui/picture)
(import x/codec/document)
(import x/codec/html)
(import x/codec/dom)
(import x/codec/css)
(import x/core/doors int/ io-write-to-str)
(import browse/doc doc-resolve doc-load doc-at doc-blocks doc-tree doc-log doc-title)

; INLINES with each link and image led by "[N]", N counted in BOX.
(def %mark-inlines
  (fn (self inlines box)
    (List flat-map
      (fn (_ x)
        (match
          ((str? x) (list x))
          ((match ((eq? (first x) (lit link)) #t) ((eq? (first x) (lit image)) #t) (#t #f))
            (do (Vector set! 0 (+ (Vector ref 0 box) 1) box)
                (list (Str8 append "[" (%number->str (Vector ref 0 box)) "]")
                      (list (first x) (List ref 1 x) (List ref 2 x) (self (List ref 3 x) box)))))
          ((match ((eq? (first x) (lit emph)) #t) ((eq? (first x) (lit strong)) #t) (#t #f))
            (list (list (first x) (self (List ref 1 x) box))))
          ((eq? (first x) (lit styled)) (list (list (lit styled) (List ref 1 x) (self (List ref 2 x) box))))
          (#t (list x))))
      inlines)))

(def %mark-blocks
  (fn (self blocks box)
    (List map
      (fn (_ b)
        (match
          ((eq? (first b) (lit heading)) (list (lit heading) (List ref 1 b) (%mark-inlines (List ref 2 b) box)))
          ((eq? (first b) (lit paragraph)) (list (lit paragraph) (%mark-inlines (List ref 1 b) box)))
          ((eq? (first b) (lit block-quote)) (list (lit block-quote) (self (List ref 1 b) box)))
          ((eq? (first b) (lit list))
            (list (lit list) (List ref 1 b) (List ref 2 b) (List ref 3 b)
                  (List map (fn (_ item) (self item box)) (List ref 4 b))))
          ((eq? (first b) (lit table))
            (list (lit table) (List ref 1 b) (List ref 2 b)
                  (List map (fn (_ row) (List map (fn (_ cell) (%mark-inlines cell box)) row)) (List ref 3 b))))
          (#t b)))
      blocks)))

(def %lines
  (fn (_ page)
    (List map (fn (_ i) (Str8 trim-right (Page line-text page i))) (List range 0 (Page count page)))))

; The document at LOC as -dump writes it, WIDTH wide.  An image is its
; picture in half blocks and 24-bit colour, WIDTH columns at most, its
; shape kept.  A form's fields are
; drawn as the page draws them, unnumbered: the page numbers them with
; the links, the references list only the links.
(def browse-dump
  (fn (_ at width . loader)
    (def got (doc-at at ((if (null? loader) doc-load (first loader)) at)))
    (def loc (first got))
    (def doc (rest got))
    (match
      ((eq? (first doc) (lit image))
        (Str8 join "" (List map (fn (_ l) (Str8 append l "\n")) (Picture lines (rest doc) width (List ref 2 doc) (lit rgb)))))
      ((not (eq? (first doc) (lit text)))
        ((fn (_ page)
           (def links (List filter (fn (_ l) (str? (first l))) (Page links page)))
           (Str8 append
             (Str8 join "" (List map (fn (_ l) (Str8 append l "\n")) (%lines page)))
             (if (null? links) ""
               (Str8 append "\nReferences\n\n"
                 (Str8 join ""
                   (List map
                     (fn (_ k)
                       (Str8 append (Str8 pad-left 5 #\space (Str8 append (%number->str (+ k 1)) ".")) " "
                                    (doc-resolve loc (first (List ref k links))) "\n"))
                     (List range 0 (List length links))))))
             ((fn (_ log)
                (if (null? log) ""
                  (Str8 append "\nScript log\n\n" (Str8 join "" (List map (fn (_ l) (Str8 append "   " l "\n")) log)))))
              (doc-log doc))))
         (Page markdown (%mark-blocks (doc-blocks doc) (Vector of 0)) width)))
      (#t (Str8 join "" (List map (fn (_ l) (Str8 append l "\n")) (%lines (Page text (rest doc) width))))))))

; --- the tree ----------------------------------------------------------------

; The computed properties of an element no sheet styles and nothing is
; above: each property's initial value.
(def %initial
  (fn (_) (Css computed (first (Dom children (Css style! (Html tree "<x-browse-none>") ()))))))

; A computed value as CSS writes it: a keyword or a number as it is,
; decorations their names or none, a colour rgb(R G B), with / A% for one
; not opaque, A its alpha as a whole percentage, and transparent for one
; wholly clear.
(def %value-text
  (fn (_ v)
    (match ((str? v) v)
           ((null? v) "none")
           ((not (pair? v)) (%number->str v))
           ((str? (first v)) (Str8 join " " v))
           ((= (List ref 3 v) 0) "transparent")
           (#t (Str8 append "rgb(" (Str8 join " " (List map %number->str (List take 3 v)))
                 (if (= (List ref 3 v) 255) ""
                   (Str8 append " / " (%number->str (int/ (+ (* (List ref 3 v) 200) 255) 510)) "%"))
                 ")")))))

; NODE's computed properties that are not INITIAL's, as " {NAME: VALUE;
; ...}", or "" when none differs or NODE has no style.
(def %style-text
  (fn (_ node initial)
    ((fn (_ set)
       (if (null? set) ""
         (Str8 append " {"
           (Str8 join "; " (List map (fn (_ p) (Str8 append (first p) ": " (%value-text (rest p)))) set))
           "}")))
     (List filter (fn (_ p) (not (equal? (rest p) (rest (Assoc find (first p) initial))))) (Css computed node)))))

(def %blank? (fn (_ s) (str=? (Str8 trim s) "")))

; TREE's elements and text a line each, indented two spaces a level, as
; (Dom outline) writes them, each element followed by the computed
; properties it has that are not their initial values.
(def %tree-text
  (fn (_ tree)
    (def initial (%initial))
    (def out (Vector of ()))
    (def line! (fn (_ depth s) (Vector set! 0 (pair (Str8 append (Str8 make (* depth 2) #\space) s "\n") (Vector ref 0 out)) out)))
    ((fn (self node depth)
       (def below (fn (_ d) (List for-each (fn (_ k) (self k d)) (Dom children node))))
       (match ((eq? (Dom kind node) (lit text))
                (unless (%blank? (Dom text node)) (line! depth (io-write-to-str (Dom text node)))))
              ((eq? (Dom kind node) (lit element))
                (do (line! depth
                      (Str8 append (Dom name node)
                        (Str8 join "" (List map (fn (_ a) (Str8 append " " (first a) "=" (io-write-to-str (rest a)))) (Dom attrs node)))
                        (%style-text node initial)))
                    (below (+ depth 1))))
              (#t (below depth))))
     tree 0)
    (Str8 join "" (List reverse (Vector ref 0 out)))))

; The HTML page at LOC as its element tree, with each element's computed
; style.  Any other document has no tree, and raises.
(def browse-tree
  (fn (_ at . loader)
    (def got (doc-at at ((if (null? loader) doc-load (first loader)) at)))
    (when (null? (doc-tree (rest got))) (Err raise (lit value) "not an HTML page, so it has no tree" at))
    (%tree-text (doc-tree (rest got)))))

; The document at LOC written as FORMAT, a format the platform writes
; (Document formats): the file, (BUF START LENGTH), its blocks under its
; title.  A text document is the one block (Document read) reads text as;
; an image is no document to write.
(def browse-write
  (fn (_ at format . loader)
    (def got (doc-at at ((if (null? loader) doc-load (first loader)) at)))
    (def doc (rest got))
    (when (eq? (first doc) (lit image)) (Err raise (lit value) "an image is not a document to write" at))
    (Document write format
      (if (eq? (first doc) (lit text)) (rest (Document read "text" (rest doc))) (doc-blocks doc))
      (doc-title (first got) doc))))

; The document at LOC as an HTML page.
(def browse-html (fn (_ at) (first (browse-write at "html"))))

(provide browse/dump browse-dump browse-tree browse-html browse-write)
