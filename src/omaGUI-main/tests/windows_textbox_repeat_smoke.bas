/'
    Project: omaGUI qualification
    File: windows_textbox_repeat_smoke.bas
    Purpose: Exercise Windows key repeat through gfxlib and the textbox.
    Responsibilities: Send key messages only to this process's graphics window,
        observe ScreenEvent repeat records, and verify deletion and navigation.
    This file does not send desktop input or claim physical keyboard coverage.
    The GUI thread owns the widget; gfxlib owns its native event queue.
'/
#lang "fb"
#define OMAGUI_IMPLEMENTATION
#define OMAGUI_PORTABLE_ONLY
#include once "omaGUI.bi"
#include once "windows.bi"

Dim Shared As HWND fixtureWindow
Dim Shared As Integer failures, checks
Dim Shared As String diagnostics

Private Sub require(ByVal condition As Integer, ByRef description As Const String)
    checks += 1
    If condition Then Exit Sub
    failures += 1
    diagnostics &= "FAIL: " & description & Chr(10)
End Sub

Private Sub nativeKey(ByVal virtualKey As UINT, ByVal scanCode As Integer, ByVal repeated As Integer, ByVal released As Integer = 0)
    ' Win32 lParam: count in bits 0..15, scan code in 16..23, extended
    ' navigation key in bit 24, previous-down in 30, and release in 31.
    Dim As ULong packed = 1 Or (CULng(scanCode) Shl 16)
    If virtualKey = VK_LEFT OrElse virtualKey = VK_RIGHT Then packed Or= &H1000000
    If repeated OrElse released Then packed Or= &H40000000
    If released Then packed Or= &H80000000
    Dim As UINT messageKind = IIf(released, WM_KEYUP, WM_KEYDOWN)
    SendMessage fixtureWindow, messageKind, virtualKey, Cast(LPARAM, packed)
    gui_UpdateAll
End Sub

backend_Init 400, 240, BACKEND_DISPLAY_ENABLED
gui_Init
Dim As Integer nativeHandle
ScreenControl FB.GET_WINDOW_HANDLE, nativeHandle
fixtureWindow = Cast(HWND, nativeHandle)
Dim As DWORD ownerPid
GetWindowThreadProcessId fixtureWindow, @ownerPid
require fixtureWindow <> 0 AndAlso ownerPid = GetCurrentProcessId(), "fixture owns native window"
Dim As Widget Ptr editor = textbox_Create("native_repeat_editor", "abcdef", 10, 10, 300, 100, -1, 0)
require editor <> 0, "allocate editor"
gui_AddWidget editor
gui_SynchronizeLayout
gui_SetFocus editor
textbox_SetCursorPosition editor, 6
gui_UpdateAll

nativeKey VK_BACK, KEY_BACKSPACE, 0
require textbox_GetText(editor) = "abcde", "native initial Backspace"
gui_UpdateAll
require textbox_GetText(editor) = "abcde", "no synthetic frame repeat"
nativeKey VK_BACK, KEY_BACKSPACE, -1
require input_KeyRepeatEvent(KEY_BACKSPACE), "gfxlib reports native repeat"
require textbox_GetText(editor) = "abcd", "native repeated Backspace"
nativeKey VK_BACK, KEY_BACKSPACE, -1
require textbox_GetText(editor) = "abc", "native successive Backspace"
nativeKey VK_BACK, KEY_BACKSPACE, 0, -1
gui_UpdateAll
require textbox_GetText(editor) = "abc", "native release stops deletion"

nativeKey VK_LEFT, KEY_LEFT, 0
nativeKey VK_LEFT, KEY_LEFT, -1
require input_KeyRepeatEvent(KEY_LEFT), "gfxlib reports extended-key repeat"
require textbox_GetCursorPosition(editor) = 1, "native Left repeat moves caret"
nativeKey VK_LEFT, KEY_LEFT, 0, -1
nativeKey VK_RIGHT, KEY_RIGHT, 0
nativeKey VK_RIGHT, KEY_RIGHT, -1
require textbox_GetCursorPosition(editor) = 3, "native Right repeat moves caret"
nativeKey VK_RIGHT, KEY_RIGHT, 0, -1

gui_ResetForTest
backend_Exit
Print diagnostics;
Print "WINDOWS_TEXTBOX_REPEAT_CHECKS;"; checks; ";"; failures
If failures <> 0 Then End 1
Print "WINDOWS_TEXTBOX_REPEAT_PASS"
End 0
' end of windows_textbox_repeat_smoke.bas
