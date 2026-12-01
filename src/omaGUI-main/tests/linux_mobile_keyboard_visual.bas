/'
    Project: omaGUI mobile qualification
    File: linux_mobile_keyboard_visual.bas
    Purpose: Check a focused text field with a Linux software keyboard.
    Responsibilities: Report public keyboard visibility, text and dismissal.
    This file does not synthesize input or access application accounts.

    Run with argument gfx2 or gfx3. Define TEST_GFX3 when building the gfxlib3
    version. Tap the on-screen a key, then Enter. The log is written in the
    current directory and ends in PASS only after the keyboard is hidden.
'/
#lang "fb"
#ifdef TEST_GFX3
    #define __FB_GFXLIB3__
#endif
#define OMAGUI_NAVIGATION_EXTENSIONS
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Const TEST_TIMEOUT_SECONDS As Integer = 60
Const PASS_DISPLAY_SECONDS As Integer = 5
' Roughly 30 frames per second keeps this interactive test inexpensive.
Const FRAME_SLEEP_MS As Integer = 33

Dim Shared As String report_name

Sub report(ByRef message As Const String)
    Dim As Integer handle = FreeFile
    Open report_name For Append As #handle
    If Err <> 0 Then End 90
    Print #handle, message
    Dim As Integer write_error = Err
    Close #handle
    If write_error <> 0 OrElse Err <> 0 Then End 90
End Sub

Function elapsed_since(ByVal started As Double) As Double
    ' TIMER wraps at midnight, including while a manual device test is running.
    Dim As Double elapsed = Timer - started
    If elapsed < 0 Then elapsed += 86400
    Return elapsed
End Function

#ifdef TEST_GFX3
If Command(1) <> "gfx3" Then End 2
#else
If Command(1) <> "gfx2" Then End 2
#endif
report_name = "mobile-keyboard-" & Command(1) & ".log"
Dim As Integer report_handle = FreeFile
Open report_name For Output As #report_handle
If Err <> 0 Then End 90
Close #report_handle
If Err <> 0 Then End 90
backend_Init 360, 640, BACKEND_DISPLAY_ENABLED, BACKEND_WINDOW_RESIZABLE
If ScreenPtr() = 0 Then
    report "DISPLAY_FAILED"
    backend_Exit
    End 3
End If
gui_Init
Dim As Widget Ptr label_one = label_Create("instruction", "Type a, then Enter", 8, 8)
Dim As Widget Ptr editor = textbox_Create("editor", "abc", 8, 55, 180, 44, 0, 0)
If label_one = 0 OrElse editor = 0 Then
    report "CREATE_FAILED"
    backend_Exit
    End 3
End If
gui_AddWidget label_one
gui_AddWidget editor
gui_SynchronizeLayout
gui_SetFocus editor
If gui_GetFocus() <> editor Then
    report "FOCUS_FAILED"
    gui_ResetForTest
    backend_Exit
    End 3
End If
report "WINDOW_READY"

Dim As Integer stage = 0, result = 1
Dim As Integer previous_visible, previous_available, state_recorded
Dim As String expected_text
Dim As Double started = Timer, pass_time = 0
Do
    Dim As Integer visible = -2, available = 0
    gui_UpdateAll
    ScreenControl FB.GET_SOFT_KEYBOARD, visible, available
    If state_recorded = 0 OrElse visible <> previous_visible OrElse available <> previous_available Then
        report "PUBLIC_STATE visible=" & Str(visible) & " available=" & Str(available)
        previous_visible = visible
        previous_available = available
        state_recorded = -1
    End If
    backend_Clear RGB(240, 240, 240)
    gui_RenderAll
    backend_Flip 0

    If stage = 0 AndAlso available <> 0 AndAlso visible = -1 Then
        report "PUBLIC_VISIBLE"
        report "AWAIT_KEY"
        stage = 1
    ElseIf stage = 1 AndAlso textbox_GetText(editor) <> "abc" Then
        expected_text = textbox_GetText(editor)
        ' Sailfish's Maliit keyboard may capitalize the first key in a session.
        If expected_text <> "abca" AndAlso expected_text <> "abcA" Then
            report "TEXT_MISMATCH"
            Exit Do
        End If
        report "TEXT_" & expected_text
        report "AWAIT_ENTER"
        stage = 2
    ElseIf stage = 2 Then
        If textbox_GetText(editor) <> expected_text Then
            report "TEXT_CHANGED_AFTER_ENTER"
            Exit Do
        End If
        If Cast(TextBoxData Ptr, editor->data)->active = 0 AndAlso _
           available <> 0 AndAlso visible = 0 Then
            report "PUBLIC_HIDDEN"
            report "ENTER_HID_KEYBOARD"
            report "PASS"
            pass_time = Timer
            stage = 3
            result = 0
        End If
    ElseIf stage = 3 AndAlso elapsed_since(pass_time) >= PASS_DISPLAY_SECONDS Then
        Exit Do
    End If
    If (stage <> 3 AndAlso elapsed_since(started) >= TEST_TIMEOUT_SECONDS) OrElse _
       backend_WindowCloseRequested() <> 0 Then
        report "TIMEOUT_OR_CLOSED"
        result = 1
        Exit Do
    End If
    Sleep FRAME_SLEEP_MS, 1
Loop

gui_SetFocus 0
gui_ResetForTest
backend_Exit
End result
' end of linux_mobile_keyboard_visual.bas
