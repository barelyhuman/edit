## diff.nim
## Parses unified diff output into structured hunk data.

import std/strutils

type
  DiffLineKind* = enum
    dlContext    ## unchanged context line
    dlAdded      ## + line
    dlRemoved    ## - line
    dlHunkHeader ## @@ ... @@

  DiffLine* = object
    kind*:    DiffLineKind
    text*:    string
    oldLine*: int   ## 1-based line number in old file (0 = n/a)
    newLine*: int   ## 1-based line number in new file (0 = n/a)

  Hunk* = object
    oldStart*: int
    oldCount*: int
    newStart*: int
    newCount*: int
    lines*:    seq[DiffLine]

  FileDiff* = object
    oldPath*: string
    newPath*: string
    hunks*:   seq[Hunk]

proc parseDiff*(rawDiff: string): FileDiff =
  ## Parse a unified diff (single file) into FileDiff.
  var hunk: Hunk
  var inHunk = false
  var oldCur  = 0
  var newCur  = 0

  for rawLine in rawDiff.splitLines():
    if rawLine.startsWith("--- "):
      result.oldPath = rawLine[4..^1].strip()
      continue
    if rawLine.startsWith("+++ "):
      result.newPath = rawLine[4..^1].strip()
      continue
    if rawLine.startsWith("@@ "):
      if inHunk:
        result.hunks.add(hunk)
      # parse @@ -oldStart,oldCount +newStart,newCount @@
      hunk = Hunk()
      inHunk = true
      let parts = rawLine.split(' ')
      # parts[1] = "-a,b"  parts[2] = "+c,d"
      if parts.len >= 3:
        let oldPart = parts[1].strip(chars = {'-'})
        let newPart = parts[2].strip(chars = {'+'})
        let oldSplit = oldPart.split(',')
        let newSplit = newPart.split(',')
        hunk.oldStart = parseInt(oldSplit[0])
        hunk.oldCount = if oldSplit.len > 1: parseInt(oldSplit[1]) else: 1
        hunk.newStart = parseInt(newSplit[0])
        hunk.newCount = if newSplit.len > 1: parseInt(newSplit[1]) else: 1
      oldCur = hunk.oldStart
      newCur = hunk.newStart
      hunk.lines.add(DiffLine(kind: dlHunkHeader, text: rawLine))
      continue

    if not inHunk: continue

    if rawLine.len == 0:
      hunk.lines.add(DiffLine(kind: dlContext, text: "", oldLine: oldCur, newLine: newCur))
      inc oldCur; inc newCur
    elif rawLine[0] == '+':
      hunk.lines.add(DiffLine(kind: dlAdded, text: rawLine[1..^1], newLine: newCur))
      inc newCur
    elif rawLine[0] == '-':
      hunk.lines.add(DiffLine(kind: dlRemoved, text: rawLine[1..^1], oldLine: oldCur))
      inc oldCur
    else:
      # context (space prefix or anything else)
      let text = if rawLine.len > 0 and rawLine[0] == ' ': rawLine[1..^1] else: rawLine
      hunk.lines.add(DiffLine(kind: dlContext, text: text, oldLine: oldCur, newLine: newCur))
      inc oldCur; inc newCur

  if inHunk:
    result.hunks.add(hunk)

proc addedCount*(fd: FileDiff): int =
  for h in fd.hunks:
    for l in h.lines:
      if l.kind == dlAdded: inc result

proc removedCount*(fd: FileDiff): int =
  for h in fd.hunks:
    for l in h.lines:
      if l.kind == dlRemoved: inc result
