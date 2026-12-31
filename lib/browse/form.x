; # x-browse -- a terminal browser on x-lang
;
; ## lib/browse/form.x -- a page's fields changed, and what a form sends
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A field's value lives in its document, whose field inline is rewritten:
; every change here answers another document, so a page gone back to has
; the values as they were left.  A field is named by its number K among
; the document's fields (doc-field-index).  The terminal (browse/browser)
; and the window (browse/window) both fill in forms through these.

(module browse/form)

(import x/type/vector)
(import x/type/path)
(import x/core/doors int& char->int)
(import browse/doc doc-resolve doc-fragment doc-blocks doc-map-fields doc-query doc-multipart)

; --- a field ----------------------------------------------------------------------

; A field inline, (field TYPE NAME VALUE ON OPTIONS FORM) as x/codec/html
; answers one: its parts, and a copy with one changed.
(def field-type (fn (_ f) (List ref 1 f)))
(def field-name (fn (_ f) (List ref 2 f)))
(def field-value (fn (_ f) (List ref 3 f)))
(def field-on (fn (_ f) (List ref 4 f)))
(def field-options (fn (_ f) (List ref 5 f)))
(def field-form (fn (_ f) (List ref 6 f)))
(def %with-value
  (fn (_ f v) (list (lit field) (field-type f) (field-name f) v (field-on f) (field-options f) (field-form f))))
(def %with-on
  (fn (_ f on) (list (lit field) (field-type f) (field-name f) (field-value f) on (field-options f) (field-form f))))
(def %form-index (fn (_ f) (if (null? (field-form f)) () (first (field-form f)))))

; Whether pressing the field X changes it in place.
(def field-changes?
  (fn (_ x) (if (str? x) #f (List includes? (field-type x) (list (lit checkbox) (lit radio) (lit select))))))

; --- changing one -----------------------------------------------------------------

; DOC with BLOCKS in place of its own.
(def %with-blocks
  (fn (_ doc blocks)
    (if (if (eq? (first doc) (lit html)) #t (eq? (first doc) (lit pdf)))
      (pair (first doc) (pair (first (rest doc)) blocks))
      (pair (lit markdown) blocks))))

; DOC with its fields mapped through F, as (doc-map-fields) calls it.
(def %edit (fn (_ doc f) (%with-blocks doc (doc-map-fields (doc-blocks doc) f))))

; Whether Y is a radio button of X's group: the same name in the same form.
(def %same-group?
  (fn (_ x y)
    (match ((not (eq? (field-type y) (lit radio))) #f)
           ((null? (field-name x)) #f)
           ((null? (field-name y)) #f)
           ((not (str=? (field-name x) (field-name y))) #f)
           (#t (eq? (%form-index x) (%form-index y))))))

; The value of the option after F's, the first after the last.
(def %next-option
  (fn (_ f)
    (def opts (field-options f))
    (if (null? opts) (field-value f)
      ((fn (self os)
         (match ((null? os) (first (first opts)))
                ((str=? (first (first os)) (field-value f))
                  (if (null? (rest os)) (first (first opts)) (first (first (rest os)))))
                (#t (self (rest os)))))
       opts))))

; DOC with its field X, number K, pressed: a checkbox turned over, a radio
; button on and its group's others off, a select at its next option.
(def form-press
  (fn (_ doc k x)
    (def t (field-type x))
    (%edit doc
      (fn (_ j y)
        (match ((eq? t (lit checkbox)) (if (= j k) (%with-on y (not (field-on y))) y))
               ((eq? t (lit select)) (if (= j k) (%with-value y (%next-option y)) y))
               ((= j k) (%with-on y #t))
               ((%same-group? x y) (%with-on y #f))
               (#t y))))))

; DOC with TEXT in its field number K.
(def form-fill
  (fn (_ doc k text) (%edit doc (fn (_ j y) (if (= j k) (%with-value y text) y)))))

; TEXT without its last character.
(def form-chop
  (fn (_ text)
    ((fn (self i)
       (if (< i 1) ""
         (if (= (int& (char->int (Str8 ref (- i 1) text)) 192) 128) (self (- i 1)) (Str8 sub 0 (- i 1) text))))
     (Str8 length text))))

; --- sending ----------------------------------------------------------------------

; What the form numbered FORM sends from BLOCKS: its named fields in
; order, a checkbox or radio button only when on, a type=button never, a
; submit button only the
; one pressed, field PRESSED.  Each is (NAME . VALUE), but a file field is
; (NAME PATH) when the form is MULTIPART, its file sent whole, and else
; (NAME . FILE), the file's name alone, as a browser sends it.
(def %params
  (fn (_ blocks form pressed multipart)
    (def out (Vector of ()))
    (def add! (fn (_ p) (Vector set! 0 (pair p (Vector ref 0 out)) out)))
    (doc-map-fields blocks
      (fn (_ j y)
        (when (if (null? (field-name y)) #f (eq? (%form-index y) form))
          ((fn (_ t)
             (match ((eq? t (lit button)) ())
                    ((eq? t (lit submit)) (when (= j pressed) (add! (pair (field-name y) (field-value y)))))
                    ((match ((eq? t (lit checkbox)) #t) (#t (eq? t (lit radio))))
                      (when (field-on y) (add! (pair (field-name y) (field-value y)))))
                    ((eq? t (lit file))
                      (add! (if multipart (list (field-name y) (field-value y))
                              (pair (field-name y) (if (str=? (field-value y) "") "" (Path basename (field-value y)))))))
                    (#t (add! (pair (field-name y) (field-value y))))))
           (field-type y)))
        y))
    (List reverse (Vector ref 0 out))))

; Whether the submit button X sends its form by POST.
(def form-post? (fn (_ x) (eq? (List ref 2 (field-form x)) (lit post))))

; URL with PARAMS as its query, in place of any it has.
(def %with-query
  (fn (_ url params)
    (def q (Str8 index-of "?" url))
    (Str8 append (if (null? q) url (Str8 sub 0 q url)) "?" (doc-query params))))

; Where the form of the submit button X, field K of DOC, sends: its action
; resolved against LOC, where DOC is, with the query for GET.
(def form-target
  (fn (_ loc doc x k)
    (def form (field-form x))
    (def action (first (doc-fragment (doc-resolve loc (List ref 1 form)))))
    (if (form-post? x) action
      (%with-query action (%params (doc-blocks doc) (first form) k #f)))))

; The body the form of X, field K of DOC, sends by POST: a query, or when
; the form's encoding is multipart, the one that carries files, a
; multipart body with them.  Raises when a file it names cannot be read.
(def form-body
  (fn (_ doc x k)
    (def form (field-form x))
    (def multipart (eq? (List ref 3 form) (lit multipart)))
    (def params (%params (doc-blocks doc) (first form) k multipart))
    (if multipart (doc-multipart params) (doc-query params))))

(provide browse/form field-type field-name field-value field-form field-changes? form-press form-fill form-chop
  form-post? form-target form-body)
