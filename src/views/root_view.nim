## views/root_view.nim
## Root layout view: file tree | git panel | editor/diff, status bar.

import nimx/[view, types, context, event, view_event_handling, keyboard]
import std/[os]
import ../theme
import ../core/buffer
import ../core/filetree
import ../core/gitpanel
import ../core/git
import ./editor_view
import ./diff_view
import ./file_tree_view
import ./git_panel_view
import ./status_bar_view

const
  StatusBarH*  = 24.0'f32
  LeftColW*    = 220.0'f32
  TreeRatio*   = 0.55
  DividerW*    = 4.0'f32
  DividerHH*   = 4.0'f32

type
  DragKind = enum dkNone, dkVert, dkHoriz

  RootView* = ref object of View
    fileTreeView*:  FileTreeView
    gitPanelView*:  GitPanelView
    editorView*:    EditorView
    diffView*:      DiffView
    statusBar*:     StatusBarView

    fileTree*:      FileTree
    gitPanel*:      GitPanel

    leftW*:         float32
    treeH*:         float32

    showFileTree*:  bool
    showGitPanel*:  bool
    diffActive*:    bool

    dragKind:       DragKind
    dragStart:      float32

    repoDir*:       string

proc newRootView*(frame: Rect): RootView =
  result = RootView()
  result.init(frame)

proc relayout*(v: RootView) {.gcsafe.}
proc openFile*(v: RootView, path: string) {.gcsafe.}
proc openDiff*(v: RootView, gf: GitFile) {.gcsafe.}
proc closeDiff*(v: RootView) {.gcsafe.}

method init*(v: RootView, frame: Rect) =
  procCall v.View.init(frame)
  v.leftW        = LeftColW
  v.showFileTree = true
  v.showGitPanel = true
  v.diffActive   = false
  v.dragKind     = dkNone

  v.statusBar = StatusBarView.new(newRect(0, frame.height - StatusBarH,
                                          frame.width, StatusBarH))
  v.addSubview(v.statusBar)

  v.editorView = EditorView.new(newRect(LeftColW + 1, 0,
                                        frame.width - LeftColW - 1,
                                        frame.height - StatusBarH))
  v.editorView.onSave = proc() {.gcsafe.} =
    v.statusBar.buf = v.editorView.buf
    v.statusBar.setNeedsDisplay()
  v.addSubview(v.editorView)

  v.diffView = DiffView.new(newRect(LeftColW + 1, 0,
                                    frame.width - LeftColW - 1,
                                    frame.height - StatusBarH))
  v.diffView.onClose = proc() {.gcsafe.} = v.closeDiff()
  v.diffView.hidden = true
  v.addSubview(v.diffView)

  v.fileTreeView = FileTreeView.new(newRect(0, 0, LeftColW, frame.height / 2))
  v.fileTreeView.onOpenFile = proc(path: string) {.gcsafe.} =
    v.openFile(path)
  v.addSubview(v.fileTreeView)

  v.gitPanelView = GitPanelView.new(newRect(0, frame.height / 2,
                                             LeftColW, frame.height / 2))
  v.gitPanelView.onOpenDiff = proc(gf: GitFile) {.gcsafe.} =
    v.openDiff(gf)
  v.addSubview(v.gitPanelView)

  v.relayout()

proc relayout*(v: RootView) {.gcsafe.} =
  let w = v.bounds.width
  let h = v.bounds.height
  let sbh = StatusBarH

  let lw = if v.showFileTree or v.showGitPanel: v.leftW else: 0.0'f32
  let rw = w - lw - 1
  let rh = h - sbh

  v.statusBar.setFrame(newRect(0, h - sbh, w, sbh))

  let rightFrame = newRect(lw + 1, 0, max(rw, 0), rh)
  v.editorView.setFrame(rightFrame)
  v.diffView.setFrame(rightFrame)

  if lw > 0:
    let totalLeftH = rh
    let treeHAvail = if v.showFileTree and v.showGitPanel:
                       v.treeH
                     elif v.showFileTree:
                       totalLeftH
                     else:
                       0.0'f32
    let gitH = if v.showGitPanel:
                 totalLeftH - treeHAvail
               else:
                 0.0'f32

    v.fileTreeView.hidden = not v.showFileTree
    v.gitPanelView.hidden = not v.showGitPanel

    if v.showFileTree:
      v.fileTreeView.setFrame(newRect(0, 0, lw, treeHAvail))
    if v.showGitPanel:
      v.gitPanelView.setFrame(newRect(0, treeHAvail, lw, gitH))
  else:
    v.fileTreeView.hidden = true
    v.gitPanelView.hidden = true

  v.setNeedsDisplay()

proc initTreeH(v: RootView) {.gcsafe.} =
  if v.treeH == 0:
    v.treeH = (v.bounds.height - StatusBarH) * TreeRatio

proc openProject*(v: RootView, dir: string) {.gcsafe.} =
  v.repoDir = dir
  v.initTreeH()

  v.fileTree = newFileTree(dir)
  v.fileTree.refresh()
  v.fileTreeView.model = v.fileTree

  v.gitPanel = newGitPanel(dir)
  v.gitPanel.refresh()
  v.gitPanelView.model = v.gitPanel

  v.statusBar.branch = v.gitPanel.branch
  v.relayout()
  discard v.fileTreeView.makeFirstResponder()

proc openFile*(v: RootView, path: string) {.gcsafe.} =
  v.diffActive = false
  v.editorView.hidden = false
  v.diffView.hidden   = true
  v.statusBar.mode      = modeEditor

  v.editorView.buf = newBuffer(path)
  v.editorView.buf.loadFile(path)
  v.editorView.scrollRow = 0
  v.editorView.scrollCol = 0
  v.statusBar.buf = v.editorView.buf
  discard v.editorView.makeFirstResponder()
  v.setNeedsDisplay()

proc openDiff*(v: RootView, gf: GitFile) {.gcsafe.} =
  v.diffActive = true
  v.editorView.hidden = true
  v.diffView.hidden   = false
  v.statusBar.mode      = modeDiff
  v.statusBar.diffFile  = os.lastPathPart(gf.path)
  v.diffView.load(v.repoDir, gf.path, gf.staged)
  v.statusBar.fileDiff  = v.diffView.fileDiff
  v.statusBar.diffStyle = v.diffView.style
  discard v.diffView.makeFirstResponder()
  v.setNeedsDisplay()

proc closeDiff*(v: RootView) {.gcsafe.} =
  v.diffActive = false
  v.editorView.hidden = false
  v.diffView.hidden   = true
  v.statusBar.mode = modeEditor
  discard v.editorView.makeFirstResponder()
  v.setNeedsDisplay()

method draw*(v: RootView, r: Rect) =
  {.cast(gcsafe).}:
    let c = currentContext()
    c.strokeWidth = 0
    c.fillColor = clrBg
    c.drawRect(r)

    if v.showFileTree or v.showGitPanel:
      c.fillColor = clrBorder
      c.drawRect(newRect(v.leftW, 0, 1, r.height - StatusBarH))

    if v.showFileTree and v.showGitPanel:
      c.fillColor = clrBorder
      c.drawRect(newRect(0, v.treeH, v.leftW, 1))

method resizeSubviews*(v: RootView, oldSize: Size) =
  {.cast(gcsafe).}:
    v.initTreeH()
    v.relayout()

method onKeyDown*(v: RootView, e: var Event): bool =
  {.cast(gcsafe).}:
    let cmd = e.modifiers.contains(VirtualKey.LeftGUI) or
              e.modifiers.contains(VirtualKey.RightGUI)

    case e.keyCode
    of VirtualKey.B:
      if cmd:
        v.showFileTree = not v.showFileTree
        v.relayout()
        return true
    of VirtualKey.G:
      if cmd:
        v.showGitPanel = not v.showGitPanel
        v.relayout()
        return true
    of VirtualKey.T:
      if cmd and v.diffActive:
        v.diffView.toggleStyle()
        v.statusBar.diffStyle = v.diffView.style
        v.statusBar.setNeedsDisplay()
        return true
    else:
      discard
    return false

method onTouchEv*(v: RootView, e: var Event): bool =
  {.cast(gcsafe).}:
    let lw = v.leftW
    let th = v.treeH

    case e.buttonState
    of bsDown:
      let x = e.localPosition.x
      let y = e.localPosition.y
      if (v.showFileTree or v.showGitPanel) and abs(x - lw) < DividerW:
        v.dragKind  = dkVert
        v.dragStart = x
        return true
      if v.showFileTree and v.showGitPanel and x < lw and abs(y - th) < DividerHH:
        v.dragKind  = dkHoriz
        v.dragStart = y
        return true

    of bsUnknown:
      if v.dragKind == dkVert:
        let delta = e.localPosition.x - v.dragStart
        v.dragStart = e.localPosition.x
        v.leftW = max(80, min(v.bounds.width * 0.5, v.leftW + delta))
        v.relayout()
        return true
      elif v.dragKind == dkHoriz:
        let delta = e.localPosition.y - v.dragStart
        v.dragStart = e.localPosition.y
        let maxH = v.bounds.height - StatusBarH
        v.treeH = max(40, min(maxH - 40, v.treeH + delta))
        v.relayout()
        return true

    of bsUp:
      v.dragKind = dkNone

    else: discard
    return false
