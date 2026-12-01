/'
    Project: omaGUI qualification
    File: native_textbox_press_repeat_smoke.bas
    Purpose: Check editor repeat when a backend labels every keydown PRESS.
    Responsibilities: Feed the real graphics queue and verify native input
        classification, textbox movement, deletion and release handling.
    This file does not synthesize desktop input or test hardware repeat timing.
    The GUI thread owns the fixture; gfxlib owns copied event records.
'/
#lang "fb"
#define OMAGUI_IMPLEMENTATION
#define OMAGUI_PORTABLE_ONLY
#include once "omaGUI.bi"

Extern "C"
    Declare Sub postNativeEvent Alias "fb_hPostEvent"(ByVal record As FB.Event Ptr)
End Extern

Dim Shared As Integer checks, failures
Dim Shared As String diagnostics

Private Sub require(ByVal condition As Integer, ByRef description As Const String)
    checks += 1
    If condition Then Exit Sub
    failures += 1
    diagnostics &= "FAIL: " & description & Chr(10)
End Sub

Private Sub nativeKey(ByVal kind As Long, ByVal scanCode As Long)
    Dim As FB.Event record
    record.type = kind
    record.scancode = scanCode
    postNativeEvent @record
    gui_UpdateAll
End Sub

backend_Init 400, 240, BACKEND_DISPLAY_ENABLED
gui_Init
Dim As Widget Ptr editor = textbox_Create("press_repeat", "", 10, 10, 300, 100, -1, 0)
require editor <> 0, "allocate editor"
If editor = 0 Then backend_Exit: End 1
gui_AddWidget editor
gui_SynchronizeLayout
gui_SetFocus editor
gui_UpdateAll

Dim keys(0 To 7) As Long = { KEY_BACKSPACE, KEY_DELETE, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_HOME, KEY_END }
Dim starts(0 To 7) As Integer = { 8, 0, 8, 0, 8, 2, 8, 6 }
Dim expected(0 To 7) As Integer = { 6, 0, 6, 2, 2, 8, 6, 8 }
For keyIndex As Integer = 0 To 7
    textbox_SetText editor, "ab" & Chr(10) & "cd" & Chr(10) & "ef", -1
    textbox_SetCursorPosition editor, starts(keyIndex)
    nativeKey FB.EVENT_KEY_PRESS, keys(keyIndex)
    require input_KeyPressEvent(keys(keyIndex)), "first keydown is a press"
    require input_KeyRepeatEvent(keys(keyIndex)) = 0, "first keydown is not a repeat"
    ' Home and End are idempotent. Move the caret so a second action is visible.
    If keyIndex >= 6 Then textbox_SetCursorPosition editor, starts(keyIndex)
    nativeKey FB.EVENT_KEY_PRESS, keys(keyIndex)
    require input_KeyRepeatEvent(keys(keyIndex)), "held keydown is a repeat"
    require input_KeyPressEvent(keys(keyIndex)) = 0, "held keydown is not a new press"
    require textbox_GetCursorPosition(editor) = expected(keyIndex), "repeat moves caret"
    If keyIndex = 0 Then require textbox_GetText(editor) = "ab" & Chr(10) & "cd" & Chr(10), "Backspace repeats deletion"
    If keyIndex = 1 Then require textbox_GetText(editor) = Chr(10) & "cd" & Chr(10) & "ef", "Delete repeats deletion"
    nativeKey FB.EVENT_KEY_RELEASE, keys(keyIndex)
    require input_KeyPressed(keys(keyIndex)) = 0, "release clears held state"
    nativeKey FB.EVENT_KEY_PRESS, keys(keyIndex)
    require input_KeyPressEvent(keys(keyIndex)), "keydown after release is a new press"
    nativeKey FB.EVENT_KEY_RELEASE, keys(keyIndex)
Next keyIndex

gui_ResetForTest
backend_Exit
Print diagnostics;
Print "NATIVE_PRESS_REPEAT_CHECKS;"; checks; ";"; failures
If failures <> 0 Then End 1
Print "NATIVE_PRESS_REPEAT_PASS"
End 0
' end of native_textbox_press_repeat_smoke.bas
