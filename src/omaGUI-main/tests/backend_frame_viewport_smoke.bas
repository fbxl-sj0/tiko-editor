/'
    Project: omaGUI Test Suite
    --------------------------

    File: backend_frame_viewport_smoke.bas

    Purpose:

        Verify frame-scoped drawable-size sampling and mode invalidation.

    Responsibilities:

        - verify repeated viewport consumers share one frame sample
        - verify a screen-depth transition refreshes the frame sample
        - verify calls outside a frame return to live sampling

    This file intentionally does NOT contain:

        - window-manager resize automation
        - timing or performance thresholds
        - application-specific layout checks
'/

#lang "fb"

#define OMAGUI_PORTABLE_ONLY
#define OMAGUI_IMPLEMENTATION
#define OMAGUI_PROFILE_BACKEND
#include once "../omaGUI.bi"

Private Sub backendFrameViewport_Fail( _
    ByVal messageText As String, ByVal exitCode As Integer _
)
    backend_EndFrame
    backend_Exit
    Print "backend frame viewport smoke failed: " & messageText
    End exitCode
End Sub

Dim As Integer viewportHeight
Dim As Integer viewportWidth

backend_Init _
    320, 240, BACKEND_HEADLESS_DRAWABLE, BACKEND_WINDOW_FIXED, _
    BACKEND_COLOR_DEPTH_TRUE_COLOR
backend_ProfileResetViewportReadCount

backend_BeginFrame
backend_GetSize viewportWidth, viewportHeight
If viewportWidth <> 320 OrElse viewportHeight <> 240 Then _
    backendFrameViewport_Fail("initial drawable size was not retained", 1)

backend_Clear RGB(12, 34, 56)
backend_GetSize viewportWidth, viewportHeight
If backend_ProfileGetViewportReadCount() <> 1 Then _
    backendFrameViewport_Fail("frame consumers sampled more than once", 2)

If backend_SetColorDepth(BACKEND_COLOR_DEPTH_256_COLOR) = 0 Then _
    backendFrameViewport_Fail("could not change drawable color depth", 3)
backend_GetSize viewportWidth, viewportHeight
If viewportWidth <> 320 OrElse viewportHeight <> 240 Then _
    backendFrameViewport_Fail("mode transition changed the drawable size", 4)
If backend_ProfileGetViewportReadCount() <> 2 Then _
    backendFrameViewport_Fail("mode change did not invalidate the frame sample", 5)

backend_EndFrame
backend_GetSize viewportWidth, viewportHeight
If backend_ProfileGetViewportReadCount() <> 3 Then _
    backendFrameViewport_Fail("outside-frame read did not sample live size", 6)

backend_Exit
Print "backend frame viewport smoke OK"
End 0

/' end of backend_frame_viewport_smoke.bas '/
