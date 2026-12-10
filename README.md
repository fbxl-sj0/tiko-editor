# Tiko Editor

The upstream Tiko project has been superseded by [tiko-lang](https://github.com/PaulSquires/tiko-lang), which includes a code editor and built-in visual designer.

Tiko is a FreeBASIC source editor. The native application is being rebuilt
with the FreeBASIC runtime and gfxlib, using the bundled omaGUI toolkit for
its interface.

The native entry point is [src/tiko.bas](src/tiko.bas). The earlier Windows
implementation is retained in `src/tiko_windows_legacy.bas` while its editor
features are ported.

## Native editor features

- Tiko's File, Edit, Search, View, Project, Compile, Debug, and Help menus,
  with omaGUI-owned nested menus for recent files/projects/sessions, User Tools,
  Preferences, and build configurations; mouse hover and keyboard navigation
  retain the parent menu and respect disabled commands
- Open Tiko's help topics and the FreeBASIC manual in omaGUI's native RTF and
  HTML viewers; F1 looks up the word under the editor caret in the manual index
- The help window follows the saved topic-column and reading-margin layout.
  RTF topics retain font families, point sizes, colors, bold, italic, underline,
  and Unicode text; line heights and scrolling use the measured document
- The editor's left tool strip, grouped source explorer, document tabs with
  previous/next and tab-list controls, and segmented status bar
- Open and save FreeBASIC source files with a file dialog
- Open multiple source, project, and session files passed on the command line;
  when no valid startup path is supplied, restore the previous session if
  enabled
- Rename a saved source file while retaining the editor's dirty state
- Load, save, and close session files in Tiko's UTF-16 format, preserving open
  files, the active tab, both split panes' caret and scroll positions, divider
  placement, bookmarks, and serialized breakpoint/fold metadata
- Load and save project files, add source files, change a project's Main,
  Module, Normal, Resource, or Header role from the tab or status-bar context
  menu, and remove a source from its project without deleting it from disk.
  Project files preserve split orientation, pane focus, caret and scroll
  positions, and divider placement
- Open recent source files and projects, and open a source file as an unsaved
  template
- Create projects from the reference-style Project Options dialog; Cancel
  preserves the current workspace. Optionally create the bundled resource and
  manifest files without replacing existing files. Windows builds include
  resource scripts; other targets retain those files in the shared project
- Edit a project's native compiler options and set command-line arguments
  for build-and-run
- Start with twelve FreeBASIC build profiles matching Tiko's 32-bit and 64-bit
  GUI, console, shared-library, and static-library configurations, then manage
  up to sixteen total in Compile > Build Configurations; profiles can select a
  32-bit, 64-bit, or native target, override the compiler executable, assign an
  accelerator, and hide from the status-bar selector. Profile options are saved
  in native settings, with selection saved per project or per document in a
  session
- Builds for a target different from Tiko's own architecture use `_tiko32` or
  `_tiko64` output names so executable and library artifacts for both targets
  can coexist; shared and static libraries use platform-appropriate suffixes
- Non-native targets use a matching `fbc32` or `fbc64` from `toolchains` or
  `PATH`, or the compiler executable set on that profile
- Discover FreeBASIC compilers in bundled `toolchains` folders and `PATH`, or
  set a custom executable under Environment Options > Compiler Setup;
  `TIKO_FBC` overrides the saved choice
- Compiler Setup retains global compiler switches, additional include paths,
  and a selected CHM manual. Switches are quoted as compiler arguments and
  applied to normal and Quick Run builds. Shared Windows subsystem choices
  are omitted when invoking a Unix compiler; explicit Windows targets retain
  them. Empty manual paths select the bundled archive
- Configure up to sixteen User Tools with keyboard shortcuts, confirmation and
  wait options, project/source/word/executable macros, and selected,
  precompile, postcompile, or editor-startup actions
- Customize application shortcuts from File > Keyboard Shortcuts: assign a
  key chord, restore one command, disable a default, or reset all bindings.
  Overrides are stored with the native editor settings
- Restore the last project or session at startup and keep a Recent Sessions
  list across launches; the startup restore option is available from
  Environment Options
- Choose Allow multiple instances in Environment Options; when it is off,
  later launches forward their source, project, or session paths to the running
  editor through a bounded FreeBASIC runtime file queue
- Select a Tiko `.theme` palette from `settings/themes`; native themes style
  the application panels, editor selection, syntax colors (including separate
  FreeBASIC, Windows API, and extra-keyword colors), and line-number gutter.
  Environment Options can open the selected theme file in a bounded native
  editor; recognized palette entries are validated and applied when saved.
  The status-bar Themes shortcut opens directly on Themes and Fonts.
  Choose omaGUI Default, Arial 10 Regular, or Cascadia Mono for source text;
  drawing, wrapping, caret movement, and mouse hit testing share each font's
  bitmap, advance, and bearing metrics
- Toggle current-line highlighting and the editor margin, and edit Tiko's
  FreeBASIC, Windows API, and extra syntax keyword lists in the native
  Environment Options dialog; the lists are stored with native user settings
  and the shipped files provide their initial contents. Display those keywords
  in lower, upper, mixed, or original case without changing source text
- Choose Compact Menus in Environment Options to reduce the menu and side-panel
  row heights; this preference is stored with native settings
- Select English, German, French, Spanish, Norwegian, or Simplified Chinese
  from the shipped localization catalogs, or import a UTF-16 `.lang` file.
  Localization also creates and edits user catalogs against the protected
  English phrases. Edits to shipped languages save an override in the user's
  `languages` settings directory; Delete removes only that override. Explicit
  Save retains the file, while Options Cancel discards unfinished edits.
  Restart Tiko to apply the selected language
- Manage up to 256 project/open documents with dirty markers and discard prompts;
  the tab context menu can close all tabs, other tabs, or tabs on either side.
  The tab strip's previous/next controls reach hidden tabs, and its tab-list
  control selects a displayed tab or, when the list fits, any open tab. Holding
  Alt while using the split control selects top/bottom orientation
- Edit source with line numbers, FreeBASIC syntax colors, configurable Tab
  indentation (four spaces by default), and automatic indentation and matching
  block completion after Return; optionally include the loop variable in
  generated `NEXT` statements. Optional bracket and quote insertion follows
  Tiko's Character Autocompletion setting. Brace matching and repeated-word
  highlighting can be enabled in Environment Options. Syntax colors and numeric
  line labels, indentation guides, and the configurable right-edge column can
  be toggled there without disabling gutter markers
- Environment Options follows the reference page layout, with inline keyword
  editors, compiler discovery and path browsing, font size from 8 to 32 points,
  extra line spacing, dropdown choices, and a separate light dialog palette.
  About uses the original Tiko logo and credits. The shortcut editor shows
  category, description, defaults, and overrides in separate columns; build
  configurations offer a scrolling compiler-option checklist
- Popup dividers, caption and accelerator columns, and dialog corners follow
  the saved references. Bundled Noto Sans UI and heading fonts keep these
  controls consistent across platforms; About uses smooth alpha-aware logo
  scaling. Build configurations can be reordered while retaining their IDs;
  the Compiler button shows or hides the optional executable override without
  covering the checklist. User Tools can browse for a working folder
  and select accelerators from the supported A-Z, 0-9, and F1-F12 keys
- Choose an indentation width and whether Tab inserts spaces or tab characters,
  convert tabs to spaces, and set saved source line endings to CRLF or LF from
  the status bar; source encoding can be ANSI (Windows-1252), UTF-8, UTF-8 with
  BOM, or UTF-16 LE with BOM
- Zoom editor text from 50% to 300% with the View menu or Ctrl+Plus, Ctrl+Minus,
  and Ctrl+0
- Split the active source into left/right or top/bottom panes with Ctrl+\ or
  Ctrl+Shift+\; both panes share edits and undo history while keeping separate
  caret and scroll positions. Project files preserve each pane's caret, scroll
  position, focus, and divider placement
- Move the explorer to either side of the editor, hide it to reclaim the space,
  and restore the window to its startup dimensions
- Collapse and expand FreeBASIC procedure bodies with the View menu or F8,
  Ctrl+F8, Shift+F8, and Ctrl+Shift+F8; Environment Options can show a
  clickable plus/minus folding margin beside procedure headers
- Browse procedures under filename-sorted source-file headings in the Functions
  pane; each file's procedures are alphabetized and navigate to their source
- Use the Explorer, Functions, and Bookmarks panel context menus to expand or
  collapse groups and close the side panel; right-click Explorer files for
  open, close, save, rename, project-role, and remove actions. Switch the
  Functions pane between Tree and List views, browse bookmarks grouped under
  every open file, clear all bookmarks after confirmation, clear one file's
  bookmarks from its header, or remove an individual bookmark
- Edit ordered Explorer category IDs and names from View > Explorer Categories;
  custom project file type IDs are retained in project files and shown in the
  Explorer
- Toggle breakpoints with F9 and bookmarks from the editor gutter by default;
  Environment Options can make gutter clicks toggle breakpoints instead. Clear
  all breakpoints with Ctrl+Shift+F9
- Complete FreeBASIC built-in and open-source TYPE names after `AS` and `NEW`,
  and source TYPE names after `CONSTRUCTOR`, `DESTRUCTOR`, and `EXTENDS`;
  member suggestions use simple `AS` declarations and scan fields and methods,
  including inherited members, after `.` and `->`. Member type lookup checks
  preceding procedure locals and parameters before globals in open documents;
  it remains source-text based
- Show signatures for source procedures in open documents when a call's
  opening parenthesis or top-level argument comma is entered; configure this
  in Environment Options
- Undo, redo, selection, copy, cut, paste, selection case conversion, and
  Find Next/Previous with Match Case, Whole Words, selected-line scope, and
  highlights for all matches;
  Replace also supports Preserve Case. Optionally center search results and
  bookmark destinations in the editor. Enter and Shift+Enter move through
  matches in either direction; in Replace mode they replace and continue, while
  Ctrl+Alt+Enter replaces all. Ctrl+I inserts a source file at the current
  selection, and Ctrl+Enter inserts a new line below the current line
- Find In Files and Replace All across the current document, open documents,
  the current project, or a folder; folder searches accept quoted filename
  patterns and can include subfolders, with case and whole-word options
- Build and run the active source file or a project's main file with its
  module sources; Quick Run compiles the active source buffer, or the project's
  main file buffer, without saving it. Regular builds follow the configurable
  Autosave files before compiling preference, enabled by default; when disabled,
  builds use saved files. Run Executable launches the existing output. The
  Environment Options `Run in Terminal` setting opens the program in an
  interactive command window when a supported terminal is available; otherwise
  output is captured in Tiko's output pane. Compiler
  warnings and errors appear in Compiler Results, the complete
  bounded command and compiler log appear in Compiler Log. Double-clicking a
  source-linked compiler, Find In Files, or TODO result line opens its file and
  moves to the reported line, including Quick Run diagnostics from unsaved
  buffers; Search menu commands cycle through the linked compiler messages.
  Successful builds and failures play short tones through FreeBASIC's sfxlib
  `SOUND` command; Environment Options can disable the successful-build tone
- Start a GDB/MI debugging session after a `-g` build, with Continue, Break,
  Step Into, Step Over, Step Out, Stop, Run to Cursor, source navigation, and
  saved source breakpoints; paused sessions show sorted frame locals and their
  current values. Set `TIKO_GDB` to select a GDB executable. Without that
  override, Windows checks for `gdb/gdb.exe` beside the native executable and
  the legacy `bin/gdb/gdb.exe` location before trying `gdb` from `PATH`
- Open the TODO/FIXME list for open documents and the editable project or user
  Notes page
  directly from the View menu
- Navigate between same-name `.bi`, `.bas`, and `.inc` files, and to the
  project's main and resource files
- Go to a Sub/Function definition in open documents or recursively through
  literal `#include` files beside their parent, beside the project, or in
  configured compiler include paths. The search is bounded to 256 files, 32
  include levels, and 16 MiB of decoded source
- Tiko's application command shortcuts start with the legacy Windows defaults
  and can be changed from File > Keyboard Shortcuts. Text editing commands,
  including clipboard operations and undo, use the same shortcut entries

The editor buffer is limited to 2 MiB. The native loader accepts source files
up to 4 MiB before decoding and line-ending normalization. It detects BOM-less
UTF-8, Windows-1252 ANSI, UTF-8 BOM, and UTF-16 LE BOM files, then saves with
the selected encoding and detected line-ending style. Compiler builds execute
on a FreeBASIC runtime worker while Tiko remains responsive. Build preparation
and wait-enabled pre-build and post-build User Tools still run in the main
thread. Runs without `Run in Terminal` also use a FreeBASIC runtime worker;
targets where the runtime cannot create a worker use a foreground fallback.
Set `TIKO_FBC` to the compiler executable path to select a compiler; otherwise
Tiko runs `fbc` from `PATH`.

Find In Files limits folder traversal to 4,096 directories and 65,536 files per
search, and only reads files up to 4 MiB. Replace All updates open dirty buffers
in memory so their unsaved edits are preserved; clean open files and files found
on disk are saved with their detected encoding and line ending.

The native editor reads Tiko's UTF-16 language catalogs for English, German,
French, Spanish, Norwegian, and Simplified Chinese. Captions that map to a
catalog entry are translated. Native status messages also use catalog
templates for runtime values; compiler output and some file-system errors
retain their source text. Cascadia Mono is the default editor
font at 11 points; the Windows build's Consolas 11 selection is kept as the
reference. The font picker also includes a bundled `Terminal (Spleen 8x16)`
bitmap face so the legacy Windows Terminal option does not depend on host font
enumeration. Noto Sans supplies the bundled dialog and menu fonts, and Noto
Sans CJK SC supplies the bundled Unicode fallback; its missing combining marks
and symbols fall back to the Noto Sans UI pack, including a zero-advance form
when a fixed-cell face maps the same combining mark as a spacing accent. The OGF1
bitmap packs contain every renderable Unicode scalar mapped by each source
font, so runtime drawing and measurement do not depend on host fonts or SDL.
The renderer draws codepoint glyphs independently and does not do
bidirectional layout or complex-script shaping. Cascadia Mono and Noto Sans
CJK SC are distributed under the SIL Open Font License. Spleen is distributed
under the BSD 2-Clause license; notices are in
`src/omaGUI-main/LICENSES/`. Remaining font parity work includes enumeration
of arbitrary host-installed fonts. Optional update
checks run asynchronously through the system `curl` command. They are enabled
by default and can be turned off in Environment Options. Startup checks fail
quietly when `curl` is unavailable. Manual checks are available from the Help
menu; opening the release page delegates to the system browser command
(`start`, `xdg-open`, or `open`).
Multiple-instance handoff opens forwarded paths in the running editor, but the
Win32 backend also restores and raises the primary window. Other gfxlib targets
open the paths without a platform-specific activation request. Native Run
captures standard output and error in Tiko's output pane when it runs
synchronously. F5 follows the active build profile on every target: console
programs open a system terminal, and GUI programs run without one. F5's
console launch does not depend on the optional Run via Terminal preference.
The native theme picker,
bounded theme-file editor, compiler include paths, build profiles, and
successful-build sound preference are implemented. Native themes apply
per-style foregrounds and backgrounds, bold, italic, and underline, caret and marker
colors, plus menu, panel, tab, status, popup, find-bar, find-input, and output
pane colors, including find cue banners. Button bevel highlights and shadows
are derived from the selected theme face so dark themes retain raised buttons.
Italic syntax and line-number
styles use a small bitmap shear that preserves character advance. Fold markers
and the editor, Explorer, and output scrollbars use their legacy theme colors.
Find-bar icon hover and selected colors are rendered by the native flat
toggle buttons. Compile success and failure markers in the status bar use
the selected theme's compile icon colors.
Type and member completion reads bounded include graphs for every open source
document, including unsaved buffers. Member completion follows chains through
TYPE fields and aliases, inherited fields and methods, and explicit return types
from function calls when declarations agree. Standalone function and TYPE method
overloads are filtered by accepted argument counts and ranked using FreeBASIC's
built-in numeric and string conversion scores when argument types are known from
literals, casts, common built-in return types, simple `AS`-typed identifiers,
and nested function or TYPE method calls with unambiguous return types.
Scalar TYPE aliases resolve before overload scoring when their declarations
are in the bounded source graph. Unknown expressions, pointer and array
parameters or aliases, and implicit conversions involving unrelated
user-defined TYPEs remain unresolved.
String literals use the active document's BOM setting to distinguish
FreeBASIC's ZSTRING and WSTRING literal types.
The native debugger supports GDB/MI execution control, source breakpoints, and
paused-frame local variables.
Native builds invoke the compiler on every request; project builds compile all
listed modules with the selected main source, so “Rebuild All” follows the same
full-build path. Native settings, including workspace restore, editor and
For/Next completion, compile autosave, build profiles, shortcuts, and recent
file, project, and session lists, are stored under the user's configuration
directory. Environment Options stores semicolon-separated global compiler
include paths and adds each path as an `-i` argument to every build. User Tool
commands are run through FreeBASIC's runtime shell interface; unchecked Wait
launches them in the background.

## Build

Install FreeBASIC 1.10.1 or newer with gfxlib support, then run the script
for your platform from the repository root:

```sh
chmod +x _compile.sh
./_compile.sh
./bin/tiko
```

On Windows, run `_compile.bat`. Both scripts build `src/tiko.bas` and include
the bundled `src/omaGUI-main` toolkit.

The Unix build uses gfxlib3 on x86_64 and AArch64 targets. Other architectures
use gfxlib2. Cross-builds can set `TIKO_TARGET_ARCH`; the script otherwise
uses `FBC_ARCH` or the native architecture reported by `uname`.

FreeBASIC 1.10.x builds use fixed-size windows, do not poll native touch
contacts, and use `BEEP` for compile feedback. FreeBASIC 1.20 or newer enables
the resizable-window flag, native touch polling, and frequency-based compile
tones.

The FreeBASIC manual remains in its original CHM file at
`settings/help/freebasic_manual.chm`. Tiko reads the table of contents,
keyword index, topic HTML, stylesheets, and images from that file on demand.
It retains the archive directory and reset table, plus one decompressed LZX
interval, rather than shipping an extracted copy of the manual. The native
reader uses FreeBASIC code and does not require an operating-system CHM service
or an external archive library.

omaGUI owns platform-specific behavior such as clipboard access. Its Win32
and xclip implementations remain gated by the target OS, with an in-process
fallback where a system clipboard is unavailable.

## Visual and interaction checks

The saved references remain under `screenshots/tiko_shots`. Native comparison
captures and their overview are under `screenshots/native`. Full-size pairs
covering the 21 original screens and popups, plus the dark and light main editor,
are in `screenshots/native/comparisons`.

The application dialog test requires a private settings directory. From the
repository root, compile it and supply an existing temporary directory:

```sh
fbc -g -exx -i src/omaGUI-main tests/tiko_dialog_smoke.bas -x /tmp/tiko-dialog-smoke
mkdir -p /tmp/tiko-test-settings /tmp/tiko-test-images
TIKO_TEST_CONFIG=/tmp/tiko-test-settings /tmp/tiko-dialog-smoke /tmp/tiko-test-images
```

It exercises the real dialogs and saves BMP screenshots when the final argument
is supplied, with `.rect` files containing the actual widget bounds. Regenerate
the PNG captures, full-size reference pairs, and overview with Pillow installed:

```sh
python3 tools/compare_tiko_screenshots.py --captures /tmp/tiko-test-images
```

The main editor capture uses a separate copy of the actual legacy sources and
project metadata. Prepare and capture it before regenerating the comparisons:

```sh
python3 tools/prepare_tiko_visual_project.py /tmp/tiko-visual-project
fbc -g -exx -i src/omaGUI-main tests/tiko_main_visual.bas -x /tmp/tiko-main-visual
TIKO_TEST_CONFIG=/tmp/tiko-test-settings /tmp/tiko-main-visual /tmp/tiko-visual-project/tiko.tiko /tmp/tiko-test-images
python3 tools/compare_tiko_screenshots.py --captures /tmp/tiko-test-images
```

`tests/tiko_localization_smoke.bas` uses the same private settings convention
to check new catalogs, Unicode phrases, selection, imports, user overrides,
English protection, cancellation, and nested deletion confirmation.

Set `OMAGUI_TEST_LOG` to a log-file path to retain individual assertions while
the graphics screen owns standard output. The toolkit's
`src/omaGUI-main/tests/nested_menu_smoke.bas` verifies
submenu ownership, mouse and keyboard navigation, viewport placement,
callback cleanup, and focus restoration. These tests use gfxlib's null driver
for a complete software framebuffer without a display. The checked-in BMP copy
of the logo preserves alpha on FreeBASIC 1.10,
whose `BLOAD` does not decode PNG; `tools/generate_tiko_logo.py` regenerates it
from the original PNG without changing its pixels.

## License

Tiko Editor is licensed under the GNU GPLv3 or later. See [LICENSE](LICENSE).

Copyright (C) 2016-2026 Paul Squires, PlanetSquires Software.

<!-- end of README.md -->
