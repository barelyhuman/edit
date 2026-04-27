## highlight.nim
## Syntax highlighting via tree-sitter FFI (dynamic grammar loading).
## Grammars are loaded from system paths at runtime.
## Falls back to no highlighting if libtree-sitter or a grammar is absent.

import std/[os, tables, strutils, dynlib]
import std/unicode

# ── tree-sitter C types ───────────────────────────────────────────────────────
# Defined as pure Nim structs matching the tree-sitter ABI (no C header needed
# since we load libtree-sitter dynamically via dynlib at runtime).

type
  TSNode {.bycopy.} = object
    context:  array[4, uint32]
    id:       pointer
    tree:     pointer

  TSParser   = distinct pointer
  TSTree     = distinct pointer
  TSLanguage = distinct pointer

  TsPoint {.bycopy.} = object
    row:    uint32
    column: uint32

  TSInputEdit {.bycopy.} = object
    startByte:      uint32
    oldEndByte:     uint32
    newEndByte:     uint32
    startPoint:     TsPoint
    oldEndPoint:    TsPoint
    newEndPoint:    TsPoint

# ── FFI bindings ──────────────────────────────────────────────────────────────

var tsLib: LibHandle = nil

type
  FnTsParserNew       = proc(): TSParser {.cdecl.}
  FnTsParserDelete    = proc(p: TSParser) {.cdecl.}
  FnTsParserSetLang   = proc(p: TSParser, lang: TSLanguage): bool {.cdecl.}
  FnTsParserParseStr  = proc(p: TSParser, old: TSTree, src: cstring, len: uint32): TSTree {.cdecl.}
  FnTsTreeDelete      = proc(t: TSTree) {.cdecl.}
  FnTsTreeRootNode    = proc(t: TSTree): TSNode {.cdecl.}
  FnTsNodeType        = proc(n: TSNode): cstring {.cdecl.}
  FnTsNodeStartByte   = proc(n: TSNode): uint32 {.cdecl.}
  FnTsNodeEndByte     = proc(n: TSNode): uint32 {.cdecl.}
  FnTsNodeChildCount  = proc(n: TSNode): uint32 {.cdecl.}
  FnTsNodeChild       = proc(n: TSNode, idx: uint32): TSNode {.cdecl.}
  FnTsNodeIsNull      = proc(n: TSNode): bool {.cdecl.}
  FnTsNodeIsNamed     = proc(n: TSNode): bool {.cdecl.}

var
  fnParserNew:      FnTsParserNew
  fnParserDelete:   FnTsParserDelete
  fnParserSetLang:  FnTsParserSetLang
  fnParserParseStr: FnTsParserParseStr
  fnTreeDelete:     FnTsTreeDelete
  fnTreeRootNode:   FnTsTreeRootNode
  fnNodeType:       FnTsNodeType
  fnNodeStartByte:  FnTsNodeStartByte
  fnNodeEndByte:    FnTsNodeEndByte
  fnNodeChildCount: FnTsNodeChildCount
  fnNodeChild:      FnTsNodeChild
  fnNodeIsNull:     FnTsNodeIsNull
  fnNodeIsNamed:    FnTsNodeIsNamed

proc loadTsLib(): bool =
  ## Try to load libtree-sitter from common locations.
  let candidates = [
    "libtree-sitter.dylib",
    "libtree-sitter.so",
    "libtree-sitter.so.0",
    "/usr/lib/libtree-sitter.so",
    "/usr/lib/libtree-sitter.so.0",
    "/usr/local/lib/libtree-sitter.dylib",
    "/opt/homebrew/lib/libtree-sitter.dylib",
  ]
  for c in candidates:
    tsLib = loadLib(c)
    if tsLib != nil: break
  if tsLib == nil: return false

  template sym(fn, name: untyped) =
    fn = cast[typeof(fn)](tsLib.symAddr(name))
    if fn == nil: return false

  sym(fnParserNew,      "ts_parser_new")
  sym(fnParserDelete,   "ts_parser_delete")
  sym(fnParserSetLang,  "ts_parser_set_language")
  sym(fnParserParseStr, "ts_parser_parse_string")
  sym(fnTreeDelete,     "ts_tree_delete")
  sym(fnTreeRootNode,   "ts_tree_root_node")
  sym(fnNodeType,       "ts_node_type")
  sym(fnNodeStartByte,  "ts_node_start_byte")
  sym(fnNodeEndByte,    "ts_node_end_byte")
  sym(fnNodeChildCount, "ts_node_child_count")
  sym(fnNodeChild,      "ts_node_child")
  sym(fnNodeIsNull,     "ts_node_is_null")
  sym(fnNodeIsNamed,    "ts_node_is_named")
  return true

# ── grammar search paths ──────────────────────────────────────────────────────

proc grammarSearchPaths(): seq[string] =
  ## Returns directories to search for grammar .so/.dylib files.
  result = @[]
  # system paths
  result.add("/usr/lib/tree-sitter")
  result.add("/usr/local/lib/tree-sitter")
  result.add("/opt/homebrew/lib/tree-sitter")
  # nvim-treesitter compiled parsers
  let home = getHomeDir()
  result.add(home / ".local/share/nvim/lazy/nvim-treesitter/parser")
  result.add(home / ".local/share/nvim/site/pack/packer/start/nvim-treesitter/parser")
  result.add(home / ".config/nvim/lazy/nvim-treesitter/parser")
  # user config override
  let configDir = home / ".config/edit"
  result.add(configDir / "parsers")

proc extensionToLang*(ext: string): string =
  const map = {
    "nim":  "nim",   "py":   "python", "js":  "javascript",
    "ts":   "typescript", "jsx": "javascript", "tsx": "tsx",
    "c":    "c",     "h":    "c",      "cpp": "cpp",  "cc":  "cpp",
    "rs":   "rust",  "go":   "go",     "rb":  "ruby",
    "java": "java",  "cs":   "c_sharp","sh":  "bash",
    "html": "html",  "css":  "css",    "json":"json",
    "toml": "toml",  "yaml": "yaml",   "yml": "yaml",
    "md":   "markdown", "lua": "lua",  "zig": "zig",
  }.toTable
  result = map.getOrDefault(ext.toLowerAscii(), "")

proc findGrammarLib(lang: string): string =
  let names = ["libtree-sitter-" & lang & ".so",
               "libtree-sitter-" & lang & ".dylib",
               lang & ".so",
               lang & ".dylib"]
  for dir in grammarSearchPaths():
    for name in names:
      let p = dir / name
      if fileExists(p): return p
  return ""

# ── highlight token type → color index ───────────────────────────────────────

type
  HighlightKind* = enum
    hkNone
    hkKeyword
    hkString
    hkComment
    hkNumber
    hkOperator
    hkType
    hkFunction
    hkVariable

  TokenSpan* = object
    startByte*: int
    endByte*:   int
    kind*:      HighlightKind

proc nodeTypeToKind(nodeType: string): HighlightKind =
  case nodeType
  of "keyword", "if", "else", "for", "while", "return", "import",
     "export", "from", "def", "class", "func", "proc", "let", "var",
     "const", "type", "pub", "fn", "use", "mod", "struct", "enum",
     "interface", "package", "match", "switch", "case", "break",
     "continue", "nil", "null", "true", "false", "and", "or", "not",
     "in", "is", "new", "delete", "typeof", "instanceof",
     "identifier" : hkNone  # too broad — skip
  else: hkNone

proc tsNodeKind(nodeType: string): HighlightKind =
  ## Map tree-sitter node types to highlight kinds.
  let t = nodeType
  if t.contains("comment"):                          return hkComment
  if t.contains("string") or t.contains("char"):    return hkString
  if t.contains("number") or t.contains("integer") or
     t.contains("float"):                            return hkNumber
  if t == "keyword" or t.endsWith("_keyword") or
     t in ["if", "else", "for", "while", "return",
            "import", "export", "proc", "func", "def",
            "let", "var", "const", "type", "pub", "fn",
            "use", "mod", "struct", "enum", "class",
            "match", "switch", "case", "break", "continue",
            "nil", "null", "true", "false", "and", "or",
            "not", "in", "is", "new", "package"]:    return hkKeyword
  if t.contains("operator") or t.contains("punct"): return hkOperator
  if t.contains("type") or t.endsWith("_type"):     return hkType
  if t.contains("function") or t.contains("method"): return hkFunction
  return hkNone

# ── highlighter state ─────────────────────────────────────────────────────────

type
  Highlighter* = ref object
    lang:       string
    gramLib:    LibHandle
    langFn:     proc(): TSLanguage {.cdecl.}
    parser:     TSParser
    tree:       TSTree
    available*: bool

var highlighterCache: Table[string, Highlighter]
var tsLoaded = false

proc getHighlighter*(ext: string): Highlighter =
  ## Returns a cached Highlighter for the given file extension, or nil.
  if not tsLoaded:
    tsLoaded = loadTsLib()
  if not tsLoaded: return nil

  let lang = extensionToLang(ext)
  if lang.len == 0: return nil

  if lang in highlighterCache:
    return highlighterCache[lang]

  let gramPath = findGrammarLib(lang)
  if gramPath.len == 0: return nil

  let glib = loadLib(gramPath)
  if glib == nil: return nil

  # grammar entry point: tree_sitter_<lang>
  let fnName = cstring("tree_sitter_" & lang.replace("-", "_"))
  let langFn = cast[proc(): TSLanguage {.cdecl.}](glib.symAddr(fnName))
  if langFn == nil:
    unloadLib(glib)
    return nil

  let parser = fnParserNew()
  if not fnParserSetLang(parser, langFn()):
    fnParserDelete(parser)
    unloadLib(glib)
    return nil

  let h = Highlighter(
    lang:      lang,
    gramLib:   glib,
    langFn:    langFn,
    parser:    parser,
    tree:      TSTree(nil.pointer),
    available: true,
  )
  highlighterCache[lang] = h
  return h

proc highlight*(h: Highlighter, source: string): seq[TokenSpan] =
  ## Parse source and return highlight spans.
  if h == nil or not h.available: return @[]

  let newTree = fnParserParseStr(h.parser, h.tree,
                                 source.cstring, source.len.uint32)
  if pointer(newTree) == nil: return @[]
  if pointer(h.tree) != nil:
    fnTreeDelete(h.tree)
  h.tree = newTree

  let root = fnTreeRootNode(h.tree)

  # Walk tree iteratively with a stack
  var stack: seq[TSNode] = @[root]
  while stack.len > 0:
    let node = stack.pop()
    if fnNodeIsNull(node): continue
    let ntype = $fnNodeType(node)
    let kind  = tsNodeKind(ntype)
    let childCount = fnNodeChildCount(node)
    if kind != hkNone and childCount == 0:
      # leaf node with a highlight
      result.add(TokenSpan(
        startByte: fnNodeStartByte(node).int,
        endByte:   fnNodeEndByte(node).int,
        kind:      kind,
      ))
    else:
      # push children in reverse for left-to-right processing
      for i in countdown(childCount.int - 1, 0):
        stack.add(fnNodeChild(node, i.uint32))
