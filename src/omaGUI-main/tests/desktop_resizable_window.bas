/'
    Project: omaGUI qualification
    File: desktop_resizable_window.bas
    Targets: Linux gfxlib2 and gfxlib3 on an X11 desktop or Xvfb.
    Module API: Standalone desktop window qualification.
    Purpose: Preserve the requested size of a resizable desktop window.
    Responsibilities: Check the initial size and the first responsive updates.
    This file intentionally does NOT contain:
        - handheld fullscreen or browser canvas tests
        - synthetic input or window-manager configuration

    Run with FBC_DEVICE_CLASS=desktop and a display larger than 400x360.
'/
#lang "fb"
#define OMAGUI_NAVIGATION_EXTENSIONS
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

backend_Init 360, 320, BACKEND_DISPLAY_ENABLED, BACKEND_WINDOW_RESIZABLE
Dim As BackendWindowMetrics metrics
If backend_GetWindowMetrics(metrics) = 0 Then
    backend_Exit
    Print "DESKTOP_WINDOW_METRICS_UNAVAILABLE"
    End 1
End If
If metrics.width <> 360 OrElse metrics.height <> 320 Then
    backend_Exit
    Print "DESKTOP_WINDOW_INITIAL_FAIL "; metrics.width; " "; metrics.height
    End 1
End If

gui_Init
For frame As Integer = 1 To 10
    gui_UpdateAll
    backend_Clear RGB(220, 220, 220)
    gui_RenderAll
    backend_Flip 0
    Sleep 10, 1
Next
If backend_GetWindowMetrics(metrics) = 0 Then
    backend_Exit
    Print "DESKTOP_WINDOW_METRICS_UNAVAILABLE"
    End 1
End If
If metrics.width <> 360 OrElse metrics.height <> 320 Then
    backend_Exit
    Print "DESKTOP_WINDOW_UPDATE_FAIL "; metrics.width; " "; metrics.height
    End 1
End If
gui_ResetForTest
backend_Exit
Print "DESKTOP_WINDOW_SIZE_PASS"
End 0
' end of desktop_resizable_window.bas
