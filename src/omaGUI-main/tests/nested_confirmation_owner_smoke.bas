/'
    Project: omaGUI
    File: nested_confirmation_owner_smoke.bas
    Purpose: Verify confirmation choices inside an application's modal owner.
    Responsibilities: Exercise real buttons and preserve unrelated owner data.
    This file does not replace dialog callbacks or require a desktop session.
'/

#lang "fb"
#define OMAGUI_REDISTRIBUTABLE_FONTS
#define OMAGUI_IMPLEMENTATION
#include once "../omaGUI.bi"

Private Sub require(ByVal condition As Integer, ByVal description As String)
    If condition Then Exit Sub
    Print "FAIL: "; description
    gui_ResetForTest
    backend_Exit
    End 1
End Sub

Private Sub destroy_Owner(ByVal owner As Widget Ptr)
    Delete Cast(Integer Ptr, owner->data)
    owner->data = 0
End Sub

backend_Init 640, 480, BACKEND_HEADLESS_DRAWABLE
gui_Init
input_ResetForTest
Dim As Widget Ptr owner = New Widget
require(owner <> 0, "allocate the application owner")
owner->name = "application_owner"
owner->w = 640 : owner->h = 480
owner->visible = -1 : owner->enabled = -1
owner->data = New Integer(&H1234567)
owner->destroy = @destroy_Owner
require(owner->data <> 0, "allocate unrelated application data")
gui_AddWidget owner
gui_SetModalRoot owner

For choiceIndex As Integer = 0 To 1
    Dim As Widget Ptr dialog = confirmdialog_Create("nested" & Str(choiceIndex), _
        "Nested confirmation", "Keep the application owner intact.", 60, 80, "Confirm")
    require(dialog <> 0, "create a confirmation")
    gui_SetParent dialog, owner
    gui_UpdateAll
    Dim As Widget Ptr action = confirmdialog_GetActionButton(dialog, choiceIndex)
    require(action <> 0, "borrow a live action button")
    input_MockMouse action->ax + 4, action->ay + 4, 1
    gui_UpdateAll
    input_MockMouse action->ax + 4, action->ay + 4, 0
    gui_UpdateAll
    require(confirmdialog_GetResultState(dialog) = IIf(choiceIndex = 0, 1, -1), _
        "the nested choice updates its own dialog")
    require(*Cast(Integer Ptr, owner->data) = &H1234567, "the parent's data is unchanged")
    gui_RemoveWidget dialog->name
    require(gui_IsModalOpen(), "removing a child preserves its modal owner")
Next choiceIndex

gui_ResetForTest
backend_Exit
Print "OMAGUI_NESTED_CONFIRM_OK"
End 0

/' end of nested_confirmation_owner_smoke.bas '/
