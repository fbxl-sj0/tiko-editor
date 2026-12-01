/'
    Project: omaGUI Tests
    File: geometry_api_smoke.bas

    Purpose:
        Verify checked widget geometry and input-lifecycle APIs.

    Responsibilities:
        - reject null and unregistered widget updates without mutation
        - clear focus and pointer capture when disabling a registered tree
        - update a registered widget's current rectangle atomically
        - preserve the caller's new rectangle as the reactive anchor base

    This file intentionally does NOT contain:
        - platform window APIs
        - VBDOS Studio application layout rules

    Targets: FreeBASIC fb dialect; use the owning project's selected build profile.
    Module API: Standalone qualification executable; no application or library entry point.
'/

#lang "fb"
#define OMAGUI_IMPLEMENTATION
#define OMAGUI_PORTABLE_ONLY
#include once "omaGUI.bi"

Private Sub geometry_Require(ByVal success As Integer, ByVal source_line As Integer)
    If success Then Exit Sub
    Print "geometry_api_smoke: FAIL at line "; source_line
    gui_ResetForTest
    backend_Exit
    Screen 0
    End 1
End Sub

ScreenControl FB.SET_DRIVER_NAME, "null"
backend_Init 320, 200, 0
Dim As Integer screen_width, screen_height, screen_depth
ScreenInfo screen_width, screen_height, screen_depth
geometry_Require screen_width = 320 AndAlso screen_height = 200 AndAlso _
    screen_depth = 32, __LINE__
gui_Init

Dim As Widget Ptr unregistered_button = button_Create( _
    "geometry_unregistered", "Unregistered", 0, 0, 20, 20, 0 _
)
geometry_Require unregistered_button <> 0, __LINE__
Dim As Integer unregistered_enabled = unregistered_button->enabled
geometry_Require gui_SetEnabled(unregistered_button, 0) = 0 AndAlso _
    unregistered_button->enabled = unregistered_enabled, __LINE__
button_Destroy unregistered_button
Delete unregistered_button

Dim As Widget Ptr dock = button_Create("geometry_dock", "Dock", 20, 30, 80, 24, 0)
geometry_Require dock <> 0, __LINE__
gui_AddWidget dock
gui_SetAnchors dock, GUI_ANCHOR_LEFT Or GUI_ANCHOR_RIGHT Or GUI_ANCHOR_TOP

' At 400 pixels wide, the initial 80-pixel control stretches by 80 pixels.
gui_SetViewportSize 400, 200
geometry_Require dock->x = 20 AndAlso dock->y = 30 AndAlso _
    dock->w = 160 AndAlso dock->h = 24, __LINE__

geometry_Require gui_SetBounds(dock, 15, 40, 200, 32), __LINE__
geometry_Require dock->x = 15 AndAlso dock->y = 40 AndAlso _
    dock->w = 200 AndAlso dock->h = 32, __LINE__
geometry_Require gui_SetBounds(0, 1, 1, 10, 10) = 0, __LINE__
geometry_Require gui_SetBounds(dock, 1, 1, 0, 10) = 0 AndAlso _
    dock->x = 15 AndAlso dock->y = 40 AndAlso _
    dock->w = 200 AndAlso dock->h = 32, __LINE__
gui_SetFocus dock
gui_SetModalRoot dock
geometry_Require gui_GetFocus() = dock AndAlso gui_IsModalOpen(), __LINE__
geometry_Require gui_SetVisible(dock, 0) AndAlso gui_GetVisible(dock) = 0 AndAlso _
    gui_GetFocus() = 0 AndAlso gui_IsModalOpen() = 0, __LINE__
geometry_Require gui_SetVisible(dock, -1) AndAlso gui_GetVisible(dock), __LINE__
geometry_Require gui_SetVisible(0, -1) = 0 AndAlso gui_GetVisible(0) = 0, __LINE__
geometry_Require gui_GetEnabled(dock) = -1 AndAlso _
    gui_SetEnabled(0, -1) = 0 AndAlso gui_GetEnabled(0) = 0, __LINE__

gui_SetFocus dock
input_MockMouse(30, 50, 1)
gui_UpdateAll()
geometry_Require gui_GetPointerCaptureName() = "geometry_dock", __LINE__
geometry_Require gui_SetEnabled(dock, 0) AndAlso _
    gui_GetEnabled(dock) = 0 AndAlso gui_GetFocus() = 0 AndAlso _
    gui_GetPointerCaptureName() = "", __LINE__
geometry_Require gui_SetEnabled(dock, -1) AndAlso _
    gui_GetEnabled(dock) = -1, __LINE__
input_MockMouse(30, 50, 0)
gui_UpdateAll()

' The rebase keeps the new origin and applies only the later viewport delta.
gui_SetViewportSize 450, 200
geometry_Require dock->x = 15 AndAlso dock->y = 40 AndAlso _
    dock->w = 250 AndAlso dock->h = 32, __LINE__

gui_ResetForTest
backend_Exit
Screen 0
Print "geometry_api_smoke: PASS (checked bounds and anchor rebase)"
End 0

/' end of geometry_api_smoke.bas '/
