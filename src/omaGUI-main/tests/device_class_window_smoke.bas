/'
    Project: omaGUI handheld qualification
    File: device_class_window_smoke.bas
    Targets: FreeBASIC fb on Linux; other targets report a skip.
    Module API: Standalone device-class and window-policy check.
    Purpose: Check device classification and requested window policy.
    Responsibilities: Open a bounded test window and inspect its backend state.
    This file intentionally does NOT contain:
        - synthetic input events
        - persistent system configuration changes

    On Linux, build with the omaGUI tree on the include path and run under
    Xvfb or a Wayland session. Examples:

        FBC_DEVICE_CLASS=desktop ./device-class-window 1
        FBC_DEVICE_CLASS=handheld ./device-class-window 2
        FBC_DEVICE_CLASS=handheld ./device-class-window 2 fullscreen
'/
#lang "fb"
#define OMAGUI_NAVIGATION_EXTENSIONS
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

#If Not Defined(__FB_LINUX__)
Print "DEVICE_CLASS_WINDOW_SKIP: Linux test"
End 0
#EndIf
If Environ("DISPLAY") = "" AndAlso Environ("WAYLAND_DISPLAY") = "" Then
    Print "DEVICE_CLASS_WINDOW_SKIP: no graphical session"
    End 0
End If

Dim expected_class As Integer = backend_DeviceClass()
If Command(1) <> "" Then expected_class = ValInt(Command(1))
Dim requested_flags As UInteger = BACKEND_WINDOW_RESIZABLE
If Command(2) = "fullscreen" Then requested_flags = BACKEND_WINDOW_FULLSCREEN
backend_Init 360, 480, BACKEND_DISPLAY_ENABLED, requested_flags
Dim As BackendDisplayState state
If backend_CaptureDisplay(state) = 0 Then End 1
If backend_DeviceClass() <> expected_class Then End 2
If expected_class <> BACKEND_DEVICE_CLASS_UNKNOWN Then
    If (backend_IsHandheld() <> 0) <> (expected_class = BACKEND_DEVICE_CLASS_HANDHELD) Then End 3
End If
If requested_flags = BACKEND_WINDOW_RESIZABLE Then
    If (state.window_flags And BACKEND_WINDOW_RESIZABLE) = 0 Then End 4
    If (state.window_flags And BACKEND_WINDOW_FULLSCREEN) <> 0 Then End 5
Else
    If (state.window_flags And BACKEND_WINDOW_FULLSCREEN) = 0 Then End 6
End If
backend_Exit
Print "OMAGUI_DEVICE_MODE_PASS class="; expected_class; " flags="; state.window_flags
End 0
' end of device_class_window_smoke.bas
