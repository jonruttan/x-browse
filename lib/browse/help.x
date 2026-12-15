; # x-browse -- a terminal browser on x-lang
;
; ## lib/browse/help.x -- about:help, the keys
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)

(module browse/help)

(def browse-help
  (Str8 join "\n"
    (list
      "# x-browse"
      ""
      "A Markdown and HTML browser.  The bar at the top lists the tabs; the"
      "line at the bottom shows the selected link or field, or where this"
      "document is."
      ""
      "## Moving"
      ""
      "- `j` `Down`: a line down; `k` `Up`: a line up"
      "- `Space` `f` `PgDn`: a page down; `b` `PgUp`: a page up"
      "- `d`: half a page down; `u`: half a page up"
      "- `g` `Home`: the top; `G` `End`: the bottom"
      ""
      "## Links"
      ""
      "- `Tab`: the next link; `p`: the previous one"
      "- `Enter` `Right` `l`: follow the selected link"
      "- `t`: follow it in a new tab"
      "- `Left` `h` `Backspace`: back"
      "- `o`: open a location; `O`: open one in a new tab"
      "- `r`: load this document again"
      "- `s`: show pages without their styles, or with them again"
      ""
      "An image is linked as its text in brackets: `Enter` shows it, fitted to the window, and back returns; `i` shows images in the page, below their brackets, or as links again.  PNG and GIF images are shown, a GIF's first image; 24-bit colour when `COLORTERM` is `truecolor` or `24bit`, else 256 colours."
      ""
      "## Forms"
      ""
      "A form's fields are selected as links are, with `Tab` and `p`."
      ""
      "- `Enter` on a text field: type its text, `Enter` to keep it, `Esc` to leave it"
      "- `Enter` on a file field: type the path of the file to send"
      "- `Enter` on a checkbox or radio button: turn it on or off"
      "- `Enter` on a select: its next option"
      "- `Enter` on a button: send the form; `t`: send it to a new tab"
      ""
      "## Searching"
      ""
      "- `/` `Ctrl-S`: search for text, any case, from the top line shown"
      "- `n`: the next match; `N`: the previous one"
      ""
      "## Tabs"
      ""
      "- `>`: the next tab; `<`: the previous one"
      "- `1` to `9`: that tab"
      "- `x`: close this tab"
      ""
      "## Sides"
      ""
      "The left side lists the tabs, the bookmarks, the pages opened, and the files under the directory the browser started in.  The right side is about the page shown: its headings, its links, the pages here that link to it, and its title and location."
      ""
      "- `[`: show or hide the left side; `]`: the right"
      "- `w`: the next pane: a side's keys move in it, `Enter` follows its link, `Esc` goes back to the page"
      "- `m`: keep this page as a bookmark, or let it go"
      ""
      "## The rest"
      ""
      "- `?`: this page, in a new tab"
      "- `Ctrl-L`: draw the screen again"
      "- `q` `Ctrl-C`: quit"
      ""
      "A location is a path, an `http://` or `https://` url, a `data:` url, `about:help`, or `-` for standard input."
      "")))

(provide browse/help browse-help)
