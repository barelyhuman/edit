## filetree.nim (core model — no UI imports)
## File tree data model: navigate directories, select files to open.

import std/[os, strutils, algorithm]

type
  TreeEntry* = object
    path*:    string   ## full path
    name*:    string   ## display name
    isDir*:   bool
    depth*:   int

  FileTree* = ref object
    rootDir*:   string
    entries*:   seq[TreeEntry]
    selected*:  int
    expanded*:  seq[string]   ## set of expanded dir paths
    scrollRow*: int

proc newFileTree*(rootDir: string): FileTree =
  result = FileTree(rootDir: rootDir, selected: 0)
  result.expanded.add(rootDir)

proc buildEntries(ft: FileTree) =
  ft.entries = @[]

  proc walk(dir: string, depth: int) =
    var dirs:  seq[string]
    var files: seq[string]
    try:
      for k, p in walkDir(dir):
        let name = lastPathPart(p)
        if name.startsWith("."): continue
        if k == pcDir: dirs.add(p)
        else:          files.add(p)
    except OSError: return
    dirs.sort()
    files.sort()
    for d in dirs:
      ft.entries.add(TreeEntry(path: d, name: lastPathPart(d), isDir: true, depth: depth))
      if d in ft.expanded:
        walk(d, depth + 1)
    for f in files:
      ft.entries.add(TreeEntry(path: f, name: lastPathPart(f), isDir: false, depth: depth))

  walk(ft.rootDir, 0)

proc refresh*(ft: FileTree) =
  buildEntries(ft)
  ft.selected = max(0, min(ft.selected, max(0, ft.entries.len - 1)))

proc selectedEntry*(ft: FileTree): TreeEntry =
  if ft.entries.len > 0 and ft.selected < ft.entries.len:
    ft.entries[ft.selected]
  else:
    TreeEntry()

proc moveUp*(ft: FileTree) =
  if ft.selected > 0: dec ft.selected

proc moveDown*(ft: FileTree) =
  if ft.selected < ft.entries.len - 1: inc ft.selected

proc ensureVisible*(ft: FileTree, visibleRows: int) =
  ## Adjust scrollRow so that ft.selected is within the visible window.
  if ft.selected < ft.scrollRow:
    ft.scrollRow = ft.selected
  elif ft.selected >= ft.scrollRow + visibleRows:
    ft.scrollRow = ft.selected - visibleRows + 1
  let maxScroll = max(0, ft.entries.len - visibleRows)
  ft.scrollRow = max(0, min(ft.scrollRow, maxScroll))

proc toggleExpand*(ft: FileTree) =
  if ft.entries.len == 0: return
  let e = ft.entries[ft.selected]
  if e.isDir:
    let idx = ft.expanded.find(e.path)
    if idx >= 0: ft.expanded.delete(idx)
    else:        ft.expanded.add(e.path)
    ft.refresh()
