/'
    Project: omaGUI qualification
    File: textbox_readonly_focus_smoke.bas
    Purpose: Check deferred focus when a read-only field is clicked.
    Responsibilities: Exercise completed and cancelled pointer captures.
    This file does not show a window or open a system keyboard.
'/
#lang "fb"
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Private Sub require(ByVal condition As Integer, ByRef message As Const String)
    If condition <> 0 Then Exit Sub
    Screen 0
    Print "READONLY_FOCUS_FAIL "; message
    End 1
End Sub

backend_Init 320, 200, BACKEND_HEADLESS_DRAWABLE
gui_Init
Dim As Widget Ptr editor = textbox_Create("editor", "edit", 10, 10, 150, 30, 0, 0)
Dim As Widget Ptr readonlyField = textbox_Create("readonly", "read", 10, 60, 150, 30, 0, 0)
require editor <> 0 AndAlso readonlyField <> 0, "allocate fields"
gui_AddWidget editor: gui_AddWidget readonlyField
textbox_SetReadOnly readonlyField, -1
gui_SetFocus editor
gui_SynchronizeLayout

' The manager has captured the read-only field but deliberately retains the
' editor focus while the keyboard is open. Release completes the transition.
widget_last_pointer_target = readonlyField
Dim As TextBoxData Ptr readonlyData = Cast(TextBoxData Ptr, readonlyField->data)
textbox_HandleMouseInput readonlyField, readonlyData, 20, 70, 1
require gui_GetFocus() = editor, "focus remains on editor during press"
textbox_HandleMouseInput readonlyField, readonlyData, 20, 70, 0
require gui_GetFocus() = readonlyField, "completed click focuses read-only field"

gui_SetFocus editor
textbox_HandleMouseInput readonlyField, readonlyData, 20, 70, 1
textbox_HandleMouseInput readonlyField, readonlyData, 200, 150, 0
require gui_GetFocus() = editor, "release outside keeps the previous focus"

gui_ResetForTest
backend_Exit
Print "READONLY_FOCUS_PASS"
' end of textbox_readonly_focus_smoke.bas
