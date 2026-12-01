/'
    Project: omaGUI Tests
    ---------------------

    File: subwindow_textsurface_smoke.bas

    Purpose:
        Verify retained byte-cell output in a SubWindow client area.

    Responsibilities:
        - check bounded grid configuration and transactional resize
        - retain explicit cell colors and CP437 byte values
        - render only inside the window client clip
        - clear retained output without discarding its allocation

    This file intentionally does NOT contain:
        - VBDOS PRINT cursor policy or source lowering
'/
#lang "fb"

#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Private Sub Require(ByVal success As Integer, ByVal source_line As Integer)
    If success Then Exit Sub
    Screen 0
    Print "subwindow_textsurface_smoke: FAIL at line "; source_line
    gui_ResetForTest
    backend_Exit
    End 1
End Sub

backend_Init 200, 140
gui_Init
input_ResetForTest

Dim As Widget Ptr window_widget = subwindow_Create( _
    "retained_window", "Retained Output", 20, 16, 120, 80, 0 _
)
Require window_widget <> 0, __LINE__
gui_AddWidget window_widget
Require subwindow_SetTextGrid(window_widget, 2, 1, 10, 20), __LINE__

Dim As ULong red_color = RGB(255, 0, 0)
Dim As ULong blue_color = RGB(0, 0, 255)
Dim As GuiTextCell cell
Require subwindow_WriteTextByte( _
    window_widget, 0, 0, 219, red_color, blue_color _
), __LINE__
Require subwindow_WriteTextByte( _
    window_widget, 1, 0, 32, red_color, blue_color _
), __LINE__
Require subwindow_ReadTextCell(window_widget, 0, 0, cell), __LINE__
Require cell.occupied AndAlso cell.character_code = 219, __LINE__
Require cell.foreground_color = red_color AndAlso _
    cell.background_color = blue_color, __LINE__

Dim As Integer window_surface_test_origin_x, window_surface_test_origin_y
gui_UpdateAll
window_surface_test_origin_x = _
    window_widget->ax + window_widget->child_clip_x
window_surface_test_origin_y = _
    window_widget->ay + window_widget->child_clip_y
backend_Clear RGB(17, 17, 17)
gui_RenderAll
Require (Point(window_surface_test_origin_x, window_surface_test_origin_y) And &hFFFFFF) = &hFF0000, __LINE__
Require (Point(window_surface_test_origin_x + 13, window_surface_test_origin_y + 5) And &hFFFFFF) = &h0000FF, __LINE__

' The SubWindow surface honors the caller's parent clip during redraw.
backend_Clear RGB(17, 17, 17)
backend_SetClip window_surface_test_origin_x + 10, _
    window_surface_test_origin_y, 10, 20
subwindow_Render window_widget
backend_ResetClip
Require (Point(window_surface_test_origin_x, window_surface_test_origin_y) And &hFFFFFF) = _
    &h111111, __LINE__
Require (Point(window_surface_test_origin_x + 13, _
    window_surface_test_origin_y + 5) And &hFFFFFF) = &h0000FF, __LINE__

Dim As GuiTextCell Ptr original_cells = _
    Cast(SubWindowData Ptr, window_widget->data)->text_surface.cells
Require original_cells <> 0, __LINE__
Require subwindow_SetTextGrid(window_widget, 256, 1, 10, 20) = 0, __LINE__
Require Cast(SubWindowData Ptr, window_widget->data)->text_surface.cells = _
    original_cells, __LINE__
Require subwindow_SetTextGrid(window_widget, 3, 1, 10, 20), __LINE__
Require subwindow_ReadTextCell(window_widget, 0, 0, cell) AndAlso _
    cell.character_code = 219, __LINE__
Require subwindow_ReadTextCell(window_widget, 2, 0, cell) AndAlso _
    cell.occupied = 0, __LINE__
Require subwindow_WriteTextByte( _
    window_widget, 3, 0, 65, red_color, blue_color _
), __LINE__
Require subwindow_WriteTextByte( _
    window_widget, 0, 0, 256, red_color, blue_color _
) = 0, __LINE__
subwindow_ClearText window_widget
Require subwindow_ReadTextCell(window_widget, 0, 0, cell) AndAlso _
    cell.occupied = 0, __LINE__
Require Cast(SubWindowData Ptr, window_widget->data)->text_surface.cells <> 0, __LINE__

gui_ResetForTest
backend_Exit
Screen 0
Print "subwindow_textsurface_smoke: PASS (bounds, retained cells, colors, clipping and clear)"
End 0

/' end of subwindow_textsurface_smoke.bas '/
