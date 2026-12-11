; # x-browse -- a terminal browser on x-lang
;
; ## lib/browse/side.x -- what the side panes show
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The sides are pages, laid out and drawn as any other, of blocks made
; here as x/codec/markdown answers them.  The left side organises: the
; open tabs, the bookmarks, the locations opened this session, newest
; first, and the files under the directory the browser started in, a
; directory's entries shown below it when it is open.  The right side is
; about the page shown: its headings as an outline, a heading's deeper
; ones below it; its links; the pages under that directory that link to
; it, its backlinks; and its title, location and kind.
;
; A side's links that are not locations say what to do in a location of
; their own: x-browse:tab/N shows tab N, x-browse:dir/PATH opens or shuts
; the directory PATH, and an outline's #SLUG goes to that heading of the
; page shown.  A name that starts with a dot is left out of the files,
; as ls leaves it out, and out of the walk for backlinks.

(module browse/side)

(import x/sys/file)
(import browse/doc doc-resolve doc-fragment doc-slug doc-load doc-blocks doc-title doc-inline-text doc-web? doc-scheme?)

(def %heading (fn (_ text) (list (lit heading) 2 (list text))))
(def %para (fn (_ inlines) (list (lit paragraph) inlines)))
(def %link (fn (_ dest text) (list (lit link) dest () (list text))))
(def %bullets (fn (_ items) (list (lit list) #f () #t items)))
(def %item (fn (_ inlines) (list (%para inlines))))
; A section: its heading, then its items, or NONE when it has none.
(def %section
  (fn (_ title items none)
    (list (%heading title) (if (null? items) (%para (list none)) (%bullets items)))))
; The lists of LS end to end.
(def %concat (fn (self ls) (if (null? ls) () (%append (first ls) (self (rest ls))))))

; --- the left side -------------------------------------------------------------

; The location of NAME in DIR, as the browser's other locations are written.
(def %in
  (fn (_ dir name)
    (match ((str=? dir ".") name)
           ((Str8 ends? "/" dir) (Str8 append dir name))
           (#t (Str8 append dir "/" name)))))

; DIR's entries in order, a name with a leading dot left out; none for a
; directory that cannot be read.
(def %entries
  (fn (_ dir)
    (List sort (fn (_ a b) (Str8 <? a b))
      (List filter (fn (_ n) (not (Str8 starts? "." n))) (guard (e ()) (File list-dir dir))))))

; The files under DIR as items, the directories in OPEN shown open.
(def %tree
  (fn (self dir open)
    (List map
      (fn (_ name)
        ((fn (_ path)
           (if (eq? (File type path) (lit dir))
             ((fn (_ head)
                (if (List includes? path open)
                  ((fn (_ inner) (if (null? inner) (list head) (list head (%bullets inner)))) (self path open))
                  (list head)))
              (%para (list (%link (Str8 append "x-browse:dir/" path) (Str8 append name "/")))))
             (%item (list (%link path name)))))
         (%in dir name)))
      (%entries dir))))

; The left side's blocks.  TABS are ((TITLE . CURRENT) ...), MARKS the
; bookmarks ((LOCATION . TITLE) ...), HISTORY locations newest first, ROOT
; the directory the files are under and OPEN its directories shown open.
(def side-left
  (fn (_ tabs marks history root open)
    (def tab-items
      ((fn (self k l)
         (if (null? l) ()
           (pair (%item ((fn (_ link) (list (if (rest (first l)) (list (lit strong) (list link)) link)))
                         (%link (Str8 append "x-browse:tab/" (%number->str k)) (Str8 append (%number->str k) " " (first (first l))))))
                 (self (+ k 1) (rest l)))))
       1 tabs))
    (%concat
      (list (%section "Tabs" tab-items "none")
            (%section "Bookmarks" (List map (fn (_ m) (%item (list (%link (first m) (rest m))))) marks) "m keeps the page shown")
            (%section "History" (List map (fn (_ l) (%item (list (%link l l)))) history) "none yet")
            (%section "Files" (%tree root open) "none")))))

; --- the right side ------------------------------------------------------------

; The longest start of L whose items P holds, and the rest: (TAKEN . REST).
(def %span
  (fn (self p l)
    (if (if (null? l) #t (not (p (first l)))) (pair () l)
      ((fn (_ r) (pair (pair (first l) (first r)) (rest r))) (self p (rest l))))))

; HEADINGS, ((LEVEL . TEXT) ...), as items: each one's deeper headings
; after it, below it.
(def %outline
  (fn (self hs)
    (if (null? hs) ()
      ((fn (_ split)
         (pair ((fn (_ head inner) (if (null? inner) (list head) (list head (%bullets inner))))
                (%para (list (%link (Str8 append "#" (doc-slug (rest (first hs)))) (rest (first hs)))))
                (self (first split)))
               (self (rest split))))
       (%span (fn (_ h) (< (first (first hs)) (first h))) (rest hs))))))

(def %headings
  (fn (_ doc)
    (List map (fn (_ b) (pair (List ref 1 b) (doc-inline-text (List ref 2 b))))
      (List filter (fn (_ b) (eq? (first b) (lit heading))) (doc-blocks doc)))))

; Every (link DEST TITLE INLINES) in X, a document's blocks or any part of
; them, in reading order.  A list's items are walked by its spine, so a
; list whose tail is not a list ends there.
(def %links-each
  (fn (self go l) (if (pair? l) (%append (go (first l)) (self go (rest l))) ())))
(def %links-in
  (fn (self x)
    (match ((not (pair? x)) ())
           ((eq? (first x) (lit link)) (list x))
           (#t (%links-each self x)))))

; DEST written against LOC, a fragment of LOC's own page as it is.
(def %against
  (fn (_ loc dest) (if (Str8 starts? "#" dest) dest (doc-resolve loc dest))))

; LOC's links, each destination once, written against LOC.
(def %links
  (fn (_ loc doc)
    ((fn (self l seen)
       (match ((null? l) ())
              ((List includes? (List ref 1 (first l)) seen) (self (rest l) seen))
              (#t (pair (%item (list (%link (%against loc (List ref 1 (first l)))
                                            ((fn (_ t) (if (str=? t "") (List ref 1 (first l)) t)) (doc-inline-text (List ref 3 (first l)))))))
                        (self (rest l) (pair (List ref 1 (first l)) seen))))))
     (%links-in (doc-blocks doc)) ())))

(def %kind (fn (_ doc) (symbol->str (first doc))))

; The right side's blocks for the page DOC at LOC, BACKLINKS the
; locations that link to it.
(def side-right
  (fn (_ loc doc backlinks)
    (%concat
      (list (%section "Outline" (%outline (%headings doc)) "no headings")
            (%section "Links" (%links loc doc) "no links")
            (%section "Backlinks" (List map (fn (_ l) (%item (list (%link l l)))) backlinks) "none found")
            (list (%heading "Page")
                  (%bullets (list (%item (list (Str8 append "Title: " (doc-title loc doc))))
                                  (%item (list (Str8 append "Location: " loc)))
                                  (%item (list (Str8 append "Kind: " (%kind doc)))))))))))

; --- backlinks -----------------------------------------------------------------

; A location as backlinks compare them: its fragment left off, dots and
; a leading ./ taken out.
(def side-place (fn (_ loc) (first (doc-fragment (doc-resolve "./" loc)))))

; The pages under DIR a link can come from: Markdown and HTML files, by
; their endings.
(def %page-name?
  (fn (_ name)
    (List any? (fn (_ e) (Str8 ends? e (Str8 downcase name))) (list ".md" ".markdown" ".mdown" ".html" ".htm"))))
(def %pages
  (fn (self dir)
    (%concat
      (List map
        (fn (_ name)
          ((fn (_ path)
             (match ((eq? (File type path) (lit dir)) (self path))
                    ((%page-name? name) (list path))
                    (#t ())))
           (%in dir name)))
        (%entries dir)))))

; Every page under ROOT, loaded by LOAD, and the places its links go:
; ((PLACE . PAGE) ...), a link a pair.  A page that does not load, and a
; link to the web or by a scheme, link nowhere.
(def side-backlinks
  (fn (_ root load)
    (List fold
      (fn (_ acc page)
        ((fn (_ doc)
           (if (if (null? doc) #t (eq? (first doc) (lit at))) acc
             (List fold
               (fn (_ acc2 link)
                 ((fn (_ dest)
                    (if (if (doc-web? dest) #t (doc-scheme? dest)) acc2
                      (pair (pair (side-place (doc-resolve page dest)) page) acc2)))
                  (List ref 1 link)))
               acc (%links-in (doc-blocks doc)))))
         (guard (e ()) (load page))))
      () (%pages root))))

; The pages of LINKS, as side-backlinks answers them, that link to LOC,
; each once, in name order.
(def side-linking
  (fn (_ links loc)
    ((fn (_ place)
       (List sort (fn (_ a b) (Str8 <? a b))
         (List fold (fn (_ acc l) (if (if (str=? (first l) place) (not (List includes? (rest l) acc)) #f) (pair (rest l) acc) acc))
           () links)))
     (side-place loc))))

(provide browse/side side-left side-right side-backlinks side-linking)
