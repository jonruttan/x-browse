# A page's events
# @weight 1

A function a script gives `(on TYPE NODE FN)` is called when NODE, or an
element in it, is pressed (`click`) or a form's button sends it
(`submit`), and the page is drawn as it leaves it.

## in the terminal

### the fixture page: a button counts; a link a script stops stays, and one it does not hear goes; a form with no name in it is not sent, and one with a name is

```browse
(def site (list (pair "events.html" (doc-load "tests/fixtures/web/events.html")) (pair "styled.html" "<h1>Styled</h1>")))
(def b (spec-browse 12 60 site "events.html" (list 'complete 'enter 'enter)))
(def row (fn (_ k) (List ref k (spec-screen b 12 60))))
(def keys (fn (_ ks) (List for-each (fn (_ k) (browse-key! b k)) ks)))
(write (list (row 1)
             (do (keys (list 'complete 'enter)) (list (browse-location b) (row 9)))
             (do (keys (list 'complete 'complete 'complete 'enter)) (list (browse-location b) (row 9)))
             (do (keys (list "p" 'enter "J" "o" 'enter 'complete 'enter)) (browse-location b))
             (do (keys (list 'left)) (row 7))
             (do (keys (list "p" "p" 'enter)) (browse-location b))))
```
---
    ("Pressed 2 times" ("events.html" "The link was pressed.") ("events.html" "A name is wanted.") "styled.html?name=Jo" "Name Jo__________________ [Send]" "styled.html")

### the last thing an event logs is said; the pressed entry stays the selected one when others come before it

```browse
(def page "<div id=d></div><button id=b>Go</button><script type=text/x-lang>(on \"click\" (by-id \"b\") (fn (_ pressed) (def a (element \"a\")) (attr! \"href\" \"new.md\" a) (append! (run \"new\") a) (append! a (by-id \"d\")) (log \"first\") (log \"added\")))</script>")
(def b (spec-browse 6 40 (list (pair "p.html" page)) "p.html" (list 'complete)))
(def last (fn (_) (List ref 5 (spec-screen b 6 40))))
(write (list (Str8 starts? "button" (last))
             (do (browse-key! b 'enter) (browse-message b))
             (do (browse-key! b 'enter) (List ref 1 (spec-screen b 6 40)))
             (do (browse-key! b "p") (Str8 starts? "new.md" (last)))))
```
---
    (#t "added" "newnew" #t)

### a box or a select changes, then is pressed: a script reads it as it is now, and cannot stop it

```browse
(def page "<input type=checkbox id=c> <select id=s><option id=one>1<option id=two>2</select> <textarea id=t></textarea><script type=text/x-lang>(def is (fn (_ yes id n) (match ((eq? (attr n (by-id id)) ()) (log \"off\")) (#t (log yes))))) (on \"click\" (by-id \"c\") (fn (_ p) (is \"checked\" \"c\" \"checked\") #f)) (on \"click\" (by-id \"s\") (fn (_ p) (is \"two\" \"two\" \"selected\") (log (text (by-id \"t\")))))</script>")
(def b (spec-browse 6 60 (list (pair "p.html" page)) "p.html" (list 'complete 'enter)))
(def said (fn (_ ks) (List for-each (fn (_ k) (browse-key! b k)) ks) (browse-message b)))
(write (list (browse-message b) (said (list 'enter))
             (said (list 'complete 'complete 'enter "h" "i" 'enter "p" 'enter))
             (List ref 1 (spec-screen b 6 60))))
```
---
    ("checked" "off" "hi" "[ ] [2] hi__________________")

## at a document

### an event goes up from the element to the document, each node's functions in the order given; one that raises is logged and stops nothing, and #f stops what comes next though the rest are called

```browse
(def d (doc-html "t.html" "<div id=d><a id=a href=u.md>k</a></div><script type=text/x-lang>(on \"click\" document (fn (_ p) (log \"document\"))) (on \"click\" (by-id \"d\") (fn (_ p) (log \"div\") (first 5))) (on \"click\" (by-id \"a\") (fn (_ p) (log (text p)))) (on \"click\" (by-id \"a\") (fn (_ p) (log \"second\") #f)) (on \"submit\" document (fn (_ p) (log \"not this\")))</script>"))
(def got (doc-event d "click" (Dom by-id "a" (doc-tree d))))
(write (list (first got) (doc-log (rest got)) (first (doc-event d "click" (Dom by-id "d" (doc-tree d))))))
```
---
    (#f ("k" "second" "div" "click: first: takes a pair" "document") #t)

### a function that does not end runs out of steps, and the next event has its own

```browse
(def d (doc-html "t.html" "<b id=x>a</b><script type=text/x-lang>(on \"click\" (by-id \"x\") (fn (self p) (self p)))</script>"))
(def press (fn (_) (rest (doc-event d "click" (Dom by-id "x" (doc-tree d))))))
(write (list (doc-log (press)) (doc-log (press))))
```
---
    (("click: bounded base: out of steps") ("click: bounded base: out of steps" "click: bounded base: out of steps"))

### each entry is the element it was laid out from: links given one string by a script, and fields with no name, which stay without one

```browse
(def d (doc-html "t.html" "<a id=a>1</a> <a id=b>2</a> <input id=c> <input type=hidden id=h> <input id=e><script type=text/x-lang>(def u \"u.md\") (attr! \"href\" u (by-id \"a\")) (attr! \"href\" u (by-id \"b\"))</script>"))
(def links (Layout links (Layout make (doc-blocks d) 400 (paint-surface (paint-make 1 (fn (_ x) ()))))))
(write (List map (fn (_ l) (def x (doc-node d (first l))) (list (Dom attr "id" x) (Dom attr "name" x) (doc-entry-of d x links))) links))
```
---
    (("a" () 0) ("b" () 1) ("c" () 2) ("e" () 3))

### on takes click or submit, an element or the document, and a function

```browse
(write (doc-log (doc-html "t.html" "<p id=x>a</p><script type=text/x-lang>(on \"keydown\" document (fn (_ p) p))</script><script type=text/x-lang>(on \"click\" (first (children (by-id \"x\"))) (fn (_ p) p))</script><script type=text/x-lang>(on \"click\" document \"f\")</script>")))
```
---
    ("script 1: on: takes \"click\" or \"submit\", an element or the document, and a function" "script 2: on: takes \"click\" or \"submit\", an element or the document, and a function" "script 3: on: takes \"click\" or \"submit\", an element or the document, and a function")

### a page with no script hears nothing

```browse
(def d (doc-html "t.html" "<a href=u.md>k</a>"))
(write (list (doc-node d "u.md") (doc-hears? d "click" (first (Dom by-tag "a" (doc-tree d))))))
```
---
    (() #f)

## in a window

### Enter and a click on a button change the page; a link a script stops is not followed; a form's button is the form's submit, and is not sent

```browse
(def page "<button id=b>Go</button> <a id=a href=u.md>k</a><form id=f><input type=submit></form><script type=text/x-lang>(on \"click\" (by-id \"b\") (fn (_ p) (log \"button\"))) (on \"click\" (by-id \"a\") (fn (_ p) (log \"link\") #f)) (on \"submit\" (by-id \"f\") (fn (_ p) (log \"form\") #f))</script>")
(def w (window-open! (window-make (spec-site (list (pair "p.html" page))) (list (pair 'tab 9) (pair 'return 13)) 300 200 1) "p.html"))
(def key (fn (_ code) (window-event! w (list 'key-down code 0 #f))))
(def at (fn (_) (list (window-location w) (window-selected w) (window-message w))))
(write (list (do (key 9) (key 13) (at)) (do (key 9) (key 13) (at)) (do (key 9) (key 13) (at))
             (do (window-event! w (list 'mouse-down 'left 12 14)) (at))))
```
---
    (("p.html" 0 "button") ("p.html" 1 "link") ("p.html" 2 "form") ("p.html" 0 "button"))

## a button that sends no form

### a type=button says that no script hears it, on Enter in the terminal and in a window, and its name is not sent with the form it is in

```browse
(def form (list 0 "g.md" 'get 'urlencoded))
(def doc (pair 'markdown (list (list 'paragraph (list (list 'field 'button "no" "Do" #f () form) " " (list 'field 'submit "go" "Go" #f () form))))))
(def site (list (pair "p.md" doc) (pair "g.md" "# G")))
(def b (spec-browse 6 40 site "p.md" (list 'complete)))
(def w (window-open! (window-make (spec-site site) (list (pair 'tab 9) (pair 'return 13)) 300 200 1) "p.md"))
(def key (fn (_ code) (window-event! w (list 'key-down code 0 #f))))
(write (list (Str8 starts? "button \"no\"" (List ref 5 (spec-screen b 6 40)))
             (do (browse-key! b 'enter) (list (browse-location b) (browse-message b)))
             (do (browse-key! b 'complete) (browse-key! b 'enter) (browse-location b))
             (do (key 9) (key 13) (window-message w))))
```
---
    (#t ("p.md" "no script hears this button") "g.md?go=Go" "no script hears this button")

### a page's own type=button markup is drawn, is pressed and not sent, and the button after it sends the form without its name

```browse
(def site (list (pair "p.html" "<form action=g.md><button type=button name=no>Do</button> <button name=go value=Go>Send</button></form>") (pair "g.md" "# G")))
(def b (spec-browse 6 40 site "p.html" (list 'complete)))
(write (list (do (browse-key! b 'enter) (list (browse-location b) (browse-message b)))
             (do (browse-key! b 'complete) (browse-key! b 'enter) (browse-location b))))
```
---
    (("p.html" "no script hears this button") "g.md?go=Go")
