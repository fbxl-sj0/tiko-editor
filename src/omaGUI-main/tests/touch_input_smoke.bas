/'
    Project: omaGUI Tests
    File: touch_input_smoke.bas
    Purpose: Check bounded touch contacts and compatibility pointer behavior.
    Responsibilities: Exercise stable IDs, dispatch masks, and final release.
    This file intentionally does NOT contain:
        platform touch hardware setup.

    Targets: FreeBASIC fb dialect with the native omaGUI backend.
    Module API boundary: Standalone development checks for the behavior described above.
'/
#lang "fb"
#define OMAGUI_PORTABLE_ONLY
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Private Sub require_result(ByVal condition As Integer, ByVal message As String)
    If condition <> 0 Then Exit Sub
    backend_Exit
    Screen 0
    Print "touch_input_smoke: "; message
    End 1
End Sub

backend_Init 320, 200, BACKEND_HEADLESS_DRAWABLE
input_ResetForTest
input_MockMouse 1, 2, 0
input_MockTouch 0, 100, 50, 7
input_Update
require_result input_FrameActivity() <> 0, "initial sample is active"
require_result _
    (input_FrameActivityFlags() And INPUT_ACTIVITY_INITIAL) <> 0, _
    "initial sample has its own activity flag"
require_result _
    (input_FrameActivityFlags() And INPUT_ACTIVITY_TOUCH) <> 0, _
    "touch contact is not classified as mouse motion"
input_Update
require_result input_FrameActivity() = 0, "unchanged sample is idle"
require_result input_FrameActivityFlags() = 0, "unchanged sample has no activity flags"
Dim As Integer x, y, id
require_result input_TouchCount() = 1, "contact count"
require_result input_Touch(0, x, y, id) <> 0, "first contact"
require_result x = 100 AndAlso y = 50 AndAlso id = 7, "contact coordinates and ID"
require_result input_MouseX() = 100 AndAlso input_MouseY() = 50, "compatibility pointer position"
require_result (input_MouseButtons() And 1) <> 0, "compatibility pointer press"

Dim As InputVerticalScrollGesture scrollGesture
Dim As Integer scrollPosition = 100
input_ResetVerticalScrollGesture scrollGesture
require_result input_UpdateVerticalScrollGesture(scrollGesture, 0, 0, 320, 200, scrollPosition, 500) = 0, "touch down starts scroll tracking"
input_MockTouch 0, 100, 48, 7
input_Update
require_result input_UpdateVerticalScrollGesture(scrollGesture, 0, 0, 320, 200, scrollPosition, 500) = 0 AndAlso scrollPosition = 100, "small touch movement remains a tap"
input_MockTouch 0, 100, 50, 7
input_Update
require_result input_UpdateVerticalScrollGesture(scrollGesture, 0, 0, 320, 200, scrollPosition, 500) = 0 AndAlso scrollPosition = 100, "returning to origin remains a tap"

input_SetDispatchMask 0, -1
require_result input_TouchCount() = 0, "touch dispatch mask"
require_result input_Touch(0, x, y, id) = 0 AndAlso id = -1, "masked contact output"
input_SetDispatchMask -1, -1

input_MockTouchCount 0
input_Update
require_result input_FrameActivity() <> 0, "touch release is active"
require_result input_TouchCount() = 0, "contact release count"
require_result input_MouseX() = 100 AndAlso input_MouseY() = 50, "release position"
require_result (input_MouseButtons() And 1) = 0, "compatibility pointer release"

input_MockMouse 3, 4, 0
input_Update
require_result input_FrameActivity() <> 0, "pointer movement is active"
require_result _
    input_FrameActivityFlags() = INPUT_ACTIVITY_POINTER_MOTION, _
    "unpressed pointer movement is classified separately"
input_MockMouse 4, 4, 1
input_Update
require_result _
    (input_FrameActivityFlags() And INPUT_ACTIVITY_MOUSE_BUTTONS) <> 0, _
    "pointer press is not classified as motion alone"
input_Update
require_result input_FrameActivity() = 0, "stationary held pointer is idle"
input_MockMouse 5, 4, 1
input_Update
require_result _
    input_FrameActivityFlags() = INPUT_ACTIVITY_POINTER_MOTION AndAlso _
    input_MouseButtons() <> 0, _
    "held-button motion remains distinguishable from unpressed motion"
input_MockMouse 4, 4, 0
input_Update
require_result _
    (input_FrameActivityFlags() And INPUT_ACTIVITY_MOUSE_BUTTONS) <> 0, _
    "pointer release is classified as button activity"
input_Update
require_result input_FrameActivity() = 0, "stationary pointer is idle"
/'
    A completed native click may arrive after a sampled touch release. Replay
    must retain both edges, rather than letting that release erase the press.
'/
useMockMouse = 0
inputNativeButtonsInitialized = -1
inputTouchPointerActive = -1
inputTouchPointerX = 100
inputTouchPointerY = 50
input_QueuePointerEvent 150, 75, 1
input_QueuePointerEvent 150, 75, 0
input_Update
require_result input_MouseX() = 150 AndAlso input_MouseY() = 75, "queued click position wins"
require_result (input_MouseButtons() And 1) <> 0, "queued press survives touch release"
input_Update
require_result (input_MouseButtons() And 1) = 0, "queued native release survives"
require_result inputTouchPointerActive = 0 AndAlso inputTouchPointerId = -1, "no stale compatibility release"

/'
    Native touch can also expose a mouse press. Its contact remains visible
    between queued edges. That duplicate contact must neither release the
    button early nor move the pointer to an old compatibility position.
'/
input_ResetForTest
useMockMouse = 0
inputNativeButtonsInitialized = -1
inputNativeX = 150
inputNativeY = 75
inputNativeButtons = 1
input_MockTouch 0, 150, 75, 17
input_QueuePointerEvent 150, 75, 1
input_Update
require_result (input_MouseButtons() And 1) <> 0, "mirrored native press"
For heldFrame As Integer = 1 To 3
    input_Update
    require_result input_MouseX() = 150 AndAlso input_MouseY() = 75, "mirrored contact retains native position"
    require_result (input_MouseButtons() And 1) <> 0, "mirrored contact retains native hold"
Next heldFrame
input_MockTouchCount 0
inputNativeButtons = 0
input_QueuePointerEvent 150, 75, 0
input_Update
require_result input_MouseX() = 150 AndAlso input_MouseY() = 75, "mirrored native release position"
require_result (input_MouseButtons() And 1) = 0, "mirrored native release"

gui_Init
input_ResetForTest
Dim As Widget Ptr nativeButton = button_Create("native-touch", "Native touch", 110, 60, 80, 30)
require_result nativeButton <> 0, "native button allocation"
gui_AddWidget nativeButton
gui_SynchronizeLayout
useMockMouse = 0
inputNativeButtonsInitialized = -1
inputNativeX = 150
inputNativeY = 75
inputNativeButtons = 1
input_MockTouch 0, 150, 75, 17
input_QueuePointerEvent 150, 75, 1
gui_UpdateAll
require_result gui_ButtonPressed("native-touch") = 0, "native button waits for release"
For buttonHeldFrame As Integer = 1 To 3
    gui_UpdateAll
    require_result gui_ButtonPressed("native-touch") = 0, "native button does not activate during hold"
Next buttonHeldFrame
' The original finger lifts while another contact remains. It must not become
' a second compatibility press after the native release activates the button.
input_MockTouch 0, 250, 160, 18
inputNativeButtons = 0
input_QueuePointerEvent 150, 75, 0
gui_UpdateAll
require_result gui_ButtonPressed("native-touch") <> 0, "native button activates on release"
gui_UpdateAll
require_result (input_MouseButtons() And 1) = 0, "remaining finger cannot claim native gesture"
require_result gui_ButtonPressed("native-touch") = 0, "native button activates once"
input_MockTouchCount 0
gui_UpdateAll
' Once every native contact ends, a touch-only source may own a new gesture.
input_MockTouch 0, 150, 75, 19
gui_UpdateAll
require_result (input_MouseButtons() And 1) <> 0, "later touch-only gesture can press"
input_MockTouchCount 0
gui_UpdateAll
require_result gui_ButtonPressed("native-touch") <> 0, "later touch-only gesture can activate"
gui_ResetForTest

' Press, motion and release can all arrive while one GUI frame is drawing.
' Keep one held motion between the edges so a scroll gesture sees distance.
input_ResetForTest
useMockMouse = 0
inputNativeButtonsInitialized = -1
inputNativeButtons = 1
input_QueuePointerEvent 100, 80, 1
input_QueuePointerMove 100, 70
input_QueuePointerMove 100, 30
inputNativeButtons = 0
input_QueuePointerEvent 100, 30, 0
Dim gesture As InputVerticalScrollGesture
scrollPosition = 100
input_Update
require_result input_UpdateVerticalScrollGesture(gesture, 0, 0, 320, 200, scrollPosition, 300) = 0, "queued drag press"
input_Update
require_result input_UpdateVerticalScrollGesture(gesture, 0, 0, 320, 200, scrollPosition, 300) <> 0, "queued drag motion"
require_result scrollPosition = 150, "queued drag scroll distance"
input_Update
require_result input_UpdateVerticalScrollGesture(gesture, 0, 0, 320, 200, scrollPosition, 300) <> 0, "queued drag release"
input_ResetForTest
backend_Exit
Print "touch_input_smoke: PASS"
End 0

/' end of touch_input_smoke.bas '/
