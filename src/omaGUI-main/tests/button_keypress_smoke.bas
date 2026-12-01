/'
    Project: omaGUI Tests
    File: button_keypress_smoke.bas
    Purpose: Verify mutable button bytes through the actual GUI input route.
    Responsibilities:
        - retain default activation while supporting cancellation and remapping
        - suppress stale input after focus, visibility, and lifetime changes
        - keep manager-owned cancel actions and pointer activation independent
    This file intentionally does NOT depend on a VB profile or native window API.
'/
#lang "fb"
#define OMAGUI_PORTABLE_ONLY
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Dim Shared As Integer checks, key_count, click_count, last_byte, callback_mode
Dim Shared As Widget Ptr other_button

Private Sub test_Require(ByVal condition As Integer, ByVal source_line As Integer)
    checks += 1
    If condition Then Exit Sub
    Print "FAIL button KeyPress line "; source_line
    End 1
End Sub

Private Sub test_Click(ByVal w As Widget Ptr)
    If w <> 0 Then click_count += 1
    If callback_mode = 6 Then gui_RemoveWidget "key_button"
End Sub

Private Sub test_KeyPress(ByVal w As Widget Ptr, ByRef character_code As Integer)
    key_count += 1
    last_byte = character_code
    Select Case callback_mode
    Case 1
        character_code = 0
    Case 2
        character_code = 13
    Case 3
        gui_SetFocus other_button
    Case 4
        test_Require(gui_SetVisible(w, 0), __LINE__)
    Case 5
        gui_RemoveWidget "key_button"
        Dim As Widget Ptr replacement = button_Create("key_button", "Replacement", 10, 10, 100, 24, @test_Click)
        test_Require(replacement <> 0, __LINE__)
        test_Require(button_SetKeyPressHandler(replacement, @test_KeyPress), __LINE__)
        gui_AddWidget replacement
        gui_SetFocus replacement
    End Select
End Sub

Private Sub test_Frame(ByRef text_value As Const String)
    input_MockMouse 300, 220, 0
    input_MockText text_value
    gui_UpdateAll
End Sub

Private Sub test_Key(ByVal scan_code As Integer, ByRef text_value As Const String = "")
    input_MockMouse 300, 220, 0
    input_MockText text_value
    input_MockKey scan_code, -1
    gui_UpdateAll
    input_MockKey scan_code, 0
    gui_UpdateAll
End Sub

backend_Init 320, 240, BACKEND_HEADLESS
gui_Init
input_ResetForTest
Dim As Widget Ptr button_widget = button_Create("key_button", "Test", 10, 10, 100, 24, @test_Click)
test_Require(button_widget <> 0, __LINE__)
gui_AddWidget button_widget
other_button = button_Create("other", "Other", 10, 60, 100, 24, @test_Click)
test_Require(other_button <> 0, __LINE__)
gui_AddWidget other_button
test_Require(button_SetKeyPressHandler(0, @test_KeyPress) = 0, __LINE__)
test_Require(button_SetKeyPressHandler(other_button, 0), __LINE__)
test_Require(button_SetKeyPressHandler(button_widget, @test_KeyPress), __LINE__)
gui_SetFocus button_widget

test_Frame "Az"
test_Require(key_count = 2 AndAlso last_byte = 122 AndAlso click_count = 0, __LINE__)
test_Key FB.SC_SPACE, " "
test_Require(key_count = 3 AndAlso last_byte = 32 AndAlso click_count = 1, __LINE__)
test_Key KEY_RETURN
test_Require(key_count = 4 AndAlso last_byte = 13 AndAlso click_count = 2, __LINE__)
test_Key KEY_BACKSPACE
test_Require(key_count = 5 AndAlso last_byte = 8 AndAlso click_count = 2, __LINE__)

callback_mode = 1
test_Key FB.SC_SPACE
test_Key KEY_RETURN
test_Require(key_count = 7 AndAlso click_count = 2, __LINE__)
callback_mode = 2
test_Frame "x"
test_Require(key_count = 8 AndAlso last_byte = 120 AndAlso click_count = 3, __LINE__)

' Escape is observed by the button first. Cancelling its byte must suppress
' the GUI manager's later cancel action, while an unchanged byte retains it.
test_Require(gui_SetCancelAction(other_button, -1), __LINE__)
callback_mode = 1
test_Key KEY_ESCAPE
test_Require(key_count = 9 AndAlso last_byte = 27 AndAlso click_count = 3, __LINE__)
callback_mode = 0
test_Key KEY_ESCAPE
test_Require(key_count = 10 AndAlso click_count = 4, __LINE__)

gui_SetFocus other_button
test_Frame "q"
test_Require(key_count = 10, __LINE__)
gui_SetFocus button_widget
test_Require(gui_SetEnabled(button_widget, 0), __LINE__)
test_Frame "q"
test_Require(key_count = 10, __LINE__)
test_Require(gui_SetEnabled(button_widget, -1), __LINE__)

gui_SetFocus button_widget
callback_mode = 3
test_Frame "ab"
test_Require(key_count = 11 AndAlso gui_GetFocus() = other_button AndAlso click_count = 4, __LINE__)
gui_SetFocus button_widget
callback_mode = 4
test_Key KEY_RETURN
test_Require(key_count = 12 AndAlso click_count = 4, __LINE__)
test_Require(gui_SetVisible(button_widget, -1), __LINE__)
gui_SetFocus button_widget
callback_mode = 5
test_Frame "ab"
button_widget = gui_FindWidget("key_button")
test_Require(key_count = 13 AndAlso button_widget <> 0 AndAlso click_count = 4, __LINE__)
callback_mode = 0
test_Frame "c"
test_Require(key_count = 14 AndAlso last_byte = 99, __LINE__)
test_Require(button_SetKeyPressHandler(button_widget, 0), __LINE__)
test_Key KEY_RETURN
test_Require(key_count = 14 AndAlso click_count = 5, __LINE__)
test_Require(button_SetKeyPressHandler(button_widget, @test_KeyPress), __LINE__)
test_Frame "  "
test_Require(key_count = 16 AndAlso click_count = 7, __LINE__)

' Cancelling one Space must not suppress unrelated text or a later repeat
' while the physical key remains held. This differs from KeyDown remapping.
callback_mode = 1
input_MockKey FB.SC_SPACE, -1
input_MockText " "
gui_UpdateAll
test_Require(key_count = 17 AndAlso click_count = 7, __LINE__)
callback_mode = 0
test_Require(input_MockKeyEvent(INPUT_KEY_EVENT_REPEAT, FB.SC_SPACE, 32), __LINE__)
input_MockText "q "
gui_UpdateAll
test_Require(key_count = 19 AndAlso last_byte = 32 AndAlso click_count = 8, __LINE__)
input_MockKey FB.SC_SPACE, 0
gui_UpdateAll
callback_mode = 6
test_Key KEY_RETURN
test_Require(key_count = 20 AndAlso click_count = 9 AndAlso gui_FindWidget("key_button") = 0, __LINE__)

gui_ResetForTest
backend_Exit
Print "button_keypress_smoke: PASS "; checks; " checks"
End 0
/' end of button_keypress_smoke.bas '/
