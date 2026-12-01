/'
    Project: omaGUI qualification
    File: keyboard_enter_visibility.bas
    Targets: Linux gfxlib2 and gfxlib3 on an isolated X11 session.
    Module API: Standalone software keyboard request qualification.
    Purpose: Keep text editing and software keyboard requests in step.
    Responsibilities: Check single-line completion, refocus and multiline Enter.
    This file intentionally does NOT contain:
        - native touch injection or an on-screen keyboard implementation
        - assumptions about an installed desktop input method
'/
#lang "fb"
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Sub require(ByVal condition As Integer, ByRef description As Const String)
    If condition <> 0 Then Exit Sub
    backend_Exit
    Print "KEYBOARD_ENTER_FAIL "; description
    End 1
End Sub

backend_Init 480, 320, BACKEND_DISPLAY_ENABLED, BACKEND_WINDOW_FIXED
gui_Init
input_ResetForTest
Dim As Widget Ptr singleLine = textbox_Create("single", "abc", 20, 20, 180, 30, 0, 0)
Dim As Widget Ptr multiLine = textbox_Create("multi", "", 20, 70, 180, 80, 1, 0)
require singleLine <> 0 AndAlso multiLine <> 0, "text fields exist"
gui_AddWidget singleLine
gui_AddWidget multiLine
gui_SetFocus singleLine
gui_UpdateAll
Dim As Integer tracksKeyboard = backend_SoftKeyboardActive()

input_MockKeyPress KEY_RETURN
gui_UpdateAll
require Cast(TextBoxData Ptr, singleLine->data)->active = 0, "single-line edit ends"
If tracksKeyboard <> 0 Then _
    require backend_SoftKeyboardActive() = 0, "single-line keyboard hidden"

input_MockMouse singleLine->ax + 8, singleLine->ay + 8, 1
gui_UpdateAll
input_MockMouse singleLine->ax + 8, singleLine->ay + 8, 0
gui_UpdateAll
require Cast(TextBoxData Ptr, singleLine->data)->active <> 0, "single-line field reactivated"
If tracksKeyboard <> 0 Then _
    require backend_SoftKeyboardActive() <> 0, "keyboard requested again"

gui_SetFocus multiLine
gui_UpdateAll
input_MockKeyPress KEY_RETURN
gui_UpdateAll
require textbox_GetText(multiLine) = Chr(10), "multiline Enter inserts a newline"
If tracksKeyboard <> 0 Then _
    require backend_SoftKeyboardActive() <> 0, "multiline keyboard stays requested"

gui_ResetForTest
backend_Exit
Print "KEYBOARD_ENTER_VISIBILITY_PASS tracked="; tracksKeyboard
End 0
' end of keyboard_enter_visibility.bas
