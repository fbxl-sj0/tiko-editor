/'
    Project: Tiko Editor Native UI Tests
    File: tiko_render_smoke.bas
    Purpose: Verify viewport syntax checkpoints against ordinary lexer replay.
    Responsibilities: Compare actual pixels after scrolling and source changes,
        including multiline comments, UTF-8 bytes and syntax policy changes.
    This file contains no native input injection or user document persistence.
'/
#lang "fb"
#define TIKO_NO_MAIN
#define TIKO_TEST_SETTINGS
#include once "../src/tiko.bas"
#include once "../src/omaGUI-main/tests/test_harness.bi"
#include once "crt/string.bi"

Dim Shared As Integer renderSmoke_Result(0 To 127), renderSmoke_ResultCount
Dim Shared As String renderSmoke_Label(0 To 127)
Private Sub renderSmoke_Record(ByVal condition As Integer, ByRef labelText As Const String)
    If renderSmoke_ResultCount > UBound(renderSmoke_Result) Then End 4
    renderSmoke_Result(renderSmoke_ResultCount) = condition
    renderSmoke_Label(renderSmoke_ResultCount) = labelText
    renderSmoke_ResultCount += 1
End Sub

Private Function renderSmoke_LineVisible( _
    ByVal w As Widget Ptr, ByVal lineNumber As Integer, ByVal lineStart As Integer _
) As Integer
    Return IIf(lineNumber >= 20 AndAlso lineNumber < 30, 0, -1)
End Function

Private Function renderSmoke_HideTail( _
    ByVal w As Widget Ptr, ByVal lineNumber As Integer, ByVal lineStart As Integer _
) As Integer
    Return IIf(lineNumber < 20, -1, 0)
End Function

Private Function renderSmoke_HideAll( _
    ByVal w As Widget Ptr, ByVal lineNumber As Integer, ByVal lineStart As Integer _
) As Integer
    Return 0
End Function

If Environ("TIKO_TEST_CONFIG") = "" Then End 2
backend_Init 640, 480, BACKEND_HEADLESS_DRAWABLE
tiko_InitIconGlyphs
backend_SetCustomFont(@tiko_IconGlyphs(32))
tiko_LoadNativeSettings
tiko_LocalizationInit
tiko_InitInterface
tiko_LoadConfiguredTheme
tiko_ApplyEditorPreferences
tiko_ResizeWidgets
tiko_CreateDocument
tiko_ResizeWidgets
Dim As TextBoxData Ptr d = Cast(TextBoxData Ptr, tiko_EditorPrimary->data)
renderSmoke_Record(tiko_EditorPrimary->visible <> 0, "test renders an open, visible editor document")
d->caret_visible = 0
d->wordwrap = 0
textbox_SetMetricsStateHandler tiko_EditorPrimary, @tiko_EditorMetricsObservation
Dim As String sourceText = "/' multiline comment" & Chr(13, 10)
For rowIndex As Integer = 1 To 999
    If rowIndex = 600 Then
        sourceText &= "'/" & Chr(13, 10)
    Else
        sourceText &= "Dim As String value = " & Chr(34) & _
            Chr(&HE4, &HB8, &HAD) & Chr(34) & Chr(13, 10)
    End If
Next rowIndex
Dim As Any Ptr replayImage = ImageCreate(640, 480, 0, 32)
Dim As Any Ptr checkpointImage = ImageCreate(640, 480, 0, 32)
If replayImage = 0 OrElse checkpointImage = 0 Then
    If replayImage <> 0 Then ImageDestroy replayImage
    If checkpointImage <> 0 Then ImageDestroy checkpointImage
    backend_Exit
    End 3
End If
Dim As Integer imageWidth, imageHeight, imageBpp, imagePitch
Dim As Any Ptr replayPixels, checkpointPixels
ImageInfo replayImage, imageWidth, imageHeight, imageBpp, imagePitch, replayPixels
ImageInfo checkpointImage, imageWidth, imageHeight, imageBpp, imagePitch, checkpointPixels

Dim As ULong pixelChecksum = 2166136261u
For caseIndex As Integer = 0 To 10
    If caseIndex = 2 Then Mid(sourceText, 1, 2) = "  "
    If caseIndex = 3 Then tiko_SyntaxHighlightingEnabled = 0
    If caseIndex = 4 Then tiko_SyntaxHighlightingEnabled = -1
    If caseIndex = 5 Then Mid(sourceText, 1, 2) = "/'"
    If caseIndex = 6 Then textbox_SetLineVisibilityHandler tiko_EditorPrimary, @renderSmoke_LineVisible
    If caseIndex = 7 Then textbox_SetLineVisibilityHandler tiko_EditorPrimary, @tiko_LineVisibility
    If caseIndex = 8 Then
        tiko_KeywordCase = TIKO_KEYWORD_CASE_UPPER
        tiko_ApplyEditorDisplayHandler(tiko_EditorPrimary)
        renderSmoke_Record(d->text_display_handler <> 0, "transformed keyword case retains its display hook")
    End If
    If caseIndex = 9 Then
        tiko_KeywordCase = TIKO_KEYWORD_CASE_ORIGINAL
        tiko_ApplyEditorDisplayHandler(tiko_EditorPrimary)
        renderSmoke_Record(d->text_display_handler = 0, "original keyword case borrows source directly")
    End If
    If caseIndex = 10 Then
        textbox_SetMetricsStateHandler tiko_EditorPrimary, 0
        textbox_SetLineVisibilityHandler tiko_EditorPrimary, @renderSmoke_LineVisible
    End If
    textbox_SetText tiko_EditorPrimary, sourceText, -1
    d->v_scroll = IIf(caseIndex = 1, 900, 535)
    textbox_SetRenderStateHandler tiko_EditorPrimary, 0
    ScreenLock
    backend_Clear tiko_ColorWindow
    gui_RenderDesktop
    Get (0, 0)-(639, 479), replayImage
    ScreenUnlock
    textbox_SetRenderStateHandler tiko_EditorPrimary, @tiko_PrepareTextRenderState
    For repeatFrame As Integer = 0 To 1
        ScreenLock
        backend_Clear tiko_ColorWindow
        gui_RenderDesktop
        Get (0, 0)-(639, 479), checkpointImage
        ScreenUnlock
        ' The complete pixel transcript is compared with a separately compiled
        ' build that disables the row index, including gutter drawing.
        Dim As UByte Ptr bytes = Cast(UByte Ptr, checkpointPixels)
        For pixelIndex As Integer = 0 To imagePitch * imageHeight - 1
            pixelChecksum Xor= bytes[pixelIndex]
            pixelChecksum = CULng((CULngInt(pixelChecksum) * 16777619u) And &HFFFFFFFFull)
        Next pixelIndex
        renderSmoke_Record(memcmp(replayPixels, checkpointPixels, imagePitch * imageHeight) = 0, _
            "checkpoint pixels match replay, case " & LTrim(Str(caseIndex)) & _
            ", frame " & LTrim(Str(repeatFrame)))
    Next repeatFrame
    If caseIndex = 0 Then
        Dim As Integer syntaxPixels
        Dim As Integer firstTextX = tiko_EditorPrimary->ax + textbox_TotalGutterWidth(d) + textbox_TextPadding(d)
        Dim As Integer firstTextY = tiko_EditorPrimary->ay + textbox_TextPadding(d)
        Dim As ULong foreground = tiko_ThemeTextStyles(TIKO_THEME_STYLE_COMMENTS).foreground
        For pixelY As Integer = firstTextY To firstTextY + textbox_LineHeight(d) - 1
            For pixelX As Integer = firstTextX To tiko_EditorPrimary->ax + tiko_EditorPrimary->w - 20
                If *Cast(ULong Ptr, Cast(UByte Ptr, checkpointPixels) + pixelY * imagePitch + pixelX * 4) = foreground Then syntaxPixels += 1
            Next pixelX
        Next pixelY
        renderSmoke_Record(syntaxPixels > 0, "visible source includes actual syntax-colored glyph pixels")
    End If
    ' Compare indexed caret and row-bound queries with the full source walk.
    ' Clearing only the count disables lookup without changing the document.
    Dim As Integer savedRowCount = d->metrics_row_count
    If caseIndex = 10 Then
        renderSmoke_Record(savedRowCount = 0, "unmanaged visibility callback retains ordinary row walks")
    Else
        renderSmoke_Record(savedRowCount > 1 AndAlso savedRowCount <= 32, _
            "large source has a bounded row index, case " & LTrim(Str(caseIndex)) & ", count " & LTrim(Str(savedRowCount)) & ", wrap " & LTrim(Str(d->wordwrap)) & ", bytes " & LTrim(Str(Len(d->text))))
    End If
    Dim As Integer queryPosition = Len(d->text) - 75
    Dim As Integer indexedRow = textbox_VisualLineForPosition(d->text, queryPosition, 0, 500, d)
    Dim As Integer indexedStart, indexedEnd, replayStart, replayEnd
    Dim As Integer indexedResult = textbox_VisualLineBounds(d->text, indexedRow, 0, 500, indexedStart, indexedEnd, d)
    Dim As Integer combinedStart, combinedEnd, combinedFound
    Dim As Integer combinedRow = textbox_VisualLineAtPosition(d->text, queryPosition, _
        0, 500, combinedStart, combinedEnd, combinedFound, d)
    renderSmoke_Record(combinedRow = indexedRow AndAlso combinedFound = indexedResult AndAlso _
        combinedStart = indexedStart AndAlso combinedEnd = indexedEnd, "combined caret query matches independent validated lookup")
    d->metrics_row_count = 0
    Dim As Integer replayRow = textbox_VisualLineForPosition(d->text, queryPosition, 0, 500, d)
    Dim As Integer replayResult = textbox_VisualLineBounds(d->text, replayRow, 0, 500, replayStart, replayEnd, d)
    d->metrics_row_count = savedRowCount
    renderSmoke_Record(indexedRow = replayRow AndAlso indexedResult = replayResult AndAlso _
        indexedStart = replayStart AndAlso indexedEnd = replayEnd, "indexed input queries match the full source walk")
    Dim As String changedPrefix = "X" & Mid(d->text, 2)
    renderSmoke_Record(textbox_CanRestoreRow(d, changedPrefix) = 0, "same-length source change cannot reuse old rows")
Next caseIndex
' A direct single-row edit must produce the same scrollbar metrics as a full
' layout. Cover the widest-row fallback, line breaks, UTF-8 and row offsets.
textbox_SetLineVisibilityHandler tiko_EditorPrimary, 0
textbox_SetMetricsStateHandler tiko_EditorPrimary, 0
For editCase As Integer = 0 To 7
    Dim As String metricsSource = String(400, "W") & Chr(13, 10)
    For rowIndex As Integer = 1 To 999
        metricsSource &= "row" & Str(rowIndex) & " " & String(80, "i") & Chr(13, 10)
    Next rowIndex
    d->text = metricsSource
    d->metrics_valid = 0
    textbox_UpdateScrollMetrics tiko_EditorPrimary, d
    Dim As Integer prefixBytes = Len(d->metrics_key) - Len(d->text)
    Select Case editCase
    Case 0: Mid(d->text, 510, 1) = "x"
    Case 1: d->text = Left(d->text, 510) & "xx" & Mid(d->text, 511)
    Case 2: d->text &= "last row"
    Case 3: d->text = String(500, "W") & Mid(d->text, 401)
    Case 4: d->text = String(200, "W") & Mid(d->text, 401)
    Case 5: d->text = Left(d->text, 510) & Chr(10) & Mid(d->text, 511)
    Case 6: Mid(d->text, 510, 1) = Chr(13)
    Case 7: d->text = Left(d->text, 510) & Chr(&HE4, &HB8, &HAD) & Mid(d->text, 511)
    End Select
    Dim As String changedMetricsKey = Left(d->metrics_key, prefixBytes) & d->text
    Dim As Integer reused = textbox_TryUpdateLineMetrics(d, d->text, changedMetricsKey)
#Ifndef OMAGUI_DISABLE_INCREMENTAL_METRICS
    renderSmoke_Record((reused <> 0) = (editCase <> 4 AndAlso editCase <> 5 AndAlso editCase <> 6), _
        "single-row metrics choose the bounded path or required full walk, case " & Str(editCase))
#EndIf
    textbox_UpdateScrollMetrics tiko_EditorPrimary, d
    Dim As String retainedMetrics = MKLongInt(d->metrics_maximum_width) & MKLongInt(d->metrics_gutter_width) & _
        MKLongInt(d->metrics_total_lines) & MKLongInt(d->metrics_vertical_visible) & MKLongInt(d->metrics_horizontal_visible)
    Dim As Integer indexedRow = textbox_VisualLineForPosition(d->text, Len(d->text) - 5, 0, 200, d)
    d->metrics_valid = 0
    textbox_UpdateScrollMetrics tiko_EditorPrimary, d
    Dim As String fullMetrics = MKLongInt(d->metrics_maximum_width) & MKLongInt(d->metrics_gutter_width) & _
        MKLongInt(d->metrics_total_lines) & MKLongInt(d->metrics_vertical_visible) & MKLongInt(d->metrics_horizontal_visible)
    renderSmoke_Record(retainedMetrics = fullMetrics, "edited scrollbar metrics match complete layout, case " & Str(editCase))
    renderSmoke_Record(indexedRow = textbox_VisualLineForPosition(d->text, Len(d->text) - 5, 0, 200, d), _
        "edited row offsets match complete layout, case " & Str(editCase))
Next editCase
' Reused caret bounds must agree with a separate row query, including the
' last visible row when the document ends in hidden rows. Wrapped rows and an
' entirely hidden document use the same helper without indexed restoration.
Dim As String boundsSource
For rowIndex As Integer = 0 To 29
    boundsSource &= "row " & Str(rowIndex) & " words to wrap" & Chr(13, 10)
Next rowIndex
For boundsCase As Integer = 0 To 3
    d->wordwrap = IIf(boundsCase = 1, -1, 0)
    textbox_SetLineVisibilityHandler tiko_EditorPrimary, 0
    If boundsCase = 2 Then textbox_SetLineVisibilityHandler tiko_EditorPrimary, @renderSmoke_HideTail
    If boundsCase = 3 Then textbox_SetLineVisibilityHandler tiko_EditorPrimary, @renderSmoke_HideAll
    For positionCase As Integer = 0 To 5
        Dim As Integer queryPosition
        Select Case positionCase
        Case 0: queryPosition = -1
        Case 1: queryPosition = 0
        Case 2: queryPosition = 1
        Case 3: queryPosition = Len(boundsSource) \ 2
        Case 4: queryPosition = Len(boundsSource)
        Case 5: queryPosition = Len(boundsSource) + 1
        End Select
        Dim As Integer foundStart, foundEnd, boundsFound, replayStart, replayEnd
        Dim As Integer foundRow = textbox_VisualLineAtPosition(boundsSource, _
            queryPosition, d->wordwrap, 50, foundStart, foundEnd, boundsFound, d)
        Dim As Integer replayFound = textbox_VisualLineBounds(boundsSource, _
            foundRow, d->wordwrap, 50, replayStart, replayEnd, d)
        renderSmoke_Record(boundsFound = replayFound AndAlso _
            (boundsFound = 0 OrElse (foundStart = replayStart AndAlso foundEnd = replayEnd)), _
            "caret bounds match row walk, layout " & Str(boundsCase) & ", position " & Str(positionCase))
    Next positionCase
Next boundsCase
' Exact cache hits may borrow the retained source. Empty strings, direct
' same-length writes and layout changes must keep the same invalidation rules.
textbox_SetLineVisibilityHandler tiko_EditorPrimary, 0
d->wordwrap = 0
d->text = ""
textbox_UpdateScrollMetrics tiko_EditorPrimary, d
Dim As String emptyMetricsKey = d->metrics_key
textbox_UpdateScrollMetrics tiko_EditorPrimary, d
renderSmoke_Record(d->metrics_valid <> 0 AndAlso d->metrics_key = emptyMetricsKey, _
    "empty source retains exact metrics on repeated calls")
d->text = boundsSource
textbox_UpdateScrollMetrics tiko_EditorPrimary, d
Dim As String completeMetricsKey = d->metrics_key
textbox_UpdateScrollMetrics tiko_EditorPrimary, d
renderSmoke_Record(d->metrics_key = completeMetricsKey, "unchanged layout retains its complete source key")
Mid(d->text, 5, 1) = Chr(0)
textbox_UpdateScrollMetrics tiko_EditorPrimary, d
renderSmoke_Record(d->metrics_key <> completeMetricsKey AndAlso _
    Right(d->metrics_key, Len(d->text)) = d->text, "same-length direct edit replaces the retained source key")
completeMetricsKey = d->metrics_key
d->extra_line_spacing += 1
textbox_UpdateScrollMetrics tiko_EditorPrimary, d
renderSmoke_Record(d->metrics_key <> completeMetricsKey AndAlso _
    Right(d->metrics_key, Len(d->text)) = d->text, "layout header change retains the exact document suffix")
textbox_SetLineVisibilityHandler tiko_EditorPrimary, @renderSmoke_HideTail
textbox_SetMetricsStateHandler tiko_EditorPrimary, 0
d->metrics_cache_callbacks = 0
d->viewport_dirty = -1
textbox_UpdateScrollMetrics tiko_EditorPrimary, d
renderSmoke_Record(d->metrics_valid <> 0 AndAlso _
    Right(d->metrics_key, Len(d->text)) = d->text, "unmanaged callback measurement retains the complete source key")
' Same-length legacy writes must be measured before caret lookup can borrow
' the prepared rows. Compare placement with an independent complete row walk.
textbox_SetLineVisibilityHandler tiko_EditorPrimary, 0
textbox_SetMetricsStateHandler tiko_EditorPrimary, 0
For mutationCase As Integer = 0 To 1
    d->text = ""
    For rowIndex As Integer = 0 To 999
        d->text &= String(50, "x") & Chr(10)
    Next rowIndex
    d->metrics_valid = 0
    textbox_UpdateScrollMetrics tiko_EditorPrimary, d
    Mid(d->text, 512, 1) = IIf(mutationCase = 0, Chr(10), Chr(13))
    d->cursor_pos = Len(d->text) - 5
    d->v_scroll = 400
    textbox_EnsureCursorVisible tiko_EditorPrimary, d
    Dim As Integer savedRowCount = d->metrics_row_count
    d->metrics_row_count = 0
    Dim As Integer referenceRow = textbox_VisualLineForPosition(d->text, d->cursor_pos, _
        0, textbox_ContentWidth(tiko_EditorPrimary, d), d)
    d->metrics_row_count = savedRowCount
    Dim As Integer expectedScroll = referenceRow - textbox_VisibleLineCount(tiko_EditorPrimary, d) + 1
    If expectedScroll < 0 Then expectedScroll = 0
    renderSmoke_Record(savedRowCount > 1 AndAlso d->v_scroll = expectedScroll, _
        "caret placement validates same-length newline mutation, case " & Str(mutationCase))
Next mutationCase
ImageDestroy replayImage
ImageDestroy checkpointImage
gui_ResetForTest
backend_Exit
Screen 0
For resultIndex As Integer = 0 To renderSmoke_ResultCount - 1
    AssertTrue(renderSmoke_Result(resultIndex), renderSmoke_Label(resultIndex))
Next resultIndex
Print "render pixel checksum: "; pixelChecksum
test_Summary
' end of tiko_render_smoke.bas
