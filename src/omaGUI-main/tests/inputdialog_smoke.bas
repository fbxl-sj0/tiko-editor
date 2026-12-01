/'
    Project: omaGUI Tests
    ---------------------

    File: inputdialog_smoke.bas

    Purpose:

        Verify bounded modal text and option result handling.

    Responsibilities:

        - construct a two-field prompt with three options
        - change generated controls and accept the dialog
        - verify copied text, boolean choices, and alternate-action state
        - verify unmodified Escape reports cancellation through the dialog

    Targets:

        The FreeBASIC compiler and host selected by the omaGUI smoke-test suite.

    Module API:

        Standalone smoke-test entry point; this file exposes no reusable library API.

    This file intentionally does NOT contain:

        - application-specific validation
        - native desktop interaction
        - screenshot comparisons
'/

#lang "fb"

#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Dim As Widget Ptr accept_button
Dim As Widget Ptr alternate_button
Dim As Widget Ptr cancel_button
Dim As Widget Ptr alternate_dialog
Dim As Widget Ptr cancel_dialog
Dim As Widget Ptr dialog_widget
Dim As Widget Ptr dialog_window
Dim As Widget Ptr second_field
Dim As Widget Ptr second_option
Dim As Widget Ptr third_option
Dim As Integer failure_count
Dim As ULong dialog_foreground, dialog_background
Dim As ULong actual_color

backend_Init 640, 480, -1
gui_Init
dialog_foreground = colordialog_GetClassicColor(1)
dialog_background = colordialog_GetClassicColor(15)
dialog_widget = inputdialog_Create( _
    "input_smoke", "Change", "Find what", "alpha", _
    "Change to", "beta", "Match case", 0, "Whole word", -1, _
    70, 70, "Find and Verify", "Search up", -1, "Change All" _
)
If dialog_widget = 0 OrElse _
   gui_IsWidgetRegistered(dialog_widget) = 0 OrElse _
   gui_IsModalOpen() = 0 Then
    Print "FAIL input dialog root registration"
    failure_count += 1
End If
gui_AddWidget dialog_widget
If dialog_widget <> 0 AndAlso dialog_widget->name <> "input_smoke" Then
    Print "FAIL repeated registration changed input dialog identity"
    failure_count += 1
End If
second_field = gui_FindWidget("input_smoke_field_1")
second_option = gui_FindWidget("input_smoke_option_1")
third_option = gui_FindWidget("input_smoke_option_2")
accept_button = gui_FindWidget("input_smoke_accept")
dialog_window = gui_FindWidget("input_smoke_window")
If dialog_widget = 0 OrElse second_field = 0 OrElse _
   second_option = 0 OrElse third_option = 0 OrElse accept_button = 0 OrElse _
   dialog_window = 0 Then
    Print "FAIL generated input controls"
    failure_count += 1
Else
    If inputdialog_SetColors( _
        dialog_widget, dialog_foreground, dialog_background _
    ) = 0 OrElse subwindow_GetClientColor( _
        dialog_window, actual_color _
    ) = 0 OrElse actual_color <> dialog_background OrElse _
    textbox_GetForegroundColor( _
        second_field, actual_color _
    ) = 0 OrElse actual_color <> dialog_foreground OrElse _
    checkbox_GetBackgroundColor( _
        second_option, actual_color _
    ) = 0 OrElse actual_color <> dialog_background OrElse _
    button_GetBackgroundColor(accept_button, actual_color) = 0 OrElse _
    actual_color <> dialog_background Then
        Print "FAIL dialog color override"
        failure_count += 1
    End If
    textbox_SetText second_field, "gamma", -1
    checkbox_Activate second_option
    button_Activate accept_button
    If inputdialog_GetResultState(dialog_widget) <> 1 OrElse _
       inputdialog_GetText(dialog_widget, 0) <> "alpha" OrElse _
       inputdialog_GetText(dialog_widget, 1) <> "gamma" OrElse _
       inputdialog_GetOption(dialog_widget, 0) <> 0 OrElse _
       inputdialog_GetOption(dialog_widget, 1) <> 0 OrElse _
       inputdialog_GetOption(dialog_widget, 2) <> -1 Then
        Print "FAIL accepted input result"
        failure_count += 1
    End If
End If

alternate_dialog = inputdialog_Create( _
    "input_alt_smoke", "Replace", "Find what", "old", _
    "Change to", "new", "", 0, "", 0, 70, 70, _
    "Find and Verify", "", 0, "Change All" _
)
alternate_button = gui_FindWidget("input_alt_smoke_alternate")
If alternate_dialog = 0 OrElse alternate_button = 0 Then
    Print "FAIL alternate input action construction"
    failure_count += 1
Else
    button_Activate alternate_button
    If inputdialog_GetResultState(alternate_dialog) <> 2 OrElse _
       inputdialog_GetText(alternate_dialog, 0) <> "old" OrElse _
       inputdialog_GetText(alternate_dialog, 1) <> "new" Then
        Print "FAIL alternate input result"
        failure_count += 1
    End If
End If

cancel_dialog = inputdialog_Create( _
    "input_cancel_smoke", "Cancel", "Value", "unchanged", "", "", _
    "", 0, "", 0, 70, 70, "Apply" _
)
gui_AddWidget cancel_dialog
cancel_button = gui_FindWidget("input_cancel_smoke_cancel")
If cancel_dialog = 0 OrElse cancel_button = 0 OrElse _
   gui_GetCancelAction(cancel_button) = 0 Then
    Print "FAIL Escape cancel action registration"
    failure_count += 1
Else
    input_MockKeyPress KEY_ESCAPE
    gui_UpdateAll
    If inputdialog_GetResultState(cancel_dialog) <> -1 OrElse _
       inputdialog_GetText(cancel_dialog, 0) <> "unchanged" Then
        Print "FAIL Escape cancel result"
        failure_count += 1
    End If
End If

backend_Clear RGB(220, 220, 220)
gui_UpdateAll
gui_RenderAll
backend_Flip
gui_ResetForTest
backend_Exit

If failure_count <> 0 Then
    Print "inputdialog_smoke: "; failure_count; " failure(s)"
    End 1
End If
Print "inputdialog_smoke: PASS"
End 0

/' end of inputdialog_smoke.bas '/
