; # x-browse -- a terminal browser on x-lang
;
; ## lib/browse/doc.x -- locations, and the documents found at them
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A location is a path on this machine, an http or https url, a data:
; url, or about:help.  A link's destination is resolved against the location of
; the document it is in, as a browser resolves a relative url: a path
; against the document's directory, an absolute path against the
; host.  `#FRAGMENT` names a heading of the document, by the slug
; GitHub gives it.
;
; A document is (KIND . CONTENT): markdown with its blocks, pdf with its
; title (or nil) and then its blocks, html with its page (doc-html) and
; then its blocks, image with its width, height and
; RGBA pixels as (Png decode) or (Gif decode) answers them, or text with
; its string.  Bytes that start with PNG's or GIF's signature are an
; image, and bytes that start %PDF- a PDF, read into the headings and
; paragraphs its text spells (x/codec/pdf-text),
; whatever the name or type; a response of any other image type
; is one this browser cannot show.  A path whose name ends as one of
; the platform's formats does (Document formats), or a response whose
; type is text/markdown or text/html, is Markdown or HTML; a directory is
; a Markdown list of its
; entries; anything else is text.  Bytes read from standard input have
; no name and no type: (doc-piped BYTES N) reads them as a page that
; starts <!doctype html or <html is HTML, else by their signature, else
; as text.  (doc-blocks DOC) answers the blocks of
; either kind, as x/tui/page lays them out.
;
; An HTML page is read with its styles (x/codec/css): its own <style>
; elements and the sheets it links, each fetched from the web or read
; from a file, resolved against the page's location; a sheet that does
; not load is left out.  What the styles hide is not in the blocks, and
; text in another colour, weight, slant or decoration is in a (styled
; STYLE INLINES); (doc-unstyled BLOCKS) takes those out.  (doc-tree DOC)
; is the page's element tree, each element with its style.  The page's
; x-lang scripts run before it is laid out (browse/script), and what they
; change is what is drawn; (doc-log DOC) is what they logged.  An event at
; an element, (doc-event DOC TYPE NODE), calls the functions the scripts
; gave it and answers the document they leave; (doc-node DOC ENTRY) is the
; element a link or a field on the page is.  A form sent by POST loads
; its action with the method and the body, (doc-load LOC post BODY), the
; body a query (doc-query) answers, application/x-www-form-urlencoded, or
; for a form whose encoding is multipart, (RUN . CONTENT-TYPE) as
; (doc-multipart) answers it, the files its file fields name sent whole.
;
; A web location that redirects answers (at URL . DOC), URL where the
; document came from: (doc-at LOC DOC) answers (LOC . DOC) with that
; taken out, the location the final one, keeping LOC's fragment, so
; links and forms resolve against the page as it was served.

(module browse/doc)

(import x/sys/file)
(import x/net/http)
(import x/codec/document)
(import x/codec/html)
(import x/codec/css)
(import x/codec/dom)
(import x/codec/png)
(import x/codec/gif)
(import x/codec/base64)
(import x/type/path)
(import browse/help browse-help)
(import browse/script script-run script-ran? script-log script-hears? script-event!)

; --- locations ---------------------------------------------------------------

(def %scheme-char?
  (fn (_ c)
    (match ((Char alphabetic? c) #t) ((Char numeric? c) #t)
           ((eq? c #\+) #t) ((eq? c #\-) #t) ((eq? c #\.) #t)
           (#t #f))))

; Whether S starts with a url scheme and its colon.
(def doc-scheme?
  (fn (_ s)
    (def n (Str8 length s))
    ((fn (self i)
       (match ((= i n) #f)
              ((eq? (Str8 ref i s) #\:) (< 0 i))
              ((= i 0) (if (Char alphabetic? (Str8 ref 0 s)) (self 1) #f))
              ((%scheme-char? (Str8 ref i s)) (self (+ i 1)))
              (#t #f)))
     0)))

(def doc-web? (fn (_ s) (if (Str8 starts? "http://" s) #t (Str8 starts? "https://" s))))

; S cut at its first C: (BEFORE . AFTER), AFTER nil when there is no C.
(def %cut
  (fn (_ c s)
    (def i (Str8 index-of c s))
    (if (null? i) (pair s ())
      (pair (Str8 sub 0 i s) (Str8 sub (+ i 1) (- (Str8 length s) (+ i 1)) s)))))

; LOC without its fragment, and the fragment or nil.
(def doc-fragment (fn (_ loc) (%cut "#" loc)))

; A url's origin, scheme://host[:port], and its path from the first /
; ("/" when it has none).
(def %origin
  (fn (_ url)
    (def start (+ (Str8 index-of "//" url) 2))
    (def rest-url (Str8 sub start (- (Str8 length url) start) url))
    (def slash (Str8 index-of "/" rest-url))
    (if (null? slash) (pair url "/")
      (pair (Str8 sub 0 (+ start slash) url)
            (Str8 sub slash (- (Str8 length rest-url) slash) rest-url)))))

; PATH's . and .. segments taken out.  A relative path keeps the .. it
; cannot go above.
(def %dots
  (fn (_ path)
    (def abs (Str8 starts? "/" path))
    (def segs (Str8 split "/" path))
    (def last (if (null? segs) "" (List last segs)))
    (def out
      (List fold
        (fn (_ acc s)
          (match ((str=? s ".") acc)
                 ((str=? s "") acc)
                 ((str=? s "..")
                   (if (if (null? acc) #f (not (str=? (first acc) ".."))) (rest acc)
                     (if abs acc (pair s acc))))
                 (#t (pair s acc))))
        () segs))
    (def body (Str8 join "/" (List reverse out)))
    (def dir? (if (str=? last "") #t (if (str=? last ".") #t (str=? last ".."))))
    (Str8 append (if abs "/" "")
                 body
                 (if (if dir? (not (str=? body "")) #f) "/" ""))))

; Everything of PATH up to and with its last /, or "" when it has none.
(def %dir
  (fn (_ path)
    (def i (Str8 last-index-of "/" path))
    (if (null? i) "" (Str8 sub 0 (+ i 1) path))))

; DEST resolved against BASE, the location of the document it is in.
(def doc-resolve
  (fn (_ base dest)
    (def b (first (doc-fragment base)))
    (match
      ((str=? dest "") b)
      ((Str8 starts? "#" dest) (Str8 append b dest))
      ((doc-scheme? dest) dest)
      ((doc-web? b)
        ((fn (_ o)
           (match ((Str8 starts? "//" dest) (Str8 append (first (%cut ":" b)) ":" dest))
                  ((Str8 starts? "/" dest) (Str8 append (first o) (%dots dest)))
                  (#t (Str8 append (first o) (%dots (Str8 append (%dir (rest o)) dest))))))
         (%origin b)))
      ((Str8 starts? "/" dest) (%dots dest))
      (#t (%dots (Str8 append (%dir b) dest))))))

; The slug GitHub gives a heading: lower case, spaces to hyphens, and
; anything not a letter, digit, hyphen or underscore left out.
(def doc-slug
  (fn (_ text)
    (def s (Str8 downcase (Str8 trim text)))
    (def n (Str8 length s))
    (Str8 join ""
      ((fn (self i acc)
         (if (= i n) (List reverse acc)
           ((fn (_ c)
              (self (+ i 1)
                (match ((eq? c #\space) (pair "-" acc))
                       ((match ((Char alphabetic? c) #t) ((Char numeric? c) #t) ((eq? c #\-) #t)
                               ((eq? c #\_) #t) ((< 127 (Char ->int c)) #t) (#t #f))
                         (pair (Str8 make 1 c) acc))
                       (#t acc))))
            (Str8 ref i s))))
       0 ()))))

; --- documents ---------------------------------------------------------------

(def %png? (fn (_ bytes) (Str8 starts? "\x89PNG\r\n\x1a\n" bytes)))
(def %gif? (fn (_ bytes) (if (Str8 starts? "GIF87a" bytes) #t (Str8 starts? "GIF89a" bytes))))
(def %picture? (fn (_ bytes) (if (%png? bytes) #t (%gif? bytes))))
; BYTES are N long: an image holds NUL bytes, which end a string's own length.
(def %image
  (fn (_ bytes n)
    (pair (lit image) (if (%png? bytes) (Png decode bytes 0 n) (Gif decode bytes 0 n)))))

; The format a response's TYPE names, of those the platform reads
; (Document formats), or nil.
(def %type-format
  (fn (_ type)
    (match ((Str8 starts? "text/markdown" type) "markdown")
           ((Str8 starts? "text/html" type) "html")
           (#t ()))))

; The format of BYTES found at NAME and served as TYPE: what the bytes'
; signature says, else the type, else the name's ending, or nil for
; text.  The platform's table knows the signatures and the endings.
(def %format-of
  (fn (_ name type bytes)
    (def signed (Document format "" bytes))
    (def typed (%type-format type))
    (match ((not (null? signed)) signed)
           ((not (null? typed)) typed)
           (#t (Document format (first (%cut "?" name)))))))

; The file or directory the local PATH names: PATH itself when there is one,
; else PATH without its query, so a form sent to a page on disk, or a sheet
; linked as site.css?v=2, finds the file.
(def %on-disk
  (fn (_ path)
    (if (null? (File type path)) (first (%cut "?" path)) path)))

; The text of the style sheet at LOC, or nil: a web location's when it
; answers with a 2xx status, or a file's.  A sheet at any other location,
; and one that does not load, is nil.
(def %sheet
  (fn (self loc)
    (def path (first (doc-fragment loc)))
    (guard (e ())
      (match
        ((doc-web? path)
          ((fn (_ r)
             ((fn (_ status) (if (if (< 199 status) (< status 300) #f) (bytes->str (rest (Assoc find (lit body) r))) ()))
              (rest (Assoc find (lit status) r))))
           (Http get path)))
        ((Str8 starts? "file://" path) (self (Str8 sub 7 (- (Str8 length path) 7) path)))
        ((doc-scheme? path) ())
        ((eq? (File type (%on-disk path)) (lit file)) (File read-all (%on-disk path)))
        (#t ())))))

; The HTML page TEXT found at AT, (html (TITLE TREE SCRIPTS NODES LAY) .
; BLOCKS): its element tree, styled, once its x-lang scripts have run
; (browse/script), their sources and the sheets it links read against AT;
; the scripts; and the tree's blocks in its styles (Css page).  When a
; script ran the page is laid out again by LAY, which answers (NODES .
; BLOCKS) as (%laid) does, and NODES are the elements of its fields; else
; both are nil.  A sheet is fetched once.
(def doc-html
  (fn (_ at text)
    (def got ())
    (def text-at (fn (_ href) (%sheet (doc-resolve at href))))
    (def fetch
      (fn (_ href)
        ((fn (_ hit) (if (null? hit) ((fn (_ t) (set! got (pair (pair href t) got)) t) (text-at href)) (rest hit)))
         (List find (fn (_ p) (str=? (first p) href)) got))))
    (def page (Css page text fetch))
    (def scripts (script-run (first page) text-at))
    (def tree (first page))
    (def lay (if (script-ran? scripts) (fn (_) (%laid tree fetch)) ()))
    (def laid (if (null? lay) (pair () (rest page)) (lay)))
    (pair (lit html) (pair (list (Html title text) tree scripts (first laid) lay) (rest laid)))))

; TEXT, N bytes of it, found at AT, as the document FORMAT names: Markdown
; its blocks, a PDF its title and blocks, as (Document read) reads them,
; an HTML page as (doc-html) reads it, and text or no format the string.
(def %document
  (fn (_ at format text n)
    (def kind (match ((null? format) (lit text))
                     ((str=? format "markdown") (lit markdown))
                     ((str=? format "html") (lit html))
                     ((str=? format "pdf") (lit pdf))
                     (#t (lit text))))
    (match ((eq? kind (lit pdf)) (pair kind (Document read format text n)))
           (#t ((fn (_ s)
                  (match ((eq? kind (lit text)) (pair kind s))
                         ((eq? kind (lit markdown)) (pair kind (rest (Document read format s))))
                         (#t (doc-html at s))))
                (if (< n (Str8 length text)) (Str8 sub 0 n text) text))))))

(def %markdown (fn (_ text) (%document "" "markdown" text (Str8 length text))))

; The N BYTES found at NAME, AT the location asked for, served as TYPE: a
; PNG or a GIF by its signature an image, any other image type one this
; browser cannot show, else the document of their format.
(def %read
  (fn (_ at name type bytes n)
    (match ((%picture? bytes) (%image bytes n))
           ((if (null? (Document format "" bytes)) (Str8 starts? "image/" type) #f)
             (Err raise (lit value) (Str8 append "an image this browser cannot show: " type) at))
           (#t (%document name (%format-of name type bytes) bytes n)))))
; Where TEXT's first byte past white space is, from I.
(def %unspaced
  (fn (self text i)
    (if (if (< i (Str8 length text)) (List includes? (Str8 ref i text) (list #\space #\tab #\newline #\return)) #f)
      (self text (+ i 1))
      i)))
; Whether TEXT, past its leading white space, opens as an HTML page does:
; <!doctype html or <html, in any case.
(def %html-start?
  (fn (_ text)
    (def i (%unspaced text 0))
    (def head "<!doctype html")
    ((fn (_ t) (if (Str8 starts? head t) #t (Str8 starts? "<html" t)))
     (Str8 downcase (Str8 sub i (if (< (- (Str8 length text) i) (Str8 length head)) (- (Str8 length text) i) (Str8 length head)) text)))))

; The document of N BYTES read from standard input, which has no name and
; no type: a PNG or a GIF an image and %PDF- a PDF, by their signatures,
; an HTML page by its start, and anything else text.
(def doc-piped
  (fn (_ bytes n)
    (if (if (null? (Document format "" bytes)) (%html-start? bytes) #f)
      (%document "-" "html" bytes n)
      (%read "-" "" "" bytes n))))

; The type a data: url names, text/plain when it names none.
(def %data-type
  (fn (_ path)
    ((fn (_ t) (if (str=? t "") "text/plain" t))
     (Str8 downcase (first (%cut ";" (first (%cut "," (Str8 sub 5 (- (Str8 length path) 5) path)))))))))

; The document a data: url holds, data:[TYPE][;PARAM...][;base64],DATA:
; DATA in base64, or percent-encoded without ;base64.  An image is read
; from base64 only.
(def %data
  (fn (_ path)
    (def parts (%cut "," (Str8 sub 5 (- (Str8 length path) 5) path)))
    (when (null? (rest parts)) (Err raise (lit value) "a data: url with no comma" path))
    (def type (%data-type path))
    (if (Str8 ends? ";base64" (Str8 downcase (first parts)))
      ((fn (_ region)
         ((fn (_ bytes n)
            (%read path "" type bytes n))
          (first region) (List ref 2 region)))
       (guard (e (Err raise (lit value) "a data: url whose base64 does not decode" path))
         (Base64 decode-region (rest parts))))
      (if (Str8 starts? "image/" type)
        (Err raise (lit value) (Str8 append "an image in a data: url not in base64: " type) path)
        ((fn (_ text) (%document path (%type-format type) text (Str8 length text)))
         (Http url-decode (rest parts)))))))

; Markdown text listing the directory DIR, its entries linked, a
; directory's name ending /.
(def %listing
  (fn (_ dir)
    (def d (if (Str8 ends? "/" dir) dir (Str8 append dir "/")))
    (def names (List sort (fn (_ a b) (Str8 <? a b)) (File list-dir d)))
    (Str8 append
      "# " d "\n\n"
      "- [../](../)\n"
      (Str8 join ""
        (List map
          (fn (_ n)
            ((fn (_ shown) (Str8 append "- [" shown "](" shown ")\n"))
             (if (eq? (File type (Str8 append d n)) (lit dir)) (Str8 append n "/") n)))
          names)))))

(def %header
  (fn (_ headers name)
    (def h (List find (fn (_ p) (str=? (Str8 downcase (first p)) name)) headers))
    (if (null? h) "" (Str8 downcase (rest h)))))

(def %fetch
  (fn (_ url method body)
    (def r (match ((not (eq? method (lit post))) (Http get (first (doc-fragment url))))
                  ((str? body) (Http post (first (doc-fragment url)) body (list (pair "Content-Type" "application/x-www-form-urlencoded"))))
                  (#t (Http post (first (doc-fragment url)) (first body) (list (pair "Content-Type" (rest body)))))))
    (def status (rest (Assoc find (lit status) r)))
    (unless (if (< 199 status) (< status 300) #f)
      (Err raise (lit io) (Str8 append "HTTP " (%number->str status)) url))
    (def body (rest (Assoc find (lit body) r)))
    (def text (bytes->str body))
    (def type (%header (rest (Assoc find (lit headers) r)) "content-type"))
    (def from ((fn (_ p) (if (null? p) (first (doc-fragment url)) (rest p))) (Assoc find (lit url) r)))
    (def doc (%read url from type text (List length body)))
    (if (str=? from (first (doc-fragment url))) doc (pair (lit at) (pair from doc)))))

; LOC and DOC as (LOC . DOC), a redirected document's (at URL . DOC)
; taken out: its location URL, with LOC's fragment when URL has none.
(def doc-at
  (fn (_ loc doc)
    (if (not (eq? (first doc) (lit at))) (pair loc doc)
      ((fn (_ url frag)
         (pair (if (if (null? frag) #t (not (null? (rest (doc-fragment url))))) url (Str8 append url "#" frag))
               (rest (rest doc))))
       (first (rest doc)) (rest (doc-fragment loc))))))

; The document at LOC, (KIND . CONTENT); a web location is asked by
; METHOD, get unless given, with BODY.  Raises an Err when there is none
; to show.
(def doc-load
  (fn (_ loc . more)
    (def path (first (doc-fragment loc)))
    (match
      ((str=? path "about:help") (%markdown browse-help))
      ((doc-web? path)
        (%fetch path (if (null? more) (lit get) (first more)) (if (null? more) () (List ref 1 more))))
      ((Str8 starts? "file://" path) (doc-load (Str8 sub 7 (- (Str8 length loc) 7) loc)))
      ((Str8 starts? "data:" path) (%data path))
      ((doc-scheme? path) (Err raise (lit value) "no way to open this" path))
      (#t
        ((fn (_ file type)
           (match ((eq? type (lit dir)) (%markdown (%listing file)))
                  ((eq? type (lit file))
                    ((fn (_ text)
                       (%read file file "" text (Assoc get (lit size) (File stat file))))
                     (File read-all file)))
                  ((null? type) (Err raise (lit io) "no such file" path))
                  (#t (Err raise (lit io) "not a file to read" path))))
         (%on-disk path) (File type (%on-disk path)))))))

; PARAMS, ((NAME . VALUE) ...), as a form sends them: each percent-encoded,
; a space a +, name=value joined by &.
(def doc-query
  (fn (_ params)
    (Str8 join "&"
      (List map
        (fn (_ p) (Str8 replace "%20" "+" (Str8 append (Http url-encode (first p)) "=" (Http url-encode (rest p)))))
        params))))

; PARAMS as a form whose encoding is multipart sends them, (RUN .
; CONTENT-TYPE): each (NAME . VALUE) a text part, and each (NAME PATH) a
; file field's, the file at PATH sent whole under its name without its
; directories.  A file field left empty is a part with no file name and
; no bytes, as a browser sends one.  A PATH that is not a file raises.
(def doc-multipart
  (fn (_ params)
    (Http multipart
      (List map
        (fn (_ p)
          (match ((str? (rest p)) p)
                 ((str=? (first (rest p)) "") (list (first p) "" (list "" 0 0)))
                 (#t ((fn (_ path)
                        (unless (eq? (File type path) (lit file)) (Err raise (lit io) (Str8 append "no file to send: " path) path))
                        (list (first p) (Path basename path)
                              (list (File read-all path) 0 (Assoc get (lit size) (File stat path)))))
                      (first (rest p))))))
        params))))

; The plain text of INLINES.
(def doc-inline-text
  (fn (self inlines)
    (Str8 join ""
      (List map
        (fn (_ x)
          (match ((str? x) x)
                 ((eq? (first x) (lit code)) (List ref 1 x))
                 ((eq? (first x) (lit softbreak)) " ")
                 ((eq? (first x) (lit hardbreak)) " ")
                 ((eq? (first x) (lit link)) (self (List ref 3 x)))
                 ((eq? (first x) (lit image)) (self (List ref 3 x)))
                 ((eq? (first x) (lit html-inline)) "")
                 ((eq? (first x) (lit styled)) (self (List ref 2 x)))
                 (#t (self (List ref 1 x)))))
        inlines))))

; BLOCKS with each (styled STYLE INLINES) replaced by its inlines: the
; page's text in the terminal's own colours and weight.  What its styles
; hide stays hidden.
(def doc-unstyled
  (fn (_ blocks)
    (def inlines
      (fn (self xs)
        (List flat-map
          (fn (_ x)
            (match
              ((str? x) (list x))
              ((eq? (first x) (lit styled)) (self (List ref 2 x)))
              ((eq? (first x) (lit link)) (list (list (lit link) (List ref 1 x) (List ref 2 x) (self (List ref 3 x)))))
              ((eq? (first x) (lit image)) (list (list (lit image) (List ref 1 x) (List ref 2 x) (self (List ref 3 x)))))
              ((match ((eq? (first x) (lit emph)) #t) ((eq? (first x) (lit strong)) #t) (#t #f))
                (list (list (first x) (self (List ref 1 x)))))
              (#t (list x))))
          xs)))
    ((fn (self bs)
       (List map
         (fn (_ b)
           (match
             ((eq? (first b) (lit heading)) (list (lit heading) (List ref 1 b) (inlines (List ref 2 b))))
             ((eq? (first b) (lit paragraph)) (list (lit paragraph) (inlines (List ref 1 b))))
             ((eq? (first b) (lit block-quote)) (list (lit block-quote) (self (List ref 1 b))))
             ((eq? (first b) (lit list))
               (list (lit list) (List ref 1 b) (List ref 2 b) (List ref 3 b)
                     (List map (fn (_ item) (self item)) (List ref 4 b))))
             ((eq? (first b) (lit table))
               (list (lit table) (List ref 1 b) (List ref 2 b)
                     (List map (fn (_ row) (List map (fn (_ cell) (inlines cell)) row)) (List ref 3 b))))
             (#t b)))
         bs))
     blocks)))

; The blocks of a Markdown, HTML or PDF document; nil for text.
(def doc-blocks
  (fn (_ doc)
    (match ((eq? (first doc) (lit markdown)) (rest doc))
           ((eq? (first doc) (lit html)) (rest (rest doc)))
           ((eq? (first doc) (lit pdf)) (rest (rest doc)))
           (#t ()))))

; An HTML page's element tree (x/codec/dom), each element with its style
; (Css computed); nil for any other document.
(def doc-tree
  (fn (_ doc) (if (eq? (first doc) (lit html)) (List ref 1 (first (rest doc))) ())))

; What an HTML page's scripts and its events logged, oldest first, a script
; that raised as "script N: MESSAGE"; nil for any other document.
(def doc-log
  (fn (_ doc) (if (eq? (first doc) (lit html)) (script-log (List ref 2 (first (rest doc)))) ())))

; A document's title: an HTML page's <title> or a PDF's, else its first heading's
; text, else the last part of LOC.
(def doc-title
  (fn (_ loc doc)
    (def t (match ((eq? (first doc) (lit html)) (first (first (rest doc))))
                  ((eq? (first doc) (lit pdf)) (first (rest doc)))
                  (#t ())))
    (def h (if (null? t) (List find (fn (_ b) (eq? (first b) (lit heading))) (doc-blocks doc)) ()))
    (match
      ((not (null? t)) t)
      ((if (null? h) (Str8 starts? "data:" loc) #f) (Str8 append "data:" (%data-type loc)))
      ((null? h)
        ((fn (_ p)
           ((fn (_ q) (if (str=? q "") p q))
            (List last (Str8 split "/" (if (Str8 ends? "/" p) (Str8 sub 0 (- (Str8 length p) 1) p) p)))))
         (first (doc-fragment loc))))
      (#t (doc-inline-text (List ref 2 h))))))

; --- a page's fields and its events ----------------------------------------------

; BLOCKS with every field replaced by (F K FIELD), K the field's number
; among the document's fields in order: the order the page files them in
; with the links, but that a hidden field is not filed.
(def doc-map-fields
  (fn (_ blocks f)
    (def k (Vector of 0))
    (def inlines
      (fn (self xs)
        (List map
          (fn (_ x)
            (match
              ((str? x) x)
              ((eq? (first x) (lit field))
                ((fn (_ n) (Vector set! 0 (+ n 1) k) (f n x)) (Vector ref 0 k)))
              ((eq? (first x) (lit link)) (list (lit link) (List ref 1 x) (List ref 2 x) (self (List ref 3 x))))
              ((eq? (first x) (lit styled)) (list (lit styled) (List ref 1 x) (self (List ref 2 x))))
              ((match ((eq? (first x) (lit emph)) #t) ((eq? (first x) (lit strong)) #t) (#t #f))
                (list (first x) (self (List ref 1 x))))
              (#t x)))
          xs)))
    ((fn (self bs)
       (List map
         (fn (_ b)
           (match
             ((eq? (first b) (lit heading)) (list (lit heading) (List ref 1 b) (inlines (List ref 2 b))))
             ((eq? (first b) (lit paragraph)) (list (lit paragraph) (inlines (List ref 1 b))))
             ((eq? (first b) (lit block-quote)) (list (lit block-quote) (self (List ref 1 b))))
             ((eq? (first b) (lit list))
               (list (lit list) (List ref 1 b) (List ref 2 b) (List ref 3 b)
                     (List map (fn (_ item) (self item)) (List ref 4 b))))
             ((eq? (first b) (lit table))
               (list (lit table) (List ref 1 b) (List ref 2 b)
                     (List map (fn (_ row) (List map (fn (_ cell) (inlines cell)) row)) (List ref 3 b))))
             (#t b)))
         bs))
     blocks)))

; The fields in BLOCKS, in the order (doc-map-fields) numbers them.
(def %fields
  (fn (_ blocks)
    (def out (Vector of ()))
    (doc-map-fields blocks (fn (_ k x) (Vector set! 0 (pair x (Vector ref 0 out)) out) x))
    (List reverse (Vector ref 0 out))))

; The number among DOC's fields of FIELD, one of them; nil for no field
; of its.
(def doc-field-index
  (fn (_ doc field)
    ((fn (self l k) (match ((null? l) ()) ((same? (first l) field) k) (#t (self (rest l) (+ k 1)))))
     (%fields (doc-blocks doc)) 0)))

; A field, (field TYPE NAME VALUE ON OPTIONS FORM), with NAME for its name.
(def %named (fn (_ f name) (pair (first f) (pair (List ref 1 f) (pair name (List drop 3 f))))))
(def %file? (fn (_ f) (eq? (List ref 1 f) (lit file))))

; The page TREE laid out in its styles, FETCH reading the sheets it links:
; (NODES . BLOCKS), NODES each field of BLOCKS with the element it is, as
; (ELEMENT . FIELD), in order.  A field's name is its element's own string,
; so that string finds the element; one with no name is given one while the
; page is laid out, and it is taken away again.
(def %laid
  (fn (_ tree fetch)
    (def elements (List flat-map (fn (_ n) (Dom by-tag n tree)) (list "input" "textarea" "select" "button")))
    (def nameless (List filter (fn (_ x) (null? (Dom attr "name" x))) elements))
    (List for-each (fn (_ x) (Dom attr! "name" (Str8 append "field " "without a name") x)) nameless)
    (def named (List map (fn (_ x) (pair (Dom attr "name" x) x)) elements))
    (def blocks (Css blocks tree fetch))
    (List for-each (fn (_ x) (Dom attr! "name" () x)) nameless)
    (def nodes (Vector of ()))
    (def shown
      (doc-map-fields blocks
        (fn (_ k f)
          (def x (rest (List find (fn (_ p) (same? (first p) (List ref 2 f))) named)))
          (def as (if (null? (Dom attr "name" x)) (%named f ()) f))
          (Vector set! 0 (pair (pair x as) (Vector ref 0 nodes)) nodes)
          as)))
    (pair (List reverse (Vector ref 0 nodes)) shown)))

; An HTML document's page, (TITLE TREE SCRIPTS NODES LAY), and its parts.
(def %page-of (fn (_ doc) (if (eq? (first doc) (lit html)) (first (rest doc)) ())))
(def %page-scripts (fn (_ page) (List ref 2 page)))
(def %page-nodes (fn (_ page) (List ref 3 page)))

; The element of DOC that ENTRY is, what a page or a layout files a link
; as: a link's destination, or a field.  Nil when no script ran, and for a
; link that is no element's.
(def doc-node
  (fn (_ doc entry)
    (def page (%page-of doc))
    (match
      ((null? page) ())
      ((not (script-ran? (%page-scripts page))) ())
      ((str? entry)
        ((fn (_ found)
           (Dom walk
             (fn (_ x)
               (when (if (null? (Vector ref 0 found)) (eq? (Dom kind x) (lit element)) #f)
                 (when (if (same? (Dom attr "href" x) entry) #t (same? (Dom attr "src" x) entry))
                   (Vector set! 0 x found))))
             (List ref 1 page))
           (Vector ref 0 found))
         (Vector of ())))
      (#t ((fn (_ k) (if (null? k) () (first (List ref k (%page-nodes page))))) (doc-field-index doc entry))))))

; The number of the element ND among LINKS, what a page or a layout files
; as DOC's links, each a list whose first is a link's destination or a
; field; nil for none.
(def doc-entry-of
  (fn (_ doc nd links)
    (def nodes (if (null? nd) () (%page-nodes (%page-of doc))))
    (def fields (if (null? nd) () (%fields (doc-blocks doc))))
    (def field
      ((fn (self ps fs) (match ((null? ps) ()) ((obj-same? (first (first ps)) nd) (first fs)) (#t (self (rest ps) (rest fs)))))
       nodes fields))
    (def it?
      (fn (_ x)
        (if (str? x) (if (same? (Dom attr "href" nd) x) #t (same? (Dom attr "src" nd) x)) (same? x field))))
    (if (null? nd) ()
      ((fn (self l k) (match ((null? l) ()) ((it? (first (first l))) k) (#t (self (rest l) (+ k 1))))) links 0))))

; The element of the form FORM, a field's (INDEX ACTION METHOD ENCODING),
; in DOC; nil when no script ran.
(def doc-form
  (fn (_ doc form)
    (def page (%page-of doc))
    (if (if (null? page) #t (not (script-ran? (%page-scripts page)))) ()
      (List ref (first form) (Dom by-tag "form" (List ref 1 page))))))

; What was typed or chosen in the field NOW, laid out as WAS, written to
; its element X, so a script reads it there: a text field's value, nil when
; it is empty, a text
; area's text, a box's checked, a select's option's selected.  A file's
; path is not written.
(def %write-field!
  (fn (_ x was now)
    (def type (List ref 1 now))
    (def value (List ref 3 now))
    (def on (List ref 4 now))
    (match
      ((eq? type (lit file)) ())
      ((List includes? type (list (lit checkbox) (lit radio)))
        (unless (eq? on (List ref 4 was)) (Dom attr! "checked" (if on "" ()) x)))
      ((str=? value (List ref 3 was)) ())
      ((eq? type (lit textarea)) (Dom text! value x))
      ((eq? type (lit select))
        ((fn (self options shown done)
           (unless (if (null? options) #t (null? shown))
             (do (def chosen (if done #f (str=? (first (first shown)) value)))
                 (Dom attr! "selected" (if chosen "" ()) (first options))
                 (self (rest options) (rest shown) (if done #t chosen)))))
         (Dom by-tag "option" x) (List ref 5 now) #f))
      (#t (Dom attr! "value" (if (str=? value "") () value) x)))))

; NODES and BLOCKS as (%laid) answers them, each file field with the path
; it has in OLD, ((ELEMENT . FIELD) ...).
(def %keep-files
  (fn (_ laid old)
    (def files (List filter (fn (_ p) (%file? (rest p))) old))
    (if (null? files) laid
      (pair (first laid)
            (doc-map-fields (rest laid)
              (fn (_ k f)
                (def x (first (List ref k (first laid))))
                (def was (if (%file? f) (List find (fn (_ p) (obj-same? (first p) x)) files) ()))
                (if (null? was) f (rest was))))))))

; Whether a script of DOC hears the event TYPE, "click" or "submit", at
; the element ND.
(def doc-hears?
  (fn (_ doc type nd)
    (if (null? nd) #f (script-hears? (%page-scripts (%page-of doc)) type nd))))

; The event TYPE at the element ND of DOC, which a script hears: what was
; put in its fields is written to its elements, the scripts are called,
; and the page is laid out again.  Answers (ALLOWED? . DOC), DOC the
; document as they leave it; ALLOWED? is #f when one stopped what the
; browser does next.
(def doc-event
  (fn (_ doc type nd)
    (def page (%page-of doc))
    (def now (List map (fn (_ p f) (pair (first p) f)) (%page-nodes page) (%fields (doc-blocks doc))))
    (List for-each (fn (_ p q) (%write-field! (first p) (rest p) (rest q))) (%page-nodes page) now)
    (def allowed (script-event! (%page-scripts page) type nd))
    (def laid (%keep-files ((List ref 4 page)) now))
    (pair allowed
          (pair (lit html)
                (pair (list (List ref 0 page) (List ref 1 page) (%page-scripts page) (first laid) (List ref 4 page))
                      (rest laid))))))

(provide browse/doc doc-scheme? doc-web? doc-fragment doc-resolve doc-slug doc-load doc-piped doc-html doc-at doc-blocks doc-tree doc-log doc-unstyled doc-title doc-inline-text doc-query doc-multipart
  doc-map-fields doc-field-index doc-entry-of doc-node doc-form doc-hears? doc-event)
