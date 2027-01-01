# A page in pixels
# @weight 1

browse/paint is the surface a window's page is laid out on and what draws
the layout on a canvas; browse/window is the window's state, which takes
a front's events and draws its frames.

## the surface

### running text is 16 pixels an em and a heading its level's share, times the scale: a line's height and ascent are the face's

Roboto's ascent is 1900 and its descent 500 of 2048 units an em: 18.75
pixels a line at 16 pixels an em, 37.5 at 32.

```browse
(def lines (fn (_ scale text) (Layout lines-in (Layout make (Markdown parse text) 400 (paint-surface (paint-make scale (fn (_ d) ())))) 0 400)))
(def box (fn (_ line) (list (first line) (List ref 2 line) (List ref 3 line))))
(write (list (paint-line-height (paint-make 1 (fn (_ d) ()))) (paint-line-height (paint-make 2 (fn (_ d) ())))
             (List map box (lines 1 "# H\n\na\n\n###### h"))
             (List map box (lines 2 "a"))))
```
---
    (19 38 ((0 38 30) (57 19 15) (95 12 10)) ((0 38 30)))

### text is as wide as the face sets it, a character's advance asked once a font: ASCII, and characters past it

```browse
(import gfx/face)
(import x/core/doors int/)
(def p (paint-make 1 (fn (_ d) ())))
(def l (Layout make (Markdown parse "Hello naïve—Hello **Hello**") 400 (paint-surface p)))
(def up (fn (_ a) (int/ (+ a 255) 256)))
(def face (fn (_ run) (Face shipped (if (= (List ref 4 run) 1) "Roboto-Bold" "Roboto-Regular"))))
(write (List map (fn (_ run) (list (List ref 2 run) (= (List ref 1 run) (up (Face width (face run) (List ref 2 run) 16)))))
                 (List ref 4 (first (Layout lines-in l 0 19)))))
```
---
    (("Hello" #t) (" " #t) ("naïve—Hello" #t) (" " #t) ("Hello" #t))

## drawing

### a page is black on white; a link is the palette's blue, underlined a pixel below the baseline; selected, it is reversed

The baseline is 15 pixels down a line, and the faces put an underline
150 of 2048 units below it, 100 thick: at 16 pixels, one pixel down and
one thick.

```browse
(def p (paint-make 1 (fn (_ d) ())))
(def l (Layout make (Markdown parse "[d](e)") 100 (paint-surface p)))
(def c (Canvas make 100 30))
(def at (fn (_ selected x y) (paint-draw! p c l 0 0 100 30 0 selected) (Canvas pixel c x y)))
(write (list (at () 0 0) (at () 0 16) (at () 0 17) (at () 99 29) (at 0 0 0) (at 0 99 0)))
```
---
    ((255 255 255 255) (92 92 255 255) (255 255 255 255) (255 255 255 255) (92 92 255 255) (255 255 255 255))

### a rule is drawn along the middle of its box, halfway between black and white; the part asked for is the part drawn

```browse
(def p (paint-make 1 (fn (_ d) ())))
(import x/core/doors int/)
(def l (Layout make (Markdown parse "> q") 100 (paint-surface p)))
(def r (first (Layout rules l)))
(def mid (+ (List ref 1 r) (int/ (- (List ref 3 r) 1) 2)))
(def c (Canvas make 120 60))
(Canvas fill! c 0 0 120 60 (list 9 9 9))
(paint-draw! p c l 10 20 100 30 0 ())
(write (list (first r) (List ref 2 r) (List ref 4 r)
             (Canvas pixel c (+ 10 mid) 20) (Canvas pixel c (+ 10 mid) 38) (Canvas pixel c (+ 10 mid) 39)
             (Canvas pixel c 9 20) (Canvas pixel c 110 20) (Canvas pixel c 10 50)))
```
---
    ('v 0 19 (127 127 127 255) (127 127 127 255) (255 255 255 255) (9 9 9 255) (9 9 9 255) (9 9 9 255))

## the window

### a page has the body's margin, 8 points; a line that holds only a picture is as high as it, a pixel a point, and the picture is stretched at another scale

dot.png is two pixels, red and green.

```browse
(def site (list (pair "pics.md" "![a dot](dot.png)") (pair "dot.png" (doc-load "tests/fixtures/dot.png"))))
(def at (fn (_ scale loc . places)
  (def c (window-frame! (window-open! (window-make (spec-site site) () (* scale 100) (* scale 80) scale) loc)))
  (List map (fn (_ xy) (List take 3 (Canvas pixel c (first xy) (rest xy)))) places)))
(write (list (at 1 "pics.md" (pair 7 8) (pair 8 8) (pair 9 8) (pair 10 8) (pair 8 7) (pair 8 9))
             (at 2 "pics.md" (pair 16 16) (pair 17 17) (pair 18 16) (pair 19 17) (pair 20 16) (pair 16 18))
             (at 1 "dot.png" (pair 8 8) (pair 9 8))))
```
---
    (((255 255 255) (255 0 0) (0 255 0) (255 255 255) (255 255 255) (255 255 255)) ((255 0 0) (255 0 0) (0 255 0) (0 255 0) (255 255 255) (255 255 255)) ((255 0 0) (0 255 0)))

### the moving keys scroll by a line, a page less a line, half that, to the ends; the wheel by three lines a step

The home page is a heading 38 high, five paragraphs 19 each and five
gaps of 19: 228, and 244 with its margins.  A window 120 high shows 101
of it above its status line, so its bottom is 143 down; a page is 82 and
half of one 41.

```browse
(def w (window-open! (window-make (spec-site spec-pages) (list (pair 'down 1) (pair 'space 32)) 300 120 1) "home.md"))
(def key (fn (_ code shift) (window-top (window-event! w (list 'key-down code shift #f)))))
(write (list (window-top w) (key 106 0) (key 1 0) (key 107 0) (key 107 0) (key 107 0)
             (key 103 1) (key 103 0) (key 100 0) (key 117 0) (key 32 0) (key 98 0) (key 102 0)
             (window-top (window-event! w (list 'mouse-wheel 0 1 5 5)))
             (window-top (window-event! w (list 'mouse-wheel 0 -2 5 5)))))
```
---
    (0 19 38 19 0 0 143 0 41 0 82 0 82 25 139)

### Tab and p select a link, Enter follows it, h goes back to where the page was; a click on a link follows it

```browse
(def site (list (pair "a.md" "[one](one.md) and [nowhere](none.md) and [top](#top)") (pair "one.md" "# One")))
(def w (window-open! (window-make (spec-site site) (list (pair 'tab 9) (pair 'return 13)) 300 200 1) "a.md"))
(def key (fn (_ code) (window-event! w (list 'key-down code 0 #f))))
(def at (fn (_) (list (window-location w) (window-selected w) (window-message w))))
(write (list (do (key 13) (at)) (do (key 9) (at)) (do (key 112) (at)) (do (key 13) (at)) (do (key 112) (key 13) (at))
             (do (key 112) (key 13) (at)) (do (key 104) (at)) (do (key 104) (at))
             (do (window-event! w (list 'mouse-down 'left 200 150)) (at))
             (do (window-event! w (list 'mouse-down 'right 10 15)) (at))
             (do (window-event! w (list 'mouse-down 'left 10 15)) (at))))
```
---
    (("a.md" () "no link selected: Tab selects one") ("a.md" 0 ()) ("a.md" 2 ()) ("a.md" 2 "no heading #top") ("a.md" 1 "no such file: none.md") ("one.md" () ()) ("a.md" () ()) ("a.md" () "nothing to go back to") ("a.md" () ()) ("a.md" () ()) ("one.md" () ()))

### the status line is reversed, under the page; a window made taller shows more, and the page laid out again when its width changes; s takes the styles off; closing it leaves

```browse
(def site (list (pair "red.html" "<p><span style=\"background-color: red\">x</span></p><p>a</p><p>b</p><p>c</p><p>d</p><p>e</p>")))
(def w (window-open! (window-make (spec-site site) () 100 100 1) "red.html"))
(def px (fn (_ x y) (List take 3 (Canvas pixel (window-frame! w) x y))))
(write (list (px 8 8) (px 99 81) (px 99 80) (window-dirty? w)
             (window-top (window-event! w (list 'key-down 71 0 #f)))
             (window-top (window-resize! w 100 300 1)) (px 99 281)
             (do (window-event! w (list 'key-down 115 0 #f)) (list (window-message w) (px 8 8)))
             (window-quit? w) (window-quit? (window-event! w (list 'close)))))
```
---
    ((255 0 0) (0 0 0) (255 255 255) #f 144 0 (0 0 0) ("page styles off" (255 255 255)) () #t)

### a window with nothing to do collects what waiting makes: the heap shrinks from one wait to the next with no frame drawn between them

```browse
(def began (first (Sys time-of-day)))
(def frames (Vector of 0))
(def last (Vector of ()))
(def shrank (Vector of #f))
(def closed (Vector of #f))
(def-class IdleFront ()
  (static
    (method open (_ title w h scale) 'win)
    (method scaling! (_ win how) win)
    (method text! (_ win on) win)
    (method keys (_) ())
    (method size (_ win) (list 300 200))
    (method density (_ win) 1)
    (method picture! (_ win w h) win)
    (method show! (_ win pixels) (Vector set! 0 () last) (Vector set! 0 (+ 1 (Vector ref 0 frames)) frames))
    (method close (_ win) ())
    ; the heap less than at the last wait, or ten seconds gone, closes it, once
    (method poll (_ win)
      (def count (Heap count))
      (when (if (null? (Vector ref 0 last)) #f (< count (Vector ref 0 last))) (Vector set! 0 #t shrank))
      (Vector set! 0 (if (= 0 (Vector ref 0 frames)) () count) last)
      (if (Vector ref 0 closed) ()
        (when (if (Vector ref 0 shrank) #t (< 10 (- (first (Sys time-of-day)) began))) (Vector set! 0 #t closed) (list 'close))))))
(def left (window-run IdleFront (list "a.md") (spec-site (list (pair "a.md" "hello")))))
(write (list left (Vector ref 0 shrank) (Vector ref 0 frames)))
```
---
    (() #t 1)
