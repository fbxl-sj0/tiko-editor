/'
    Project: omaGUI Tests
    File: button_keyevents_smoke.bas
    Purpose: Qualify button scan-code callbacks through the real input snapshot.
    Responsibilities: Check event ordering, mapping, modifiers and callback lifetime,
        including removal from both button and textbox release handlers.
    This file intentionally does NOT inject operating-system events or emulate VB.
'/
#lang "fb"
#define OMAGUI_PORTABLE_ONLY
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"
Dim Shared As Integer checks, callback_mode, clicks
Dim Shared As String trace
Dim Shared As Widget Ptr other_button
Declare Sub TestDown(ByVal w As Widget Ptr, ByRef scan_code As Integer, ByRef modifiers As Integer)
Declare Sub TestUp(ByVal w As Widget Ptr, ByRef scan_code As Integer, ByRef modifiers As Integer)
Declare Sub TestPress(ByVal w As Widget Ptr, ByRef character_code As Integer)
Private Sub Require(ByVal condition As Integer, ByRef detail As Const String)
    checks += 1
    If condition Then Exit Sub
    Print "FAIL "; detail; " trace="; trace
    End 1
End Sub
Private Function EventText(ByRef kind As Const String, ByVal scan_code As Integer, ByVal modifiers As Integer) As String
    Return kind & LTrim(Str(scan_code)) & ":" & LTrim(Str(modifiers)) & ";"
End Function
Private Sub TestClick(ByVal w As Widget Ptr)
    clicks += 1: trace &= "C;"
    If callback_mode = 15 Then gui_UpdateAll
End Sub
Private Function MakeButton() As Widget Ptr
    If gui_FindWidget("key") <> 0 Then gui_RemoveWidget "key"
    Dim As Widget Ptr w = button_Create("key", "Keys", 10, 10, 100, 24, @TestClick)
    Require(w <> 0, "allocate button")
    gui_AddWidget w
    Require(button_SetKeyDownHandler(w, @TestDown), "attach Down")
    Require(button_SetKeyUpHandler(w, @TestUp), "attach Up")
    Require(button_SetKeyPressHandler(w, @TestPress), "attach character callback")
    gui_SetFocus w
    Return w
End Function
Sub TestDown(ByVal w As Widget Ptr, ByRef scan_code As Integer, ByRef modifiers As Integer)
    trace &= EventText("D", scan_code, modifiers)
    Select Case callback_mode
    Case 1: scan_code = 0
    Case 2: scan_code = KEY_RETURN
    Case 3: gui_SetFocus other_button
    Case 4: gui_SetVisible w, 0
    Case 5: MakeButton()
    Case 6: button_Update w
    Case 12: gui_UpdateAll
    Case 13: input_ResetForTest
    End Select
End Sub
Sub TestPress(ByVal w As Widget Ptr, ByRef character_code As Integer)
    trace &= "P" & LTrim(Str(character_code)) & ";"
    If callback_mode = 14 Then gui_UpdateAll
End Sub
Sub TestUp(ByVal w As Widget Ptr, ByRef scan_code As Integer, ByRef modifiers As Integer)
    trace &= EventText("U", scan_code, modifiers)
    Select Case callback_mode
    Case 7: gui_RemoveWidget "key"
    Case 8: gui_SetVisible w, 0
    Case 9: gui_SetFocus other_button
    Case 10: MakeButton()
    Case 11: gui_RemoveWidget "entry"
    Case 16: gui_UpdateAll
    End Select
End Sub
Private Sub ResetCase(ByVal mode As Integer)
    input_ResetForTest
    input_MockMouse 300, 220, 0
    callback_mode = mode: trace = "": clicks = 0
End Sub
Private Sub Pulse(ByVal scan_code As Long, ByVal modifiers As Long = 0, ByRef text_value As Const String = "")
    input_MockText text_value
    Require(input_MockKeyEvent(INPUT_KEY_EVENT_PRESS, scan_code, 0, modifiers), "queue press")
    Require(input_MockKeyEvent(INPUT_KEY_EVENT_RELEASE, scan_code, 0, modifiers), "queue release")
    gui_UpdateAll
End Sub
backend_Init 320, 240, BACKEND_HEADLESS
gui_Init
' The implementation-include fixture can reach the private counter to prove
' rollover without waiting for the 64-bit frame domain to be exhausted.
inputFrameSerial = &hFFFFFFFFFFFFFFFFULL
input_Update
Require(input_FrameSerial() = 1, "frame identity rollover remains defined and skips zero")
Dim As ULongInt initial_frame_serial = input_FrameSerial()
input_ResetForTest
Require(input_FrameSerial() <> initial_frame_serial, "test reset replaces snapshot identity")
initial_frame_serial = input_FrameSerial()
input_MockText "queued"
Require(input_FrameSerial() = initial_frame_serial, "queuing does not replace the current snapshot")
input_Update
Require(input_FrameSerial() <> initial_frame_serial, "input update replaces snapshot identity")
initial_frame_serial = input_FrameSerial()
input_SetDispatchMask 0, 0
Require(input_FrameSerial() = initial_frame_serial, "dispatch masking retains raw snapshot identity")
input_ResumeAfterScreenChange
Require(input_FrameSerial() <> initial_frame_serial, "screen handoff replaces snapshot identity")
other_button = button_Create("other", "Other", 10, 60, 100, 24)
Require(other_button <> 0, "allocate alternate focus")
gui_AddWidget other_button
Dim As Widget Ptr w = MakeButton()
Require(button_SetKeyDownHandler(0, @TestDown) = 0 AndAlso button_SetKeyUpHandler(0, @TestUp) = 0, "null widget rejected")
ResetCase 0
Pulse KEY_RETURN, 0, Chr(13)
Require(trace = EventText("D", KEY_RETURN, 0) & "P13;C;" & EventText("U", KEY_RETURN, 0), "Down, character, activation, release order")
Require(clicks = 1, "single activation")
ResetCase 1
Pulse KEY_RETURN, 0, Chr(13)
Require(trace = EventText("D", KEY_RETURN, 0) & EventText("U", KEY_RETURN, 0) AndAlso clicks = 0, "Down cancellation masks action and character but retains raw Up")
ResetCase 2
Pulse FB.SC_F4
Require(trace = EventText("D", FB.SC_F4, 0) & "P13;C;" & EventText("U", FB.SC_F4, 0), "mapped activation retains original release identity")
For modifiers As Long = 0 To 7
    ResetCase 0
    input_MockKeyEvent INPUT_KEY_EVENT_PRESS, FB.SC_F1, 0, modifiers
    input_MockKeyEvent INPUT_KEY_EVENT_REPEAT, FB.SC_F1, 0, modifiers
    input_MockKeyEvent INPUT_KEY_EVENT_RELEASE, FB.SC_F1, 0, modifiers
    gui_UpdateAll
    Require(trace = EventText("D", FB.SC_F1, modifiers) & EventText("D", FB.SC_F1, modifiers) & _
        EventText("U", FB.SC_F1, modifiers), "repeat and release retain each chord")
Next modifiers
For mode As Integer = 3 To 5
    w = MakeButton(): ResetCase mode
    Pulse KEY_RETURN, 0, Chr(13)
    Require(trace = EventText("D", KEY_RETURN, 0) AndAlso clicks = 0, "redirect/hide/replacement ends old delivery")
Next mode
w = MakeButton(): ResetCase 6
Pulse KEY_RETURN, 0, Chr(13)
Require(trace = EventText("D", KEY_RETURN, 0) & "P13;C;" & EventText("U", KEY_RETURN, 0), "nested update does not recursively notify")
For mode As Integer = 12 To 13
    w = MakeButton(): ResetCase mode
    Pulse KEY_RETURN, 0, Chr(13)
    Require(trace = EventText("D", KEY_RETURN, 0) AndAlso clicks = 0, "snapshot replacement ends Down batch before old byte/action processing")
Next mode
w = MakeButton(): ResetCase 14
Pulse KEY_RETURN, 0, Chr(13)
Require(trace = EventText("D", KEY_RETURN, 0) & "P13;" AndAlso clicks = 0, "snapshot replacement from KeyPress prevents stale activation")
w = MakeButton(): ResetCase 15
Pulse KEY_RETURN, 0, Chr(13)
Require(trace = EventText("D", KEY_RETURN, 0) & "P13;C;" AndAlso clicks = 1, "snapshot replacement from Click prevents stale release delivery")
For mode As Integer = 7 To 10
    w = MakeButton(): ResetCase mode
    input_MockKeyEvent INPUT_KEY_EVENT_RELEASE, FB.SC_F1, 0, 0
    input_MockKeyEvent INPUT_KEY_EVENT_RELEASE, FB.SC_F2, 0, 0
    gui_UpdateAll
    Require(trace = EventText("U", FB.SC_F1, 0), "release callback lifetime ends remaining delivery")
Next mode
Dim As Widget Ptr entry = textbox_Create("entry", "text", 10, 110, 180, 24, 0, 0)
Require(entry <> 0, "allocate textbox lifetime case")
gui_AddWidget entry
Require(button_SetKeyDownHandler(entry, @TestDown) = 0 AndAlso button_SetKeyUpHandler(entry, @TestUp) = 0, "wrong widget type rejected")
Require(textbox_SetKeyUpHandler(entry, @TestUp), "attach editor release")
gui_SetFocus entry: ResetCase 11
input_MockKeyEvent INPUT_KEY_EVENT_RELEASE, FB.SC_F1, 0, 0
input_MockKeyEvent INPUT_KEY_EVENT_RELEASE, FB.SC_F2, 0, 0
gui_UpdateAll
Require(trace = EventText("U", FB.SC_F1, 0) AndAlso gui_FindWidget("entry") = 0, "textbox release removal does not reuse freed editor data")
entry = textbox_Create("entry", "text", 10, 110, 180, 24, 0, 0)
Require(entry <> 0, "allocate editor reentry case")
gui_AddWidget entry
Require(textbox_SetKeyUpHandler(entry, @TestUp), "attach editor reentry release")
gui_SetFocus entry: ResetCase 16
input_MockKeyEvent INPUT_KEY_EVENT_RELEASE, FB.SC_F1, 0, 0
input_MockKeyEvent INPUT_KEY_EVENT_RELEASE, FB.SC_F2, 0, 0
gui_UpdateAll
Require(trace = EventText("U", FB.SC_F1, 0), "textbox release batch stops when callback replaces its input frame")
gui_ResetForTest
backend_Exit
Print "Button key events: PASS "; checks; " checks"
End 0
/' end of button_keyevents_smoke.bas '/
