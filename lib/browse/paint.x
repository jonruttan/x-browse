; # x-browse -- a terminal browser on x-lang
;
; ## lib/browse/paint.x -- a page's layout painted in pixels
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; A painter is the surface a window's page is laid out on (x/codec/layout)
; and what draws that layout on a canvas (gfx/canvas).  A unit is a pixel.
; Text is set from the gfx library's faces: Roboto, Roboto Bold for bold
; text and headings, Roboto Mono for code, which has no bold.  Italic is
; the upright face sheared.  Running text is %base-px pixels an em and a
; heading its level's share of that, both times the painter's scale, the
; screen's pixels a point.
;
; A character's advance is asked of the face once a font and kept: (Face
; width) reads each glyph's outline record on every call, and a layout
; measures every word.  A run's text is set as a mask once and kept while
; a frame draws it: the masks kept are those the last frame drew, so a
; page scrolled a line sets only the line that came into view.
;
; A style's colours are the 256-colour palette's, xterm's: the terminal's
; own text colour is black here and its background white.  Dim text is
; halfway between the two, as the rules are.

(module browse/paint)

(import x/type/vector)
(import x/codec/layout)
(import x/codec/utf8 utf8-seq-len)
(import x/tui/style)
(import x/core/doors int/ char->int)
(import gfx/canvas)
(import gfx/face)

; --- sizes ----------------------------------------------------------------------

; CSS's medium font size as browsers set it, in pixels (CSS Fonts 3, 3.5).
(def %base-px 16)

; A heading's font size, a percentage of the running text's, by level;
; level 0 is running text (HTML, 15.3.6 Sections and headings: 2em,
; 1.5em, 1.17em, 1em, 0.83em, 0.67em).
(def %heading-percent (list 100 200 150 117 100 83 67))

; Where the shipped faces' post tables put an underline, in the 2048 units
; of their em: its top that far below the baseline, and that thick.
(def %em-units 2048)
(def %underline-below 150)
(def %underline-thick 100)

; An oblique face leans 14 degrees unless a font says (CSS Fonts 4,
; 2.4): a pixel across for every %lean-rows up, 1 / tan 14.
(def %lean-rows 4)

(def %faces (list "Roboto-Regular" "Roboto-Bold" "RobotoMono-Regular"))

; --- colours --------------------------------------------------------------------

(def %ink (list 0 0 0))
(def %paper (list 255 255 255))

; The palette's first sixteen, xterm's defaults (XTerm-col.ad).
(def %ansi
  (list (list 0 0 0) (list 205 0 0) (list 0 205 0) (list 205 205 0)
        (list 0 0 238) (list 205 0 205) (list 0 205 205) (list 229 229 229)
        (list 127 127 127) (list 255 0 0) (list 0 255 0) (list 255 255 0)
        (list 92 92 255) (list 255 0 255) (list 0 255 255) (list 255 255 255)))

; The colour cube's levels (xterm, 256colres.pl).
(def %levels (list 0 95 135 175 215 255))

; What is left of A, 0 or more, divided by N.
(def %left (fn (_ a n) (- a (* n (int/ a n)))))

; Colour C of the 256: the sixteen, the 6 x 6 x 6 cube from 16, then 24
; greys from 232, 8 and every 10 after.
(def %palette
  (fn (_ c)
    (match ((< c 16) (List ref c %ansi))
           ((< c 232)
             ((fn (_ k) (list (List ref (int/ k 36) %levels) (List ref (%left (int/ k 6) 6) %levels) (List ref (%left k 6) %levels)))
              (- c 16)))
           (#t ((fn (_ v) (list v v v)) (+ 8 (* 10 (- c 232))))))))

(def %halfway
  (fn (_ a b) (List map (fn (_ i) (int/ (+ (List ref i a) (List ref i b)) 2)) (list 0 1 2))))

; STYLE's text colour and what is behind it, (INK . PAPER): PAPER nil when
; the style gives no background, so nothing is filled.  A reversed style's
; two are exchanged, and it always has a background.
(def %colours
  (fn (_ style)
    (def fg ((fn (_ c) (if (null? c) %ink (%palette c))) (Style fg style)))
    (def bg ((fn (_ c) (if (null? c) () (%palette c))) (Style bg style)))
    (def ink (if (Style has? style (lit dim)) (%halfway fg (if (null? bg) %paper bg)) fg))
    (if (Style has? style (lit reverse))
      (pair (if (null? bg) %paper bg) ink)
      (pair ink bg))))

; --- the painter ----------------------------------------------------------------

; A painter is a vector: 0 its scale, 1 the faces opened, by their place
; in %faces, 2 its fonts, ((KEY . FONT) ...), 3 what answers a picture, 4
; the masks this frame has drawn and 5 those the last one drew, each
; ((FONT TEXT . MASK) ...).
(def %scale (fn (_ p) (Vector ref 0 p)))

(def %face
  (fn (_ p i)
    (when (null? (Vector ref i (Vector ref 1 p)))
      (Vector set! i (Face shipped (List ref i %faces)) (Vector ref 1 p)))
    (Vector ref i (Vector ref 1 p))))

; A font is a vector: 0 its face, 1 its pixels an em, 2 whether it leans,
; 3 the advances of the characters below 128, by code, 4 those of the
; others, ((CHARACTER . ADVANCE) ...), 5 its face's metrics at its size.
(def %font-make
  (fn (_ face px lean)
    (Vector of face px lean (Vector make 128 ()) () (Face metrics face px))))

; The font text in STYLE is set in: LEVEL 0 for running text or a
; heading's, MONO for code.  One font a face, a size and a lean, kept.
(def %font
  (fn (_ p style level mono)
    (def i (match (mono 2) ((Style has? style (lit bold)) 1) (#t 0)))
    (def lean (Style has? style (lit italic)))
    (def key (+ i (* 3 (+ level (if lean 7 0)))))
    ((fn (_ kept)
       (if (null? kept)
         ((fn (_ f) (Vector set! 2 (pair (pair key f) (Vector ref 2 p)) p) f)
          (%font-make (%face p i) (int/ (* (%scale p) %base-px (List ref level %heading-percent)) 100) lean))
         (rest kept)))
     (List find (fn (_ e) (= (first e) key)) (Vector ref 2 p)))))

(def %px (fn (_ font) (Vector ref 1 font)))

; Parts of 256 as whole pixels, none lost.
(def %up (fn (_ v) (int/ (+ v 255) 256)))

(def %height (fn (_ font) ((fn (_ m) (%up (+ (first m) (List ref 1 m) (List ref 2 m)))) (Vector ref 5 font))))
(def %ascent (fn (_ font) (%up (first (Vector ref 5 font)))))

; The advance of the one character S in FONT, in 1/256 of a pixel.
(def %set-advance (fn (_ font s) (Face width (Vector ref 0 font) s (%px font))))

(def %ascii-advance
  (fn (_ font code text i)
    (when (null? (Vector ref code (Vector ref 3 font)))
      (Vector set! code (%set-advance font (Str8 sub i 1 text)) (Vector ref 3 font)))
    (Vector ref code (Vector ref 3 font))))

(def %other-advance
  (fn (_ font s)
    ((fn (_ kept)
       (if (null? kept)
         ((fn (_ a) (Vector set! 4 (pair (pair s a) (Vector ref 4 font)) font) a) (%set-advance font s))
         (rest kept)))
     (List find (fn (_ e) (str=? (first e) s)) (Vector ref 4 font)))))

; How far TEXT moves the pen in FONT, in 1/256 of a pixel: each
; character's advance, kept.
(def %advance
  (fn (_ font text)
    (def end (Str8 length text))
    ((fn (self i sum)
       (if (< i end)
         ((fn (_ b)
            (if (< b 128)
              (self (+ i 1) (+ sum (%ascii-advance font b text i)))
              ((fn (_ n) (self (+ i n) (+ sum (%other-advance font (Str8 sub i n text)))))
               ((fn (_ n) (match ((< n 1) 1) ((< (- end i) n) (- end i)) (#t n))) (utf8-seq-len b)))))
          (char->int (Str8 ref i text)))
         sum))
     0 0)))

(def %width (fn (_ font text) (%up (%advance font text))))

; TEXT set in FONT as (Face mask) answers it: the last frame's when it
; drew this text, else set now.  Kept for the next.
(def %mask
  (fn (_ p font text)
    (def same? (fn (_ e) (if (eq? (first e) font) (str=? (first (rest e)) text) #f)))
    ((fn (_ now)
       (if (null? now)
         ((fn (_ before)
            ((fn (_ m) (Vector set! 4 (pair (pair font (pair text m)) (Vector ref 4 p)) p) m)
             (if (null? before) (Face mask (Vector ref 0 font) text (%px font)) (rest (rest before)))))
          (List find same? (Vector ref 5 p)))
         (rest (rest now))))
     (List find same? (Vector ref 4 p)))))

; A frame begins: the masks the one before it drew are the ones kept.
(def %frame! (fn (_ p) (Vector set! 5 (Vector ref 4 p) p) (Vector set! 4 () p)))

; --- drawing --------------------------------------------------------------------

(def %blank? (fn (_ s) (str=? (Str8 trim s) "")))

; A divided by N, rounded down, and what is left: N above 0.
(def %floor-div (fn (_ a n) (if (< a 0) (- 0 (int/ (- (+ n -1) a) n)) (int/ a n))))
(def %floor-rem (fn (_ a n) (- a (* n (%floor-div a n)))))

; MASK stamped in COLOUR on CANVAS, its pen at X and its baseline at Y.
; Leaning, it is stamped in bands of %lean-rows rows, each a pixel right
; of the one below: a row D rows above the baseline is D / %lean-rows
; pixels right, one below it left.
(def %stamp!
  (fn (_ canvas x y mask colour lean)
    (def m (first mask))
    (def left (- x (List ref 1 mask)))
    (def top (- y (List ref 2 mask)))
    (if (not lean)
      (Canvas stamp! canvas left top m 0 0 (first m) (List ref 1 m) colour)
      ((fn (self r)
         (when (< r (List ref 1 m))
           ((fn (_ d)
              ((fn (_ rows)
                 (Canvas stamp! canvas (+ left (%floor-div d %lean-rows)) (+ top r) m 0 r (first m) rows colour)
                 (self (+ r rows)))
               (+ 1 (%floor-rem d %lean-rows))))
            (- (List ref 2 mask) r))))
       0))))

; TEXT drawn in FONT and STYLE on CANVAS: its pen at X, its line's top at
; Y, its baseline ASCENT below that, the line HEIGHT high and the text
; WIDTH wide.  A style's background fills the text's part of the line;
; an underline and a strike are as thick as the faces' own underline.
(def %text!
  (fn (_ p canvas x y width height ascent text font style)
    (def c (%colours style))
    (def thick ((fn (_ t) (if (< t 1) 1 t)) (int/ (* (%px font) %underline-thick) %em-units)))
    (unless (null? (rest c)) (Canvas fill! canvas x y width height (rest c)))
    (unless (%blank? text)
      (%stamp! canvas x (+ y ascent) (%mask p font text) (first c) (Vector ref 2 font)))
    (when (Style has? style (lit underline))
      (Canvas fill! canvas x (+ y ascent (int/ (* (%px font) %underline-below) %em-units)) width thick (first c)))
    (when (Style has? style (lit strike))
      ; through the middle of the capitals
      (Canvas fill! canvas x (- (+ y ascent) (int/ (%up (List ref 3 (Vector ref 5 font))) 2)) width thick (first c)))))

; The picture SRC drawn W by H with its top left at X Y: as it is when
; that is its size, else stretched to it.
(def %picture!
  (fn (_ canvas x y w h src)
    (if (if (= w (first src)) (= h (List ref 1 src)) #f)
      (Canvas blend! canvas x y src 0 0 w h)
      (Canvas nine! canvas x y w h src 0 0 0 0))))

(def %run!
  (fn (_ p canvas x y line run selected)
    (def what (List ref 2 run))
    (def at (+ x (List ref 1 line) (first run)))
    (def style ((fn (_ s) (if (if (null? selected) #f (if (null? (List ref 5 run)) #f (= (List ref 5 run) selected)))
                            (Style with s (lit (reverse)))
                            s))
                (List ref 4 run)))
    (if (str? what)
      (%text! p canvas at y (List ref 1 run) (List ref 2 line) (List ref 3 line) what (List ref 3 run) style)
      ; a picture stands on the baseline
      ((fn (_ src)
         (unless (null? src)
           (%picture! canvas at (- (+ y (List ref 3 line)) (List ref 4 what)) (List ref 3 what) (List ref 4 what) src)))
       ((Vector ref 3 p) (List ref 1 what))))))

; A rule's line, one pixel a point thick along the middle of its box.
(def %rule!
  (fn (_ p canvas x y rule)
    (def k (%scale p))
    (def colour (%halfway %ink %paper))
    (if (eq? (first rule) (lit h))
      (Canvas fill! canvas (+ x (List ref 1 rule)) (+ y (List ref 2 rule) (int/ (- (List ref 4 rule) k) 2)) (List ref 3 rule) k colour)
      (Canvas fill! canvas (+ x (List ref 1 rule) (int/ (- (List ref 3 rule) k) 2)) (+ y (List ref 2 rule)) k (List ref 4 rule) colour))))

; --- what a window asks for -----------------------------------------------------

; A painter at SCALE pixels a point.  PICTURES answers a picture's canvas
; for its destination, or nil for one that is not shown.
(def paint-make (fn (_ scale pictures) (Vector of scale (Vector make 3 ()) () pictures () ())))

; The surface P lays a document out on.  A picture is as many points wide
; and high as it has pixels.
(def paint-surface
  (fn (_ p)
    (Layout surface
      (fn (_ style level mono) (%font p style level mono))
      (fn (_ text font) (%width font text))
      ()
      (fn (_ font) (%height font))
      (fn (_ font) (%ascent font))
      (fn (_ destination)
        ((fn (_ src) (if (null? src) () (pair (* (%scale p) (first src)) (* (%scale p) (List ref 1 src)))))
         ((Vector ref 3 p) destination)))
      ())))

; The part of LAYOUT from TOP down drawn on CANVAS in the W by H pixels at
; X Y, on white: its lines, its rules, the link SELECTED reversed.  What
; reaches past the bottom of that part is drawn too: the caller draws
; what is below it afterwards.
(def paint-draw!
  (fn (_ p canvas layout x y w h top selected)
    (%frame! p)
    (Canvas fill! canvas x y w h %paper)
    (List for-each
      (fn (_ line)
        (List for-each (fn (_ run) (%run! p canvas x (+ y (- (first line) top)) line run selected)) (List ref 4 line)))
      (Layout lines-in layout top h))
    (List for-each
      (fn (_ rule)
        (when (if (< (List ref 2 rule) (+ top h)) (< top (+ (List ref 2 rule) (List ref 4 rule))) #f)
          (%rule! p canvas x (- y top) rule)))
      (Layout rules layout))
    canvas))

; CANVAS white all over: what is beside a page and under it.
(def paint-clear!
  (fn (_ canvas) (Canvas fill! canvas 0 0 (first canvas) (List ref 1 canvas) %paper)))

; The height of a line of P's running text: what a moving key scrolls
; by, and how high a bar is.
(def paint-line-height (fn (_ p) (%height (%font p 0 0 #f))))

; TEXT drawn on CANVAS in STYLE's running-text font, in a bar W wide and a
; line high with its top left at X Y, filled with the style's background,
; the text a space in from its left.  A window's status line: drawn after
; the page (paint-draw!), over what of it reaches there.
(def paint-bar!
  (fn (_ p canvas x y w text style)
    (def font (%font p style 0 #f))
    (def c (%colours style))
    (Canvas fill! canvas x y w (%height font) (if (null? (rest c)) %paper (rest c)))
    (unless (%blank? text)
      (%stamp! canvas (+ x (%width font " ")) (+ y (%ascent font)) (%mask p font text) (first c) #f))
    canvas))

; TEXT's width in the font (paint-bar!) sets STYLE in.
(def paint-bar-width (fn (_ p text style) (%width (%font p style 0 #f) text)))

(provide browse/paint paint-make paint-surface paint-draw! paint-clear! paint-line-height paint-bar! paint-bar-width)
