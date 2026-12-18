# The command line
# @weight 1

browse/cli declares its options to the platform's Opts: what parse
accepts is what usage prints, in short and --long spellings.


## the declaration

### the usage names every option, short and long

```browse
(def text (Opts usage browse-options))
(write (List map (fn (_ s) (Str8 includes? s text)) (list "-d,--dump" "-w,--width" "-t,--to" "-T,--tree" "-V,--version" "-h,--help" "x -l browse --")))
```
---
    (#t #t #t #t #t #t #t)

### short, long and --long=value spell one option; locations pass through; an unknown option is named

```browse
(import x/sys/opts)
(def o1 (Opts parse browse-options (list "-d" "-w" "40" "a.md")))
(def o2 (Opts parse browse-options (list "--dump" "--width=40" "a.md" "b.md")))
(def o3 (Opts parse browse-options (list "-dump" "a.md")))
(write (list (Opts on? o1 "-d") (Opts value o1 "-w") (Opts operands o1)
             (Opts on? o2 "-d") (Opts value o2 "-w") (Opts operands o2)
             (Opts unknown o3)))
```
---
    (#t "40" ("a.md") #t "40" ("a.md" "b.md") "-dump")

### --to names a format, and a format it does not write is refused

```browse
(import x/sys/opts)
(def o (Opts parse browse-options (list "-t" "html" "a.md")))
(write (list (Opts value o "-t") (Opts operands o) (browse-main (list "--to=rtf" "a.md"))))
```
---
    ("html" ("a.md") 2)

### --to takes every format the platform writes

```browse
(import x/sys/opts)
(write (List map (fn (_ f) (Opts value (Opts parse browse-options (list "-t" f "a.md")) "-t")) (list "text" "markdown" "html" "pdf")))
```
---
    ("text" "markdown" "html" "pdf")

### --window, --web and --listen are declared; --listen takes an address, with a port from 1 to 65535 when it names one

```browse
(import x/sys/opts)
(def text (Opts usage browse-options))
(def o (Opts parse browse-options (list "--web" "--listen=0.0.0.0:8000" "a.md")))
(write (list (List map (fn (_ s) (Str8 includes? s text)) (list "-G,--window" "-W,--web" "-L,--listen"))
             (Opts on? o "-W") (Opts on? o "-G") (Opts value o "-L")
             (List map (fn (_ a) (browse-main (list "-W" "-L" a "a.md"))) (list "h:0" "h:65536" "h:x" ":"))))
```
---
    ((#t #t #t) #t #f "0.0.0.0:8000" (2 2 2 2))
