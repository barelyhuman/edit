## views/diff_view.nim
## Custom-drawn diff pane: inline and side-by-side modes.

import nimx/[view, types, context, font, event, view_event_handling, keyboard]
import std/strutils
import ../theme
import ../core/diff
import ../core/git

type
  DiffView* = ref object of View
    fileDiff*:   FileDiff
    filePath*:   string
    style*:      DiffStyle
    scrollRow*:  int
    onClose*:    proc() {.gcsafe.}

method init*(v: DiffView, frame: Rect) =
  procCall v.View.init(frame)
  v.style = dsInline

method clipType*(v: DiffView): ClipType = ctDefaultClip
method acceptsFirstResponder*(v: DiffView): bool = true

proc load*(v: DiffView, repoDir, filePath: string, staged: bool) =
  v.filePath  = filePath
  v.scrollRow = 0
  let raw = gitDiff(repoDir, filePath, staged)
  v.fileDiff  = parseDiff(raw)
  v.setNeedsDisplay()

proc toggleStyle*(v: DiffView) =
  v.style = if v.style == dsInline: dsSideBySide else: dsInline
  v.setNeedsDisplay()

proc allLines(fd: FileDiff): seq[DiffLine] =
  for h in fd.hunks:
    for l in h.lines:
      result.add(l)

# ── drawing helpers ───────────────────────────────────────────────────────────

proc drawInline(v: DiffView, c: GraphicsContext, r: Rect, f: Font, lines: seq[DiffLine]) =
  let lh = lineHeight()
  let gutterW = 52.0'f32
  let pad = 8.0'f32

  for i in v.scrollRow..<lines.len:
    let y = (i - v.scrollRow).float32 * lh
    if y > r.height: break
    let dl = lines[i]

    case dl.kind
    of dlAdded:
      c.fillColor = clrAddedBg
      c.drawRect(newRect(0, y, r.width, lh))
    of dlRemoved:
      c.fillColor = clrRemovedBg
      c.drawRect(newRect(0, y, r.width, lh))
    of dlHunkHeader:
      c.fillColor = clrHunkBg
      c.drawRect(newRect(0, y, r.width, lh))
    of dlContext:
      discard

    c.fillColor = clrLineNum
    let oldStr = if dl.oldLine > 0: $dl.oldLine else: "  "
    let newStr = if dl.newLine > 0: $dl.newLine else: "  "
    c.drawText(f, newPoint(pad, y + (lh - f.height) / 2),
               align(oldStr, 4) & " " & align(newStr, 4))

    let marker = case dl.kind
      of dlAdded:      "+"
      of dlRemoved:    "-"
      of dlHunkHeader: " "
      of dlContext:    " "
    c.fillColor = case dl.kind
      of dlAdded:   clrAdded
      of dlRemoved: clrRemoved
      else:         clrMuted
    c.drawText(f, newPoint(gutterW, y + (lh - f.height) / 2), marker)

    c.fillColor = case dl.kind
      of dlHunkHeader: clrHunkText
      of dlAdded:      clrText
      of dlRemoved:    clrText
      of dlContext:    clrMuted
    c.drawText(f, newPoint(gutterW + 16, y + (lh - f.height) / 2), dl.text)

proc drawSideBySide(v: DiffView, c: GraphicsContext, r: Rect, f: Font, lines: seq[DiffLine]) =
  let lh = lineHeight()
  let halfW = r.width / 2
  let gutterW = 36.0'f32
  let pad = 6.0'f32

  c.fillColor = clrBorder
  c.drawRect(newRect(halfW, 0, 1, r.height))

  for i in v.scrollRow..<lines.len:
    let y = (i - v.scrollRow).float32 * lh
    if y > r.height: break
    let dl = lines[i]

    case dl.kind
    of dlHunkHeader:
      c.fillColor = clrHunkBg
      c.drawRect(newRect(0, y, r.width, lh))
      c.fillColor = clrHunkText
      c.drawText(f, newPoint(pad, y + (lh - f.height) / 2), dl.text)
      continue
    of dlRemoved:
      c.fillColor = clrRemovedBg
      c.drawRect(newRect(0, y, halfW - 1, lh))
      c.fillColor = clrLineNum
      c.drawText(f, newPoint(pad, y + (lh - f.height) / 2), align($dl.oldLine, 4))
      c.fillColor = clrRemoved
      c.drawText(f, newPoint(gutterW, y + (lh - f.height) / 2), dl.text)
    of dlAdded:
      c.fillColor = clrAddedBg
      c.drawRect(newRect(halfW + 1, y, halfW - 1, lh))
      c.fillColor = clrLineNum
      c.drawText(f, newPoint(halfW + pad, y + (lh - f.height) / 2), align($dl.newLine, 4))
      c.fillColor = clrAdded
      c.drawText(f, newPoint(halfW + gutterW, y + (lh - f.height) / 2), dl.text)
    of dlContext:
      c.fillColor = clrMuted
      c.drawText(f, newPoint(gutterW, y + (lh - f.height) / 2), dl.text)
      c.drawText(f, newPoint(halfW + gutterW, y + (lh - f.height) / 2), dl.text)

method draw*(v: DiffView, r: Rect) =
  {.cast(gcsafe).}:
    let c = currentContext()
    c.strokeWidth = 0

    c.fillColor = clrBg
    c.drawRect(r)

    let f = monoFont()
    if f.isNil: return

    if v.fileDiff.hunks.len == 0:
      c.fillColor = clrMuted
      c.drawText(f, newPoint(16, 16), "No changes")
      return

    let lines = allLines(v.fileDiff)

    c.withClippingRect(r):
      case v.style
      of dsInline:     drawInline(v, c, r, f, lines)
      of dsSideBySide: drawSideBySide(v, c, r, f, lines)

# ── input ─────────────────────────────────────────────────────────────────────

method onKeyDown*(v: DiffView, e: var Event): bool =
  {.cast(gcsafe).}:
    case e.keyCode
    of VirtualKey.Up:
      v.scrollRow = max(0, v.scrollRow - 1)
      v.setNeedsDisplay()
      return true
    of VirtualKey.Down:
      inc v.scrollRow
      v.setNeedsDisplay()
      return true
    of VirtualKey.PageUp:
      let lh = lineHeight()
      let rows = max(1, int(v.bounds.height / lh) - 1)
      v.scrollRow = max(0, v.scrollRow - rows)
      v.setNeedsDisplay()
      return true
    of VirtualKey.PageDown:
      let lh = lineHeight()
      let rows = max(1, int(v.bounds.height / lh) - 1)
      v.scrollRow += rows
      v.setNeedsDisplay()
      return true
    of VirtualKey.Escape:
      if v.onClose != nil: v.onClose()
      return true
    else:
      return false

method onScroll*(v: DiffView, e: var Event): bool =
  {.cast(gcsafe).}:
    let lh = lineHeight()
    let delta = -int(e.offset.y / lh * 3)
    v.scrollRow = max(0, v.scrollRow + delta)
    v.setNeedsDisplay()
    return true
