## views/git_panel_view.nim
## Custom-drawn git status panel with stage/unstage support.

import nimx/[view, types, context, font, event, view_event_handling, keyboard]
import std/os
import ../theme
import ../core/git
import ../core/gitpanel

type
  GitPanelView* = ref object of View
    model*:        GitPanel
    onOpenDiff*:   proc(gf: GitFile) {.gcsafe.}
    rowHeight:     float32
    hoverIdx:      int
    scrollAccum:   float32

method init*(v: GitPanelView, frame: Rect) =
  procCall v.View.init(frame)
  v.rowHeight = 22.0
  v.hoverIdx  = -1

proc visibleRows(v: GitPanelView): int =
  let contentH = v.bounds.height - 26.0'f32
  max(1, int(contentH / v.rowHeight))

method clipType*(v: GitPanelView): ClipType = ctDefaultClip
method acceptsFirstResponder*(v: GitPanelView): bool = true

proc statusMark(f: GitFile): string =
  let staged = if f.staged: "●" else: "○"
  let mark = case f.status
    of fsModified:  "M"
    of fsAdded:     "A"
    of fsDeleted:   "D"
    of fsRenamed:   "R"
    of fsUntracked: "?"
    of fsUnmerged:  "U"
  staged & mark

proc statusColor(f: GitFile): Color =
  if f.staged: clrStaged
  else:
    case f.status
    of fsModified:  clrUnstaged
    of fsAdded:     clrAdded
    of fsDeleted:   clrRemoved
    of fsRenamed:   clrUnstaged
    of fsUntracked: clrMuted
    of fsUnmerged:  clrRemoved

method draw*(v: GitPanelView, r: Rect) =
  {.cast(gcsafe).}:
    let c = currentContext()
    let f = uiFont()
    let rh = v.rowHeight
    c.strokeWidth = 0

    c.fillColor = clrPanelBg
    c.drawRect(r)

    let headerH = 24.0'f32
    let branchStr = if v.model != nil and v.model.branch.len > 0:
                      "GIT  ⎇ " & v.model.branch
                    else: "GIT"
    c.fillColor = clrMuted
    c.drawText(f, newPoint(10, (headerH - f.height) / 2), branchStr)

    c.fillColor = clrBorder
    c.drawRect(newRect(0, 0, r.width, 1))

    if v.model == nil or v.model.files.len == 0:
      c.fillColor = clrMuted
      c.drawText(f, newPoint(10, headerH + 6), "no changes")
      return

    let startY = headerH + 2
    let scroll  = v.model.scrollRow.float32

    for i, gf in v.model.files:
      let y = startY + (i.float32 - scroll) * rh
      if y + rh < startY: continue
      if y > r.height: break

      let isSel = i == v.model.selected
      let rowRect = newRect(0, y, r.width, rh)

      if isSel:
        c.fillColor = clrSelectionBg
        c.drawRect(rowRect)
      elif i == v.hoverIdx:
        c.fillColor = clrActiveBg
        c.drawRect(rowRect)

      let dotR = 5.0'f32
      let dotX = 12.0'f32
      let dotY = y + (rh - dotR * 2) / 2
      c.fillColor = statusColor(gf)
      c.drawEllipseInRect(newRect(dotX, dotY, dotR * 2, dotR * 2))

      let mark = statusMark(gf)
      let mx = dotX + dotR * 2 + 4
      c.fillColor = statusColor(gf)
      c.drawText(f, newPoint(mx, y + (rh - f.height) / 2), mark)

      let namex = mx + f.sizeOfString(mark).width + 6
      c.fillColor = clrText
      let fname = os.lastPathPart(gf.path)
      c.drawText(f, newPoint(namex, y + (rh - f.height) / 2), fname)

      if isSel:
        let hint = if gf.staged: "U" else: "S"
        let hw = f.sizeOfString(hint).width + 8
        c.fillColor = clrActiveBg
        let hintR = newRect(r.width - hw - 4, y + 3, hw, rh - 6)
        c.drawRoundedRect(hintR, 3)
        c.fillColor = clrMuted
        c.drawText(f, newPoint(hintR.x + 4, y + (rh - f.height) / 2), hint)

    c.fillColor = clrBorder
    c.drawRect(newRect(r.width - 1, 0, 1, r.height))

method onKeyDown*(v: GitPanelView, e: var Event): bool =
  {.cast(gcsafe).}:
    if v.model == nil: return false
    case e.keyCode
    of VirtualKey.Up:
      v.model.moveUp()
      v.model.ensureVisible(v.visibleRows())
      v.setNeedsDisplay()
      return true
    of VirtualKey.Down:
      v.model.moveDown()
      v.model.ensureVisible(v.visibleRows())
      v.setNeedsDisplay()
      return true
    of VirtualKey.Return:
      let gf = v.model.selectedFile()
      if gf.path.len > 0 and v.onOpenDiff != nil:
        v.onOpenDiff(gf)
      return true
    of VirtualKey.S:
      v.model.stageSelected()
      v.setNeedsDisplay()
      return true
    of VirtualKey.U:
      v.model.unstageSelected()
      v.setNeedsDisplay()
      return true
    else:
      return false

method onTouchEv*(v: GitPanelView, e: var Event): bool =
  {.cast(gcsafe).}:
    if e.buttonState == bsDown:
      discard v.makeFirstResponder()
      if v.model == nil: return true
      let headerH = 26.0'f32
      let relY = e.localPosition.y - headerH
      if relY < 0: return true
      let idx = v.model.scrollRow + int(relY / v.rowHeight)
      if idx >= 0 and idx < v.model.files.len:
        if idx == v.model.selected:
          let gf = v.model.selectedFile()
          if gf.path.len > 0 and v.onOpenDiff != nil:
            v.onOpenDiff(gf)
        else:
          v.model.selected = idx
      v.setNeedsDisplay()
      return true
    return false

method onScroll*(v: GitPanelView, e: var Event): bool =
  {.cast(gcsafe).}:
    if v.model == nil: return false
    v.scrollAccum -= e.offset.y
    let steps = int(v.scrollAccum / v.rowHeight)
    if steps != 0:
      v.scrollAccum -= steps.float32 * v.rowHeight
      let maxScroll = max(0, v.model.files.len - v.visibleRows())
      v.model.scrollRow = max(0, min(v.model.scrollRow + steps, maxScroll))
      v.setNeedsDisplay()
    return true
