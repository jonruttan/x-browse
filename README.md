# x-browse

<p align="center"><img src="docs/bitwise-banner.svg" alt="x-browse, with Bitwise the owl" width="100%"></p>

A terminal browser written in
[x-lang](https://github.com/jonruttan/x-lang), in the vein of lynx, links
and w3m, loaded as a lang.  It browses Markdown and HTML: headings, bold,
italic, code, quotes, lists, links and forms drawn with the terminal's
attributes and the page's own styles, in tabs, and PNG and GIF images in half-block characters.  It runs a
page's x-lang scripts, and no other kind, and keeps no cookies.

    x -l browse -- [LOCATION ...]
    x -l browse -- -d [-w N] LOCATION
    x -l browse -- -t FORMAT LOCATION
    x -l browse -- -T LOCATION
    x -l browse -- -G LOCATION
    x -l browse -- -W [-L ADDRESS[:PORT]] LOCATION
    x -l browse -- -V | -h

A location is a path, a `file://`, `http://` or `https://` url, a `data:`
url, `about:help`, or `-` for standard input.  A path with a query, as a
form sent to a page on disk makes, is the file before the `?` unless one
has the whole name.
Each location given opens in a tab of its own; with none, the browser
opens the current directory, or standard input when that is not a
terminal, so `CMD | x -l browse` pages CMD's output as `more` does.
Standard input is shown as it comes, its first screen before the input
ends, and the keys are read from the terminal.  It has no name or type:
it is HTML when it starts `<!doctype html` or `<html`, a PNG, a GIF or a
PDF by its first bytes, and otherwise text.  A file ending `.md`, `.markdown` or
`.mdown`, or a response of type `text/markdown`, is read as Markdown; one
ending `.html` or `.htm`, or a response of type `text/html`, as HTML,
shown as the same headings, lists, quotes, code, links and tables;
a directory is shown as a list of its entries, linked;
anything else is shown as text.  A file or response whose bytes start
`%PDF-` is a PDF, whatever its name or type: its text is shown as
headings and paragraphs, read from where the file places its glyphs.

## Keys

    j Down          a line down            k Up           a line up
    Space f PgDn    a page down            b PgUp         a page up
    d               half a page down       u              half a page up
    g Home          the top                G End          the bottom

    Tab             the next link or field p              the previous one
    Enter Right l   follow the link        t              follow it in a new tab
    Left h BS       back
    o               open a location        O              open one in a new tab
    r               load the document again

    Enter           on a text field, type its text; on a file field, the
                    path of the file to send; on a checkbox or a radio
                    button, turn it on or off; on a select, its next option;
                    on a button, send the form (t sends it to a new tab)

    / Ctrl-S        search for text        n              the next match
                                           N              the previous match

    >               the next tab           <              the previous tab
    1-9             that tab               x              close this tab

    [               the left side          ]              the right side
    w               the next pane          Esc            back to the page
    m               bookmark the page, or let its bookmark go

    ?               the keys, in a new tab
    Ctrl-L          draw the screen again
    q Ctrl-C        quit

The bar at the top lists the tabs, the current one bold.  The bottom
line shows where the selected link goes, or with none selected where the
document is, and on the right the lines shown and how many there are.

## Sides

`[` shows or hides a side pane on the left, `]` one on the right.  A
side's first row is its title, Index on the left and This page on the
right, bold while the side has the keys.  A side shown takes the keys,
and `w` moves them to the next pane shown, `Esc` back to the page.  In a side the moving keys move, Tab selects its
links, and Enter follows one.  The left side lists the open tabs, the
bookmarks, the pages opened this session, newest first, and the files
under the directory the browser started in, a name with a leading dot
left out; Enter on a directory shows its entries below it, or hides
them.  The right side is about the page shown: its headings, a heading's
deeper ones below it, Enter going to one; its links; its backlinks, the
Markdown and HTML pages under the starting directory that link to it,
looked for the first time the side is shown and again on `r`; and its
title, location and kind.  A side takes up to a quarter of the width,
28 columns at most, and is not drawn on a terminal too narrow to give it
8.

`m` keeps the page shown as a bookmark, and on a page kept lets it go.
Bookmarks are kept in `x-browse/bookmarks` under `$XDG_DATA_HOME`, or
`~/.local/share` when that is not set, a line each: the location, a
tab, the title.

A link is resolved against the document it is in, as a browser
resolves a relative url.  A link's `#fragment` goes to the heading whose
GitHub slug it is.  Each tab keeps the documents it came from; going
back shows one where it was left, the same link selected.

A search is for text in any case, from the top line shown: the line it
is found on goes to the top.  `n` looks on from the last match while it
is on the screen, otherwise from the top line; `N` looks back the same
way.  `/` with nothing typed searches for the last text again.

A form's fields are drawn as lynx draws them: a text field as its text
padded with underscores, a checkbox as `[ ]` or `[X]`, a radio button as
`( )` or `(*)`, a select as its chosen option in brackets, a button as
its label in brackets.  They are selected as links are, and the bottom
line says what the selected one is.  `Enter` on a button sends the form:
by GET it opens the action with the fields as the query, by POST it
sends them as the body, `application/x-www-form-urlencoded`, or
`multipart/form-data` when the form's `enctype` says so.  A file field
holds a path: a multipart form sends the file there whole under its
name, and any other form sends the name alone.  What is
typed into a form stays with the document in its tab, so going back
finds it as it was left.

## --dump

`-d`, `--dump`, writes the document as text on standard output, laid out
`-w N`, `--width N`, columns wide (80 when not given), as lynx's `-dump` does: each link's text
led by its number in brackets, a form's fields drawn as the browser draws
them, and after the document the list of where the links go.  A PNG or GIF
image is written as its picture in half blocks and 24-bit colour, no
wider than the columns.

## --to

`-t FORMAT`, `--to FORMAT`, writes the document on standard output in a
format: `text`, as `--dump` writes it, or one the platform writes,
`markdown`, `html` or `pdf`, the document's blocks under its title.  A
Markdown file, an HTML page or a PDF goes in and any of them comes out;
a text file is one code block, and an image is no document to write.

    x -l browse -- -t html notes.md > notes.html
    x -l browse -- -t markdown paper.pdf > paper.md
    x -l browse -- -t pdf https://example.com/ > page.pdf

## --tree

`-T`, `--tree`, writes an HTML page on standard output as its elements, a
line each, indented two spaces a level: an element's name, its
attributes, and in braces the computed properties it has that are not
their initial values.  A run of text is a line of its own, written as a
string.

    x -l browse -- -T tests/fixtures/web/styled.html

      body {display: block}
        h1 {display: block; color: rgb(204 0 0); font-weight: 700}
          "Styled Page"
        p class="note" {display: block; font-style: italic; text-decoration-line: underline}
          "A note, "
          span style="font-weight: bold" {font-weight: 700; font-style: italic}
            "loud"
          " and plain."
        p class="gone" {display: none}
          "Not shown."

Any other document has no tree.

## Styles

An HTML page is shown in its styles: its `<style>` elements, the sheets
it links with `<link rel=stylesheet>`, fetched from the web or read from
a file, and its `style` attributes, cascaded as CSS cascades them over a
browser's own sheet.  An element whose `display` is `none` or that is
not visible is left out.  Text whose colour, background, weight, slant
or decoration differs from the page's own is drawn that way, a colour as
the nearest of the terminal's 256.  The page's own text colour and
background are the terminal's.  Nothing else of CSS is drawn: no
margins, widths or floats, and a media query that asks for a size does
not hold.  A sheet that does not load is left out.

`s` shows every page without its styles, in the terminal's own colours
and weight, and with them again.  What the styles hide stays hidden.

## A window

`-G`, `--window`, shows the first location in a window instead of the
terminal, and `-W`, `--web`, in a browser's tab at the address it prints.
`-L`, `--listen ADDRESS[:PORT]`, says where the tab's page is served:
127.0.0.1 and the first free port from 8080 unless given, any free port
for an address alone.  A window needs SDL3 on the machine; a tab needs
nothing.

    x -l browse -- -G README.md
    x -l browse -- -W -L 0.0.0.0:8000 https://example.com/

The page is laid out in pixels, as wide as the window less a browser's
margin, in the fonts of the gfx library: Roboto, Roboto Bold for bold
text and headings, Roboto Mono for code.  Italic is the upright face
sheared.  Running text is 16 pixels an em and a heading its level's
share, as a browser's own sheet sets them, at as many pixels a point as
the screen has.  A PNG or a GIF in the page is drawn where it stands,
a pixel a point.  The colours are the terminal's 256: black on white, a
link blue.

There is one page and a status line: no tabs, no side panes, no
search.  The moving keys, Tab and `p`, Enter, the back keys, `r`, `s`
and `q` are the terminal's; the wheel scrolls and a click on a link
follows it.  A form is filled in and sent as in the terminal, by Enter or
a click on its fields: a text field takes the keys until Enter or Tab,
its text on the status line, and Escape leaves it as it was.  A window is
told which key was pressed, not which sign it types, so the signs on
shift, `@` and `?` among them, cannot be typed in one yet.

## Images

An image in a page is its alternative text in brackets, a link to the
image.  Enter on it shows the image fitted to the window, two pixels a
character cell in half blocks; the back keys return.  `i` shows a page's
images inline, each below its brackets, fitted to the page's width and a
row short of the window, and `i` again puts them back to links; it holds
for every tab.  An image is loaded once a location while the browser
runs, and one that does not load, or is not a PNG or a GIF, stays a link.  A
location whose
bytes are a PNG or a GIF opens as an image, whatever its name or type; a
GIF shows its first image, so an animation stands still.  Colours
are 24-bit when `COLORTERM` is `truecolor` or `24bit`, else the nearest
of the 256-colour palette.

## https

https is x-lang's own TLS 1.3, written in x.  The server's certificate is
checked against Mozilla's roots for the host.  Neither has had an
independent review.

## Scripts

A page's `<script type="text/x-lang">` elements run once it is read, in
document order, its own text or the text at its `src`; a script of any
other type, JavaScript among them, is not run.  The page is drawn as its
scripts leave it.  They share a bounded base of the page's own
(x-lang's `x/type/bounded-base`): no files, processes or network, and
3,000 calls of the functions they make.  A script reaches the page
through these words, each taking what x-lang's `x/codec/dom` word of the
same name takes:

| Word                       | What                                         |
|----------------------------|----------------------------------------------|
| `document`                 | the page's document node                     |
| `(by-id ID)`               | the element whose id is ID, or nil           |
| `(by-tag NAME)`            | the elements named NAME, in document order   |
| `(text NODE)`              | the text in NODE                             |
| `(attr NAME NODE)`         | NODE's attribute NAME, or nil                |
| `(children NODE)`          | NODE's children                              |
| `(parent NODE)`            | NODE's parent, or nil                        |
| `(element NAME)`           | a new element, in no tree                    |
| `(run TEXT)`               | a new run of text, in no tree                |
| `(text! TEXT NODE)`        | NODE's text made TEXT                        |
| `(attr! NAME VALUE NODE)`  | an attribute set, or taken away by nil       |
| `(append! CHILD NODE)`     | CHILD made NODE's last child                 |
| `(remove! NODE)`           | NODE taken out of its tree                   |
| `(on TYPE NODE FN)`        | FN called when NODE has an event             |
| `(log TEXT)`               | TEXT added to the page's log                 |

A node or a string a script holds is not a function: calling one raises.
A script that raises stops there, and the next one runs; its message is
in the log as `script N: MESSAGE`.  `--dump` writes the log after the
references.  Scripts need x-lang's assembler lane; where the engine has
none, the page is drawn without them.

`(on TYPE NODE FN)` hears two events: `"click"`, Enter or a press on a
link, a button or a field, and `"submit"`, a form's button sending it.
FN is called with the element the event happened to, when that is NODE or
is in it, and may use another 3,000 calls; the page is then drawn as FN
leaves it, and the last thing logged is on the status line:

```html
<button id="b">Press</button> <span id="s"></span>
<script type="text/x-lang">
  (on "click" (by-id "b") (fn (_ pressed) (text! "pressed" (by-id "s"))))
</script>
```

An FN that answers `#f` stops what comes next, the link followed or the
form sent.  A box or a select changes before its click and stays changed.
What is typed in a field is its `value` attribute, nil when it is empty; a
text area's is its text, a box's `checked`, an option's `selected`, and a
file's path is not there.  Only what Tab selects is pressed, so a click on
other text is not heard.

## Install

It needs x-lang v0.74.0, the release `bundle.xon` declares.

    make install    # into <share>/bundles/browse

## Tests

    make test X=/path/to/x
    make check X=/path/to/x
    make card X=/path/to/x

[docs/card.md](docs/card.md) is the card: the locations, the options, the
keys and the forms in tables, and rows that `make card` runs over the
fixtures.

## Not yet

In a window: tabs, the side panes, search, forms and headings' links.
Images other than PNG and GIF, and images in `data:` urls not in base64.
A PDF's images,
tables and columns, and an encrypted PDF.

## Licence

MIT No Attribution (MIT-0). See [LICENSE](LICENSE).
