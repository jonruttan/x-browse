# A page's scripts
# @weight 1

browse/script: a page's `<script type="text/x-lang">` elements run once
it is read, in document order, in a bounded base of the page's own, and
the page is drawn as they leave it.

## running

### -dump of a page its scripts change: text set, a link's href set, items added, a paragraph taken away; a script by src; what they log after the references

```browse
(write (browse-dump "tests/fixtures/web/script.html" 40))
```
---
    "Hello from x-lang\n\nSee [1]a styled page.\n\n• one\n• two\n• three\n\nReferences\n\n   1. tests/fixtures/web/styled.html\n\nScript log\n\n   changed the page\n   script 2: first: takes a pair\n   read from script.x\n   script 4: bounded base: out of steps\n"

### only x-lang's type is run, in any case; a page with none has no log

```browse
(write (list (doc-log (doc-html "t.html" "<p>a</p><script>(log \"x\")</script><script type=text/javascript>(log \"y\")</script>"))
             (doc-log (doc-html "t.html" "<script type=TEXT/X-LANG>(log \"z\")</script>"))
             (doc-blocks (doc-html "t.html" "<p>a</p><script>(log \"x\")</script>"))))
```
---
    (() ("z") (('paragraph ("a"))))

## what a script is given

### a word given what it does not take raises; the script stops there and the next one runs

```browse
(write (doc-log (doc-html "t.html" "<p id=x>a</p><script type=text/x-lang>(text! 5 (by-id \"x\")) (log \"not reached\")</script><script type=text/x-lang>(log \"next\")</script>")))
```
---
    ("script 1: text!: takes a string and a node" "next")

### a script reaches no word of the browser's own

```browse
(write (doc-log (doc-html "t.html" "<script type=text/x-lang>(%base)</script><script type=text/x-lang>(op (a) e a)</script>")))
```
---
    ("script 1: %base: not a bounded base's word" "script 2: op: not a bounded base's word")

### a node or a string a script holds is not a function

```browse
(write (doc-log (doc-html "t.html" "<p id=x>a</p><script type=text/x-lang>((by-id \"x\") 1)</script><script type=text/x-lang>(\"abc\" length)</script>")))
```
---
    ("script 1: bounded base: only a function can be called" "script 2: bounded base: only a function can be called")

### a script that ends inside a form is said and not run, and the page is drawn

```browse
((fn (_ d) (write (list (doc-log d) (doc-blocks d))))
 (doc-html "t.html" "<p>a</p><script type=text/x-lang>(log \"x\"</script>"))
```
---
    (("script 1: Unterminated input") (('paragraph ("a"))))

### a src that does not load is said and not run

```browse
(write (doc-log (doc-html "tests/fixtures/t.html" "<script type=text/x-lang src=none.x></script>")))
```
---
    ("script 1: no script at none.x")
