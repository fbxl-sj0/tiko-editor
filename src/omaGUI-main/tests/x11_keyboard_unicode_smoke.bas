/'
    Project: omaGUI Tests
    File: x11_keyboard_unicode_smoke.bas
    Purpose: Check ordered native keyboard text in a normal X11 window.
    Responsibilities: Report text received by a focused editor to a test log.
    This file does not inject keys or operate the user's desktop.

    Set OMAGUI_TEST_LOG to a writable path, then type a, a-diaeresis, the
    Chinese character U+4E2D, U+1F600, and b. Define TEST_GFX3 to test
    gfxlib3. A caller can use an isolated Xvfb session for this test.
'/
#lang "fb"
#ifdef TEST_GFX3
    #define __FB_GFXLIB3__
#endif
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Const TEST_TIMEOUT_SECONDS As Integer = 25
Const FRAME_SLEEP_MS As Integer = 20
Dim Shared As String reportName

Private Sub Report(ByRef message As Const String)
    Dim As Integer handle = FreeFile
    Open reportName For Append As #handle
    If Err <> 0 Then End 90
    Print #handle, message
    Close #handle
    If Err <> 0 Then End 90
End Sub

Private Function EncodedBytes(ByRef value As Const String) As String
    Dim As String encoded
    For byteIndex As Integer = 1 To Len(value)
        encoded &= Hex(Asc(value, byteIndex), 2)
    Next byteIndex
    Return encoded
End Function

reportName = Environ("OMAGUI_TEST_LOG")
If Len(reportName) = 0 Then End 2
ScreenControl FB.SET_DRIVER_NAME, "x11"
backend_Init(400, 240, BACKEND_DISPLAY_ENABLED)
If ScreenPtr() = 0 Then
    Report "DISPLAY_FAILED"
    End 3
End If
ScreenControl FB.SET_WINDOW_TITLE, "omaGUI X11 keyboard smoke"
gui_Init()
Dim As Widget Ptr editor = textbox_Create("editor", "", 8, 8, 220, 48, 0, 0)
If editor = 0 Then
    Report "CREATE_FAILED"
    End 3
End If
gui_AddWidget(editor)
gui_SynchronizeLayout()
gui_SetFocus(editor)
Report "READY"

Dim As String expectedText = "a" & Chr(&HC3, &HA4) & _
    Chr(&HE4, &HB8, &HAD) & Chr(&HF0, &H9F, &H98, &H80) & "b"
Dim As Double started = Timer
Dim As Integer result = 1
Do
    gui_UpdateAll()
    backend_Clear RGB(240, 240, 240)
    gui_RenderAll()
    backend_Flip 0
    If textbox_GetText(editor) = expectedText Then
        Report "TEXT_UTF8_" & EncodedBytes(textbox_GetText(editor))
        Report "PASS"
        result = 0
        Exit Do
    End If
    Dim As Double elapsed = Timer - started
    If elapsed < 0 Then elapsed += 86400
    If elapsed >= TEST_TIMEOUT_SECONDS OrElse backend_WindowCloseRequested() <> 0 Then
        Report "ACTUAL_UTF8_" & EncodedBytes(textbox_GetText(editor))
        Report "TIMEOUT_OR_CLOSED"
        Exit Do
    End If
    Sleep FRAME_SLEEP_MS, 1
Loop

gui_SetFocus 0
gui_ResetForTest()
backend_Exit()
Screen 0
End result

/' end of x11_keyboard_unicode_smoke.bas '/
