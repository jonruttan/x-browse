# The browser
# @weight 1

browse/browser driven by keys, as (Term key) decodes them, on a small
site of Markdown held in a list; what it draws read back a row at a
time: the tab bar, the window, and the status line.


## moving

### the first screen, then a line down and to the bottom

```browse
(write (list (spec-screen (spec-browse 6 24 spec-pages "home.md" ()) 6 24)
             (spec-screen (spec-browse 6 24 spec-pages "home.md" (list "j")) 6 24)
             (spec-screen (spec-browse 6 24 spec-pages "home.md" (list "G")) 6 24)))
```
---
    ((" 1 Home" "Home" "" "See one and two." "" "home.md           1-4/11") (" 1 Home" "" "See one and two." "" "line" "home.md           2-5/11") (" 1 Home" "" "line" "" "last" "home.md          8-11/11"))

## links

### Tab selects a link and the status line shows where it goes; Enter follows it, Left comes back

```browse
(write (list (spec-screen (spec-browse 6 24 spec-pages "home.md" (list 'complete)) 6 24)
             (spec-screen (spec-browse 6 24 spec-pages "home.md" (list 'complete 'enter)) 6 24)
             (spec-screen (spec-browse 6 24 spec-pages "home.md" (list 'complete 'enter 'left)) 6 24)
             (browse-message (spec-browse 6 24 spec-pages "home.md" (list 'left)))))
```
---
    ((" 1 Home" "Home" "" "See one and two." "" "one.md            1-4/11") (" 1 One" "One" "" "Back home." "" "one.md             1-3/3") (" 1 Home" "Home" "" "See one and two." "" "one.md            1-4/11") "nothing to go back to")

### a link's fragment goes to the heading of that slug

```browse
(write (spec-screen (spec-browse 6 24 spec-pages "home.md" (list 'complete 'complete 'enter)) 6 24))
```
---
    (" 1 Two" "" "Later" "" "end" "two.md#later     8-11/11")

## tabs

### t opens a link in a new tab; > and < move between them; x closes one

```browse
(def b (spec-browse 6 30 spec-pages "home.md" (list 'complete "t")))
(def at (fn (_) (list (List ref 0 (spec-screen b 6 30)) (browse-location b))))
(write (list (at) (do (browse-key! b "<") (at)) (do (browse-key! b ">") (at))
             (do (browse-key! b "x") (at)) (do (browse-key! b "x") (browse-message b))))
```
---
    ((" 1 Home         2 One" "one.md") (" 1 Home         2 One" "home.md") (" 1 Home         2 One" "one.md") (" 1 Home" "home.md") "the last tab stays open: q quits")

## asking

### o asks for a location; Enter opens it, a missing one is said

```browse
(def b (spec-browse 6 30 spec-pages "home.md" (list "o" "t" "w" "o" ".")))
(write (list (List ref 5 (spec-screen b 6 30))
             (do (List for-each (fn (_ k) (browse-key! b k)) (list "m" "d" 'enter)) (browse-location b))
             (do (List for-each (fn (_ k) (browse-key! b k)) (list "o" "n" "o" 'enter)) (List ref 5 (spec-screen b 6 30)))
             (browse-quit? (browse-key! b "q"))))
```
---
    ("Open: two." "two.md" "no such file: no        1-4/11" #t)

## the status line

### a location too long for it keeps its end

```browse
(write (List ref 5 (spec-screen (spec-browse 6 24 (list (pair "a/very/long/path/to/home.md" (rest (first spec-pages)))) "a/very/long/path/to/home.md" ()) 6 24)))
```
---
    "…path/to/home.md  1-4/11"

## paging

### PgDn and PgUp move a page, as Space and b do

```browse
(write (list (List ref 1 (spec-screen (spec-browse 6 24 spec-pages "home.md" (list 'page-down)) 6 24))
             (List ref 1 (spec-screen (spec-browse 6 24 spec-pages "home.md" (list 'page-down 'page-up)) 6 24))))
```
---
    ("line" "Home")

## searching

### / asks for text; Enter finds it from the top, any case; n and N move between matches

```browse
(def b (spec-browse 6 24 spec-pages "home.md" (list "/" "LINE")))
(def row (fn (_ k) (List ref k (spec-screen b 6 24))))
(write (list (row 5)
             (do (browse-key! b 'enter) (row 1))
             (do (browse-key! b "n") (browse-key! b "n") (row 5))
             (do (browse-key! b "n") (browse-message b))
             (do (browse-key! b "N") (row 5))
             (do (browse-key! b "N") (browse-key! b "N") (browse-message b))))
```
---
    ("Search: LINE" "line" "home.md          8-11/11" "not found below: LINE" "home.md          7-10/11" "not found above: LINE")

### n before any search says so; / with nothing typed searches for the last text again

```browse
(def b (spec-browse 6 24 spec-pages "home.md" (list "n")))
(write (list (browse-message b)
             (do (List for-each (fn (_ k) (browse-key! b k)) (list "/" "last" 'enter "g" "/" 'enter))
                 (List ref 4 (spec-screen b 6 24)))))
```
---
    ("nothing to search for" "last")

## forms

### fields are selected as links are and drawn as lynx draws them; Enter on a text field asks for its text, on a checkbox turns it on, on a select moves to its next option

```browse
(def b (spec-browse 6 40 spec-forms "form.html" (list 'complete)))
(def row (fn (_ k) (List ref k (spec-screen b 6 40))))
(def keys (fn (_ ks) (List for-each (fn (_ k) (browse-key! b k)) ks)))
(write (list (row 0) (row 1) (row 3) (row 5)
             (do (keys (list 'enter "d" "u")) (row 5))
             (do (keys (list 'enter)) (row 1))
             (do (keys (list 'complete)) (row 5))
             (do (keys (list 'enter 'complete 'enter 'enter)) (row 1))
             (do (keys (list 'complete)) (row 5))))
```
---
    (" 1 Ask" "Q: ____________________ [ ] [a] [Go]" "(*) ( ) [Send]" "text field \"q\"                     1-3/3" "q: du" "Q: du__________________ [ ] [a] [Go]" "checkbox \"c\"                       1-3/3" "Q: du__________________ [X] [a] [Go]" "found.md?q=du&c=1&s=a              1-3/3")

### Enter on a button sends the form by GET, the fields as the query; back finds the values kept; Esc leaves a text field as it was

```browse
(def b (spec-browse 6 40 spec-forms "form.html" (list 'complete 'enter "d" "u" 'enter 'complete 'enter 'complete 'complete 'enter)))
(def row (fn (_ k) (List ref k (spec-screen b 6 40))))
(write (list (browse-location b) (row 1)
             (do (browse-key! b 'left) (list (browse-location b) (row 1)))
             (do (List for-each (fn (_ k) (browse-key! b k)) (list "p" "p" "p" 'enter "x" 'escape)) (row 1))))
```
---
    ("found.md?q=du&c=1&s=a" "Found" ("form.html" "Q: du__________________ [X] [a] [Go]") "Q: du__________________ [X] [a] [Go]")

### a field in a table's cell is selected and sent as any other

```browse
(def b (spec-browse 6 40 (list (pair "grid.html" "<form action=\"found.md\"><table><tr><td>Q<td><input name=q></table><input type=submit value=Go></form>")
                               (pair "found.md" "# Found"))
                    "grid.html" (list 'complete 'enter "d" 'enter 'complete 'enter)))
(write (browse-location b))
```
---
    "found.md?q=d"

### a hidden field is sent and is not an entry: the box after it changes, and the button pressed is sent

```browse
(def b (spec-browse 6 40 (list (pair "f.html" "<form action=g.md><input type=hidden name=h value=1><input type=checkbox name=c> <input type=submit name=go></form>") (pair "g.md" "# G"))
                    "f.html" (list 'complete 'enter 'complete 'enter)))
(write (browse-location b))
```
---
    "g.md?h=1&c=on&go=Submit"

### a radio button turns the others of its group off; a form sent by POST goes through the loader with its body

```browse
(def b (spec-browse 6 40 spec-forms "form.html" (list 'complete 'complete 'complete 'complete 'complete 'complete 'enter)))
(def row (fn (_ k) (List ref k (spec-screen b 6 40))))
(write (list (row 3) (do (browse-key! b 'complete) (row 5))
             (do (browse-key! b 'enter) (list (browse-location b) (row 1) (row 3)))))
```
---
    ("( ) (*) [Send]" "POST in.md                         1-3/3" ("in.md" "Sent" "post r=y&b=1"))

### Enter on a file field asks for a path; a multipart form sends the file whole under its name, then the other fields

```browse
(def typed (fn (_ s) (List map (fn (_ i) (Str8 sub i 1 s)) (List range 0 (Str8 length s)))))
(def b (spec-browse 6 40 spec-uploads "up.html" (list 'complete)))
(def row (fn (_ k) (List ref k (spec-screen b 6 40))))
(write (list (row 5)
             (do (List for-each (fn (_ k) (browse-key! b k))
                   (List append (list 'enter) (typed "tests/fixtures/notes.txt") (list 'enter 'complete 'complete 'enter)))
                 (list (browse-location b) (row 3)))
             (rest (Vector ref 0 spec-posted))
             (spec-run-text (Vector ref 0 spec-posted))))
```
---
    ("file field \"f\"                     1-4/4" ("in.md" "post multipart") "multipart/form-data; boundary=x-lang-form-0" "--x-lang-form-0\r\nContent-Disposition: form-data; name=\"f\"; filename=\"notes.txt\"\r\nContent-Type: application/octet-stream\r\n\r\nplain text\n\twith a tab\n\r\n--x-lang-form-0\r\nContent-Disposition: form-data; name=\"t\"\r\n\r\nhi\r\n--x-lang-form-0--\r\n")

### a file field sent by GET is its file's name; a path that is not a file is said and nothing is sent

```browse
(def typed (fn (_ s) (List map (fn (_ i) (Str8 sub i 1 s)) (List range 0 (Str8 length s)))))
(def send (fn (_ path pick)
  (def b (spec-browse 6 40 spec-uploads "up.html" (List append pick (list 'enter) (typed path) (list 'enter))))
  (List for-each (fn (_ k) (browse-key! b k)) (if (= (List length pick) 1) (list 'complete 'complete 'enter) (list 'complete 'enter)))
  (list (browse-location b) (browse-message b))))
(write (list (send "tests/fixtures/notes.txt" (list 'complete 'complete 'complete 'complete))
             (send "tests/fixtures/none.txt" (list 'complete))))
```
---
    (("in.md?g=notes.txt" ()) ("up.html" "no file to send: tests/fixtures/none.txt"))

## images

### Enter on an image's link shows it: the window empty, the picture fitted to it; back returns and the picture goes

```browse
(def site (list (pair "pics.md" "# Pics\n\n![a dot](dot.png)")
                (pair "dot.png" (doc-load "tests/fixtures/dot.png"))))
(def b (spec-browse 6 30 site "pics.md" (list 'complete 'enter)))
(write (list (spec-screen b 6 30) (browse-pictures b 'rgb) (browse-pictures b 'indexed)
             (same? (rest (first (browse-pictures b 'rgb))) (rest (first (browse-pictures b 'rgb))))
             (do (browse-key! b 'left) (list (browse-location b) (browse-pictures b 'rgb)))))
```
---
    ((" 1 dot.png" "" "" "" "" "dot.png                  0-0/0") ((1 . "\x1b[0;38;2;255;0;0m▀\x1b[0;38;2;0;255;0m▀\x1b[0m")) ((1 . "\x1b[0;38;5;196m▀\x1b[0;38;5;46m▀\x1b[0m")) #t ("pics.md" ()))

### i shows a page's images inline: empty lines below each one's brackets, its picture's rows in the window; one that does not load stays a link; i again puts them back

```browse
(def site (list (pair "pics.md" "# Pics\n\nA dot: ![a dot](dot.png) here.\n\nNone: ![gone](none.png)\n\nend")
                (pair "dot.png" (doc-load "tests/fixtures/dot.png"))))
(def b (spec-browse 9 30 site "pics.md" (list "i")))
(write (list (spec-screen b 9 30) (browse-message b) (browse-pictures b 'rgb)
             (do (browse-key! b "j") (browse-pictures b 'indexed))
             (do (browse-key! b "i") (list (browse-message b) (browse-pictures b 'rgb) (List ref 3 (spec-screen b 9 30))))))
```
---
    ((" 1 Pics" "Pics" "" "A dot: [a dot]" "" "here." "" "None: [gone]" "images inline            1-7/9") "images inline" ((4 . "\x1b[0;38;2;255;0;0m▀\x1b[0;38;2;0;255;0m▀\x1b[0m")) ((3 . "\x1b[0;38;5;196m▀\x1b[0;38;5;46m▀\x1b[0m")) ("images as links" () "A dot: [a dot] here."))

## styles

### a page is drawn in its styles; s draws every page without them, and s again with them

```browse
(def b (spec-browse 6 30 (list (pair "red.html" "<p><span style=\"color: red\">red</span> and plain</p>")) "red.html" ()))
(def at (fn (_) (Screen style-at (browse-draw! b (Screen make 6 30)) 1 0)))
(write (list (at) (do (browse-key! b "s") (list (at) (browse-message b)))
             (do (browse-key! b "s") (list (at) (browse-message b)))
             (List ref 1 (spec-screen b 6 30))))
```
---
    (50432 (0 "page styles off") (50432 "page styles on") "red and plain")

## standard input

### a document that grows is loaded again where it stands: the top line kept, the other tabs left as they were

```browse
(def box (Vector of "a\nb\nc\nd\n"))
(def site (spec-site spec-pages))
(def b (browse-make 4 24 (fn (_ loc . more) (if (str=? loc "-") (pair 'text (Vector ref 0 box)) (site loc)))))
(browse-open! b "-" 'tab)
(browse-open! b "one.md" 'tab)
(browse-key! b "1")
(browse-key! b "j")
(def before (spec-screen b 4 24))
(Vector set! 0 "a\nb\nc\nd\ne\nf\ng\n" box)
(browse-refresh! b "-")
(def after (spec-screen b 4 24))
(browse-key! b ">")
(write (list before after (spec-screen b 4 24)))
```
---
    ((" 1 -         2 One" "b" "c" "-                  2-3/4") (" 1 -         2 One" "b" "c" "-                  2-3/7") (" 1 -         2 One" "One" "" "one.md             1-2/3"))

## sides

### [ shows the left side and gives it the keys: the tabs, the pages opened, the files; Enter opens a directory below it and a file in the page; Esc gives the keys back

```browse
(Heap collect)
(def b (browse-make 14 80))
(browse-root! b "tests/fixtures")
(browse-open! b "tests/fixtures/index.md" 'tab)
(browse-key! b "[")
(def shown (spec-screen b 14 80))
(List for-each (fn (_ k) (browse-key! b k)) (list 'complete 'complete 'complete 'complete 'complete 'complete 'complete 'complete 'complete 'enter))
(def opened (spec-screen b 14 80))
(List for-each (fn (_ k) (browse-key! b k)) (list 'complete 'enter))
(def followed (spec-screen b 14 80))
(browse-key! b 'escape)
(browse-key! b "[")
(write (list shown opened followed (browse-location b) (spec-screen b 14 80)))
```
---
    ((" 1 Fixtures" "Index              │Fixtures" "Tabs               │" "                   │A page and the same page." "• 1 Fixtures       │" "                   │• Italic and bold" "Bookmarks          │• Back home" "                   │" "m keeps the page   │" "shown              │" "                   │" "History            │" "                   │" "tests/fixtures/index.md                                                    1-6/6") (" 1 Fixtures" "Index              │Fixtures" "  dex.md           │" "                   │A page and the same page." "Files              │" "                   │• Italic and bold" "• dot.gif          │• Back home" "• dot.png          │" "• hello.pdf        │" "• index.md         │" "• notes.txt        │" "• page.html        │" "• sub/             │" "tests/fixtures/index.md                                                    1-6/6") (" 1 A page" "Index              │A page" "• tests/fixtures/in│" "  dex.md           │Up to the index." "                   │" "Files              │Second part" "                   │" "• dot.gif          │The end." "• dot.png          │" "• hello.pdf        │" "• index.md         │" "• notes.txt        │" "• page.html        │" "tests/fixtures/sub/page.md                                                 1-7/7") "tests/fixtures/sub/page.md" (" 1 A page" "A page" "" "Up to the index." "" "Second part" "" "The end." "" "" "" "" "" "tests/fixtures/sub/page.md                                                 1-7/7"))

### ] shows the right side: the page's outline, its links, the pages under the root that link to it, its title; Enter on a heading goes to it

```browse
(Heap collect)
(def b (browse-make 12 80))
(browse-root! b "tests/fixtures")
(browse-open! b "tests/fixtures/sub/page.md" 'tab)
(browse-key! b "]")
(def shown (spec-screen b 12 80))
(browse-resize! b 6 80)
(List for-each (fn (_ k) (browse-key! b k)) (list 'complete 'complete 'enter))
(write (list shown (spec-screen b 6 80)))
```
---
    ((" 1 A page" "A page                                                      │This page" "                                                            │Outline" "Up to the index.                                            │" "                                                            │• A page" "Second part                                                 │  ◦ Second part" "                                                            │" "The end.                                                    │Links" "                                                            │" "                                                            │• index" "                                                            │" "tests/fixtures/sub/page.md                                                 1-7/7") (" 1 A page" "                                                            │This page" "Second part                                                 │" "                                                            │• A page" "The end.                                                    │  ◦ Second part" "tests/fixtures/sub/page.md                                                 4-7/7"))

### m keeps the page as a bookmark, shown on the left; w moves the keys between the panes; a side with no room is not drawn

```browse
(Heap collect)
(def b (spec-browse 10 80 spec-pages "home.md" (list "m" "[" "w" "w")))
(def marked (spec-screen b 10 80))
(browse-key! b "m")
(def let-go (List ref 9 (spec-screen b 10 80)))
(def narrow (spec-browse 6 30 spec-pages "home.md" (list "[")))
(write (list marked let-go (spec-screen narrow 6 30)))
```
---
    ((" 1 Home" "Index              │Home" "Tabs               │" "                   │See one and two." "• 1 Home           │" "                   │line" "Bookmarks          │" "                   │line" "• Home             │" "home.md                                                                   1-8/11") "bookmark let go: home.md                                                  1-8/11" (" 1 Home" "Home" "" "See one and two." "" "home.md                 1-4/11"))
