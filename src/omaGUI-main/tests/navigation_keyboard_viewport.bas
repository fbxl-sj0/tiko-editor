/'
    Project: omaGUI qualification
    File: navigation_keyboard_viewport.bas
    Targets: FreeBASIC fb with the optional navigation profile.
    Module API: Standalone focused-field viewport qualification.
    Purpose: Keep a focused text field visible in a short mobile viewport.
    Responsibilities: Check scene translation, hit testing and restoration.
    This file intentionally does NOT contain:
        - a visible desktop window
        - physical input or an operating-system keyboard
'/
#lang "fb"
#define OMAGUI_NAVIGATION_EXTENSIONS
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

backend_Init 160, 60, BACKEND_HEADLESS_DRAWABLE
gui_Init
Dim As Widget Ptr label_one = label_Create("label", "Label", 2, 4)
Dim As Widget Ptr editor = textbox_Create("editor", "abc", 8, 55, 80, 40, 0, 0)
If label_one = 0 OrElse editor = 0 Then End 1
gui_AddWidget label_one
gui_AddWidget editor
gui_SetFocus editor
gui_SynchronizeLayout
gui_EnsureFocusedTextInViewport -1, 60
If editor->ay <> 20 OrElse editor->y <> 55 OrElse label_one->ay <> -31 Then End 2
If gui_FindTopmostPointerWidget(15, 25) <> editor Then End 3

gui_SynchronizeLayout
gui_EnsureFocusedTextInViewport -1, 60, -1
If editor->ay <> 0 OrElse editor->y <> 55 OrElse label_one->ay <> -51 Then End 6
If gui_FindTopmostPointerWidget(15, 5) <> editor Then End 7

gui_SynchronizeLayout
gui_EnsureFocusedTextInViewport 0, 60
If editor->ay <> 55 OrElse label_one->ay <> 4 Then End 4

editor->h = 100
gui_SynchronizeLayout
gui_EnsureFocusedTextInViewport -1, 60
If editor->ay <> 0 OrElse editor->y <> 55 Then End 5
gui_ResetForTest
backend_Exit
Print "NAVIGATION_KEYBOARD_VIEWPORT_PASS"
End 0
' end of navigation_keyboard_viewport.bas
