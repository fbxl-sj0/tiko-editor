/'
    Project: omaGUI Tests
    File: selector_keyevents_smoke.bas
    Purpose: Exercise list and combo key notifications through real input frames.
    Responsibilities: Check navigation, mapping, modifiers and callback lifetime.
    This file intentionally does NOT emulate VB or inject operating-system input.
'/
#lang "fb"
#define OMAGUI_PORTABLE_ONLY
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Dim Shared As Integer checks, family, callback_mode
Dim Shared As String trace
Dim Shared As Widget Ptr other_widget
Declare Function MakeSelector() As Widget Ptr

Private Sub Require(ByVal condition As Integer, ByRef detail As Const String)
    checks += 1
    If condition Then Exit Sub
    Print "FAIL "; detail; " family="; family; " mode="; callback_mode; " trace="; trace
    End 1
End Sub

Private Function Selected(ByVal w As Widget Ptr) As Integer
    If family = 0 Then Return listbox_GetSelectedIndex(w)
    Return combobox_GetSelectedIndex(w)
End Function

Private Function EventText(ByRef kind As Const String, ByVal code As Integer, ByVal modifiers As Integer, ByVal w As Widget Ptr) As String
    Return kind & LTrim(Str(code)) & ":" & LTrim(Str(modifiers)) & ":" & LTrim(Str(Selected(w))) & ";"
End Function

Private Sub TestDown(ByVal w As Widget Ptr, ByRef code As Integer, ByRef modifiers As Integer)
    trace &= EventText("D", code, modifiers, w)
    Select Case callback_mode
    Case 1: code = 0
    Case 2: code = KEY_DOWN
    Case 3: gui_SetFocus other_widget
    Case 4: gui_SetVisible w, 0
    Case 5: MakeSelector()
    Case 6: w->update(w)
    Case 7: gui_UpdateAll
    Case 8: input_ResetForTest
    Case 9: gui_SetEnabled w, 0
    Case 17
        If family = 0 Then
            listbox_SetKeyDownHandler w, 0: listbox_SetKeyUpHandler w, 0
        Else
            combobox_SetKeyDownHandler w, 0: combobox_SetKeyUpHandler w, 0
        End If
        w->update(w)
    End Select
End Sub

Private Sub TestUp(ByVal w As Widget Ptr, ByRef code As Integer, ByRef modifiers As Integer)
    trace &= EventText("U", code, modifiers, w)
    Select Case callback_mode
    Case 10: gui_RemoveWidget "keys"
    Case 11: MakeSelector()
    Case 12: gui_SetFocus other_widget
    Case 13: gui_SetVisible w, 0
    Case 14: gui_SetEnabled w, 0
    Case 15: gui_UpdateAll
    Case 16: input_ResetForTest
    End Select
End Sub

Function MakeSelector() As Widget Ptr
    If gui_FindWidget("keys") <> 0 Then gui_RemoveWidget "keys"
    Dim As Widget Ptr w
    If family = 0 Then
        w = listbox_Create("keys", 10, 10, 140, 100)
        Require(w <> 0, "allocate list")
        For row As Integer = 0 To 2
            listbox_AddItem w, "row" & LTrim(Str(row))
        Next row
        Require(listbox_SetSelectedIndex(w, 0), "initial list row")
        Require(listbox_SetKeyDownHandler(w, @TestDown) AndAlso listbox_SetKeyUpHandler(w, @TestUp), "attach list events")
    Else
        w = combobox_Create("keys", 10, 10, 140, 24)
        Require(w <> 0, "allocate combo")
        For row As Integer = 0 To 2
            Require(combobox_AddItem(w, "row" & LTrim(Str(row))), "add combo row")
        Next row
        Require(combobox_SetSelectedIndex(w, 0), "initial combo row")
        Require(combobox_SetKeyDownHandler(w, @TestDown) AndAlso combobox_SetKeyUpHandler(w, @TestUp), "attach combo events")
    End If
    gui_AddWidget w: gui_SetFocus w
    Return w
End Function

Private Sub ResetCase(ByVal mode As Integer)
    input_ResetForTest
    input_MockMouse 310, 230, 0
    callback_mode = mode: trace = ""
End Sub

Private Sub Pulse(ByVal code As Long, ByVal modifiers As Long = 0)
    Require(input_MockKeyEvent(INPUT_KEY_EVENT_PRESS, code, 0, modifiers), "queue press")
    Require(input_MockKeyEvent(INPUT_KEY_EVENT_RELEASE, code, 0, modifiers), "queue release")
    gui_UpdateAll
End Sub

backend_Init 320, 240, BACKEND_HEADLESS
gui_Init
other_widget = button_Create("other", "Other", 180, 10, 100, 24)
Require(other_widget <> 0, "allocate alternate focus")
gui_AddWidget other_widget
Require(listbox_SetKeyDownHandler(other_widget, @TestDown) = 0 AndAlso _
    combobox_SetKeyUpHandler(other_widget, @TestUp) = 0, "wrong widget type rejected")
Require(listbox_SetKeyUpHandler(0, @TestUp) = 0 AndAlso _
    combobox_SetKeyDownHandler(0, @TestDown) = 0, "null widget rejected")
For family_index As Integer = 0 To 1
    family = family_index
    Dim As Widget Ptr w = MakeSelector()
    ResetCase 0: Pulse KEY_DOWN
    Require(trace = "D80:0:0;U80:0:1;" AndAlso Selected(w) = 1, "Down and Up bracket navigation")
    w = MakeSelector(): ResetCase 1: Pulse KEY_DOWN
    Require(trace = "D80:0:0;U80:0:0;" AndAlso Selected(w) = 0, "Down cancellation retains raw release")
    w = MakeSelector(): ResetCase 2: Pulse FB.SC_F4
    Require(trace = "D62:0:0;U62:0:1;" AndAlso Selected(w) = 1, "Down mapping changes navigation but not release identity")
    For modifiers As Long = 0 To 7
        w = MakeSelector(): ResetCase 0
        input_MockKeyEvent INPUT_KEY_EVENT_PRESS, FB.SC_F1, 0, modifiers
        input_MockKeyEvent INPUT_KEY_EVENT_REPEAT, FB.SC_F1, 0, modifiers
        input_MockKeyEvent INPUT_KEY_EVENT_RELEASE, FB.SC_F1, 0, modifiers
        gui_UpdateAll
        Dim As String chord = "59:" & LTrim(Str(modifiers)) & ":0;"
        Require(trace = "D" & chord & "D" & chord & "U" & chord, "each repeat retains its modifiers")
    Next modifiers
    For mode As Integer = 3 To 9
        w = MakeSelector(): ResetCase mode: Pulse KEY_DOWN
        If mode = 6 Then
            Require(trace = "D80:0:0;U80:0:1;" AndAlso Selected(w) = 1, "direct nested update does not recursively notify or navigate")
        Else
            Require(trace = "D80:0:0;", "Down ownership or frame change ends the batch")
        End If
    Next mode
    For mode As Integer = 10 To 16
        w = MakeSelector(): ResetCase mode
        input_MockKeyEvent INPUT_KEY_EVENT_RELEASE, FB.SC_F1, 0, 0
        input_MockKeyEvent INPUT_KEY_EVENT_RELEASE, FB.SC_F2, 0, 0
        gui_UpdateAll
        Require(trace = "U59:0:0;", "Up ownership or frame change ends remaining releases")
    Next mode
    w = MakeSelector(): ResetCase 17: Pulse KEY_DOWN
    Require(trace = "D80:0:0;" AndAlso Selected(w) = 1, "withdrawing callbacks during Down does not navigate twice through reentry")
    w = MakeSelector(): ResetCase 0
    gui_SetFocus other_widget: Pulse FB.SC_F1
    Require(trace = "", "unfocused selector receives no keys")
Next family_index
gui_ResetForTest
backend_Exit
Print "Selector key events: PASS "; checks; " checks"
End 0
/' end of selector_keyevents_smoke.bas '/
