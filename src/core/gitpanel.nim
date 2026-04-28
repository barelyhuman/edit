## gitpanel.nim (core model — no UI imports)
## Git panel data model: status list, stage/unstage actions.


import git

type
  GitPanel* = ref object
    repoDir*:   string
    files*:     seq[GitFile]
    selected*:  int
    scrollRow*: int
    branch*:    string

proc newGitPanel*(repoDir: string): GitPanel =
  GitPanel(repoDir: repoDir)

proc refresh*(gp: GitPanel) =
  gp.files    = gitStatus(gp.repoDir)
  gp.branch   = gitBranch(gp.repoDir)
  gp.selected = max(0, min(gp.selected, max(0, gp.files.len - 1)))

proc moveUp*(gp: GitPanel) =
  if gp.selected > 0: dec gp.selected

proc moveDown*(gp: GitPanel) =
  if gp.selected < gp.files.len - 1: inc gp.selected

proc selectedFile*(gp: GitPanel): GitFile =
  if gp.files.len > 0 and gp.selected < gp.files.len:
    gp.files[gp.selected]
  else:
    GitFile()

proc ensureVisible*(gp: GitPanel, visibleRows: int) =
  if gp.selected < gp.scrollRow:
    gp.scrollRow = gp.selected
  elif gp.selected >= gp.scrollRow + visibleRows:
    gp.scrollRow = gp.selected - visibleRows + 1
  let maxScroll = max(0, gp.files.len - visibleRows)
  gp.scrollRow = max(0, min(gp.scrollRow, maxScroll))

proc stageSelected*(gp: GitPanel) =
  if gp.files.len == 0: return
  gitStage(gp.repoDir, gp.selectedFile().path)
  gp.refresh()

proc unstageSelected*(gp: GitPanel) =
  if gp.files.len == 0: return
  gitUnstage(gp.repoDir, gp.selectedFile().path)
  gp.refresh()
