/-
Released under Apache 2.0 license as described in the file LICENSE.
Authors: Eric Vergo (Two-Circle Solutions), Claude (Anthropic)
-/

/-!
# Drawn file icons: the set and the mapping

The own file-type icons of IDEiL, which PILean draws at build time. `IdeilArt.FileIcons` draws
each one. `ideil-art icons` writes them into the bundle as bitmaps, which the GUI stores in its
mask store. This module is the part that the UI needs:

* which icons exist (`FileIcon`), and the name under which each is stored;
* the mapping from a file or folder name to its icon, as data (`byName`, `byExtension`,
  `folderByName`), with one function that reads it (`ofName`).

A name that the tables do not know has no drawn icon. The explorer, tabs and pickers then keep the
Codicon glyph (`Ideil.UI.PxIcons.ofName`).

Names match with ASCII case ignored (macOS file systems ignore case). An exact name comes first
(`lakefile.lean`, `LICENSE`), then the extension after the last dot. A `.lean` file in a folder
named `blueprint` is a Verso document.
-/

namespace Ideil.UI

/-- One drawn icon. -/
inductive FileIcon where
  /-- A Lean source file. -/
  | lean
  /-- A Verso document (a `.lean` file of a blueprint). -/
  | verso
  /-- The build file of Lake (`lakefile.lean`, `lakefile.toml`). -/
  | lakefile
  /-- The manifest of Lake for packages set to one revision (`lake-manifest.json`). -/
  | manifest
  /-- The file that sets the toolchain (`lean-toolchain`). -/
  | toolchain
  /-- Markdown. -/
  | markdown
  /-- TeX and LaTeX sources. -/
  | tex
  /-- BibTeX databases and styles. -/
  | bibtex
  /-- JSON. -/
  | json
  /-- TOML. -/
  | toml
  /-- YAML. -/
  | yaml
  /-- Raster and vector images. -/
  | image
  /-- Plain text and logs. -/
  | text
  /-- Shell scripts. -/
  | shell
  /-- Python. -/
  | python
  /-- C sources. -/
  | c
  /-- C and C++ headers. -/
  | header
  /-- Objective-C sources. -/
  | objc
  /-- HTML. -/
  | html
  /-- CSS. -/
  | css
  /-- JavaScript and TypeScript. -/
  | js
  /-- PDF documents. -/
  | pdf
  /-- Archives (zip, tar, compressed files). -/
  | archive
  /-- The own files of Git (`.gitignore`, `.gitattributes`, `.gitmodules`). -/
  | git
  /-- License and notice files. -/
  | license
  /-- A folder, closed. -/
  | folder
  /-- A folder, open. -/
  | folderOpen
  /-- The build folder `.lake` of Lake, closed. -/
  | folderLake
  /-- `.lake`, open. -/
  | folderLakeOpen
  /-- The folder `.git` of Git, closed. -/
  | folderGit
  /-- `.git`, open. -/
  | folderGitOpen
  /-- A blueprint folder, closed. -/
  | folderBlueprint
  /-- A blueprint folder, open. -/
  | folderBlueprintOpen
  /-- A tests folder, closed. -/
  | folderTests
  /-- A tests folder, open. -/
  | folderTestsOpen
deriving Repr, BEq, Inhabited, Hashable

namespace FileIcon

/-- Each icon, in the order of the contact sheet of the set. -/
def all : Array FileIcon :=
  #[.lean, .verso, .lakefile, .manifest, .toolchain, .markdown, .tex, .bibtex, .json, .toml,
    .yaml, .image, .text, .shell, .python, .c, .header, .objc, .html, .css, .js, .pdf, .archive,
    .git, .license, .folder, .folderOpen, .folderLake, .folderLakeOpen, .folderGit,
    .folderGitOpen, .folderBlueprint, .folderBlueprintOpen, .folderTests, .folderTestsOpen]

/-- The name of the icon: the stem of its keys in the mask store and of its files. -/
def name : FileIcon → String
  | .lean => "lean" | .verso => "verso" | .lakefile => "lakefile" | .manifest => "manifest"
  | .toolchain => "toolchain" | .markdown => "markdown" | .tex => "tex" | .bibtex => "bibtex"
  | .json => "json" | .toml => "toml" | .yaml => "yaml" | .image => "image" | .text => "text"
  | .shell => "shell" | .python => "python" | .c => "c" | .header => "header" | .objc => "objc"
  | .html => "html" | .css => "css" | .js => "js" | .pdf => "pdf" | .archive => "archive"
  | .git => "git" | .license => "license" | .folder => "folder" | .folderOpen => "folder-open"
  | .folderLake => "folder-lake" | .folderLakeOpen => "folder-lake-open"
  | .folderGit => "folder-git" | .folderGitOpen => "folder-git-open"
  | .folderBlueprint => "folder-blueprint" | .folderBlueprintOpen => "folder-blueprint-open"
  | .folderTests => "folder-tests" | .folderTestsOpen => "folder-tests-open"

/-- The position of the icon in `all`. -/
def index (i : FileIcon) : Nat := (all.idxOf? i).getD 0

/-- The open form of a folder icon (a file icon is its own open form). -/
def opened : FileIcon → FileIcon
  | .folder => .folderOpen | .folderLake => .folderLakeOpen | .folderGit => .folderGitOpen
  | .folderBlueprint => .folderBlueprintOpen | .folderTests => .folderTestsOpen
  | i => i

/-- The point size for which the icons are drawn. Each file icon in the chrome is 16 points
square. -/
def pt : Nat := 16

/-- The backing scales, in percent, at which the icons are drawn (one and two device pixels for
each point). At all other scales, the chrome keeps the Codicon glyphs. -/
def scales : Array Nat := #[100, 200]

/-- The key of icon `i` drawn for a light (`light`) or dark theme at backing scale `dpi` percent:
`fi.<name>.<l|d>.<pixels>`, for example `fi.lean.d.32`. The GUI stores the bitmap under it, and a
`ChromeOp.bitmap` draws it. -/
def key (i : FileIcon) (light : Bool) (dpi : Nat) : String :=
  s!"fi.{i.name}.{if light then "l" else "d"}.{pt * dpi / 100}"

/-- Each key, `keys[(index * 2 + light) * scales.size + s]`, made one time. Thus a frame finds a
key in the table instead of building it. -/
def keys : Array String := Id.run do
  let mut out := #[]
  for i in all do
    for light in [false, true] do
      for d in scales do
        out := out.push (key i light d)
  return out

/-- `key i light dpi` from the table `keys`. It is `none` for a backing scale at which the icons
are not drawn. -/
def key? (i : FileIcon) (light : Bool) (dpi : Nat) : Option String := do
  let s ← scales.idxOf? dpi
  keys[(i.index * 2 + (if light then 1 else 0)) * scales.size + s]?

/-! ### The mapping -/

/-- The exact file names (lower case) and their icons. -/
def byName : Array (String × FileIcon) :=
  #[("lakefile.lean", .lakefile), ("lakefile.toml", .lakefile),
    ("lake-manifest.json", .manifest), ("lean-toolchain", .toolchain),
    (".gitignore", .git), (".gitattributes", .git), (".gitmodules", .git), (".gitkeep", .git),
    ("license", .license), ("license.md", .license), ("license.txt", .license),
    ("licence", .license), ("licence.md", .license), ("licence.txt", .license),
    ("copying", .license), ("copying.txt", .license), ("notice", .license),
    ("notice.md", .license), ("notice.txt", .license), ("unlicense", .license)]

/-- The extensions (lower case, without the dot) and their icons. -/
def byExtension : Array (String × FileIcon) :=
  #[("lean", .lean), ("md", .markdown), ("markdown", .markdown),
    ("tex", .tex), ("sty", .tex), ("cls", .tex), ("ltx", .tex), ("bib", .bibtex),
    ("bst", .bibtex), ("json", .json), ("jsonc", .json), ("toml", .toml), ("yaml", .yaml),
    ("yml", .yaml), ("png", .image), ("jpg", .image), ("jpeg", .image), ("gif", .image),
    ("svg", .image), ("webp", .image), ("bmp", .image), ("ico", .image), ("tif", .image),
    ("tiff", .image), ("icns", .image), ("txt", .text), ("log", .text), ("text", .text),
    ("sh", .shell), ("bash", .shell), ("zsh", .shell), ("py", .python), ("c", .c),
    ("h", .header), ("hpp", .header), ("m", .objc), ("mm", .objc), ("html", .html),
    ("htm", .html), ("css", .css), ("js", .js), ("mjs", .js), ("cjs", .js), ("ts", .js),
    ("pdf", .pdf), ("zip", .archive), ("tar", .archive), ("gz", .archive), ("tgz", .archive),
    ("bz2", .archive), ("xz", .archive), ("7z", .archive)]

/-- The folder names (lower case) and their closed icons. Each other folder is `folder`. -/
def folderByName : Array (String × FileIcon) :=
  #[(".lake", .folderLake), (".git", .folderGit), ("blueprint", .folderBlueprint),
    ("test", .folderTests), ("tests", .folderTests), ("__tests__", .folderTests)]

/-- `s` with ASCII letters in lower case. -/
def lower (s : String) : String := s.map Char.toLower

/-- The extension of a file name in lower case. It is the text after the last dot, when the dot is
not the first or the last character. It is `""` when there is none, as for `.gitignore` and
`Makefile`. -/
def extension (name : String) : String :=
  match (name.splitOn ".").reverse with
  | e :: _ :: rest => if (rest.isEmpty && name.startsWith ".") || e.isEmpty then "" else lower e
  | _ => ""

/-- The value of `k` in the table `t`. -/
def lookup (t : Array (String × FileIcon)) (k : String) : Option FileIcon :=
  (t.find? (·.1 == k)).map (·.2)

/-- The drawn icon of a file or folder named `name` (its last path component):

* a folder has its icon by its name, closed or `open_`;
* a file has its icon by its exact name, then by its extension;
* `none` when the tables do not know the file.

`inBlueprint` means that the file is in a folder named `blueprint`, which makes a `.lean` file a
Verso document. -/
def ofName (name : String) (isDir : Bool := false) (open_ : Bool := false)
    (inBlueprint : Bool := false) : Option FileIcon :=
  let n := lower name
  if isDir then
    let i := (lookup folderByName n).getD .folder
    some (if open_ then i.opened else i)
  else
    match lookup byName n with
    | some i => some i
    | none =>
      match lookup byExtension (extension name) with
      | some .lean => some (if inBlueprint then .verso else .lean)
      | r => r

/-- True if a path (`/`-separated) has a folder named `blueprint` (any case) above its last
component. -/
def underBlueprint (path : String) : Bool :=
  ((path.splitOn "/").dropLast).any (lower · == "blueprint")

/-- The drawn icon of the file at `path`. It is `ofName` on its last component, with the
information if it is in a blueprint folder. -/
def ofPath (path : String) : Option FileIcon :=
  let name := ((path.splitOn "/").getLast?).getD path
  ofName name (inBlueprint := underBlueprint path)

end FileIcon

end Ideil.UI
