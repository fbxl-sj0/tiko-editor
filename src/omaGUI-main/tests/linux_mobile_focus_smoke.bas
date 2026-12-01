/'
    Project: omaGUI Linux handheld tests
    File: linux_mobile_focus_smoke.bas
    Purpose: Check focus and button activation with a software keyboard open.
    Responsibilities: Report the editor, read-only field and button state.
    This file does not synthesize input or change device configuration.

    Set OMAGUI_FOCUS_LOG and OMAGUI_FOCUS_STOP to writable paths. Create the
    stop file after the test. Define TEST_GFX3 for the gfxlib3 backend.
'/
#lang "fb"
#ifdef TEST_GFX3
    #define __FB_GFXLIB3__
#endif
#define OMAGUI_NAVIGATION_EXTENSIONS
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Const SAMPLE_INTERVAL_SECONDS As Double = 0.5
Const TEST_TIMEOUT_SECONDS As Double = 90.0
Const FRAME_SLEEP_MS As Integer = 33

Dim Shared As String reportPath
Dim Shared As Integer buttonCount

Private Sub report(ByRef message As Const String)
    Dim As Integer handle = FreeFile
    Open reportPath For Append As #handle
    If Err <> 0 Then End 90
    Print #handle, message
    Close #handle
    If Err <> 0 Then End 90
End Sub

Private Sub buttonClicked(ByVal target As Widget Ptr)
    If target = 0 Then Exit Sub
    buttonCount += 1
    report "BUTTON " & Str(buttonCount)
End Sub

reportPath = Environ("OMAGUI_FOCUS_LOG")
Dim As String stopPath = Environ("OMAGUI_FOCUS_STOP")
If Len(reportPath) = 0 OrElse Len(stopPath) = 0 Then End 2

backend_Init 360, 640, BACKEND_DISPLAY_ENABLED, BACKEND_WINDOW_RESIZABLE
If ScreenPtr() = 0 Then
    report "DISPLAY_FAILED"
    End 3
End If
ScreenControl FB.SET_WINDOW_TITLE, "omaGUI Linux focus smoke"
gui_Init

' A short row near the bottom tests both clipped and keyboard-overlaid forms.
Dim As Widget Ptr form = subwindow_Create("form", "Focus", 0, 0, 220, 380, 0)
Dim As Widget Ptr editor = textbox_Create("editor", "abc", 8, 315, 70, 32, 0, 0)
Dim As Widget Ptr readonlyField = textbox_Create("readonly", "read", 82, 315, 70, 32, 0, 0)
Dim As Widget Ptr button = button_Create("action", "Run", 156, 315, 56, 32, @buttonClicked)
If form = 0 OrElse editor = 0 OrElse readonlyField = 0 OrElse button = 0 Then
    report "CREATE_FAILED"
    backend_Exit
    End 3
End If
gui_AddWidget form
gui_AddWidget editor: gui_SetParent editor, form
gui_AddWidget readonlyField: gui_SetParent readonlyField, form
gui_AddWidget button: gui_SetParent button, form
textbox_SetReadOnly readonlyField, -1
gui_SynchronizeLayout
gui_SetFocus editor
report "READY"

Dim As Double started = Timer, nextSample = 0
Dim As Integer previousButtons = 0, touchSeen = 0
Do
    Dim As Double elapsed = Timer - started
    If elapsed < 0 Then elapsed += 86400.0
    gui_UpdateAll
    If input_TouchCount() > 0 Then touchSeen = -1
    If input_MouseButtons() <> previousButtons Then
        report "POINTER " & Str(input_MouseX()) & " " & Str(input_MouseY()) & _
            " " & Str(input_MouseButtons())
        previousButtons = input_MouseButtons()
    End If
    backend_Clear RGB(240, 240, 240)
    gui_RenderAll
    backend_Flip 0

    If elapsed >= nextSample Then
        Dim As BackendWindowMetrics metrics
        Dim As Integer logicalWidth, logicalHeight
        Dim As Integer deviceClass = FB.GFX_DEVICE_CLASS_UNKNOWN
        Dim As String focusName = "none"
        Dim As Widget Ptr currentFocus = gui_GetFocus()
        If currentFocus <> 0 Then focusName = currentFocus->name
        backend_GetSize logicalWidth, logicalHeight
        ScreenControl FB.GET_DEVICE_CLASS, deviceClass
        If backend_GetWindowMetrics(metrics) <> 0 Then
            report "SAMPLE " & Str(CInt(elapsed * 1000)) & _
                " WINDOW " & Str(metrics.width) & " " & Str(metrics.height) & _
                " DPI " & Str(metrics.dpi) & " ROT " & Str(metrics.rotation) & _
                " CLASS " & Str(deviceClass) & _
                " IME " & Str(metrics.keyboard_visible) & " " & Str(metrics.keyboard_available) & _
                " LOGICAL " & Str(logicalWidth) & " " & Str(logicalHeight) & _
                " FOCUS " & focusName & " BUTTONS " & Str(buttonCount) & _
                " TOUCH " & Str(touchSeen) & " TEXT " & textbox_GetText(editor) & _
                " EDIT " & Str(editor->ax) & " " & Str(editor->ay) & _
                " READ " & Str(readonlyField->ax) & " " & Str(readonlyField->ay) & _
                " ACTION " & Str(button->ax) & " " & Str(button->ay) & _
                " SIZE " & Str(button->w) & " " & Str(button->h) & _
                " PAN " & Str(gui_ResponsivePanY)
        End If
        nextSample = elapsed + SAMPLE_INTERVAL_SECONDS
        If Len(Dir(stopPath)) > 0 Then Exit Do
    End If
    If elapsed >= TEST_TIMEOUT_SECONDS OrElse backend_WindowCloseRequested() <> 0 Then Exit Do
    Sleep FRAME_SLEEP_MS, 1
Loop

gui_SetFocus 0
gui_ResetForTest
backend_Exit
report "DONE"
End 0

/' end of linux_mobile_focus_smoke.bas '/
