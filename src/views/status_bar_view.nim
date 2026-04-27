## views/status_bar_view.nim
## Single custom-drawn status bar at the bottom of the window.

import nimx/[view, types, context, font]
import std/strutils
import ../theme
import ../core/buffer
import ../core/diff
import ../core/git

type
  AppMode* = enum
    modeEditor
    modeDiff

  StatusBarView* = ref object of View
    mode*:      AppMode
    buf*:       Buffer
    branch*:    string
    diffFile*:  string
    fileDiff*:  FileDiff
    diffStyle*: DiffStyle

method init*(v: StatusBarView, frame: Rect) =
  procCall v.View.init(frame)
  v.backgroundColor = clrStatusBg

method draw*(v: StatusBarView, r: Rect) =
  procCall v.View.draw(r)
  let c = currentContext()
  let f = uiFont()
  let h = r.height
  let pad = 10.0'f32

  c.fillColor = clrStatusBg
  c.drawRect(r)

  case v.mode
  of modeEditor:
    # Left: focus badge + filename + modified dot
    var leftText = ""
    if v.buf != nil:
      let fname = if v.buf.filePath.len > 0: v.buf.filePath else: "untitled"
      let mod   = if v.buf.modified: "  ●" else: ""
      leftText = "  " & fname & mod
    else:
      leftText = "  edit"

    c.fillColor = clrMuted
    c.drawText(f, newPoint(pad, (h - f.height) / 2), leftText)

    # Right: line:col + branch
    if v.buf != nil:
      let pos = $(v.buf.cursor.line + 1) & ":" & $(v.buf.cursor.col + 1)
      let branchStr = if v.branch.len > 0: "  ⎇ " & v.branch else: ""
      let rightText = pos & branchStr & "  "
      let tw = f.sizeOfString(rightText).width
      c.fillColor = clrMuted
      c.drawText(f, newPoint(r.width - tw, (h - f.height) / 2), rightText)

  of modeDiff:
    let adds = addedCount(v.fileDiff)
    let dels = removedCount(v.fileDiff)
    let styleStr = case v.diffStyle
      of dsInline:     "inline"
      of dsSideBySide: "split"
    let leftText = "  DIFF  " & v.diffFile & "  +" & $adds & "  -" & $dels
    let rightText = "[" & styleStr & "]  Cmd+T: toggle   Esc: close  "

    c.fillColor = clrAdded
    # draw +N in green, -N in red inline would need per-span drawing;
    # for now draw all as muted and highlight the counts
    c.fillColor = clrMuted
    c.drawText(f, newPoint(pad, (h - f.height) / 2), leftText)
    let tw = f.sizeOfString(rightText).width
    c.drawText(f, newPoint(r.width - tw, (h - f.height) / 2), rightText)

  # top border line
  c.fillColor = clrBorder
  c.strokeWidth = 0
  c.drawRect(newRect(0, 0, r.width, 1))
