<!--
    Project: fbCAD
    File: FBCAD_COMPAT.md
    Purpose: Record the consumer changes kept with the updated omaGUI source.
    Responsibilities: Describe compatibility APIs, input behavior, and checks.
    This file intentionally does NOT describe unrelated fbCAD architecture.
-->

# fbCAD compatibility layer

The fbCAD additions were carried in a separate omaGUI source tree. They are
now reconciled with the other active C: and E: copies.
`TREE.sha256`, `OMAGUI_SOURCE.sha256`, and `SNAPSHOT.sha256` describe the
current synchronized source. The project-root `FBCAD_OMAGUI_OVERLAY.sha256`
also verifies fbCAD's consumer files. See `docs/SYNCHRONIZATION.md` for the
combined contracts and qualification scope.

## Backend APIs

fbCAD retains the backend APIs used by its renderer and editor:

- `backend_CaptureImage` validates the requested rectangle, image dimensions,
  and display depth before copying the current work page. gfxlib3 GET orders
  pending draws and performs its own readback; capture does not require a GL
  interop callback, which is unavailable on null and Vulkan backends.
- `backend_DestroyImage` releases caller-owned gfxlib images.
- `backend_GetDesktopSize` and `backend_SetFrameLimit` provide the startup
  sizing and frame pacing used by the editor.
- `backend_GetFontGlyph` exposes backend-owned glyph pixels and the same
  advance and bearing measurements used by omaGUI text layout.
- Additional font-pack slots keep fbCAD's loaded Liberation faces separate
  from the built-in terminal font.

## Input and command handling

The GUI input hook routes native keyboard input after focus and pointer
resolution, then leaves event delivery with the widget manager. The
`input_SetTextBoundaryKey` API preserves later native events when a prompt
accepts a space.

The FreeBASIC layer assembles key text from the ordered native event stream
when `OMAGUI_ORDERED_TEXT_INPUT` is enabled. It stops at Enter, Escape,
navigation keys, and configured command boundaries. Native event collection
is capped at twice the retained key-event capacity per frame.

fbCAD enables ordered text in `editor/cad_app.bas`. Its command textbox lets
omaGUI finish inserting text before the navigation callback submits Enter.
Idle command lines retain inline options such as `NEW BLANK`; prompt values
continue to accept Space as a token boundary.

## Verification

The November 17, 2026 fbCAD Git reconciliation retains the local shared-toolkit
consolidation and adds the newer fbCAD table-cell release events and graphics
packets. ListBox keeps its keyboard callbacks and separate keyboard activation
counter alongside the cell event counter. The November 17 follow-up also aligns
these additions with Templari-Client/omaGUI-main, retains its Latin-1 regeneration inputs and
historical platform notes, and guards native glyph packets for older SDKs.
Other application copies have not been updated by this follow-up.

The editor builds with `make editor`. `make check-editor-gui` exercises command
entry, text editing, file dialogs, document actions, and shutdown under Xvfb.

<!-- end of FBCAD_COMPAT.md -->
