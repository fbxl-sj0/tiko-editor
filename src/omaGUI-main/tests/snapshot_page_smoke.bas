/'
    Project: omaGUI
    ---------------

    File: snapshot_page_smoke.bas

    Targets:

        FreeBASIC FB dialect with a gfxlib2 or gfxlib3 desktop backend.

    Module API:

        Standalone snapshot regression with no exported API.

    Purpose:

        Verify snapshots capture the displayed frame and preserve drawing state.

    Responsibilities:

        - distinguish the displayed page from a partly drawn work page
        - check that snapshot capture restores the work page
        - verify complete clipped redraws across alternating work pages
        - check the retained single-page rendering path

    This file intentionally does NOT contain:

        - application widgets or interactive input
        - a general bitmap decoder
        - image comparison utilities
'/

#lang "fb"

#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Private Sub snapshot_Require(ByVal condition As Integer, ByRef message As Const String)
    If condition <> 0 Then Exit Sub
    backend_Exit()
    Print "snapshot page smoke failed: "; message
    End 1
End Sub

Private Function snapshot_FirstPixel(ByRef filePath As Const String) As ULong
    Dim As Integer fileNumber = FreeFile()
    Dim As UByte blueValue, greenValue, redValue

    snapshot_Require Open(filePath For Binary Access Read As #fileNumber) = 0, _
        "cannot read the snapshot"
    snapshot_Require Lof(fileNumber) >= 57, "snapshot has no first pixel"
    ' A BMP written by the backend has a 54-byte header and BGR pixel bytes.
    ' FreeBASIC binary file positions begin at one, so the first pixel is 55.
    Get #fileNumber, 55, blueValue
    Get #fileNumber, , greenValue
    Get #fileNumber, , redValue
    Close #fileNumber
    Return RGB(redValue, greenValue, blueValue)
End Function

Private Function snapshot_ReadBytes( _
    ByRef filePath As Const String, _
    ByRef fileBytes As String _
) As Integer
    ' Keep the allocation bounded; the smoke uses a 16-by-12 framebuffer.
    Const SNAPSHOT_MAX_BYTES As LongInt = 65536
    Dim As Integer fileNumber = FreeFile()
    Dim As LongInt fileLength

    fileBytes = ""
    If Open(filePath For Binary Access Read As #fileNumber) <> 0 Then _
        Return 0

    fileLength = LOF(fileNumber)
    If fileLength < 54 OrElse fileLength > SNAPSHOT_MAX_BYTES Then
        Close #fileNumber
        Return 0
    End If

    fileBytes = Space(CInt(fileLength))
    Get #fileNumber, 1, fileBytes
    If Err <> 0 Then
        Close #fileNumber
        fileBytes = ""
        Return 0
    End If

    Close #fileNumber
    Return -1
End Function

Dim As String filePath = ExePath() & "/snapshot_page_smoke.bmp"
Dim As String partialFrameFirst, partialFrameSecond
Dim As Integer workPage
Dim As Integer retainedPageResult

backend_Init 16, 12, BACKEND_HEADLESS_DRAWABLE
backend_Clear RGB(11, 22, 33)
backend_Flip()
backend_Clear RGB(44, 55, 66)
workPage = backend_GetWorkPage()
snapshot_Require backend_IsDoubleBuffered() <> 0, "double-buffer state was not reported"
backend_SaveSnapshot filePath
snapshot_Require snapshot_FirstPixel(filePath) = RGB(11, 22, 33), _
    "double-buffered capture did not use the displayed frame"
snapshot_Require backend_GetWorkPage() = workPage, "capture changed the work page"
snapshot_Require Point(0, 0) = RGB(44, 55, 66), "capture did not restore drawing state"

' Seed both pages with the same complete frame before exercising bounded swaps.
backend_Clear RGB(71, 93, 151)
backend_Flip(0)
backend_Clear RGB(71, 93, 151)

backend_SetClip 4, 4, 8, 4
backend_Clear RGB(191, 41, 57)
backend_ResetClip
backend_Flip(0)
backend_SaveSnapshot filePath
snapshot_Require snapshot_ReadBytes(filePath, partialFrameFirst) <> 0, _
    "cannot read the first clipped frame"

' The old front page is one update behind. Rebuild this complete region there
' before swapping it into view, as the Studio editor path does.
backend_SetClip 4, 4, 8, 4
backend_Clear RGB(191, 41, 57)
backend_ResetClip
backend_Flip(0)
backend_SaveSnapshot filePath
snapshot_Require snapshot_ReadBytes(filePath, partialFrameSecond) <> 0, _
    "cannot read the second clipped frame"
snapshot_Require Len(partialFrameFirst) = Len(partialFrameSecond) AndAlso _
    StrComp(partialFrameFirst, partialFrameSecond, 0) = 0, _
    "replaying the clipped region changed the displayed frame"

ScreenLock
retainedPageResult = backend_UseRetainedPage()
ScreenUnlock
snapshot_Require retainedPageResult <> 0, "cannot select the retained page"
snapshot_Require backend_IsDoubleBuffered() = 0, "retained page kept double buffering active"
backend_Clear RGB(77, 88, 99)
backend_SaveSnapshot filePath
snapshot_Require snapshot_FirstPixel(filePath) = RGB(77, 88, 99), _
    "retained capture did not use the drawn frame"
snapshot_Require Point(0, 0) = RGB(77, 88, 99), "retained capture changed drawing state"

snapshot_Require Kill(filePath) = 0, "cannot remove the private snapshot"
backend_Exit()
Print "snapshot page smoke passed"
End 0

/' end of snapshot_page_smoke.bas '/
