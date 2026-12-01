/'
    Project: omaGUI qualification
    File: textbox_repeat_smoke.bas
    Purpose: Verify native repeat delivery to deletion and caret navigation.
    Responsibilities: Held latches, release, selection, callback cancellation,
        input masks, remapping, and read-only editor boundaries.
    This file does not inject operating-system input or connect to a server.
    The main thread owns all GUI state and deterministic input records.
'/
#lang "fb"
#define OMAGUI_IMPLEMENTATION
#define OMAGUI_PORTABLE_ONLY
#include once "omaGUI.bi"

Dim Shared As Integer checks, failures, backspaceCallbacks
Dim Shared As String diagnostics

Private Sub require(ByVal condition As Integer, ByRef description As Const String)
    checks += 1
    If condition Then Exit Sub
    failures += 1
    diagnostics &= "FAIL: " & description & Chr(10)
End Sub

Private Sub repeatKey(ByVal scanCode As Integer)
    require input_MockKeyEvent(INPUT_KEY_EVENT_REPEAT, scanCode), "queue repeat"
    gui_UpdateAll
End Sub

Private Sub releaseKey(ByVal scanCode As Integer)
    input_MockKey scanCode, 0
    gui_UpdateAll
End Sub

Private Sub cancelBackspace(ByVal target As Widget Ptr, ByRef characterCode As Integer)
    If characterCode <> 8 Then Exit Sub
    backspaceCallbacks += 1
    characterCode = 0
End Sub

Private Sub cancelKey(ByVal target As Widget Ptr, ByRef scanCode As Integer, ByRef modifiers As Integer)
    scanCode = 0
End Sub

backend_Init 400, 240, BACKEND_HEADLESS_DRAWABLE
gui_Init
input_ResetForTest
Dim As Widget Ptr editor = textbox_Create("repeat_editor", "abcdef", 10, 10, 300, 180, -1, 0)
require editor <> 0, "allocate editor"
gui_AddWidget editor
gui_SynchronizeLayout
gui_SetFocus editor
textbox_SetCursorPosition editor, 6

input_MockKey KEY_BACKSPACE, -1
gui_UpdateAll
require textbox_GetText(editor) = "abcde", "initial Backspace"
gui_UpdateAll
require textbox_GetText(editor) = "abcde", "held state alone does not repeat every frame"
repeatKey KEY_BACKSPACE
require textbox_GetText(editor) = "abcd", "held Backspace repeats"
repeatKey KEY_BACKSPACE
require textbox_GetText(editor) = "abc", "successive Backspace repeats"
releaseKey KEY_BACKSPACE
gui_UpdateAll
require textbox_GetText(editor) = "abc", "release stops deletion"

textbox_SetCursorPosition editor, 0
input_MockKey KEY_DELETE, -1
gui_UpdateAll
repeatKey KEY_DELETE
require textbox_GetText(editor) = "c", "held Delete repeats"
releaseKey KEY_DELETE

textbox_SetText editor, "abcdef", -1
textbox_SetCursorPosition editor, 6
input_MockKey KEY_LEFT, -1
gui_UpdateAll
repeatKey KEY_LEFT
require textbox_GetCursorPosition(editor) = 4, "Left repeats"
releaseKey KEY_LEFT
input_MockKey KEY_RIGHT, -1
gui_UpdateAll
repeatKey KEY_RIGHT
require textbox_GetCursorPosition(editor) = 6, "Right repeats"
releaseKey KEY_RIGHT

input_MockKey FB.SC_LSHIFT, -1
input_MockKey KEY_LEFT, -1
gui_UpdateAll
repeatKey KEY_LEFT
Dim As TextBoxData Ptr editorData = editor->data
require Abs(editorData->sel_end - editorData->sel_start) = 2, "Shift+Left extends selection on repeat"
releaseKey KEY_LEFT
releaseKey FB.SC_LSHIFT

' Each line has three bytes including its newline. Keep the desired column
' away from line boundaries to check both directions without wrapping.
textbox_SetText editor, "ab" & Chr(10) & "cd" & Chr(10) & "ef", -1
textbox_SetCursorPosition editor, 8
input_MockKey KEY_UP, -1
gui_UpdateAll
repeatKey KEY_UP
require textbox_GetCursorPosition(editor) = 2, "Up repeats across logical lines"
releaseKey KEY_UP
input_MockKey KEY_DOWN, -1
gui_UpdateAll
repeatKey KEY_DOWN
require textbox_GetCursorPosition(editor) = 8, "Down repeats across logical lines"
releaseKey KEY_DOWN

input_MockKey KEY_HOME, -1
gui_UpdateAll
textbox_SetCursorPosition editor, 8
repeatKey KEY_HOME
require textbox_GetCursorPosition(editor) = 6, "Home repeats"
releaseKey KEY_HOME
input_MockKey KEY_END, -1
gui_UpdateAll
textbox_SetCursorPosition editor, 6
repeatKey KEY_END
require textbox_GetCursorPosition(editor) = 8, "End repeats"
releaseKey KEY_END

' Native repeat and release may both arrive while a slow frame is drawing.
require input_MockKeyEvent(INPUT_KEY_EVENT_REPEAT, KEY_LEFT), "queue final repeat"
require input_MockKeyEvent(INPUT_KEY_EVENT_RELEASE, KEY_LEFT), "queue final release"
gui_UpdateAll
require textbox_GetCursorPosition(editor) = 7, "repeat survives release in same frame"
gui_UpdateAll
require textbox_GetCursorPosition(editor) = 7, "repeat is consumed for one frame"

textbox_SetText editor, "abc", -1
textbox_SetCursorPosition editor, 3
editorData->key_press_handler = @cancelBackspace
input_MockKey KEY_BACKSPACE, -1
gui_UpdateAll
repeatKey KEY_BACKSPACE
require backspaceCallbacks = 2 AndAlso textbox_GetText(editor) = "abc", "KeyPress cancels initial and repeated Backspace"
releaseKey KEY_BACKSPACE
editorData->key_press_handler = 0
editorData->key_down_handler = @cancelKey
repeatKey KEY_LEFT
require textbox_GetCursorPosition(editor) = 3, "KeyDown can cancel a repeat"
editorData->key_down_handler = 0

textbox_SetReadOnly editor, -1
repeatKey KEY_BACKSPACE
require textbox_GetText(editor) = "abc", "repeat respects read-only editing"
textbox_SetReadOnly editor, 0

input_MockKey KEY_RETURN, -1
gui_UpdateAll
Dim As String afterReturn = textbox_GetText(editor)
repeatKey KEY_RETURN
require textbox_GetText(editor) = afterReturn, "Return remains latched while held"
releaseKey KEY_RETURN

' The accessor shares dispatch masks and callback key mappings with press edges.
repeatKey KEY_LEFT
require input_KeyRepeatEvent(KEY_LEFT), "repeat accessor sees native kind"
require input_KeyPressEvent(KEY_LEFT) = 0, "repeat remains separate from press"
input_SetDispatchMask -1, 0
require input_KeyRepeatEvent(KEY_LEFT) = 0, "masked repeat is unavailable"
input_SetDispatchMask -1, -1
require input_SetKeyEventMapping(KEY_LEFT, KEY_RIGHT), "map repeat"
require input_KeyRepeatEvent(KEY_LEFT) = 0 AndAlso input_KeyRepeatEvent(KEY_RIGHT), "repeat follows remapping"
require input_SetKeyEventMapping(KEY_LEFT, 0), "cancel repeat"
require input_KeyRepeatEvent(KEY_RIGHT) = 0, "cancelled repeat is unavailable"
require input_KeyRepeatEvent(-1) = 0 AndAlso input_KeyRepeatEvent(256) = 0, "repeat accessor bounds"

gui_ResetForTest
backend_Exit
Print diagnostics;
Print "TEXTBOX_REPEAT_CHECKS;"; checks; ";"; failures
If failures <> 0 Then End 1
Print "TEXTBOX_REPEAT_PASS"
End 0
' end of textbox_repeat_smoke.bas
