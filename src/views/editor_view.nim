## views/editor_view.nim
## Custom-drawn editor pane: text rendering, cursor, scroll, keyboard.

import nimx/[view, types, context, font, event, view_event_handling, keyboard]
import std/unicode
import ../theme
import ../core/buffer

type
  EditorView* = ref object of View
    buf*:          Buffer
    scrollRow*:    int
    scrollCol*:    int       ## horizontal scroll in rune columns
    charW:         float32   ## cached monospace character width
    scrollAccum:   float32   ## sub-line scroll accumulator
    onSave*:       proc() {.gcsafe.}

method init*(v: EditorView, frame: Rect) =
  procCall v.View.init(frame)
  v.buf = newBuffer()

method clipType*(v: EditorView): ClipType = ctDefaultClip
method acceptsFirstResponder*(v: EditorView): bool = true

proc charWidth(v: EditorView): float32 =
  if v.charW <= 0:
    let f = monoFont()
    if f != nil:
      v.charW = f.sizeOfString("M").width
  result = if v.charW > 0: v.charW else: 8.0

proc lineNumWidth(v: EditorView): float32 =
  let digits = max(3, ($v.buf.lineCount).len)
  return v.charWidth() * float32(digits + 2)

proc ensureCursorVisible(v: EditorView) =
  let lh  = lineHeight()
  let cw  = v.charWidth()
  let gnw = v.lineNumWidth()
  let visRows = max(1, int((v.bounds.height - lh) / lh))
  let visCols = max(1, int((v.bounds.width - gnw) / cw) - 2)

  if v.buf.cursor.line < v.scrollRow:
    v.scrollRow = v.buf.cursor.line
  elif v.buf.cursor.line >= v.scrollRow + visRows:
    v.scrollRow = v.buf.cursor.line - visRows + 1

  if v.buf.cursor.col < v.scrollCol:
    v.scrollCol = v.buf.cursor.col
  elif v.buf.cursor.col >= v.scrollCol + visCols:
    v.scrollCol = v.buf.cursor.col - visCols + 1

# ── drawing ────────────────────────────────────────────────────────────────────

method draw*(v: EditorView, r: Rect) =
  {.cast(gcsafe).}:
    let c = currentContext()
    let f = monoFont()
    c.strokeWidth = 0

    c.fillColor = clrBg
    c.drawRect(r)

    if f == nil: return

    let lh   = lineHeight()
    let cw   = v.charWidth()
    let gnw  = v.lineNumWidth()
    let pad  = 4.0'f32

    c.withClippingRect(r):
      let firstRow = v.scrollRow
      let lastRow  = min(v.buf.lineCount - 1,
                         firstRow + int(r.height / lh) + 1)

      for row in firstRow..lastRow:
        let y = float32(row - firstRow) * lh

        if row == v.buf.cursor.line:
          c.fillColor = clrCurrentLine
          c.drawRect(newRect(0, y, r.width, lh))

        let lnStr = $(row + 1)
        let lnX   = gnw - cw * float32(lnStr.len) - pad
        c.fillColor = if row == v.buf.cursor.line: clrText else: clrLineNum
        c.drawText(f, newPoint(lnX, y + (lh - f.height) / 2), lnStr)

        let runeSeq = v.buf.lines[row]
        let startCol = min(v.scrollCol, runeSeq.len)
        let visRunes = runeSeq[startCol..^1]
        let lineStr  = $visRunes

        c.fillColor = clrText
        c.drawText(f, newPoint(gnw + pad, y + (lh - f.height) / 2), lineStr)

      let cur = v.buf.cursor
      if cur.line >= firstRow and cur.line <= lastRow:
        let cy       = float32(cur.line - firstRow) * lh
        let curRunes = v.buf.lines[cur.line]
        let sc       = min(v.scrollCol, curRunes.len)
        let cc       = min(cur.col, curRunes.len)
        let beforeCx = if cc > sc: $curRunes[sc..<cc] else: ""
        let cx       = gnw + pad + f.sizeOfString(beforeCx).width
        c.fillColor = clrCursor
        c.drawRect(newRect(cx, cy + 2, 2, lh - 4))

      c.fillColor = clrBorder
      c.drawRect(newRect(gnw, 0, 1, r.height))

# ── keyboard ───────────────────────────────────────────────────────────────────

method onKeyDown*(v: EditorView, e: var Event): bool =
  {.cast(gcsafe).}:
    if v.buf == nil: return false

    let shift = e.modifiers.contains(VirtualKey.LeftShift) or
                e.modifiers.contains(VirtualKey.RightShift)
    let cmd   = e.modifiers.contains(VirtualKey.LeftGUI) or
                e.modifiers.contains(VirtualKey.RightGUI)

    case e.keyCode
    of VirtualKey.Return:
      v.buf.insertNewLine()
      v.ensureCursorVisible()
      v.setNeedsDisplay()
      return true

    of VirtualKey.Backspace:
      v.buf.deleteCharBack()
      v.ensureCursorVisible()
      v.setNeedsDisplay()
      return true

    of VirtualKey.Delete:
      v.buf.deleteCharForward()
      v.ensureCursorVisible()
      v.setNeedsDisplay()
      return true

    of VirtualKey.Left:
      v.buf.moveCursorLeft()
      v.ensureCursorVisible()
      v.setNeedsDisplay()
      return true

    of VirtualKey.Right:
      v.buf.moveCursorRight()
      v.ensureCursorVisible()
      v.setNeedsDisplay()
      return true

    of VirtualKey.Up:
      v.buf.moveCursorUp()
      v.ensureCursorVisible()
      v.setNeedsDisplay()
      return true

    of VirtualKey.Down:
      v.buf.moveCursorDown()
      v.ensureCursorVisible()
      v.setNeedsDisplay()
      return true

    of VirtualKey.Home:
      v.buf.moveLineStart()
      v.ensureCursorVisible()
      v.setNeedsDisplay()
      return true

    of VirtualKey.End:
      v.buf.moveLineEnd()
      v.ensureCursorVisible()
      v.setNeedsDisplay()
      return true

    of VirtualKey.PageUp:
      let rows = max(1, int(v.bounds.height / lineHeight()) - 1)
      for _ in 0..<rows: v.buf.moveCursorUp()
      v.ensureCursorVisible()
      v.setNeedsDisplay()
      return true

    of VirtualKey.PageDown:
      let rows = max(1, int(v.bounds.height / lineHeight()) - 1)
      for _ in 0..<rows: v.buf.moveCursorDown()
      v.ensureCursorVisible()
      v.setNeedsDisplay()
      return true

    of VirtualKey.S:
      if cmd:
        v.buf.saveFile()
        if v.onSave != nil: v.onSave()
        v.setNeedsDisplay()
        return true

    of VirtualKey.Z:
      if cmd:
        if shift: v.buf.redo() else: v.buf.undo()
        v.ensureCursorVisible()
        v.setNeedsDisplay()
        return true

    of VirtualKey.Tab:
      for _ in 0..1: v.buf.insertChar(Rune(' '))
      v.ensureCursorVisible()
      v.setNeedsDisplay()
      return true

    else:
      return false

method onTextInput*(v: EditorView, s: string): bool =
  {.cast(gcsafe).}:
    if v.buf == nil: return false
    for r in s.runes:
      v.buf.insertChar(r)
    v.ensureCursorVisible()
    v.setNeedsDisplay()
    return true

method onTouchEv*(v: EditorView, e: var Event): bool =
  {.cast(gcsafe).}:
    if e.buttonState == bsDown:
      discard v.makeFirstResponder()
      let f   = monoFont()
      if f == nil: return true
      let lh  = lineHeight()
      let gnw = v.lineNumWidth()
      let pad = 4.0'f32

      let row = v.scrollRow + int(e.localPosition.y / lh)
      let clickedLine = max(0, min(row, v.buf.lineCount - 1))
      let lineRunes   = v.buf.lines[clickedLine]
      let targetX     = e.localPosition.x - gnw - pad

      # Walk runes from scrollCol accumulating rendered widths, pick the
      # column whose midpoint is closest to the click X.
      var col       = v.scrollCol
      var accumulated = 0.0'f32
      for i in v.scrollCol..<lineRunes.len:
        let glyphW = f.sizeOfString($lineRunes[i]).width
        if accumulated + glyphW / 2.0 >= targetX:
          break
        accumulated += glyphW
        col = i + 1

      v.buf.cursor.line = clickedLine
      v.buf.cursor.col  = max(0, min(col, lineRunes.len))
      v.setNeedsDisplay()
      return true
    return false

method onScroll*(v: EditorView, e: var Event): bool =
  {.cast(gcsafe).}:
    let lh = lineHeight()
    v.scrollAccum -= e.offset.y
    let steps = int(v.scrollAccum / lh)
    if steps != 0:
      v.scrollAccum -= steps.float32 * lh
      let maxScroll = max(0, v.buf.lineCount - max(1, int(v.bounds.height / lh)))
      v.scrollRow = max(0, min(v.scrollRow + steps, maxScroll))
      v.setNeedsDisplay()
    return true
