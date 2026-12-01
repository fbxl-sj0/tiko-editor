/'
    Project: omaGUI Linux handheld tests
    File: linux_mobile_rotation_smoke.bas
    Purpose: Observe an editor while a compositor rotates its output.
    Responsibilities: Record window metrics, keyboard state, focus and input.
    This file does not change the display layout or synthesize input.

    Set OMAGUI_ROTATION_LOG and OMAGUI_ROTATION_STOP to writable paths.
    Create the stop file after the test. Define TEST_GFX3 for gfxlib3.
    Set OMAGUI_ROTATION_LOW_EDITOR to 1 or window to test an occluded field.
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

Private Sub report(ByRef message As Const String)
    Dim As Integer handle = FreeFile
    Open reportPath For Append As #handle
    If Err <> 0 Then End 90
    Print #handle, message
    Close #handle
    If Err <> 0 Then End 90
End Sub

Private Function textBytes(ByRef value As Const String) As String
    Dim As String result
    For byteIndex As Integer = 1 To Len(value)
        result &= Hex(Asc(value, byteIndex), 2)
    Next byteIndex
    Return result
End Function

reportPath = Environ("OMAGUI_ROTATION_LOG")
Dim As String stopPath = Environ("OMAGUI_ROTATION_STOP")
If Len(reportPath) = 0 OrElse Len(stopPath) = 0 Then End 2

backend_Init 360, 640, BACKEND_DISPLAY_ENABLED, BACKEND_WINDOW_RESIZABLE
If ScreenPtr() = 0 Then
    report "DISPLAY_FAILED"
    End 3
End If
ScreenControl FB.SET_WINDOW_TITLE, "omaGUI Linux rotation smoke"
gui_Init
Dim As Widget Ptr label = label_Create("instruction", "Rotate and type", 8, 8)
Dim As Integer editorTop = 55
Dim As String editorMode = Environ("OMAGUI_ROTATION_LOW_EDITOR")
If editorMode = "1" OrElse editorMode = "window" Then editorTop = 350
Dim As Widget Ptr editor = textbox_Create("editor", "abc", 8, editorTop, 180, 44, 0, 0)
If label = 0 OrElse editor = 0 Then
    report "CREATE_FAILED"
    backend_Exit
    End 3
End If
gui_AddWidget label
If editorMode = "window" Then
    Dim As Widget Ptr windowWidget = subwindow_Create("editor_window", "Editor", 0, 15, 260, 420, 0)
    If windowWidget = 0 Then
        report "CREATE_FAILED"
        backend_Exit
        End 3
    End If
    gui_AddWidget windowWidget
    gui_SetParent editor, windowWidget
End If
gui_AddWidget editor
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
        Dim As Integer logicalWidth, logicalHeight, framebufferWidth, framebufferHeight
        Dim As Integer deviceClass = FB.GFX_DEVICE_CLASS_UNKNOWN
        Dim As Integer desktopWidth, desktopHeight
        Dim As String currentDriver
        backend_GetSize logicalWidth, logicalHeight
        ScreenInfo framebufferWidth, framebufferHeight
        ScreenControl FB.GET_DEVICE_CLASS, deviceClass
        ScreenControl FB.GET_DESKTOP_SIZE, desktopWidth, desktopHeight
        ScreenControl FB.GET_DRIVER_NAME, currentDriver
        If backend_GetWindowMetrics(metrics) <> 0 Then
            Dim As String value = textbox_GetText(editor)
            report "SAMPLE " & Str(CInt(elapsed * 1000)) & _
                " WINDOW " & Str(metrics.width) & " " & Str(metrics.height) & _
                " DPI " & Str(metrics.dpi) & " ROT " & Str(metrics.rotation) & _
                " CLASS " & Str(deviceClass) & _
                " HANDHELD " & Str(backend_IsHandheld()) & _
                " DRIVER " & currentDriver & _
                " DESKTOP " & Str(desktopWidth) & " " & Str(desktopHeight) & _
                " IME " & Str(metrics.keyboard_visible) & " " & Str(metrics.keyboard_available) & _
                " LOGICAL " & Str(logicalWidth) & " " & Str(logicalHeight) & _
                " FRAMEBUFFER " & Str(framebufferWidth) & " " & Str(framebufferHeight) & _
                " FOCUS " & Str(IIf(gui_GetFocus() = editor, -1, 0)) & _
                " ACTIVE " & Str(Cast(TextBoxData Ptr, editor->data)->active) & _
                " TOUCH " & Str(touchSeen) & " TEXT " & textBytes(value) & _
                " EDIT " & Str(editor->ax) & " " & Str(editor->ay) & _
                " " & Str(editor->w) & " " & Str(editor->h) & _
                " PAN " & Str(gui_ResponsivePanY) & _
                " KEYBOARD " & Str(backend_SoftKeyboardActive()) & _
                " OVERLAP " & Str(backend_SoftKeyboardMayOverlap()) & _
                " BASELINE " & Str(gui_KeyboardViewportBefore) & _
                " CANDIDATE " & Str(gui_KeyboardViewportCandidate) & _
                " RESPONSIVE " & Str(gui_ResponsiveWindows)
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

/' end of linux_mobile_rotation_smoke.bas '/
