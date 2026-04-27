## buffer.nim
## Text buffer: lines stored as seq[seq[Rune]] with undo/redo stack.

import std/[unicode, strutils]

const MaxUndo = 500

type
  CursorPos* = object
    line*: int
    col*:  int   ## rune index (not byte)

  EditKind = enum
    ekInsertChar
    ekDeleteChar
    ekInsertLine
    ekDeleteLine
    ekSplitLine
    ekJoinLine

  Edit = object
    kind:   EditKind
    line:   int
    col:    int
    rune:   Rune       ## for char edits
    text:   seq[Rune]  ## for line edits

  Buffer* = ref object
    lines*:    seq[seq[Rune]]
    cursor*:   CursorPos
    filePath*: string
    modified*: bool
    undoStack: seq[Edit]
    redoStack: seq[Edit]

proc newBuffer*(path: string = ""): Buffer =
  result = Buffer(
    lines:    @[newSeq[Rune]()],
    cursor:   CursorPos(line: 0, col: 0),
    filePath: path,
    modified: false,
  )

proc lineCount*(b: Buffer): int = b.lines.len

proc currentLine*(b: Buffer): seq[Rune] =
  if b.cursor.line < b.lines.len:
    b.lines[b.cursor.line]
  else:
    @[]

proc clampCursor*(b: Buffer) =
  b.cursor.line = max(0, min(b.cursor.line, b.lines.len - 1))
  let lineLen = b.lines[b.cursor.line].len
  b.cursor.col  = max(0, min(b.cursor.col, lineLen))

# ── load / save ──────────────────────────────────────────────────────────────

proc loadFile*(b: Buffer, path: string) =
  b.filePath = path
  b.lines    = @[]
  b.modified = false
  b.undoStack = @[]
  b.redoStack = @[]
  b.cursor    = CursorPos()
  try:
    let content = readFile(path)
    for ln in content.splitLines():
      b.lines.add(toRunes(ln))
    if b.lines.len == 0:
      b.lines.add(@[])
  except IOError:
    b.lines = @[newSeq[Rune]()]

proc saveFile*(b: Buffer) =
  if b.filePath.len == 0: return
  var out_str = ""
  for i, ln in b.lines:
    if i > 0: out_str.add('\n')
    out_str.add($ln)
  writeFile(b.filePath, out_str)
  b.modified = false

# ── raw mutations (no undo recording) ────────────────────────────────────────

proc rawInsertChar(b: Buffer, line, col: int, r: Rune) =
  b.lines[line].insert(r, col)

proc rawDeleteChar(b: Buffer, line, col: int): Rune =
  result = b.lines[line][col]
  b.lines[line].delete(col)

proc rawSplitLine(b: Buffer, line, col: int) =
  let tail = b.lines[line][col..^1]
  b.lines[line] = b.lines[line][0..<col]
  b.lines.insert(tail, line + 1)

proc rawJoinLine(b: Buffer, line: int) =
  ## joins line+1 onto line
  b.lines[line].add(b.lines[line + 1])
  b.lines.delete(line + 1)

# ── undo/redo ─────────────────────────────────────────────────────────────────

proc pushUndo(b: Buffer, e: Edit) =
  b.undoStack.add(e)
  if b.undoStack.len > MaxUndo:
    b.undoStack.delete(0)
  b.redoStack = @[]

# ── public editing API ────────────────────────────────────────────────────────

proc insertChar*(b: Buffer, r: Rune) =
  let l = b.cursor.line
  let c = b.cursor.col
  b.pushUndo(Edit(kind: ekInsertChar, line: l, col: c, rune: r))
  b.rawInsertChar(l, c, r)
  inc b.cursor.col
  b.modified = true

proc deleteCharBack*(b: Buffer) =
  ## Backspace
  let l = b.cursor.line
  let c = b.cursor.col
  if c > 0:
    let r = b.lines[l][c - 1]
    b.pushUndo(Edit(kind: ekDeleteChar, line: l, col: c - 1, rune: r))
    discard b.rawDeleteChar(l, c - 1)
    dec b.cursor.col
    b.modified = true
  elif l > 0:
    let joinCol = b.lines[l - 1].len
    b.pushUndo(Edit(kind: ekJoinLine, line: l - 1, col: joinCol))
    b.rawJoinLine(l - 1)
    b.cursor.line = l - 1
    b.cursor.col  = joinCol
    b.modified = true

proc deleteCharForward*(b: Buffer) =
  ## Delete key
  let l = b.cursor.line
  let c = b.cursor.col
  if c < b.lines[l].len:
    let r = b.lines[l][c]
    b.pushUndo(Edit(kind: ekDeleteChar, line: l, col: c, rune: r))
    discard b.rawDeleteChar(l, c)
    b.modified = true
  elif l < b.lines.len - 1:
    b.pushUndo(Edit(kind: ekJoinLine, line: l, col: b.lines[l].len))
    b.rawJoinLine(l)
    b.modified = true

proc insertNewLine*(b: Buffer) =
  let l = b.cursor.line
  let c = b.cursor.col
  b.pushUndo(Edit(kind: ekSplitLine, line: l, col: c))
  b.rawSplitLine(l, c)
  b.cursor.line = l + 1
  b.cursor.col  = 0
  b.modified = true

proc undo*(b: Buffer) =
  if b.undoStack.len == 0: return
  let e = b.undoStack.pop()
  b.redoStack.add(e)
  case e.kind
  of ekInsertChar:
    discard b.rawDeleteChar(e.line, e.col)
    b.cursor = CursorPos(line: e.line, col: e.col)
  of ekDeleteChar:
    b.rawInsertChar(e.line, e.col, e.rune)
    b.cursor = CursorPos(line: e.line, col: e.col + 1)
  of ekSplitLine:
    b.rawJoinLine(e.line)
    b.cursor = CursorPos(line: e.line, col: e.col)
  of ekJoinLine:
    b.rawSplitLine(e.line, e.col)
    b.cursor = CursorPos(line: e.line + 1, col: 0)
  of ekInsertLine, ekDeleteLine:
    discard  ## not yet used
  b.modified = true

proc redo*(b: Buffer) =
  if b.redoStack.len == 0: return
  let e = b.redoStack.pop()
  b.undoStack.add(e)
  case e.kind
  of ekInsertChar:
    b.rawInsertChar(e.line, e.col, e.rune)
    b.cursor = CursorPos(line: e.line, col: e.col + 1)
  of ekDeleteChar:
    discard b.rawDeleteChar(e.line, e.col)
    b.cursor = CursorPos(line: e.line, col: e.col)
  of ekSplitLine:
    b.rawSplitLine(e.line, e.col)
    b.cursor = CursorPos(line: e.line + 1, col: 0)
  of ekJoinLine:
    b.rawJoinLine(e.line)
    b.cursor = CursorPos(line: e.line, col: e.col)
  of ekInsertLine, ekDeleteLine:
    discard
  b.modified = true

# ── cursor movement ───────────────────────────────────────────────────────────

proc moveCursorLeft*(b: Buffer) =
  if b.cursor.col > 0:
    dec b.cursor.col
  elif b.cursor.line > 0:
    dec b.cursor.line
    b.cursor.col = b.lines[b.cursor.line].len

proc moveCursorRight*(b: Buffer) =
  let lineLen = b.lines[b.cursor.line].len
  if b.cursor.col < lineLen:
    inc b.cursor.col
  elif b.cursor.line < b.lines.len - 1:
    inc b.cursor.line
    b.cursor.col = 0

proc moveCursorUp*(b: Buffer) =
  if b.cursor.line > 0:
    dec b.cursor.line
    b.cursor.col = min(b.cursor.col, b.lines[b.cursor.line].len)

proc moveCursorDown*(b: Buffer) =
  if b.cursor.line < b.lines.len - 1:
    inc b.cursor.line
    b.cursor.col = min(b.cursor.col, b.lines[b.cursor.line].len)

proc moveLineStart*(b: Buffer) =
  b.cursor.col = 0

proc moveLineEnd*(b: Buffer) =
  b.cursor.col = b.lines[b.cursor.line].len
