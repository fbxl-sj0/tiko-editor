/'
    Project: omaGUI tests
    File: clipboard_portable_smoke.bas
    Purpose: Verify portable clipboard behavior with host access explicitly disabled.
    Responsibilities: Check synchronous reads, byte bounds and local fallback.
    This file does not open a window or touch the host clipboard.
'/
#lang "fb"
#define OMAGUI_ENABLE_HOST_CLIPBOARD
#define OMAGUI_PORTABLE_ONLY
#define OMAGUI_DISABLE_HOST_CLIPBOARD
#include once "src/backend/clipboard.bas"

clipboard_Initialize
clipboard_SetText "local" & Chr(10) & "clipboard"
If clipboard_RequestText() <> CLIPBOARD_READ_READY Then End 1
If clipboard_PollText() <> CLIPBOARD_READ_READY Then End 2
If clipboard_GetText() <> "local" & Chr(10) & "clipboard" Then End 3
clipboard_CancelRead
If clipboard_GetText() <> "local" & Chr(10) & "clipboard" Then End 4
clipboard_SetText String(CLIPBOARD_MAX_TEXT_BYTES + 1, "x")
If Len(clipboard_GetText()) <> CLIPBOARD_MAX_TEXT_BYTES Then End 5
clipboard_ClearLocal
If clipboard_GetText() <> "" Then End 6
Print "PORTABLE_CLIPBOARD_PASS checks=6"
End 0
' end of clipboard_portable_smoke.bas
