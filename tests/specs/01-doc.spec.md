# Locations and documents
# @weight 1

browse/doc: where a link goes from the document it is in, the slug a
heading's fragment names, and what loading a location answers.

## resolve

### a path against the document's directory, dots taken out

```browse
(write (list (doc-resolve "docs/a.md" "b.md") (doc-resolve "docs/a.md" "../b.md")
             (doc-resolve "docs/a.md" "./sub/../c.md#x") (doc-resolve "/srv/a.md" "/etc/b.md")
             (doc-resolve "a.md" "../../b.md") (doc-resolve "docs/a.md#top" "#end")
             (doc-resolve "docs/a.md" "") (doc-resolve "docs/" "x/")))
```
---
    ("docs/b.md" "b.md" "docs/c.md#x" "/etc/b.md" "../../b.md" "docs/a.md#end" "docs/a.md" "docs/x/")

### a url against the document's url

```browse
(write (list (doc-resolve "https://h.org/a/b.md" "c.md") (doc-resolve "https://h.org/a/b.md" "/c.md")
             (doc-resolve "https://h.org/a/b.md" "../c.md") (doc-resolve "https://h.org" "c.md")
             (doc-resolve "http://h.org/a/" "//g.org/x") (doc-resolve "a.md" "mailto:me@h.org")
             (doc-scheme? "about:help") (doc-scheme? "c:d") (doc-scheme? "1a:b") (doc-web? "https://x")))
```
---
    ("https://h.org/a/c.md" "https://h.org/c.md" "https://h.org/c.md" "https://h.org/c.md" "http://g.org/x" "mailto:me@h.org" #t #t #f #t)

## slugs

### lower case, spaces to hyphens, punctuation left out

```browse
(write (list (doc-slug "Second part") (doc-slug " Keys & tabs! ") (doc-slug "x-lang_v0.39")))
```
---
    ("second-part" "keys--tabs" "x-lang_v039")

## loading

### a Markdown file, text, a directory, and what is not there

```browse
(write (list (first (doc-load "tests/fixtures/index.md")) (doc-load "tests/fixtures/notes.txt")
             (doc-title "tests/fixtures/index.md" (doc-load "tests/fixtures/index.md"))
             (doc-title "tests/fixtures/notes.txt" (doc-load "tests/fixtures/notes.txt"))
             (doc-load "tests/fixtures/sub")
             (guard (e (e msg)) (doc-load "tests/fixtures/none.md"))
             (guard (e (e msg)) (doc-load "gopher://h"))))
```
---
    ('markdown ('text . "plain text\n\twith a tab\n") "Fixtures" "notes.txt" ('markdown ('heading 1 ("tests/fixtures/sub/")) ('list #f () #t ((('paragraph (('link "../" () ("../"))))) (('paragraph (('link "page.md" () ("page.md")))))))) "no such file" "no way to open this")

### a local location is found without its query, unless a file has the whole name; a form is sent to one, and a sheet read from one

```browse
(def styled (fn (_ href) (doc-blocks (doc-html "tests/fixtures/web/a.html" (Str8 append "<link rel=stylesheet href=\"" href "\"><p class=note>A</p>")))))
(def b (browse-make 6 40 (fn (_ loc . more)
  (if (str=? loc "tests/fixtures/ask.html")
    (doc-html loc "<form action=notes.txt><input name=q value=hi><input type=submit></form>") (doc-load loc)))))
(browse-open! b "tests/fixtures/ask.html" 'tab)
(List for-each (fn (_ k) (browse-key! b k)) (list 'complete 'complete 'enter))
(write (list (doc-load "tests/fixtures/notes.txt?a=1&b=2") (doc-load "tests/fixtures/web/site.css?own")
             (first (doc-load "file://tests/fixtures/index.md?a#top")) (first (doc-load "tests/fixtures/sub?a"))
             (guard (e (e msg)) (doc-load "tests/fixtures/none.md?a"))
             (browse-location b) (browse-message b)
             (equal? (styled "site.css?v=2") (styled "site.css")) (equal? (styled "site.css") (styled "none.css"))))
```
---
    (('text . "plain text\n\twith a tab\n") ('text . "its own\n") 'markdown 'markdown "no such file" "tests/fixtures/notes.txt?q=hi" () #t #f)

### a redirected document's location is where it came from, with the fragment asked for; any other passes through

```browse
(write (list (doc-at "https://h.org/a#top" (pair 'at (pair "https://w.h.org/b" (pair 'text "t"))))
             (doc-at "https://h.org/a#top" (pair 'at (pair "https://w.h.org/b#end" (pair 'text "t"))))
             (doc-at "a.md" (pair 'text "t"))))
```
---
    (("https://w.h.org/b#top" 'text . "t") ("https://w.h.org/b#end" 'text . "t") ("a.md" 'text . "t"))

### a PNG file is an image, its size and RGBA pixels; its title is its name

```browse
(def d (doc-load "tests/fixtures/dot.png"))
(write (list (first d) (List ref 1 d) (List ref 2 d) (Bytes hex (list (List ref 3 d) 0 8))
             (doc-title "tests/fixtures/dot.png" d) (doc-blocks d)))
```
---
    ('image 2 1 "ff0000ff00ff00ff" "dot.png" ())

### a GIF is an image as a PNG is: from a file, or a data: url; a GIF's bytes under another name are still an image

```browse
(def g (doc-load "tests/fixtures/dot.gif"))
(def u (doc-load "data:image/gif;base64,R0lGODlhAgABAPAAAP8AAAD/ACH5BAAAAAAALAAAAAACAAEAAAICRAoAOw=="))
(def t (doc-load "data:text/plain;base64,R0lGODlhAgABAPAAAP8AAAD/ACH5BAAAAAAALAAAAAACAAEAAAICRAoAOw=="))
(write (list (first g) (List ref 1 g) (List ref 2 g) (Bytes hex (list (List ref 3 g) 0 8))
             (doc-title "tests/fixtures/dot.gif" g)
             (Bytes hex (list (List ref 3 u) 0 8)) (first t)))
```
---
    ('image 2 1 "ff0000ff00ff00ff" "dot.gif" "ff0000ff00ff00ff" 'image)

### a data: url in base64: a PNG an image, a page by its type, text without one; its title is data: and the type; another image type, or bad base64, is refused

```browse
(def png "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAIAAAB7QOjdAAAAD0lEQVQI12P4z8DA8J8BAAf/Af8Jop8XAAAAAElFTkSuQmCC")
(def d (doc-load png))
(write (list (first d) (List ref 1 d) (List ref 2 d) (Bytes hex (list (List ref 3 d) 0 8)) (doc-title png d)
             (doc-load "data:text/markdown;charset=utf-8;base64,IyBIaQoKVGhlcmUu")
             (doc-load "data:;base64,IyBIaQoKVGhlcmUu")
             (doc-title "data:;base64,IyBIaQoKVGhlcmUu" (doc-load "data:;base64,IyBIaQoKVGhlcmUu"))
             (guard (e (e msg)) (doc-load "data:image/jpeg;base64,/9j/4AAQ"))
             (guard (e (e msg)) (doc-load "data:;base64,!!!!"))))
```
---
    ('image 2 1 "ff0000ff00ff00ff" "data:image/png" ('markdown ('heading 1 ("Hi")) ('paragraph ("There."))) ('text . "# Hi\n\nThere.") "data:text/plain" "an image this browser cannot show: image/jpeg" "a data: url whose base64 does not decode")

### a data: url not in base64 is percent-decoded: a page by its type, text without one; an image, or one with no comma, is refused

```browse
(write (list (doc-load "data:,hi%20there%21")
             (doc-load "data:text/markdown,%23%20Hi%0A%0AThere.")
             (doc-title "data:text/markdown,%23%20Hi" (doc-load "data:text/markdown,%23%20Hi"))
             (guard (e (e msg)) (doc-load "data:image/svg+xml,%3Csvg%3E"))
             (guard (e (e msg)) (doc-load "data:text/plain"))))
```
---
    (('text . "hi there!") ('markdown ('heading 1 ("Hi")) ('paragraph ("There."))) "Hi" "an image in a data: url not in base64: image/svg+xml" "a data: url with no comma")

### standard input has no name or type: HTML by its start, in any case past white space, an image by its signature, anything else text

```browse
(def piped (fn (_ s) (doc-piped s (Str8 length s))))
(def png "tests/fixtures/dot.png")
(write (list (List map (fn (_ s) (first (piped s)))
               (list "  \n<!DOCTYPE HTML><h1>Hi</h1>" "<html><p>x</p></html>" "plain <b>text</b>" "# Not *Markdown*" "" "<!doctype htm"))
             (doc-title "-" (piped "<!doctype html><title>T</title><p>x</p>"))
             (piped "a <b>\n")
             (List take 3 (doc-piped (File read-all png) (Assoc get 'size (File stat png))))))
```
---
    (('html 'html 'text 'text 'text 'text) "T" ('text . "a <b>\n") ('image 2 1))

## dump

### an image: its picture in half blocks and 24-bit colour

```browse
(write (browse-dump "tests/fixtures/dot.png" 40))
```
---
    "\x1b[0;38;2;255;0;0m▀\x1b[0;38;2;0;255;0m▀\x1b[0m\n"

### a GIF dumps as a PNG of the same pixels does

```browse
(write (equal? (browse-dump "tests/fixtures/dot.gif" 40) (browse-dump "tests/fixtures/dot.png" 40)))
```
---
    #t

### lynx's: link text led by its number, the references after

```browse
(write (browse-dump "tests/fixtures/index.md" 40))
```
---
    "Fixtures\n\nA [1]page and the [2]same page.\n\n• Italic and bold\n• [3]Back home\n\nReferences\n\n   1. tests/fixtures/sub/page.md\n   2. tests/fixtures/sub/page.md#second-part\n   3. tests/fixtures/index.md\n"

### a link in a table's cell is numbered as any other

```browse
(write (browse-dump "tests/fixtures/table.md" 40))
```
---
    "Table\n\nPage   │  Where\n───────┼────────\n[1]one │ [2]home\n\nReferences\n\n   1. tests/fixtures/sub/page.md\n   2. tests/fixtures/index.md\n"

## html

### an HTML file: its title, its blocks as Markdown's, and its links resolved as Markdown's are

```browse
(def d (doc-load "tests/fixtures/page.html"))
(write (list (first d) (doc-title "tests/fixtures/page.html" d) (doc-blocks d)
             (doc-title "tests/fixtures/sub/page.md" (doc-load "tests/fixtures/sub/page.md"))))
```
---
    ('html "A Page & its title" (('heading 1 (('styled 1 ("Fixture Page")))) ('paragraph ("A " ('link "sub/page.md" () ("page")) " and " ('link "index.md" "home" ("home")) ", with " ('strong ("bold")) ", " ('emph ("italic")) " and " ('code "code") ".")) ('list #f () #t ((('paragraph ("one"))) (('paragraph ("two " ('image "x.png" () ("an image"))))))) ('table #t (() ()) ((("Name") ("Value")) (("a") ("1")))) ('code-block "" "kept   as\n  written\n")) "A page")

### -dump of an HTML page: the links numbered and resolved against it

```browse
(write (browse-dump "tests/fixtures/page.html" 40))
```
---
    "Fixture Page\n\nA [1]page and [2]home, with bold, italic\nand code.\n\n• one\n• two [3][an image]\n\nName │ Value\n─────┼──────\na    │ 1\n\nkept   as\n  written\n\nReferences\n\n   1. tests/fixtures/sub/page.md\n   2. tests/fixtures/index.md\n   3. tests/fixtures/x.png\n"

## styles

### a page is read in its styles: a style element's, a linked sheet's beside the page, an attribute's; a sheet not there is left out; what they hide is not in the blocks

```browse
(def d (doc-load "tests/fixtures/web/styled.html"))
(write (list (doc-title "tests/fixtures/web/styled.html" d) (doc-blocks d)))
```
---
    ("Styled" (('heading 1 (('styled 41217 ("Styled Page")))) ('paragraph (('styled 12 ("A note, " ('styled 13 ("loud")) " and plain."))))))

### the blocks without their styles: each styled run is its inlines

```browse
(write (doc-unstyled (doc-blocks (doc-load "tests/fixtures/web/styled.html"))))
```
---
    (('heading 1 ("Styled Page")) ('paragraph ("A note, " "loud" " and plain.")))

### --tree: each element a line, its attributes, then the computed properties that are not their initial values

```browse
(write (browse-tree "tests/fixtures/web/styled.html"))
```
---
    "html {display: block}\n  head {display: none}\n    title {display: none}\n      \"Styled\"\n    link rel=\"stylesheet\" href=\"site.css\" {display: none}\n    link rel=\"stylesheet\" href=\"none.css\" {display: none}\n    style {display: none}\n      \".gone { display: none } h1 { color: #c00 }\"\n  body {display: block}\n    h1 {display: block; color: rgb(204 0 0); font-weight: 700}\n      \"Styled Page\"\n    p class=\"note\" {display: block; font-style: italic; text-decoration-line: underline}\n      \"A note, \"\n      span style=\"font-weight: bold\" {font-weight: 700; font-style: italic}\n        \"loud\"\n      \" and plain.\"\n    p class=\"gone\" {display: none}\n      \"Not shown.\"\n"

### a document that is not an HTML page has no tree

```browse
(write (guard (e (e msg)) (browse-tree "tests/fixtures/index.md")))
```
---
    "not an HTML page, so it has no tree"

## pdf

### a PDF file is its headings and paragraphs, by its signature; its title is its /Title

```browse
(def p (doc-load "tests/fixtures/hello.pdf"))
(write (list (first p) (doc-title "tests/fixtures/hello.pdf" p) (doc-blocks p)))
```
---
    ('pdf "Fixture title" (('heading 1 ("A PDF fixture")) ('paragraph ("This paragraph is set on two lines, the first reaching the margin and a word broken across them, in " ('strong ("bold")) ".")) ('paragraph ("A second paragraph."))))

### a PDF dumps as the page it is laid out as

```browse
(write (browse-dump "tests/fixtures/hello.pdf" 40))
```
---
    "A PDF fixture\n\nThis paragraph is set on two lines, the\nfirst reaching the margin and a word\nbroken across them, in bold.\n\nA second paragraph.\n"

## html

### a document is written as an HTML page under its title

```browse
(write (browse-html "tests/fixtures/page.html"))
```
---
    "<!DOCTYPE html>\n<html>\n<head>\n<meta charset=\"utf-8\">\n<title>A Page &amp; its title</title>\n</head>\n<body>\n<h1>Fixture Page</h1>\n<p>A <a href=\"sub/page.md\">page</a> and <a href=\"index.md\" title=\"home\">home</a>, with <strong>bold</strong>, <em>italic</em> and <code>code</code>.</p>\n<ul>\n<li>one</li>\n<li>two <img src=\"x.png\" alt=\"an image\" /></li>\n</ul>\n<table>\n<thead>\n<tr>\n<th>Name</th>\n<th>Value</th>\n</tr>\n</thead>\n<tbody>\n<tr>\n<td>a</td>\n<td>1</td>\n</tr>\n</tbody>\n</table>\n<pre><code>kept   as\n  written\n</code></pre>\n</body>\n</html>\n"

### a PDF is written as HTML, and Markdown, and text as one code block

```browse
(write (list (browse-html "tests/fixtures/hello.pdf") (browse-html "tests/fixtures/sub/page.md") (browse-html "tests/fixtures/notes.txt")))
```
---
    ("<!DOCTYPE html>\n<html>\n<head>\n<meta charset=\"utf-8\">\n<title>Fixture title</title>\n</head>\n<body>\n<h1>A PDF fixture</h1>\n<p>This paragraph is set on two lines, the first reaching the margin and a word broken across them, in <strong>bold</strong>.</p>\n<p>A second paragraph.</p>\n</body>\n</html>\n" "<!DOCTYPE html>\n<html>\n<head>\n<meta charset=\"utf-8\">\n<title>A page</title>\n</head>\n<body>\n<h1>A page</h1>\n<p>Up to the <a href=\"../index.md\">index</a>.</p>\n<h2>Second part</h2>\n<p>The end.</p>\n</body>\n</html>\n" "<!DOCTYPE html>\n<html>\n<head>\n<meta charset=\"utf-8\">\n<title>notes.txt</title>\n</head>\n<body>\n<pre><code>plain text\n\twith a tab\n</code></pre>\n</body>\n</html>\n")

### an image is no document to write

```browse
(write (guard (e (e msg)) (browse-html "tests/fixtures/dot.png")))
```
---
    "an image is not a document to write"

## to

### a document written as Markdown, and as a PDF that reads back with its title

```browse
(import x/codec/document)
(def out (browse-write "tests/fixtures/page.html" "pdf"))
(write (list (first (browse-write "tests/fixtures/page.html" "markdown"))
             (first (browse-write "tests/fixtures/hello.pdf" "markdown"))
             (Document format "out" (first out))
             (first (Document read "pdf" (first out) (List ref 2 out)))
             (guard (e (e msg)) (browse-write "tests/fixtures/dot.png" "pdf"))))
```
---
    ("# Fixture Page\n\nA [page](sub/page.md) and [home](index.md \"home\"), with **bold**, *italic* and `code`.\n\n- one\n- two ![an image](x.png)\n\n| Name | Value |\n| --- | --- |\n| a | 1 |\n\n```\nkept   as\n  written\n```\n" "# A PDF fixture\n\nThis paragraph is set on two lines, the first reaching the margin and a word broken across them, in **bold**.\n\nA second paragraph.\n" "pdf" "A Page & its title" "an image is not a document to write")
