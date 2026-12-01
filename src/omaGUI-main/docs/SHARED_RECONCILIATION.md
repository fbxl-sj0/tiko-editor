<!--
    Project: omaGUI
    File: SHARED_RECONCILIATION.md
    Purpose: Record the shared source contract and consumer contributions.
    Responsibilities: Explain compatibility choices and guarded host extensions.
    This file does not qualify platform packages or replace historical snapshots.
-->

# Shared consumer reconciliation, November 25, 2026

All active consumers use the same maintained source, tests, helper documents
and redistributable runtime font packs.
`OMAGUI_SHARED.sha256` identifies those shared files. `OMAGUI_SOURCE.sha256`
continues to describe FreeBASIC source and tests. `SNAPSHOT.sha256` retains each
consumer's existing release subset and font exclusions; `TREE.sha256` describes
that consumer's actual local files. Historical snapshots are preserved.

The combined library retains the earlier Optical/NewJRPG editor caches, row
repair, syntax checkpoints and control events; Tiko/OpenMidiSesh registry and
input-region work; FS4 display-state/OpenGL contracts; and Templari repeat,
clipboard, measured keyboard-layout and browser text handling.

The newer contributions are reconciled as follows:

- fbCAD: graphics batches and SDK fallback guards, eight-column tables,
  keyboard/cell events, extended bundled font selection, and consumed button
  activation polling. `gui_ButtonPressed` consumes a completed activation;
  a hidden/disabled owner clears a pending activation rather than replaying it
  when the form reopens. Applications must poll each activation once.
- Templari: browser repeat normalization, Unicode text-style rendering and
  retained IME reservation/rotation tests. Layout height may exclude an IME
  while drawing and pointer transforms keep the complete logical canvas.
- TurboTrek: Windows gfxlib3 startup/resize reconciliation, bounded fractional
  glyph coverage, reduced-scale strokes, producer frame pacing, host viewport
  and software-keyboard hooks, and optional static-name lookup caching.
- EWB: guarded native Android bridge, usable viewport/inset mapping, opt-in
  touch file dialogs, menu hover ownership, DOS filesystem compatibility,
  HTML em-space decoding and a portable controller-API capability guard.
- FS4 and EWB: signed 32-bit BMP dimension handling. Reject the unrepresentable
  minimum height before conversion or absolute-value arithmetic.

## Compatibility boundaries

`OMAGUI_ANDROID_NATIVE_BRIDGE` remains opt-in. The C bridge is shipped beside
the shared backend but is only linked by a host selecting that profile.
`backend_SetSoftKeyboardRequestHandler` overrides the ordinary host request;
otherwise the Android bridge or existing ScreenControl path handles it.
`backend_SetResponsiveMinimumSize` is an explicit authored-layout opt-in.

`OMAGUI_STATIC_WIDGET_NAMES` enables the bounded registry lookup cache. Such
hosts must keep registered names immutable. Ordinary callers retain mutable
names. Both paths return the first registered case-insensitive match, invalidate
cached hits and misses when the registry changes, and never change priority
merely because a later widget has the exact requested spelling.

Graphics fast paths only accept the coordinate space they implement. Native
pixel packets fall back for inset canvases, while reduced glyph coverage shifts
its output origin by the same insets as strokes and pointer mapping. The native
controller capability check refers to `GetXPad`, not a nonexistent namespaced
builtin; semantic mock-controller actions remain available independently.

All widget, renderer and cache operations remain on the GUI thread. Applications
must rebuild after changes to public widget records. A successful source build
or deterministic framebuffer test does not establish device/GPU/browser timing.
The synchronization report records the actual checks performed and their limits.

<!-- end of SHARED_RECONCILIATION.md -->
