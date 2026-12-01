/'
    Project: omaGUI qualification
    File: navigation_profile_smoke.bas
    Targets: FreeBASIC fb with the optional navigation profile.
    Module API: Standalone navigation and viewport qualification program.
    Purpose: Exercise navigation, scaled clipping and container sizing.
    Responsibilities: Test public behavior on a drawable null driver.
    This file intentionally does NOT contain:
        - a visible desktop window
        - input from a physical controller
'/
#lang "fb"
#define OMAGUI_NAVIGATION_EXTENSIONS
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Dim Shared As Integer checks
Dim Shared As Integer navigationIdleUpdateCalls
Private Sub countNavigationIdleUpdate(ByVal w As Widget Ptr)
    navigationIdleUpdateCalls += 1
End Sub
Sub require(ByVal condition As Integer, ByVal description As String)
    checks += 1
    If condition = 0 Then
        ' Return output to the console before reporting a drawable-mode failure.
        Screen 0
        Print "NAVIGATION_FAIL "; description
        End 1
    End If
End Sub

backend_SetDisplayOptions 0, 60
backend_Init 320, 200, BACKEND_HEADLESS_DRAWABLE
gui_Init
input_ResetForTest

' Exercise the real focus layout with synthetic keyboard observations. The
' drawable null driver cannot report a compositor keyboard of its own.
Dim As Widget Ptr overlayEditor = textbox_Create("overlay_editor", "abc", 8, 150, 180, 30, 0, 0)
require overlayEditor <> 0, "overlay editor allocation"
gui_AddWidget overlayEditor
gui_SetFocus overlayEditor
gui_SynchronizeLayout
gui_ResponsiveFocusVisibleForKeyboard 0, 0
Sleep 300, 1
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 8, "overlay keyboard brings standalone editor to top"
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 8, "overlay pan does not accumulate"
gui_ResponsiveFocusVisibleForKeyboard -1, 0
gui_SynchronizeLayout
require overlayEditor->ay = 150, "unknown desktop keyboard does not move editor"
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SetViewportSize 320, 160
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 8, "small viewport shrink can still leave a keyboard overlay"

require backend_NormalizeKeyboardOcclusionTop(-1, 1, 160, 0, 160, 160) = 160, "known empty overlap marks reserved viewport"
require backend_NormalizeKeyboardOcclusionTop(-2, 1, 160, 0, 160, 160) = -1, "unknown visibility cannot confirm empty overlap"
require backend_NormalizeKeyboardOcclusionTop(-1, 1, 0, 0, 160, 160) = -1, "legacy zero bounds remain unknown"
require backend_NormalizeKeyboardOcclusionTop(0, 1, 160, 0, 160, 160) = -1, "hidden keyboard cannot confirm reservation"
require backend_NormalizeKeyboardOcclusionTop(-1, 0, 160, 0, 160, 160) = -1, "unavailable keyboard cannot confirm reservation"
require backend_NormalizeKeyboardOcclusionTop(-1, 1, 320, 0, 320, 160) = 160, "reserved viewport scales to logical height"
require backend_NormalizeKeyboardOcclusionTop(-1, 1, 161, 0, 160, 160) = -1, "empty overlap outside drawable is rejected"
require backend_NormalizeKeyboardOcclusionTop(-1, 1, 80, 80, 160, 160) = 80, "positive overlap keeps its measured limit"
gui_ResponsiveFocusVisibleForKeyboard -1, -1, 0, 160
gui_SynchronizeLayout
require overlayEditor->ay = 126, "measured small reservation uses actual viewport"
gui_ResponsiveFocusVisibleForKeyboard -1, -1, 0, 160
gui_SynchronizeLayout
require overlayEditor->ay = 126, "measured reservation pan does not accumulate"
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SetViewportSize 320, 200
gui_SynchronizeLayout
gui_ResponsiveFocusVisibleForKeyboard 0, 0
Sleep 300, 1
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SetViewportSize 320, 100
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 66, "resized viewport uses its actual height"
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SetViewportSize 320, 200
gui_SynchronizeLayout
require overlayEditor->ay = 150, "closing keyboard restores standalone geometry"
gui_ResponsiveFocusVisibleForKeyboard 0, 0
Sleep 300, 1
gui_ResponsiveFocusVisibleForKeyboard 0, 0

' A compositor configure can precede its keyboard visibility observation.
' Keep the last settled full height during that short callback gap.
gui_SetViewportSize 320, 100
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 66, "pending resize retains keyboard reservation baseline"
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SynchronizeLayout
Sleep 300, 1
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 8, "settled shorter window establishes its own baseline"
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SetViewportSize 320, 200
gui_SynchronizeLayout
gui_ResponsiveFocusVisibleForKeyboard 0, 0
Sleep 300, 1
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SetViewportSize 320, 100
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 66, "keyboard reservation before rotation"
gui_SetViewportSize 200, 250
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 150, "rotated reserved viewport does not become an overlay"
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 150, "rotated keyboard pan does not accumulate"
gui_SetViewportSize 256, 120
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 86, "scaled reserved viewport uses its actual height"
gui_SetViewportSize 320, 200
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 8, "restored full viewport can use keyboard overlay fallback"
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SynchronizeLayout
Sleep 300, 1
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SetViewportSize 320, 100
gui_ResponsiveFocusVisibleForKeyboard 0, 0, -1
Sleep 300, 1
gui_ResponsiveFocusVisibleForKeyboard 0, 0, -1
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 66, "pending keyboard request preserves baseline past resize settle time"
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SynchronizeLayout
Sleep 300, 1
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 8, "completed keyboard request allows a new settled baseline"
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SetViewportSize 320, 200
gui_SynchronizeLayout
gui_ResponsiveFocusVisibleForKeyboard 0, 0
Sleep 300, 1
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SetViewportSize 300, 100
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayEditor->ay = 8, "window resize is not mistaken for keyboard space"
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SetViewportSize 320, 200
gui_SynchronizeLayout
gui_RemoveWidget "overlay_editor"

' Simulate the measured panel limit while exercising real public size and
' drawing-coordinate APIs. The null driver has no native panel of its own.
Dim As Integer layoutWidth, layoutHeight, canvasWidth, canvasHeight
Dim As Integer canvasLeft, canvasTop, canvasRight, canvasBottom
backend_LayoutHeight = 100
backend_GetSize layoutWidth, layoutHeight
backend_GetCanvasSize canvasWidth, canvasHeight
require layoutWidth = 320 AndAlso layoutHeight = 100, "keyboard reserves layout height"
require canvasWidth = 320 AndAlso canvasHeight = 200, "keyboard preserves complete canvas"
require backend_NavigationBounds(10, 50, 19, 59, canvasLeft, canvasTop, canvasRight, canvasBottom), "canvas bounds remain available"
' This fixture selects a 60 percent display scale above: ten logical rows
' still occupy six physical rows after reserving keyboard layout space.
require canvasTop = 30 AndAlso canvasBottom = 35, "keyboard layout does not stretch drawing coordinates"
Dim As BackendDisplayState keyboardDisplay
require backend_CaptureDisplay(keyboardDisplay), "capture display with reserved keyboard space"
require keyboardDisplay.width = 192 AndAlso keyboardDisplay.height = 120, "display snapshot retains physical dimensions"
require backend_SetColorDepth(16), "change depth with reserved keyboard space"
Dim As Integer modeWidth, modeHeight, modeDepth
ScreenInfo modeWidth, modeHeight, modeDepth
require modeWidth = 192 AndAlso modeHeight = 120 AndAlso modeDepth = 16, "depth change preserves physical drawable"
require backend_RestoreDisplay(keyboardDisplay), "restore captured display with reserved keyboard space"
ScreenInfo modeWidth, modeHeight, modeDepth
require modeWidth = 192 AndAlso modeHeight = 120 AndAlso modeDepth = 32, "restored mode preserves physical drawable"
backend_GetCanvasSize canvasWidth, canvasHeight
require canvasWidth = 320 AndAlso canvasHeight = 200, "mode restoration preserves logical canvas"
backend_SetResponsiveDisplay 0
backend_GetSize layoutWidth, layoutHeight
require layoutWidth = 320 AndAlso layoutHeight = 200, "disabling responsive display restores complete layout"

Dim As Widget Ptr overlayWindow = subwindow_Create("overlay_window", "Window", 0, 10, 250, 180, 0)
Dim As Widget Ptr windowEditor = textbox_Create("window_editor", "abc", 8, 140, 180, 30, 0, 0)
require overlayWindow <> 0 AndAlso windowEditor <> 0, "window editor allocation"
gui_AddWidget overlayWindow: gui_AddWidget windowEditor
gui_SetParent windowEditor, overlayWindow
gui_SetFocus windowEditor
gui_SynchronizeLayout
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require windowEditor->ay = 8, "overlay keyboard brings window editor to top"
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SynchronizeLayout
require windowEditor->ay = 150 AndAlso overlayWindow->ay = 10, "closing keyboard restores window geometry"
windowEditor->y = 240
overlayWindow->content_height = 300
gui_SynchronizeLayout
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
gui_ResponsiveFocusVisibleForKeyboard -1, -1
gui_SynchronizeLayout
require overlayWindow->content_scroll_y > 0 AndAlso windowEditor->ay = 8, _
    "overlay pan follows a scrolled window editor"
gui_ResponsiveFocusVisibleForKeyboard 0, 0
gui_SynchronizeLayout
require overlayWindow->ay = 10 AndAlso windowEditor->ay >= overlayWindow->ay, _
    "closing keyboard restores scrolled window"
gui_RemoveWidget "overlay_window"

Dim As Widget Ptr navigationUpdateProbe = gui_CreateWidgetBase()
require navigationUpdateProbe <> 0, "navigation update probe allocation"
navigationUpdateProbe->name = "navigation_update_probe"
navigationUpdateProbe->w = 1
navigationUpdateProbe->h = 1
navigationUpdateProbe->update = @countNavigationIdleUpdate
gui_AddWidget navigationUpdateProbe
gui_UpdateAll()
require navigationIdleUpdateCalls = 1, "initial navigation frame updates widgets"
input_MockGamepad 0, 0, 0.8, 0
gui_UpdateAll(0)
require navigationIdleUpdateCalls = 2, _
    "controller movement keeps static-screen callbacks active"
gui_UpdateAll(0)
require navigationIdleUpdateCalls = 3, _
    "held controller input keeps repeat callbacks active"
input_MockGamepad 0, 0, 0, 0
gui_UpdateAll(0)
require navigationIdleUpdateCalls = 4, _
    "controller release retains the navigation update path"
gui_RemoveWidgetPtr navigationUpdateProbe
navigationUpdateProbe = 0
Dim As Widget Ptr scopeRoot = gui_BeginInputScope("scopeRoot", 0, 0, 320, 200)
require scopeRoot <> 0, "scopeRoot allocation"
Dim As Widget Ptr first = button_Create("first", "First", 10, 10, 80, 30)
Dim As Widget Ptr secondButton = button_Create("secondButton", "Second", 100, 10, 80, 30)
gui_AddWidget first: gui_AddWidget secondButton
require gui_ResponsivePanForFocus(55, 44, 73) = 30, "keyboard pan fits the focused field"
require gui_ResponsivePanForFocus(55, 44, 200) = 0, "keyboard pan clears when the viewport grows"
require gui_ResponsivePanForFocus(55, 200, 73) = 55, "oversized field keeps its top visible"
require gui_ResponsivePanForFocus(-1, 44, 73) = 0, "negative field position does not pan"
gui_SynchronizeLayout
gui_ResponsivePanY = 7
gui_SynchronizeLayout
require scopeRoot->ay = -7 AndAlso first->ay = 3, "viewport pan moves parent and child together"
gui_ResponsivePanY = 0
gui_SynchronizeLayout
require scopeRoot->ay = 0 AndAlso first->ay = 10, "viewport pan restores design geometry"
gui_SetFocusable first, 1: gui_SetFocusable secondButton, 2
gui_SetFocusNeighbor first, INPUT_ACTION_RIGHT, secondButton
gui_SetDirectionalFocus -1
gui_FocusFirst
gui_EndInputScopeBuild
gui_UpdateAll
require gui_GetFocus() = first, "explicit focus order"
require first->parent = scopeRoot AndAlso secondButton->parent = scopeRoot, "scopeRoot membership"
input_MockGamepad 0, FB.XPAD_DPAD_RIGHT
gui_UpdateAll
require gui_GetFocus() = secondButton, "controller neighbor"
input_MockGamepad 0, 0: gui_UpdateAll
input_MockGamepad FB.XPAD_BUTTON_A, 0: gui_UpdateAll
require gui_ButtonPressed("secondButton"), "controller activation survives widget update"
require input_ActionPressed(INPUT_ACTION_ACCEPT) = 0, "action consumed once"
input_MockGamepad 0, 0: gui_UpdateAll
require gui_ButtonPressed("secondButton") = 0, "activation resets next frame"
input_MockTouchCount 1
input_MockTouch 0, 20, 20, 42
gui_UpdateAll
require input_TouchPhase(0) = INPUT_TOUCH_BEGAN AndAlso input_TouchId(0) = 42, "touch identity begins"
input_MockTouch 0, 25, 20, 42
gui_UpdateAll
require input_TouchPhase(0) = INPUT_TOUCH_MOVED, "touch moves"
input_MockTouchCount 0
gui_UpdateAll
require input_TouchCount() = 1 AndAlso input_TouchPhase(0) = INPUT_TOUCH_ENDED, "touch ending survives one frame"
require input_MouseButtons() = 0 AndAlso input_PrimaryTouchIndex() = -1, "ended touch does not hold pointer"
gui_UpdateAll
require input_TouchCount() = 0, "ending record expires"
gui_SetFocus first
gui_RemoveWidget "secondButton"
input_MockGamepad 0, FB.XPAD_DPAD_RIGHT: gui_UpdateAll
require gui_GetFocus() = first, "removed neighbor is safe"
Dim As Widget Ptr listWidget = listbox_Create("controller_list", 10, 40, 180, 120)
gui_SetParent listWidget, scopeRoot
gui_AddWidget listWidget
For itemIndex As Integer = 0 To 9
    listbox_AddItem listWidget, "Item " & itemIndex
Next
gui_SetFocus listWidget
input_MockGamepad 0, 0
input_MockMouse 20, 80, 1
gui_UpdateAll
input_MockMouse 20, 0, 1
gui_UpdateAll
input_MockMouse 20, 0, 0
gui_UpdateAll
Dim As ListBoxData Ptr touchListData = listWidget->data
require touchListData->scroll_top >= 2, "touch swipe scrolls list"
require listbox_GetActivationCount(listWidget) = 0, "swipe does not activate row"
input_MockMouse 20, 80, 1: gui_UpdateAll
input_MockMouse 20, 80, 0: gui_UpdateAll
require listbox_GetActivationCount(listWidget) = 1, "row tap activates once"
Dim As Integer selectedBefore = touchListData->selected_index
input_MockGamepad 0, FB.XPAD_DPAD_DOWN: gui_UpdateAll
require touchListData->selected_index = selectedBefore + 1, "controller moves list selection"
input_MockGamepad 0, 0: gui_UpdateAll
input_MockKey KEY_UP, -1: gui_UpdateAll
require touchListData->selected_index = selectedBefore, "keyboard moves list once"
input_MockKey KEY_UP, 0: gui_UpdateAll
gui_SetDefaultButton first
input_MockGamepad FB.XPAD_BUTTON_A, 0: gui_UpdateAll
require gui_ButtonPressed("first"), "list controller acceptance uses default command"

Dim As Widget Ptr container = layout_Create("row", 0, 50, 300, 60, GUI_LAYOUT_ROW, 5, 5)
gui_AddWidget container
Dim As Widget Ptr child = button_Create("child", "Child", 0, 0, 20, 20)
gui_AddWidget child: gui_SetParent child, container
gui_SetPreferredSize child, 20, 20
gui_SetMinimumSize child, 10, 10
gui_SetLayoutWeight child, 1
layout_Apply container
require child->x = 5 AndAlso child->w = 290, "weighted row placement"
require layout_HasOverflow(container) = 0, "row fits"
child->layout_weight = 65536
layout_Apply container
require layout_HasOverflow(container), "invalid direct metadata rejected"

Dim As Integer logicalW, logicalH, physicalW, physicalH
backend_GetSize logicalW, logicalH: ScreenInfo physicalW, physicalH
require logicalW = 320 AndAlso logicalH = 200, "logical dimensions retained"
require physicalW = 192 AndAlso physicalH = 120, "physical scale applied"
require backend_PhysicalToLogicalX(physicalW - 1) = 319, "pointer right endpoint"
require backend_PhysicalToLogicalY(physicalH - 1) = 199, "pointer bottom endpoint"
require backend_PhysicalToLogicalX(0) = 1, "downscaled pointer matches drawn pixel"
require backend_PhysicalToLogicalX(-1) = -1, "pointer outside surface"

Dim As Integer mappedStart, mappedExtent
require backend_MapTextInputAxis(20, 40, 240, 360, mappedStart, mappedExtent), "text input high DPI"
require mappedStart = 30 AndAlso mappedExtent = 60, "text input canvas position"
require backend_MapTextInputAxis(10, 1, 320, 192, mappedStart, mappedExtent), "text input downscale"
require mappedStart = 6 AndAlso mappedExtent = 1, "narrow text input remains addressable"
require backend_MapTextInputAxis(239, 2, 240, 360, mappedStart, mappedExtent) = 0, "text input bounds"
require mappedStart = 0 AndAlso mappedExtent = 0, "invalid text input is cleared"
backend_Clear RGB(0,0,0)
backend_SetClip 40, 40, 80, 60
backend_Rect 0, 0, 320, 200, RGB(255,0,0), 1
backend_ResetClip
Window: View Screen
require (Point(10,10) And &hFFFFFF) = 0, "clip protects exterior"
require (Point(40,40) And &hFFFFFF) = &hFF0000, "clipped logical drawing reaches interior"
backend_NavigationClip 0, 0, 319, 199
Dim As Integer textWidth = backend_GetTextWidth("Test")
backend_SetTextScale 2
require backend_GetTextWidth("Test") = textWidth * 2, "large text metrics"
require backend_GetTextHeight() = 28, "large text line height"
gui_ResetForTest
backend_Exit

' Fullscreen keeps the physical surface size and scales the logical viewport.
backend_SetDisplayOptions -1, 150
Dim As Integer fullscreenWidth = 720, fullscreenHeight = 1280
Dim As UInteger fullscreenFlags = 0
backend_NavigationCreate fullscreenWidth, fullscreenHeight, fullscreenFlags
require (fullscreenFlags And BACKEND_WINDOW_FULLSCREEN) <> 0, "fullscreen option sets backend flag"
require (fullscreenFlags And BACKEND_WINDOW_RESIZABLE) = 0, "fullscreen option does not select resizable mode"
require fullscreenWidth = 720 AndAlso fullscreenHeight = 1280, "fullscreen keeps physical dimensions"
require omagui_nav_logical_w = 480 AndAlso omagui_nav_logical_h = 853, "fullscreen scale changes logical dimensions"
require backend_PhysicalToLogicalX(1) = 1, "upscaled pointer matches drawn pixel"

backend_SetDisplayOptions 0, 50
fullscreenWidth = 720: fullscreenHeight = 1280
fullscreenFlags = BACKEND_WINDOW_FULLSCREEN
backend_NavigationCreate fullscreenWidth, fullscreenHeight, fullscreenFlags
require fullscreenWidth = 720 AndAlso fullscreenHeight = 1280, "explicit fullscreen keeps physical dimensions"
require omagui_nav_logical_w = 1440 AndAlso omagui_nav_logical_h = 2560, "small fullscreen scale expands logical dimensions"
require backend_PhysicalToLogicalX(719) = 1439, "fullscreen pointer reaches right edge"

backend_SetDisplayOptions 0, 100
fullscreenWidth = 720: fullscreenHeight = 1280
fullscreenFlags = BACKEND_WINDOW_FILL Or BACKEND_WINDOW_RESIZABLE
backend_NavigationCreate fullscreenWidth, fullscreenHeight, fullscreenFlags
require fullscreenWidth = 720 AndAlso fullscreenHeight = 1280, "display-sized window keeps physical dimensions"
require (fullscreenFlags And BACKEND_WINDOW_RESIZABLE) <> 0, "display-sized window stays resizable"
require (fullscreenFlags And BACKEND_WINDOW_FULLSCREEN) = 0, "display-sized window stays under compositor control"

Print "NAVIGATION_CONTRACT_PASS checks="; checks
End 0
' end of navigation_profile_smoke.bas
