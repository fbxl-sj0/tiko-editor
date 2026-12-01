/'
    Project: omaGUI qualification
    File: windows_ordered_text_smoke.bas
    Purpose: Keep ordered text on the correct side of native command boundaries.
    Responsibilities: Own one native test window, enqueue its Windows messages,
        and check text delivery plus Unicode encoding across sampled frames.
    This file does not send desktop input or use application documents.
'/
#lang "fb"
#define OMAGUI_IMPLEMENTATION
#define OMAGUI_PORTABLE_ONLY
#define OMAGUI_ORDERED_TEXT_INPUT
#include once "omaGUI.bi"
#If Defined(__FB_WIN32__) And Not Defined(__FB_JS__)
#include once "windows.bi"
Dim Shared As HWND ownedWindow
Dim Shared As Integer checks, failures
Dim Shared As String diagnostics
Private Sub require(ByVal condition As Integer, ByRef description As Const String)
    checks += 1
    If condition Then Exit Sub
    failures += 1
    diagnostics &= description & Chr(10)
End Sub
Private Sub enqueueKey(ByVal virtualKey As UINT, ByVal scanCode As Integer, ByVal characterCode As Integer)
    Dim As ULong packed = 1 Or (CULng(scanCode) Shl 16)
    SendMessage ownedWindow, WM_KEYDOWN, virtualKey, Cast(LPARAM, packed)
    If characterCode <> 0 Then SendMessage ownedWindow, WM_CHAR, characterCode, Cast(LPARAM, packed)
    packed Or= &hC0000000UL
    SendMessage ownedWindow, WM_KEYUP, virtualKey, Cast(LPARAM, packed)
End Sub
backend_Init 320, 180, BACKEND_DISPLAY_ENABLED
gui_Init
Dim As Integer nativeHandle
ScreenControl FB.GET_WINDOW_HANDLE, nativeHandle
ownedWindow = Cast(HWND, nativeHandle)
Dim As DWORD ownerPid
GetWindowThreadProcessId ownedWindow, @ownerPid
require ownedWindow <> 0 AndAlso ownerPid = GetCurrentProcessId(), "own the native fixture window"
input_Update
enqueueKey Asc("A"), FB.SC_A, Asc("a")
enqueueKey VK_RETURN, KEY_RETURN, 13
enqueueKey Asc("B"), FB.SC_B, Asc("b")
input_Update
Dim As String firstText = input_PollTextInput()
require firstText = "a", "text before Return stays in the command frame: " & firstText
require input_KeyPressEvent(KEY_RETURN), "Return boundary remains an action edge"
input_Update
Dim As String secondText = input_PollTextInput()
require secondText = "b", "text after Return waits for the following frame: " & secondText
input_SetTextBoundaryKey FB.SC_SPACE, -1
enqueueKey Asc("X"), FB.SC_X, Asc("x")
enqueueKey VK_SPACE, FB.SC_SPACE, 32
enqueueKey Asc("Y"), FB.SC_Y, Asc("y")
input_Update
require input_PollTextInput() = "x ", "configured Space closes its token frame"
input_Update
require input_PollTextInput() = "y", "text after configured Space is retained"
require input_EncodeTextByte(&h1F600) = Chr(&hF0, &h9F, &h98, &h80), "ordered encoder retains four-byte Unicode"
require input_EncodeTextByte(&hD800) = "", "ordered encoder rejects lone surrogates"
gui_ResetForTest
backend_Exit
Print diagnostics;
Print "WINDOWS_ORDERED_TEXT_CHECKS;"; checks; ";"; failures
If failures <> 0 Then End 1
Print "WINDOWS_ORDERED_TEXT_PASS"
End 0
#Else
Print "WINDOWS_ORDERED_TEXT_SKIP"
End 0
#EndIf
' end of windows_ordered_text_smoke.bas
