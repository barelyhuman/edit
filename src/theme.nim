## theme.nim
## Color palette and font constants for the editor.

import nimx/[types, font]
import std/os

# ── Colors ────────────────────────────────────────────────────────────────────

template c(r, g, b: int): Color = newColorB(r, g, b)

let
  # Backgrounds
  clrBg*          = c(26,  27,  30)   # #1a1b1e  — editor bg
  clrPanelBg*     = c(30,  31,  34)   # #1e1f22  — sidebar bg
  clrActiveBg*    = c(37,  38,  43)   # #25262b  — hover / active row
  clrSelectionBg* = c(38,  79, 120)   # #264f78  — text selection
  clrCurrentLine* = c(37,  38,  43)   # #25262b  — current line highlight
  clrStatusBg*    = c(13,  14,  16)   # #0d0e10  — status bar bg
  clrBorder*      = c(46,  47,  53)   # #2e2f35  — divider lines

  # Text
  clrText*        = c(212, 212, 212)  # #d4d4d4  — normal text
  clrMuted*       = c(106, 115, 125)  # #6a737d  — muted / secondary
  clrLineNum*     = c(74,  85, 104)   # #4a5568  — line numbers

  # Git / diff
  clrAdded*       = c(63, 185,  80)   # #3fb950  — added lines
  clrRemoved*     = c(248, 81,  73)   # #f85149  — removed lines
  clrStaged*      = c(86, 211, 100)   # #56d364  — staged file
  clrUnstaged*    = c(227, 179,  65)  # #e3b341  — unstaged file
  clrAddedBg*     = newColorB(63, 185, 80, 30)   # faint green bg
  clrRemovedBg*   = newColorB(248, 81, 73, 30)   # faint red bg
  clrHunkBg*      = c(13,  58,  74)   # #0d3a4a  — hunk header bg
  clrHunkText*    = c(86, 201, 215)   # #56c9d7  — hunk header text

  # Syntax highlight
  clrKeyword*     = c(86, 156, 214)   # #569cd6  — blue
  clrString*      = c(206, 145, 120)  # #ce9178  — orange-red
  clrComment*     = c(106, 153,  85)  # #6a9955  — green-gray
  clrNumber*      = c(181, 206, 168)  # #b5cea8  — light green
  clrOperator*    = c(212, 212, 212)  # #d4d4d4  — same as text
  clrType*        = c(78, 201, 176)   # #4ec9b0  — teal
  clrFunction*    = c(220, 220, 170)  # #dcdcaa  — yellow
  clrVariable*    = c(156, 220, 254)  # #9cdcfe  — light blue

  # UI accents
  clrAccent*      = c(0, 122, 204)    # #007acc  — VS Code blue
  clrCursor*      = c(255, 255, 255)  # #ffffff

# ── Fonts ─────────────────────────────────────────────────────────────────────

const
  FontSizeEditor*   = 14.0'f32
  FontSizeUI*       = 13.0'f32
  FontSizeSmall*    = 11.0'f32
  LineHeightMult*   = 1.4'f32   # line height = font height * this

var
  gMonoFont*:   Font
  gUIFont*:     Font

proc loadFonts*() =
  ## Call once after the window is created.
  let resDir = getAppDir() / "res"

  # Try bundled JetBrains Mono first
  let jbMono = resDir / "JetBrainsMono-Regular.ttf"
  if fileExists(jbMono):
    gMonoFont = newFontWithFile(jbMono, FontSizeEditor)
  else:
    gMonoFont = systemFontOfSize(FontSizeEditor)

  let jbMonoUI = resDir / "JetBrainsMono-Regular.ttf"
  if fileExists(jbMonoUI):
    gUIFont = newFontWithFile(jbMonoUI, FontSizeUI)
  else:
    gUIFont = systemFontOfSize(FontSizeUI)

proc monoFont*(): Font {.gcsafe.} =
  {.cast(gcsafe).}:
    if gMonoFont.isNil: gMonoFont = systemFontOfSize(FontSizeEditor)
    result = gMonoFont

proc uiFont*(): Font {.gcsafe.} =
  {.cast(gcsafe).}:
    if gUIFont.isNil: gUIFont = systemFontOfSize(FontSizeUI)
    result = gUIFont

proc lineHeight*(): float32 {.gcsafe.} =
  monoFont().height * LineHeightMult
