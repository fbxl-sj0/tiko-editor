/'
    Project: omaGUI tests
    File: browser_clipboard_smoke.bas
    Purpose: Exercise the compiled browser clipboard and textbox dispatch.
    Responsibilities: Expose a bounded command mailbox to the browser test driver.
    This file does not use an existing browser profile or a public service.
'/
#lang "fb"
#define OMAGUI_ENABLE_HOST_CLIPBOARD
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Dim Shared As Integer overrideCount
Private Function pasteOverride(ByVal w As Widget Ptr, ByVal keyCode As Integer) As Integer
    If keyCode <> FB.SC_V Then Return 0
    overrideCount += 1
    textbox_InsertAtSelection w, "override:" & clipboard_GetText()
    Return -1
End Function

backend_Init 640, 320
gui_Init
Dim As Widget Ptr editor = textbox_Create("editor", "start", 20, 20, 560, 90, 1, 1)
Dim As Widget Ptr other = textbox_Create("other", "other", 20, 130, 560, 60, 0, 0)
gui_AddWidget editor
gui_AddWidget other
gui_SetFocus editor
Dim As Integer commandValue, resultValue
Do
    commandValue = clipboard_BrowserScript("Module.clipboardCommand||0")
    clipboard_BrowserScript("Module.clipboardCommand=0")
    Select Case commandValue
    Case 1
        Dim As ZString Ptr valueText = clipboard_BrowserString("Module.clipboardValue||''")
        clipboard_SetText *valueText
    Case 2
        resultValue = clipboard_RequestText()
    Case 3
        resultValue = clipboard_PollText()
    Case 4
        clipboard_CancelRead
    Case 5
        resultValue = textbox_Paste(editor)
    Case 6
        gui_SetFocus other
    Case 7
        gui_SetFocus editor
        textbox_SetText editor, "start", -1
        textbox_SetSelectionRange editor, 0, 5
    Case 8
        textbox_SetText editor, "changed", -1
    Case 9
        resultValue = textbox_Undo(editor)
    Case 10
        resultValue = textbox_Copy(editor)
    Case 11
        textbox_SetReadOnly editor, -1
    Case 12
        textbox_SetReadOnly editor, 0
    Case 13
        resultValue = textbox_Cut(editor)
    Case 14
        textbox_SetSelectionRange editor, 1, 2
    Case 15
        ' fblint: disable-next-line FBL008 FBL-SEC-004 REASON: Exercise masking with fixed public fixture text.
        textbox_SetPasswordChar other, Asc("*")
        textbox_SetSelectionRange other, 0, 5
        resultValue = textbox_Copy(other)
    Case 16
        resultValue = textbox_Cut(other)
        ' fblint: disable-next-line FBL008 FBL-SEC-004 REASON: Restore the fixture's display mode.
        textbox_SetPasswordChar other, 0
    Case 17
        textbox_SetInputLimit editor, 4
    Case 18
        clipboard_SetText "a" & Chr(0) & "b"
    Case 19
        textbox_SetInputLimit editor, 0
        textbox_SetControlShortcutHandler editor, @pasteOverride
    Case 20
        clipboard_ClearLocal
    Case 21
        clipboard_SetHostEnabled 0
    Case 22
        clipboard_SetHostEnabled -1
    End Select
    backend_Clear RGB(240, 240, 240)
    gui_UpdateAll
    gui_RenderAll
    backend_Flip
    Dim As String cachedText = clipboard_GetText()
    Dim As String editorText = textbox_GetText(editor)
    Dim As String reportScript = "Module.clipboardReport={result:" & LTrim(Str(resultValue)) & _
        ",cached:UTF8ToString(" & LTrim(Str(Cast(UInteger, StrPtr(cachedText)))) & _
        "),editor:UTF8ToString(" & LTrim(Str(Cast(UInteger, StrPtr(editorText)))) & _
        "),overrides:" & LTrim(Str(overrideCount)) & "};"
    If commandValue <> 0 Then reportScript &= "Module.clipboardAck=" & LTrim(Str(commandValue)) & ";"
    clipboard_BrowserScript StrPtr(reportScript)
    Sleep 10, 1
Loop
' end of browser_clipboard_smoke.bas
