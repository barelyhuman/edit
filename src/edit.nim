## edit.nim
## Entry point: creates the window and root view, then runs the application.

import nimx/[app, window, view, types]
import std/[os, strutils]
import theme
import views/root_view

proc main() =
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
