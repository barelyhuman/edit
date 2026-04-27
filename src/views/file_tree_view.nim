## views/file_tree_view.nim
## Custom-drawn file tree panel.

import nimx/[view, types, context, font, event, view_event_handling, keyboard]
import std/os
import ../theme
import ../core/filetree

type
  FileTreeView* = ref object of View
    model*:       FileTree
    onOpenFile*:  proc(path: string)
    rowHeight:    float32

method init*(v: FileTreeView, frame: Rect) =
  procCall v.View.init(frame)
  v.rowHeight = 22.0

method clipType*(v: FileTreeView): ClipType = ctDefaultClip
method acceptsFirstResponder*(v: FileTreeView): bool = true

# ── drawing ───────────────────────────────────────────────────────────────────

method draw*(v: FileTreeView, r: Rect) =
  let c = currentContext()
  let f = uiFont()
  let rh = v.rowHeight
  c.strokeWidth = 0

  # background
  c.fillColor = clrPanelBg
  c.drawRect(r)

  # header
  let headerH = 24.0'f32
  c.fillColor = clrPanelBg
  c.drawRect(newRect(0, 0, r.width, headerH))
  c.fillColor = clrMuted
  c.drawText(f, newPoint(10, (headerH - f.height) / 2), "FILES")

  # bottom border of header
  c.fillColor = clrBorder
  c.drawRect(newRect(0, headerH, r.width, 1))

  if v.model == nil: return

  let entries = v.model.entries
  let scroll  = v.model.scrollRow.float32
  let startY  = headerH + 2

  for i, e in entries:
    let y = startY + (i.float32 - scroll) * rh
    if y + rh < startY: continue
    if y > r.height: break

    let isSel = i == v.model.selected
    let rowRect = newRect(0, y, r.width, rh)

    if isSel:
      c.fillColor = clrSelectionBg
      c.drawRect(rowRect)
    elif v.isFirstResponder and i == v.model.selected:
      c.fillColor = clrActiveBg
      c.drawRect(rowRect)

    let indent = 10.0 + e.depth.float32 * 14.0
    let icon = if e.isDir:
                 if e.path in v.model.expanded: "▾ " else: "▸ "
               else: "  "

    c.fillColor = if e.isDir: clrUnstaged else: clrText
    c.drawText(f, newPoint(indent, y + (rh - f.height) / 2), icon & e.name)

  # right border
  c.fillColor = clrBorder
  c.drawRect(newRect(r.width - 1, 0, 1, r.height))

# ── input ─────────────────────────────────────────────────────────────────────

method onKeyDown*(v: FileTreeView, e: var Event): bool =
  if v.model == nil: return false
  case e.keyCode
  of VirtualKey.Up:
    v.model.moveUp()
    v.setNeedsDisplay()
    return true
  of VirtualKey.Down:
    v.model.moveDown()
    v.setNeedsDisplay()
    return true
  of VirtualKey.Return, VirtualKey.Right:
    let entry = v.model.selectedEntry()
    if entry.path.len == 0: return true
    if entry.isDir:
      v.model.toggleExpand()
    else:
      if v.onOpenFile != nil:
        v.onOpenFile(entry.path)
    v.setNeedsDisplay()
    return true
  of VirtualKey.Left:
    let entry = v.model.selectedEntry()
    if entry.isDir and entry.path in v.model.expanded:
      v.model.toggleExpand()
      v.setNeedsDisplay()
    return true
  else:
    return false

method onTouchEv*(v: FileTreeView, e: var Event): bool =
  if e.buttonState == bsDown:
    discard v.makeFirstResponder()
    if v.model == nil: return true
    let headerH = 24.0'f32 + 2.0'f32
    let relY = e.localPosition.y - headerH
    if relY < 0: return true
    let idx = v.model.scrollRow + int(relY / v.rowHeight)
    if idx < v.model.entries.len:
      v.model.selected = idx
      let entry = v.model.selectedEntry()
      if entry.path.len > 0 and not entry.isDir and v.onOpenFile != nil:
        v.onOpenFile(entry.path)
      elif entry.isDir:
        v.model.toggleExpand()
    v.setNeedsDisplay()
    return true
  return false

method onScroll*(v: FileTreeView, e: var Event): bool =
  if v.model == nil: return false
  let delta = -int(e.offset.y / v.rowHeight)
  v.model.scrollRow = max(0, v.model.scrollRow + delta)
  v.setNeedsDisplay()
  return true
