## views/file_tree_view.nim
## Custom-drawn file tree panel.

import nimx/[view, types, context, font, event, view_event_handling, keyboard]

import ../theme
import ../core/filetree

type
  FileTreeView* = ref object of View
    model*:       FileTree
    onOpenFile*:  proc(path: string) {.gcsafe.}
    rowHeight:    float32
    scrollAccum:  float32   ## sub-row scroll accumulator

method init*(v: FileTreeView, frame: Rect) =
  procCall v.View.init(frame)
  v.rowHeight = 22.0

method clipType*(v: FileTreeView): ClipType = ctDefaultClip
method acceptsFirstResponder*(v: FileTreeView): bool = true

# Returns the number of fully-visible rows in the content area.
proc visibleRows(v: FileTreeView): int =
  let contentH = v.bounds.height - 26.0'f32   # headerH + separator
  max(1, int(contentH / v.rowHeight))

# Truncate `text` with trailing "…" so it fits within `maxW` pixels using font `f`.
proc truncate(f: Font, text: string, maxW: float32): string =
  if f.sizeOfString(text).width <= maxW:
    return text
  var t = text
  while t.len > 0:
    let candidate = t & "…"
    if f.sizeOfString(candidate).width <= maxW:
      return candidate
    t = t[0 ..< t.len - 1]
  return "…"

method draw*(v: FileTreeView, r: Rect) =
  {.cast(gcsafe).}:
    let c = currentContext()
    let f = uiFont()
    let rh = v.rowHeight
    c.strokeWidth = 0

    c.fillColor = clrPanelBg
    c.drawRect(r)

    let headerH = 24.0'f32
    c.fillColor = clrPanelBg
    c.drawRect(newRect(0, 0, r.width, headerH))
    c.fillColor = clrMuted
    c.drawText(f, newPoint(10, (headerH - f.height) / 2), "FILES")

    c.fillColor = clrBorder
    c.drawRect(newRect(0, headerH, r.width, 1))

    if v.model == nil: return

    let entries = v.model.entries
    let scroll  = v.model.scrollRow.float32
    let startY  = headerH + 2
    let rightPad = 6.0'f32

    for i, e in entries:
      let y = startY + (i.float32 - scroll) * rh
      if y + rh < startY: continue
      if y > r.height: break

      let isSel = i == v.model.selected
      let rowRect = newRect(0, y, r.width, rh)

      if isSel:
        c.fillColor = clrSelectionBg
        c.drawRect(rowRect)

      let indent = 10.0 + e.depth.float32 * 14.0
      let icon = if e.isDir:
                   if e.path in v.model.expanded: "▾ " else: "▸ "
                 else: "  "

      let maxTextW = r.width - indent - rightPad
      let displayName = truncate(f, icon & e.name, maxTextW)

      c.fillColor = if e.isDir: clrUnstaged else: clrText
      c.drawText(f, newPoint(indent, y + (rh - f.height) / 2), displayName)

    c.fillColor = clrBorder
    c.drawRect(newRect(r.width - 1, 0, 1, r.height))

method onKeyDown*(v: FileTreeView, e: var Event): bool =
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
    of VirtualKey.Return, VirtualKey.Right:
      let entry = v.model.selectedEntry()
      if entry.path.len == 0: return true
      if entry.isDir:
        v.model.toggleExpand()
        v.model.ensureVisible(v.visibleRows())
      else:
        if v.onOpenFile != nil:
          v.onOpenFile(entry.path)
      v.setNeedsDisplay()
      return true
    of VirtualKey.Left:
      let entry = v.model.selectedEntry()
      if entry.isDir and entry.path in v.model.expanded:
        v.model.toggleExpand()
        v.model.ensureVisible(v.visibleRows())
        v.setNeedsDisplay()
      return true
    else:
      return false

method onTouchEv*(v: FileTreeView, e: var Event): bool =
  {.cast(gcsafe).}:
    if e.buttonState == bsDown:
      discard v.makeFirstResponder()
      if v.model == nil: return true
      let headerH = 24.0'f32 + 2.0'f32
      let relY = e.localPosition.y - headerH
      if relY < 0: return true
      let idx = v.model.scrollRow + int(relY / v.rowHeight)
      if idx >= 0 and idx < v.model.entries.len:
        v.model.selected = idx
        let entry = v.model.selectedEntry()
        if entry.path.len > 0 and not entry.isDir and v.onOpenFile != nil:
          v.onOpenFile(entry.path)
        elif entry.isDir:
          v.model.toggleExpand()
          v.model.ensureVisible(v.visibleRows())
      v.setNeedsDisplay()
      return true
    return false

method onScroll*(v: FileTreeView, e: var Event): bool =
  {.cast(gcsafe).}:
    if v.model == nil: return false
    # Accumulate fractional scroll so small trackpad deltas aren't lost.
    v.scrollAccum -= e.offset.y
    let steps = int(v.scrollAccum / v.rowHeight)
    if steps != 0:
      v.scrollAccum -= steps.float32 * v.rowHeight
      let maxScroll = max(0, v.model.entries.len - v.visibleRows())
      v.model.scrollRow = max(0, min(v.model.scrollRow + steps, maxScroll))
      v.setNeedsDisplay()
    return true
