; # x-browse -- a terminal browser on x-lang
;
; ## lib/browse/base.x -- what the entry and the specs reach
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)

(provide browse/base browse-version browse-main browse-options browse-dump browse-tree browse-html browse-write
  doc-scheme? doc-web? doc-fragment doc-resolve doc-slug doc-load doc-piped doc-html doc-at doc-blocks doc-tree
  doc-unstyled doc-title doc-query
  browse-make browse-open! browse-refresh! browse-key! browse-resize! browse-draw! browse-quit? browse-tabs
  browse-location browse-message browse-pictures browse-picture-column browse-bookmarks! browse-root!)

(import browse/doc doc-scheme? doc-web? doc-fragment doc-resolve doc-slug doc-load doc-piped doc-html doc-at doc-blocks
  doc-tree doc-unstyled doc-title doc-query)
(import browse/dump browse-dump browse-tree browse-html browse-write)
(import browse/browser browse-make browse-open! browse-refresh! browse-key! browse-resize! browse-draw! browse-quit?
  browse-tabs browse-location browse-message browse-pictures browse-picture-column browse-bookmarks! browse-root!)
(import browse/cli browse-main browse-options browse-version)
