# Forms in a window
# @weight 1

browse/window with browse/form: a window's fields are filled in as the
terminal's are, its forms sent, and a link to a heading moves to it.
Keys are SDL's codes, a letter's its lower case, with what is held, and what
they type comes after them as text events.

## filling in

### text typed, a box ticked, a select moved on and the form sent by GET; the page gone back to has them still

```browse
(def keys (list (pair 'tab 9) (pair 'return 13) (pair 'backspace 8) (pair 'space 32)))
(def w (window-open! (window-make (spec-site spec-forms) keys 300 200 1) "form.html"))
(def key (fn (_ code held) (window-event! w (list 'key-down code held #f))))
(def tab (fn (_) (key 9 0)))
(def enter (fn (_) (key 13 0)))
(tab) (enter)
(def before (window-typing w))
(def types (fn (_ code held text) (key code held) (window-event! w (list 'text text))))
(types 104 1 "H") (types 105 0 "i") (types 32 0 " ") (types 50 1 "@") (types 101 0 "é") (key 8 0)
(def typed (window-typing w))
(enter)
(def kept (window-typing w))
(tab) (enter) (tab) (enter) (tab) (enter)
(def sent (window-location w))
(key 104 0)
(def back (window-location w))
(tab) (enter)
(write (list before typed kept sent back (window-typing w)))
```
---
    ("" "Hi @" () "found.md?q=Hi+%40&c=1&s=2" "form.html" "Hi @")

### a form sent by POST goes through the loader with its body, one radio button of its group on

```browse
(Vector set! 0 () spec-posted)
(def w (window-open! (window-make (spec-site spec-forms) (list (pair 'tab 9) (pair 'return 13)) 300 200 1) "form.html"))
(def key (fn (_ code) (window-event! w (list 'key-down code 0 #f))))
(key 112) (key 112) (key 13) (key 9) (key 13)
(write (list (window-location w) (Vector ref 0 spec-posted)))
```
---
    ("in.md" "r=y&b=1")

### while a field takes text the keys are its own, and only a text event types; Tab keeps the text and moves on, Escape leaves the field as it was; the key that chose the field types nothing in it

```browse
(def keys (list (pair 'tab 9) (pair 'return 13) (pair 'escape 27)))
(def w (window-open! (window-make (spec-site spec-forms) keys 300 200 1) "form.html"))
(def key (fn (_ code) (window-event! w (list 'key-down code 0 #f))))
(def texts (fn (_ s) (window-event! w (list 'text s))))
(def at (fn (_) (list (window-typing w) (window-selected w))))
(key 9)
(write (list (do (key 108) (texts "l") (at))
             (do (key 113) (list (window-quit? w) (at)))
             (do (texts "q") (at)) (do (texts "日本") (at))
             (do (key 9) (texts "x") (at))
             (do (key 112) (texts "p") (key 13) (key 122) (texts "z") (at))
             (do (key 27) (texts "y") (at)) (do (key 13) (at))))
```
---
    (("" 0) (() ("" 0)) ("q" 0) ("q日本" 0) (() 1) ("q日本z" 0) (() 0) ("q日本" 0))

### a press on a field takes its text, and one elsewhere keeps what was typed

```browse
(def w (window-open! (window-make (spec-site (list (pair "p.html" "<form action=g.md><input name=a></form>"))) () 300 200 1) "p.html"))
(def press (fn (_ x y) (window-event! w (list 'mouse-down 'left x y))))
(press 12 14)
(window-event! w (list 'text "x"))
(def typed (window-typing w))
(press 200 150)
(def kept (window-typing w))
(press 12 14)
(write (list typed kept (window-typing w)))
```
---
    ("x" () "x")

### text wider than the window is drawn from its end on, whole characters at a time

```browse
(def w (window-open! (window-make (spec-site (list (pair "p.html" (Str8 append "<input name=a value=\"" (Str8 join "" (List map (fn (_ i) "é") (List range 0 60))) "\">")))) () 100 100 1) "p.html"))
(window-event! w (list 'mouse-down 'left 12 14))
(window-frame! w)
(write (list (Str8 length (window-typing w)) (window-dirty? w)))
```
---
    (120 #f)

### a script hears a box's click with the box changed, and stops a form before it is sent

```browse
(def page "<form id=f action=g.md><input type=checkbox id=c name=c value=1> <input type=submit></form><script type=text/x-lang>(on \"click\" (by-id \"c\") (fn (_ p) (log (match ((attr \"checked\" p) \"on\") (#t \"off\"))))) (on \"submit\" (by-id \"f\") (fn (_ p) (log \"stopped\") #f))</script>")
(def w (window-open! (window-make (spec-site (list (pair "p.html" page) (pair "g.md" "# G"))) (list (pair 'tab 9) (pair 'return 13)) 300 200 1) "p.html"))
(def key (fn (_ code) (window-event! w (list 'key-down code 0 #f))))
(key 9)
(write (list (do (key 13) (window-message w)) (do (key 13) (window-message w))
             (do (key 9) (key 13) (list (window-location w) (window-message w)))))
```
---
    ("on" "off" ("p.html" "stopped"))

## a link to a heading

The second page is a heading 38 high, three paragraphs 19 each and gaps
of 19, so its second heading is 171 down, and 179 with the margin.

### a page opened at a heading, a link to one in the page that wraps, and one that is not there

```browse
(def site (list (pair "b.md" "# One\n\n[go](#a-long-heading-that-wraps) [no](#none)\n\n## A long heading that wraps\n\nx")))
(def w (window-open! (window-make (spec-site spec-pages) () 300 60 1) "two.md#later"))
(def v (window-open! (window-make (spec-site site) (list (pair 'tab 9) (pair 'return 13)) 150 60 1) "b.md"))
(def key (fn (_ code) (window-event! v (list 'key-down code 0 #f))))
(write (list (window-top w)
             (do (key 9) (key 13) (window-top v))
             (do (key 9) (key 13) (window-message v))))
```
---
    (179 103 "no heading #none")
