# Forms in a window
# @weight 1

browse/window with browse/form: a window's fields are filled in as the
terminal's are, its forms sent, and a link to a heading moves to it.
Keys are SDL's codes, a letter's its lower case, with what is held.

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
(key 104 1) (key 105 0) (key 32 0) (key 50 0) (key 120 0) (key 8 0)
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
    ("" "Hi 2" () "found.md?q=Hi+2&c=1&s=2" "form.html" "Hi 2")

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

### while a field takes text the keys are its own; Tab keeps the text and moves on, Escape leaves the field as it was; a sign on shift is said, a command's key is no text, caps lock turns shift over

```browse
(def keys (list (pair 'tab 9) (pair 'return 13) (pair 'escape 27)))
(def w (window-open! (window-make (spec-site spec-forms) keys 300 200 1) "form.html"))
(def key (fn (_ code held) (window-event! w (list 'key-down code held #f))))
(def at (fn (_) (list (window-typing w) (window-selected w) (window-message w))))
(key 9 0) (key 13 0)
(write (list (do (key 113 0) (list (window-quit? w) (at)))
             (do (key 50 1) (at)) (do (key 97 64) (at))
             (do (key 97 8192) (key 97 8193) (at))
             (do (key 9 0) (at))
             (do (key 112 0) (key 13 0) (key 122 0) (at))
             (do (key 27 0) (at)) (do (key 13 0) (at))))
```
---
    ((() ("q" 0 ())) ("q" 0 "a window cannot type the signs on shift") ("q" 0 ()) ("qAa" 0 ()) (() 1 ()) ("qAaz" 0 ()) (() 0 ()) ("qAa" 0 ()))

### a press on a field takes its text, and one elsewhere keeps what was typed

```browse
(def w (window-open! (window-make (spec-site (list (pair "p.html" "<form action=g.md><input name=a></form>"))) () 300 200 1) "p.html"))
(def press (fn (_ x y) (window-event! w (list 'mouse-down 'left x y))))
(press 12 14)
(window-event! w (list 'key-down 120 0 #f))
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
