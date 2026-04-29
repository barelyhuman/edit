## edit.nim
## Entry point: creates the window and root view, then runs the application.

import nimx/[window, view, types]
import std/[os, exitprocs]
import posix
import posix/termios
import theme
import views/root_view

# When launched from a terminal the kernel TTY driver echoes every keystroke
# back to the terminal output (independent of AppKit).  Suppress that by
# turning off ECHO (and ICANON so arrow-key escape sequences aren't buffered).
# We restore the original terminal settings on exit.

var origTermios: Termios
var termiosValid = false

proc restoreTTY() {.noconv.} =
  if termiosValid:
    discard tcSetAttr(STDIN_FILENO, TCSAFLUSH, addr origTermios)

proc suppressTTYEcho() =
  if isatty(STDIN_FILENO) == 0: return
  if tcGetAttr(STDIN_FILENO, addr origTermios) != 0: return
  termiosValid = true
  addExitProc(restoreTTY)
  var raw = origTermios
  raw.c_lflag = raw.c_lflag and not (ECHO or ICANON)
  discard tcSetAttr(STDIN_FILENO, TCSAFLUSH, addr raw)

proc main() =
  suppressTTYEcho()
  runApplication:
    let screenW = 1280.0'f32
    let screenH = 800.0'f32
    let win = newWindow(newRect(100, 100, screenW, screenH))
    win.title = "edit"

    loadFonts()

    let root = newRootView(win.bounds)
    win.addSubview(root)

    # open project from first CLI arg, or current dir
    let args = commandLineParams()
    let projectDir = if args.len > 0: args[0] else: getCurrentDir()
    root.openProject(projectDir)

main()
