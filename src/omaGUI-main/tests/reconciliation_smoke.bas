/'
    Project: omaGUI qualification
    File: reconciliation_smoke.bas
    Purpose: Check contracts where independent consumer improvements interact.
    Responsibilities: Name ordering, consumed button events and inset rendering.
    This file does not test physical input, a desktop clipboard or device timing.
    The fixture owns its drawable and widgets on the GUI thread.
'/
#lang "fb"
#define OMAGUI_IMPLEMENTATION
#define OMAGUI_NAVIGATION_EXTENSIONS
#define OMAGUI_STATIC_WIDGET_NAMES
#define OMAGUI_PORTABLE_ONLY
#define OMAGUI_DISABLE_HOST_CLIPBOARD
#include once "omaGUI.bi"

Dim Shared As Integer checks
Private Sub require(ByVal condition As Integer, ByRef description As Const String)
    checks += 1
    If condition Then Exit Sub
    gui_ResetForTest
    backend_Exit
    Print "RECONCILIATION_FAIL: "; description
    End 1
End Sub

backend_Init 100, 80, BACKEND_HEADLESS_DRAWABLE
gui_Init
input_ResetForTest

Dim As Widget Ptr firstButton = button_Create("Mixed", "First", 0, 0, 40, 24)
Dim As Widget Ptr secondButton = button_Create("mixed", "Second", 50, 0, 40, 24)
gui_AddWidget firstButton
' The importer fast path bypasses ordinary duplicate-name suffixing.
gui_AddGeneratedWidget secondButton
require gui_FindWidget("mixed") = firstButton, "lookup preserves registration order across case variants"
require gui_FindWidget("mixed") = firstButton, "cached lookup preserves the same order"
gui_RemoveWidget "Mixed"
require gui_FindWidget("mixed") = secondButton, "removing the cached match exposes the next widget"
require gui_FindWidget("later") = 0, "missing names can be cached"
Dim As Widget Ptr laterButton = button_Create("later", "Later", 0, 30, 40, 24)
gui_AddWidget laterButton
require gui_FindWidget("later") = laterButton, "adding a widget invalidates a cached miss"

input_MockMouse 60, 10, 1
gui_UpdateAll
input_MockMouse 60, 10, 0
gui_UpdateAll
require gui_ButtonPressed("mixed"), "released pointer produces a polled activation"
require gui_ButtonPressed("mixed") = 0, "polling consumes the activation without another GUI frame"

gui_ResetForTest
omagui_nav_logical_w = 200
omagui_nav_logical_h = 160
omagui_nav_offset_x = 7
omagui_nav_offset_y = 11
backend_NavigationClip 0, 0, 199, 159
backend_Clear RGB(255, 255, 255)
' A fully covered two-by-two source glyph becomes one pixel at half scale.
Dim As UByte glyph(0 To 5) = {2, 2, 255, 255, 255, 255}
require backend_DrawReducedGlyph(20, 20, @glyph(0), RGB(0, 0, 0), 255), "fractional glyph uses reduced coverage rendering"
require (Point(17, 21) And &hFFFFFF) = 0, "reduced glyph respects the physical inset"
require (Point(10, 10) And &hFFFFFF) = &hFFFFFF, "unshifted raster location remains untouched"
omagui_nav_offset_x = 0
omagui_nav_offset_y = 0
backend_Exit
Print "RECONCILIATION_PASS checks="; checks
End 0
' end of reconciliation_smoke.bas
