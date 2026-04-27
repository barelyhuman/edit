## git.nim
## Runs git commands and returns structured data.

import std/[osproc, strutils, os]

type
  FileStatus* = enum
    fsModified    = "M"
    fsAdded       = "A"
    fsDeleted     = "D"
    fsRenamed     = "R"
    fsUntracked   = "?"
    fsUnmerged    = "U"

  GitFile* = object
    path*:       string
    status*:     FileStatus
    staged*:     bool

  DiffStyle* = enum
    dsInline
    dsSideBySide

proc gitRootDir*(fromPath: string): string =
  ## Walk up from fromPath to find the .git directory.
  var dir = fromPath
  while dir.len > 0 and dir != "/":
    if dirExists(dir / ".git"):
      return dir
    dir = parentDir(dir)
  return ""

proc gitBranch*(repoDir: string): string =
  let (outp, code) = execCmdEx("git -C " & quoteShell(repoDir) & " rev-parse --abbrev-ref HEAD")
  if code == 0:
    result = outp.strip()
  else:
    result = ""

proc gitStatus*(repoDir: string): seq[GitFile] =
  ## Runs `git status --porcelain` and returns changed files.
  let (outp, code) = execCmdEx("git -C " & quoteShell(repoDir) & " status --porcelain")
  if code != 0: return @[]
  for rawLine in outp.splitLines():
    if rawLine.len < 4: continue
    let xy   = rawLine[0..1]
    let path = rawLine[3..^1].strip(chars = {'"'})
    # xy[0] = staged status, xy[1] = unstaged status
    let stagedChar   = xy[0]
    let unstagedChar = xy[1]

    proc charToStatus(c: char): FileStatus =
      case c
      of 'M': fsModified
      of 'A': fsAdded
      of 'D': fsDeleted
      of 'R': fsRenamed
      of 'U': fsUnmerged
      else:   fsUntracked

    if stagedChar != ' ' and stagedChar != '?':
      result.add(GitFile(path: path, status: charToStatus(stagedChar), staged: true))
    if unstagedChar != ' ':
      result.add(GitFile(path: path, status: charToStatus(unstagedChar), staged: false))

proc gitDiff*(repoDir, filePath: string, staged: bool): string =
  ## Returns raw unified diff output for a file.
  let cachedFlag = if staged: "--cached " else: ""
  let cmd = "git -C " & quoteShell(repoDir) & " diff " & cachedFlag & "HEAD -- " & quoteShell(filePath)
  let (outp, _) = execCmdEx(cmd)
  result = outp

proc gitStage*(repoDir, filePath: string) =
  discard execCmdEx("git -C " & quoteShell(repoDir) & " add -- " & quoteShell(filePath))

proc gitUnstage*(repoDir, filePath: string) =
  discard execCmdEx("git -C " & quoteShell(repoDir) & " restore --staged -- " & quoteShell(filePath))
