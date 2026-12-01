/'
    Project: omaGUI render tests
    File: textbox_row_damage_smoke.bas
    Purpose: Verify bounded TextBox damage and clipped replay.
    Responsibilities: Check same-line edits, nearby cursor movement, revision
        tracking, exact framebuffer output, and safe conservative fallbacks.
    This file intentionally does NOT contain: IDE policy or network benchmarks.

    The smoke runs on omaGUI's drawable headless backend and owns its framebuffer.
    Test rendering and image capture run on the same graphics-owning thread.
'/
#lang "fb"
#define OMAGUI_PORTABLE_ONLY
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"
#include once "crt/string.bi"

Private Const ROW_DAMAGE_SMOKE_WIDTH As Integer = 320
Private Const ROW_DAMAGE_SMOKE_HEIGHT As Integer = 200
Private Const ROW_DAMAGE_SMOKE_BACKGROUND As ULong = RGB(23, 31, 39)

Private Sub Fail(ByRef messageText As Const String)
    gui_ResetForTest
    backend_Exit
    Print "textbox row damage smoke failed: "; messageText
    End 1
End Sub

Private Sub RenderFullScene()
    ScreenLock
    backend_ResetClip
    backend_Clear ROW_DAMAGE_SMOKE_BACKGROUND
    gui_SynchronizeLayout
    gui_RenderAllResolved
    ScreenUnlock 1, 0
End Sub

Private Sub RenderClippedScene( _
    ByVal x As Integer, ByVal y As Integer, _
    ByVal widthValue As Integer, ByVal heightValue As Integer _
)
    ScreenLock
    backend_SetClip x, y, widthValue, heightValue
    backend_Clear ROW_DAMAGE_SMOKE_BACKGROUND
    gui_SynchronizeLayout
    gui_RenderAllResolved
    backend_ResetClip
    ScreenUnlock 1, 0
End Sub

backend_Init ROW_DAMAGE_SMOKE_WIDTH, ROW_DAMAGE_SMOKE_HEIGHT, _
    BACKEND_HEADLESS_DRAWABLE, 0, BACKEND_COLOR_DEPTH_TRUE_COLOR
gui_Init

Dim As Widget Ptr editor = textbox_Create( _
    "row_damage_editor", "PRINT 1" & Chr(10) & "PRINT 2", _
    12, 12, 280, 150, -1, 0, TEXTBOX_SCROLLBAR_ALWAYS _
)
If editor = 0 Then Fail "editor allocation"
gui_AddWidget editor
textbox_SetSyntaxMode editor, TEXTBOX_SYNTAX_FREEBASIC
textbox_SetSyntaxSemanticLookup editor, 0
textbox_SetLineNumbers editor, -1
If textbox_SetCursorPosition(editor, 3) = 0 Then _
    Fail "initial caret placement"
gui_SetFocus editor
gui_UpdateAll
Cast(TextBoxData Ptr, editor->data)->caret_visible = 0
RenderFullScene

Dim As Any Ptr referenceImage = ImageCreate( _
    ROW_DAMAGE_SMOKE_WIDTH, ROW_DAMAGE_SMOKE_HEIGHT, 0, 32 _
)
Dim As Any Ptr actualImage = ImageCreate( _
    ROW_DAMAGE_SMOKE_WIDTH, ROW_DAMAGE_SMOKE_HEIGHT, 0, 32 _
)
If referenceImage = 0 OrElse actualImage = 0 Then _
    Fail "framebuffer image allocation"
Dim As Integer imageWidth, imageHeight, imageBytesPerPixel, imagePitch
Dim As Any Ptr referencePixels, actualPixels
If ImageInfo( _
    referenceImage, imageWidth, imageHeight, imageBytesPerPixel, imagePitch, _
    referencePixels _
) <> 0 OrElse ImageInfo( _
    actualImage, imageWidth, imageHeight, imageBytesPerPixel, imagePitch, actualPixels _
) <> 0 Then Fail "framebuffer image access"
If imageWidth <> ROW_DAMAGE_SMOKE_WIDTH OrElse _
   imageHeight <> ROW_DAMAGE_SMOKE_HEIGHT OrElse _
   imageBytesPerPixel < 1 OrElse imageBytesPerPixel > 4 OrElse _
   imagePitch < imageWidth * imageBytesPerPixel Then _
    Fail "unexpected framebuffer image layout"

Dim As String previousObservation = textbox_GetRenderObservation(editor)
If textbox_InsertAtSelection(editor, "42") = 0 Then _
    Fail "same-line source edit"
Dim As String nextObservation = textbox_GetRenderObservation(editor)
Dim As Integer damageX, damageY, damageWidth, damageHeight
If textbox_GetCursorRowRenderDamage( _
    editor, previousObservation, nextObservation, _
    damageX, damageY, damageWidth, damageHeight _
) = 0 Then Fail "same-line edit was not bounded to its row"
If damageX <> editor->ax OrElse damageWidth <> editor->w OrElse _
   damageHeight <= 0 OrElse damageHeight >= editor->h OrElse _
   damageY < editor->ay OrElse _
   damageY + damageHeight > editor->ay + editor->h Then _
    Fail "same-line damage bounds"
RenderClippedScene damageX, damageY, damageWidth, damageHeight
Get (0, 0)-(ROW_DAMAGE_SMOKE_WIDTH - 1, ROW_DAMAGE_SMOKE_HEIGHT - 1), actualImage
RenderFullScene
Get (0, 0)-(ROW_DAMAGE_SMOKE_WIDTH - 1, ROW_DAMAGE_SMOKE_HEIGHT - 1), referenceImage
Dim As Integer firstDifferentX = -1
Dim As Integer firstDifferentY = -1
Dim As Const UByte Ptr referenceBytes = referencePixels
Dim As Const UByte Ptr actualBytes = actualPixels
Dim As Integer pixelBytes = imageBytesPerPixel
For pixelY As Integer = 0 To imageHeight - 1
    For pixelX As Integer = 0 To imageWidth - 1
        Dim As Integer pixelOffset = pixelY * imagePitch + pixelX * pixelBytes
        If memcmp(referenceBytes + pixelOffset, _
            actualBytes + pixelOffset, pixelBytes) <> 0 Then
            firstDifferentX = pixelX
            firstDifferentY = pixelY
            Exit For
        End If
    Next pixelX
    If firstDifferentX >= 0 Then Exit For
Next pixelY
If firstDifferentX >= 0 Then
    Dim As Integer firstX = ROW_DAMAGE_SMOKE_WIDTH
    Dim As Integer firstY = ROW_DAMAGE_SMOKE_HEIGHT
    Dim As Integer lastX = -1
    Dim As Integer lastY = -1
    For pixelY As Integer = 0 To imageHeight - 1
        For pixelX As Integer = 0 To imageWidth - 1
            Dim As Integer pixelOffset = pixelY * imagePitch + pixelX * pixelBytes
            If memcmp(referenceBytes + pixelOffset, _
                actualBytes + pixelOffset, pixelBytes) <> 0 Then
                If pixelX < firstX Then firstX = pixelX
                If pixelY < firstY Then firstY = pixelY
                If pixelX > lastX Then lastX = pixelX
                If pixelY > lastY Then lastY = pixelY
            End If
        Next pixelX
    Next pixelY
    Fail "clipped replay mismatch, damage=" & LTrim(Str(damageX)) & "," & _
        LTrim(Str(damageY)) & " " & LTrim(Str(damageWidth)) & "x" & _
        LTrim(Str(damageHeight)) & ", pixels=" & LTrim(Str(firstX)) & "," & _
        LTrim(Str(firstY)) & " to " & LTrim(Str(lastX)) & "," & _
        LTrim(Str(lastY)) & ", layout=" & LTrim(Str(imageWidth)) & "x" & _
        LTrim(Str(imageHeight)) & "x" & LTrim(Str(imageBytesPerPixel)) & ", pitch=" & _
        LTrim(Str(imagePitch))
End If
Print "same-line damage: "; damageWidth; "x"; damageHeight

' Cursor-only frames advance the existing key without making another
' document-sized string and retain the existing row-damage decision.
previousObservation = textbox_GetRenderObservation(editor)
Dim As String movementPreviousObservation = previousObservation
Dim As Any Ptr observationBuffer = StrPtr(previousObservation)
Dim As Integer observationLength = Len(previousObservation)
If textbox_SetCursorPosition(editor, 4) = 0 Then _
    Fail "same-line cursor movement"
If textbox_AdvanceRenderObservation( _
    editor, previousObservation, damageX, damageY, damageWidth, damageHeight _
) = 0 Then Fail "unchanged document observation was not advanced"
Dim As String movementNextObservation = textbox_GetRenderObservation(editor)
Dim As Integer expectedDamageX, expectedDamageY
Dim As Integer expectedDamageWidth, expectedDamageHeight
If textbox_GetCursorRowRenderDamage( _
    editor, movementPreviousObservation, movementNextObservation, _
    expectedDamageX, expectedDamageY, expectedDamageWidth, expectedDamageHeight _
) = 0 Then Fail "reference cursor movement was not row-bounded"
If StrPtr(previousObservation) <> observationBuffer OrElse _
   Len(previousObservation) <> observationLength OrElse _
   damageX <> expectedDamageX OrElse damageY <> expectedDamageY OrElse _
   damageWidth <> expectedDamageWidth OrElse _
   damageHeight <> expectedDamageHeight OrElse _
   textbox_RenderObservationMatches(editor, previousObservation, 0) = 0 Then _
    Fail "cursor observation advance or row bounds"

' Nearby vertical movement must repaint both caret rows without replaying the
' whole editor. Compare that clipped frame pixel-for-pixel with a full render.
RenderFullScene
Dim As String adjacentPrevious = textbox_GetRenderObservation(editor)
Dim As String adjacentReference = adjacentPrevious
If textbox_SetCursorPosition(editor, 12) = 0 Then _
    Fail "adjacent-line cursor movement"
If textbox_AdvanceRenderObservation( _
    editor, adjacentPrevious, damageX, damageY, damageWidth, damageHeight _
) = 0 Then Fail "adjacent-line observation was not advanced"
Dim As String adjacentNext = textbox_GetRenderObservation(editor)
If textbox_GetCursorRowRenderDamage( _
    editor, adjacentReference, adjacentNext, _
    expectedDamageX, expectedDamageY, _
    expectedDamageWidth, expectedDamageHeight _
) = 0 Then Fail "adjacent-line movement was not bounded"
If damageX <> expectedDamageX OrElse damageY <> expectedDamageY OrElse _
   damageWidth <> expectedDamageWidth OrElse _
   damageHeight <> expectedDamageHeight OrElse _
   damageX <> editor->ax OrElse damageWidth <> editor->w OrElse _
   damageY < editor->ay OrElse damageHeight >= editor->h OrElse _
   damageY + damageHeight > editor->ay + editor->h Then _
    Fail "adjacent-line damage bounds"
RenderClippedScene damageX, damageY, damageWidth, damageHeight
Get (0, 0)-(ROW_DAMAGE_SMOKE_WIDTH - 1, ROW_DAMAGE_SMOKE_HEIGHT - 1), actualImage
RenderFullScene
Get (0, 0)-(ROW_DAMAGE_SMOKE_WIDTH - 1, ROW_DAMAGE_SMOKE_HEIGHT - 1), referenceImage
For pixelY As Integer = 0 To imageHeight - 1
    For pixelX As Integer = 0 To imageWidth - 1
        Dim As Integer pixelOffset = pixelY * imagePitch + pixelX * pixelBytes
        If memcmp(referenceBytes + pixelOffset, _
            actualBytes + pixelOffset, pixelBytes) <> 0 Then _
            Fail "adjacent-line clipped replay mismatch"
    Next pixelX
Next pixelY
Print "adjacent-line damage: "; damageWidth; "x"; damageHeight

' Legacy code may write through TextBoxData without advancing its serial.
' A changed source must leave the retained observation untouched for fallback.
Dim As TextBoxData Ptr editorData = Cast(TextBoxData Ptr, editor->data)
Dim As String savedObservation = previousObservation
Dim As UByte savedSourceByte = editorData->text[0]
editorData->text[0] = savedSourceByte Xor 1
If textbox_AdvanceRenderObservation( _
    editor, previousObservation, damageX, damageY, damageWidth, damageHeight _
) <> 0 Then Fail "changed source used the in-place observation path"
editorData->text[0] = savedSourceByte
If previousObservation <> savedObservation Then _
    Fail "changed-source fallback altered the retained observation"

previousObservation = textbox_GetRenderObservation(editor)
If textbox_InsertAtSelection(editor, Chr(10)) = 0 Then _
    Fail "line-break source edit"
nextObservation = textbox_GetRenderObservation(editor)
If textbox_GetCursorRowRenderDamage( _
    editor, previousObservation, nextObservation, _
    damageX, damageY, damageWidth, damageHeight _
) <> 0 Then Fail "line-break edit did not request a full repaint"

If textbox_SetText(editor, "PRINT 1" & Chr(10) & "PRINT 2", -1) = 0 OrElse _
   textbox_SetCursorPosition(editor, 3) = 0 Then _
    Fail "block-comment fixture reset"
textbox_SetSyntaxSemanticLookup editor, -1
gui_UpdateAll
previousObservation = textbox_GetRenderObservation(editor)
If textbox_InsertAtSelection(editor, "42") = 0 Then _
    Fail "semantic-index source edit"
nextObservation = textbox_GetRenderObservation(editor)
If textbox_GetCursorRowRenderDamage( _
    editor, previousObservation, nextObservation, _
    damageX, damageY, damageWidth, damageHeight _
) <> 0 Then Fail "semantic lookup edit did not request a full repaint"

textbox_SetSyntaxSemanticLookup editor, 0
If textbox_SetText(editor, "PRINT 1" & Chr(10) & "PRINT 2", -1) = 0 OrElse _
   textbox_SetCursorPosition(editor, 3) = 0 Then _
    Fail "block-comment fixture reset"
gui_UpdateAll
RenderFullScene
previousObservation = textbox_GetRenderObservation(editor)
If textbox_InsertAtSelection(editor, "/'") = 0 Then _
    Fail "block-comment delimiter edit"
nextObservation = textbox_GetRenderObservation(editor)
If textbox_GetCursorRowRenderDamage( _
    editor, previousObservation, nextObservation, _
    damageX, damageY, damageWidth, damageHeight _
) <> 0 Then Fail "block-comment edit did not request a full repaint"

' Studio owns this editor and changes its source only through TextBox APIs.
' Serial-tracked render and metrics keys retain fixed metadata, not a duplicate
' of the complete source buffer. Multiple short rows exercise the incremental
' metrics path without letting one unusually long line dominate the fixture.
Dim As String trackedSource
' 512 short rows keep this fixture above four KiB without a long edited line.
For trackedLineIndex As Integer = 0 To 511
    trackedSource &= "AAAAAAAA" & Chr(10)
Next trackedLineIndex
If textbox_SetText(editor, trackedSource, -1) = 0 OrElse _
   textbox_SetCursorPosition(editor, 3) = 0 Then _
    Fail "serial-tracking fixture reset"
gui_UpdateAll
RenderFullScene
If textbox_SetRenderObservationSerialTracking(editor, -1) = 0 Then _
    Fail "serial tracking enable"
gui_UpdateAll
If editorData->metrics_compact_key = 0 OrElse _
   Len(editorData->metrics_key) >= Len(editorData->text) Then _
    Fail "serial-tracked metrics retained a source-sized copy"
Dim As Integer trackedMetricKeyLength = Len(editorData->metrics_key)
Dim As Integer trackedMetricMaximumWidth = editorData->metrics_maximum_width
Dim As String trackedObservation = textbox_GetRenderObservation(editor)
If Len(trackedObservation) >= Len(editorData->text) Then _
    Fail "serial-tracked observation retained a source-sized copy"
Dim As Any Ptr trackedObservationBuffer = StrPtr(trackedObservation)
Dim As Integer trackedObservationLength = Len(trackedObservation)
Dim As ULong trackedChangeSerial = textbox_GetChangeSerial(editor)
If textbox_SetCursorPosition(editor, 4) = 0 OrElse _
   textbox_GetChangeSerial(editor) <> trackedChangeSerial Then _
    Fail "caret movement changed the source revision"
If textbox_AdvanceRenderObservation( _
    editor, trackedObservation, damageX, damageY, damageWidth, damageHeight _
) = 0 OrElse StrPtr(trackedObservation) <> trackedObservationBuffer OrElse _
   Len(trackedObservation) <> trackedObservationLength OrElse _
   textbox_RenderObservationMatches(editor, trackedObservation, 0) = 0 Then _
    Fail "serial-tracked caret observation was not advanced in place"
If textbox_InsertAtSelection(editor, "2") = 0 Then _
    Fail "serial-tracking source edit"
gui_UpdateAll
If editorData->metrics_compact_key = 0 OrElse _
   Len(editorData->metrics_key) <> trackedMetricKeyLength OrElse _
   editorData->metrics_row_source_length <> Len(editorData->text) OrElse _
   editorData->metrics_maximum_width <= trackedMetricMaximumWidth Then _
    Fail "serial-tracked row metrics were not advanced compactly"
If textbox_AdvanceRenderObservation( _
    editor, trackedObservation, damageX, damageY, damageWidth, damageHeight _
) <> 0 OrElse StrPtr(trackedObservation) <> trackedObservationBuffer Then _
    Fail "a changed source reused its stale serial observation"
Dim As String trackedNextObservation = textbox_GetRenderObservation(editor)
If textbox_GetCursorRowRenderDamage( _
    editor, trackedObservation, trackedNextObservation, _
    damageX, damageY, damageWidth, damageHeight _
) = 0 Then Fail "serial-tracked single-line edit lost bounded damage"
If textbox_InsertAtSelection(editor, Chr(10)) = 0 Then _
    Fail "serial-tracked line-break edit"
Dim As String trackedStructuralObservation = _
    textbox_GetRenderObservation(editor)
If textbox_GetCursorRowRenderDamage( _
    editor, trackedNextObservation, trackedStructuralObservation, _
    damageX, damageY, damageWidth, damageHeight _
) <> 0 Then Fail "serial-tracked line-break edit did not request a full repaint"
If textbox_SetText( _
    editor, "PRINT" & Chr(13) & Chr(10) & "PRINT 2", -1 _
) = 0 OrElse textbox_SetCursorPosition(editor, 6) = 0 Then _
    Fail "serial-tracked CRLF fixture reset"
gui_UpdateAll
previousObservation = textbox_GetRenderObservation(editor)
If textbox_InsertAtSelection(editor, "X") = 0 Then _
    Fail "serial-tracked CRLF-interior edit"
gui_UpdateAll
Dim As String trackedCRLFObservation = textbox_GetRenderObservation(editor)
If textbox_GetCursorRowRenderDamage( _
    editor, previousObservation, trackedCRLFObservation, _
    damageX, damageY, damageWidth, damageHeight _
) <> 0 Then Fail "CRLF-interior edit did not request a full repaint"
textbox_SetHorizontalScrollbar editor, TEXTBOX_SCROLLBAR_ALWAYS
If textbox_SetText(editor, "PRINT 1", -1) = 0 OrElse _
   textbox_SetCursorPosition(editor, 3) = 0 Then _
    Fail "serial-tracked horizontal-scroll fixture reset"
gui_UpdateAll
previousObservation = textbox_GetRenderObservation(editor)
If textbox_InsertAtSelection(editor, "X") = 0 Then _
    Fail "serial-tracked horizontal-scroll edit"
gui_UpdateAll
Dim As String trackedHorizontalObservation = _
    textbox_GetRenderObservation(editor)
If textbox_GetCursorRowRenderDamage( _
    editor, previousObservation, trackedHorizontalObservation, _
    damageX, damageY, damageWidth, damageHeight _
) <> 0 Then _
    Fail "visible horizontal scrollbar edit did not request a full repaint"

textbox_SetHorizontalScrollbar editor, TEXTBOX_SCROLLBAR_NONE
If textbox_SetText(editor, "PRINT 1", -1) = 0 OrElse _
   textbox_SetCursorPosition(editor, 3) = 0 Then _
    Fail "serial-tracked comment fixture reset"
gui_UpdateAll
previousObservation = textbox_GetRenderObservation(editor)
If textbox_InsertAtSelection(editor, "/'") = 0 Then _
    Fail "serial-tracked block-comment delimiter edit"
Dim As String trackedCommentObservation = _
    textbox_GetRenderObservation(editor)
If textbox_GetCursorRowRenderDamage( _
    editor, previousObservation, trackedCommentObservation, _
    damageX, damageY, damageWidth, damageHeight _
) <> 0 Then Fail "serial-tracked comment delimiter did not request a full repaint"
If textbox_SetRenderObservationSerialTracking(editor, 0) = 0 Then _
    Fail "serial tracking disable"

ImageDestroy referenceImage
ImageDestroy actualImage
gui_ResetForTest
backend_Exit
Print "textbox_row_damage_smoke: PASS (bounded row, exact replay, safe fallbacks)"
/' end of textbox_row_damage_smoke.bas '/
