/'
    Project: omaGUI Tests
    File: unicode_native_input_smoke.bas
    Purpose: Check native Linux Unicode text delivery into an editor.
    Responsibilities: Preserve text order, avoid replay and respect byte limits.
    This file does not connect to a compositor or synthesize device input.
'/
#lang "fb"
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

#if defined(__FB_LINUX__) and not defined(__FB_JS__)
Declare Sub test_PostEvent Cdecl Alias "fb_hPostEvent"(ByVal eventValue As FB.Event Ptr)
Declare Sub test_PostKey Cdecl Alias "fb_hPostKey"(ByVal keyValue As Long)

Private Sub Require(ByVal condition As Integer, ByRef description As Const String)
    If condition Then Exit Sub
    Screen 0
    Print "unicode_native_input_smoke: FAIL "; description
    End 1
End Sub

Private Sub PostText(ByVal codepoint As Long)
    Dim As FB.Event eventValue
    eventValue.type = FB.EVENT_KEY_PRESS
    eventValue.scancode = 0
    eventValue.ascii = codepoint
    If codepoint > 0 AndAlso codepoint <= 255 Then test_PostKey(codepoint)
    test_PostEvent(@eventValue)
    eventValue.type = FB.EVENT_KEY_RELEASE
    test_PostEvent(@eventValue)
End Sub

ScreenControl FB.SET_DRIVER_NAME, "null"
backend_Init(400, 240, BACKEND_DISPLAY_ENABLED)
gui_Init()
Dim As Widget Ptr editor = textbox_Create("editor", "", 10, 10, 220, 90, -1, 0)
gui_AddWidget(editor)
gui_SynchronizeLayout()
gui_SetFocus(editor)
useMockMouse = 0
useMockKeys = 0
useMockText = 0
gui_UpdateAll()

Dim As String accented = Chr(&HC3, &HA9)
Dim As String chinese = Chr(&HE4, &HB8, &HAD)
Dim As String emoji = Chr(&HF0, &H9F, &H98, &H80)
PostText(Asc("q"))
gui_UpdateAll()
Require(textbox_GetText(editor) = "q", "ordinary ASCII input must remain usable")
textbox_SetText(editor, "", -1)
PostText(Asc("A"))
PostText(&HE9)
PostText(&H4E2D)
PostText(&H1F600)
PostText(Asc("z"))
gui_UpdateAll()
Require(textbox_GetText(editor) = "A" & accented & chinese & emoji & "z", _
    "mixed ASCII and Unicode text must retain event order")
gui_UpdateAll()
Require(textbox_GetText(editor) = "A" & accented & chinese & emoji & "z", _
    "legacy input must not replay after the Unicode batch")
PostText(Asc("b"))
' The legacy queue can be drained after SCREENEVENT polling while a new key
' arrives. Its event still belongs to the next frame and must not disappear.
Dim As String drainedKey = Inkey
Require(drainedKey = "b", "the fixture must simulate a drained legacy key")
gui_UpdateAll()
Require(textbox_GetText(editor) = "A" & accented & chinese & emoji & "zb", _
    "a later ASCII event must survive an earlier legacy queue drain")

textbox_SetText(editor, "", -1)
PostText(&HD800)
PostText(&H110000)
PostText(-1)
PostText(&H7F)
PostText(&H85)
PostText(&HE9)
gui_UpdateAll()
Require(textbox_GetText(editor) = accented, _
    "invalid scalars and control characters must not enter text")

' A compositor can deliver more press/release pairs than the public key-event
' snapshot holds. The text buffer must still retain one complete commit.
inputKeyEventLength = 0
inputKeyEventOverflow = 0
inputNativeTextLength = 0
inputNativeUseEventText = 0
Dim As FB.Event burstEvent
burstEvent.scancode = 0
burstEvent.ascii = &HE9
For characterIndex As Integer = 1 To 200
    burstEvent.type = FB.EVENT_KEY_PRESS
    input_CollectNativeKey(burstEvent)
    burstEvent.type = FB.EVENT_KEY_RELEASE
    input_CollectNativeKey(burstEvent)
Next characterIndex
Require(inputKeyEventOverflow <> 0, "the public key-event overflow must be reported")
Require(Len(input_NativeUnicodeFrameText()) = 400, _
    "a Unicode commit must survive key-event snapshot overflow")
inputKeyEventLength = 0
inputKeyEventOverflow = 0
inputNativeTextLength = 0
burstEvent.type = FB.EVENT_KEY_PRESS
For characterIndex As Integer = 1 To INPUT_NATIVE_TEXT_CAPACITY + 1
    input_CollectNativeKey(burstEvent)
Next characterIndex
Require(inputNativeTextLength = INPUT_NATIVE_TEXT_CAPACITY AndAlso inputKeyEventOverflow <> 0, _
    "the native text buffer must reject and report overflow")

gui_ResetForTest()
backend_Exit()
Screen 0
Print "unicode_native_input_smoke: passed"
End 0
#else
Print "unicode_native_input_smoke: skipped (Linux only)"
End 0
#endif

/' end of unicode_native_input_smoke.bas '/
