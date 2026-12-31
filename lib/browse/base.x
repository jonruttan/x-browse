; # x-browse -- a terminal browser on x-lang
;
; ## lib/browse/base.x -- what the entry and the specs reach
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)

(provide browse/base browse-version browse-main browse-options browse-dump browse-tree browse-html browse-write
  doc-scheme? doc-web? doc-fragment doc-resolve doc-slug doc-load doc-piped doc-html doc-at doc-blocks doc-tree
  doc-log doc-unstyled doc-title doc-query doc-node doc-entry-of doc-hears? doc-event
  browse-make browse-open! browse-refresh! browse-key! browse-resize! browse-draw! browse-quit? browse-tabs
  browse-location browse-message browse-pictures browse-picture-column browse-bookmarks! browse-root!
  paint-make paint-surface paint-draw! paint-clear! paint-line-height paint-bar! paint-bar-width
  window-make window-open! window-resize! window-event! window-frame! window-quit? window-dirty?
  window-location window-message window-top window-selected window-typing window-run)

(import browse/doc doc-scheme? doc-web? doc-fragment doc-resolve doc-slug doc-load doc-piped doc-html doc-at doc-blocks
  doc-tree doc-log doc-unstyled doc-title doc-query doc-node doc-entry-of doc-hears? doc-event)
(import browse/dump browse-dump browse-tree browse-html browse-write)
(import browse/browser browse-make browse-open! browse-refresh! browse-key! browse-resize! browse-draw! browse-quit?
  browse-tabs browse-location browse-message browse-pictures browse-picture-column browse-bookmarks! browse-root!)
(import browse/cli browse-main browse-options browse-version)
(import browse/paint paint-make paint-surface paint-draw! paint-clear! paint-line-height paint-bar! paint-bar-width)
(import browse/window window-make window-open! window-resize! window-event! window-frame! window-quit?
  window-dirty? window-location window-message window-top window-selected window-typing window-run)
