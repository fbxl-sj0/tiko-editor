/'
    Project: Tiko Editor
    File: tiko_native_render.bi
    Purpose: Describe application-owned visual state for retained GUI drawing.
    Responsibilities: Include syntax, indicator and document gutter state in
        editor observations; retain ordinary repainting for unobserved controls.
    This file contains no input dispatch, file writes or graphics page handling.
'/

#ifndef TIKO_NATIVE_RENDER_BI
#define TIKO_NATIVE_RENDER_BI


' -------------------------------------------------------------------------
' Fixed-width visual observations
' -------------------------------------------------------------------------
' Preserve the previous native MKLongInt bytes, including signed style flags.
' Explicit fields avoid padding from the application theme structures. The
' GUI thread owns these snapshots; no borrowed address survives a comparison.
Private Type Tiko_RenderPaletteFields
    As LongInt values(0 To 69 + TIKO_THEME_STYLE_COUNT * 5 - 1)
End Type
#assert SizeOf(Tiko_RenderPaletteFields) = (69 + TIKO_THEME_STYLE_COUNT * 5) * SizeOf(LongInt)
Private Type Tiko_RenderLayoutFields
    As LongInt values(0 To 2)
End Type
#assert SizeOf(Tiko_RenderLayoutFields) = 3 * SizeOf(LongInt)
Private Sub tiko_RenderFillPalette(ByRef fields As Tiko_RenderPaletteFields)
    fields.values(0) = tiko_ColorWindow
    fields.values(1) = tiko_ColorMenu
    fields.values(2) = tiko_ColorPanel
    fields.values(3) = tiko_ColorToolbar
    fields.values(4) = tiko_ColorEditor
    fields.values(5) = tiko_ColorTab
    fields.values(6) = tiko_ColorLine
    fields.values(7) = tiko_ColorHover
    fields.values(8) = tiko_ColorActive
    fields.values(9) = tiko_ColorText
    fields.values(10) = tiko_ColorMuted
    fields.values(11) = tiko_ColorAccent
    fields.values(12) = tiko_ColorStatusBar
    fields.values(13) = tiko_ColorStatusText
    fields.values(14) = tiko_ColorCompileSuccess
    fields.values(15) = tiko_ColorCompileFailure
    fields.values(16) = tiko_ColorOutput
    fields.values(17) = tiko_ColorFindPanel
    fields.values(18) = tiko_ColorFindText
    fields.values(19) = tiko_ColorFindLeftEdge
    fields.values(20) = tiko_ColorFindNotFound
    fields.values(21) = tiko_ColorFindCueBanner
    fields.values(22) = tiko_ColorFindTextboxBackground
    fields.values(23) = tiko_ColorFindHotText
    fields.values(24) = tiko_ColorFindIconHotBackground
    fields.values(25) = tiko_ColorFindIconSelectedBackground
    fields.values(26) = tiko_ColorOutputText
    fields.values(27) = tiko_ColorOutputTextBackground
    fields.values(28) = tiko_ColorOutputHotText
    fields.values(29) = tiko_ColorOutputHotBackground
    fields.values(30) = tiko_ColorOutputDivider
    fields.values(31) = tiko_ColorOutputCloseHot
    fields.values(32) = tiko_ColorMenuText
    fields.values(33) = tiko_ColorMenuHotText
    fields.values(34) = tiko_ColorMenuHot
    fields.values(35) = tiko_ColorPanelText
    fields.values(36) = tiko_ColorPanelTextBackground
    fields.values(37) = tiko_ColorPanelHotText
    fields.values(38) = tiko_ColorPanelHot
    fields.values(39) = tiko_ColorPanelButtonText
    fields.values(40) = tiko_ColorPanelButtonHotText
    fields.values(41) = tiko_ColorPanelButtonHot
    fields.values(42) = tiko_ColorTabText
    fields.values(43) = tiko_ColorTabTextBackground
    fields.values(44) = tiko_ColorTabHotText
    fields.values(45) = tiko_ColorTabHot
    fields.values(46) = tiko_ColorTabCloseHot
    fields.values(47) = tiko_ColorCaret
    fields.values(48) = tiko_ColorSyntaxComment
    fields.values(49) = tiko_ColorSyntaxKeyword
    fields.values(50) = tiko_ColorSyntaxKeyword2
    fields.values(51) = tiko_ColorSyntaxKeyword3
    fields.values(52) = tiko_ColorSyntaxOperator
    fields.values(53) = tiko_ColorSyntaxString
    fields.values(54) = tiko_ColorSyntaxNumber
    fields.values(55) = tiko_ColorSyntaxPreprocessor
    fields.values(56) = tiko_ColorBraceGood
    fields.values(57) = tiko_ColorBraceBad
    fields.values(58) = tiko_ColorOccurrence
    fields.values(59) = tiko_ColorBookmark
    fields.values(60) = tiko_ColorBreakpoint
    fields.values(61) = tiko_ColorDebugLine
    fields.values(62) = tiko_ColorBookmarkBackground
    fields.values(63) = tiko_ColorBreakpointBackground
    fields.values(64) = tiko_ColorDebugLineBackground
    fields.values(65) = tiko_ColorLineNumber
    fields.values(66) = tiko_ColorLineNumberBackground
    fields.values(67) = tiko_ColorCurrentLine
    fields.values(68) = tiko_ColorIndentGuide
    For styleIndex As Integer = 0 To TIKO_THEME_STYLE_COUNT - 1
        Dim As Integer fieldOffset = 69 + styleIndex * 5
        With tiko_ThemeTextStyles(styleIndex)
            fields.values(fieldOffset + 0) = .foreground
            fields.values(fieldOffset + 1) = .background
            fields.values(fieldOffset + 2) = .bold
            fields.values(fieldOffset + 3) = .italic
            fields.values(fieldOffset + 4) = .underline
        End With
    Next styleIndex
End Sub

Private Function tiko_RenderPaletteObservation() As String
    Dim As Tiko_RenderPaletteFields fields
    tiko_RenderFillPalette fields
    Dim As String result = String(SizeOf(fields), 0)
    If Len(result) <> SizeOf(fields) Then
        gui_InvalidateAll
        Return ""
    End If
    memcpy StrPtr(result), @fields.values(0), SizeOf(fields)
    Return result
End Function

Private Function tiko_RenderPaletteMatches(ByRef key As Const String) As Integer
    If Len(key) <> SizeOf(Tiko_RenderPaletteFields) Then Return 0
    Dim As Tiko_RenderPaletteFields fields
    tiko_RenderFillPalette fields
    Return oma_BytesEqual(StrPtr(key), @fields.values(0), SizeOf(fields))
End Function

Private Sub tiko_RenderFillLayout(ByRef fields As Tiko_RenderLayoutFields)
    ' Split mode followed by horizontal and vertical divider coordinates.
    fields.values(0) = tiko_EditorSplitMode
    fields.values(1) = tiko_SplitDividerX
    fields.values(2) = tiko_SplitDividerY
End Sub

Private Function tiko_RenderLayoutObservation() As String
    Dim As Tiko_RenderLayoutFields fields
    tiko_RenderFillLayout fields
    Dim As String result = String(SizeOf(fields), 0)
    If Len(result) <> SizeOf(fields) Then
        gui_InvalidateAll
        Return ""
    End If
    memcpy StrPtr(result), @fields.values(0), SizeOf(fields)
    Return result
End Function

Private Function tiko_RenderLayoutMatches(ByRef key As Const String) As Integer
    If Len(key) <> SizeOf(Tiko_RenderLayoutFields) Then Return 0
    Dim As Tiko_RenderLayoutFields fields
    tiko_RenderFillLayout fields
    Return oma_BytesEqual(StrPtr(key), @fields.values(0), SizeOf(fields))
End Function


Private Function tiko_EditorMetricsObservation(ByVal w As Widget Ptr) As String
    If w = 0 OrElse w->data = 0 OrElse tiko_IsEditorWidget(w) = 0 Then Return ""
    Dim As String result = MKLongInt(tiko_ActiveDocument)
    If tiko_ActiveDocument < 0 OrElse tiko_ActiveDocument >= tiko_DocumentCount Then Return result
    Dim As TextBoxData Ptr d = Cast(TextBoxData Ptr, w->data)
    Dim As TikoDocument Ptr document = @tiko_Documents(tiko_ActiveDocument)
    result &= MKLongInt(document->fold_count)
    If document->fold_count < 0 OrElse document->fold_count > TIKO_MAX_FOLD_POINTS Then Return result
    ' Caret motion changes visibility only when it enters or leaves a collapsed
    ' range. Keep that exposure state, along with every range boundary, in the
    ' key instead of rescanning layout for each column within an ordinary row.
    For foldIndex As Integer = 0 To document->fold_count - 1
        Dim As Integer exposed = IIf(d->cursor_pos > document->fold_offsets(foldIndex) AndAlso _
            d->cursor_pos < document->fold_end_offsets(foldIndex), -1, 0)
        result &= MKLongInt(document->fold_offsets(foldIndex)) & _
            MKLongInt(document->fold_end_offsets(foldIndex)) & MKLongInt(exposed)
    Next foldIndex
    Return result
End Function

Private Function tiko_EditorObservationCountsValid() As Integer
    If tiko_DocumentCount < 0 OrElse tiko_DocumentCount > TIKO_MAX_DOCUMENTS Then Return 0
    If tiko_OccurrenceRangeCount < 0 Then Return 0
    If tiko_OccurrenceRangeCount > 0 Then
        If LBound(tiko_OccurrenceRanges) <> 0 OrElse _
           tiko_OccurrenceRangeCount - 1 > UBound(tiko_OccurrenceRanges) Then Return 0
    End If
    If tiko_ActiveDocument >= 0 AndAlso tiko_ActiveDocument < tiko_DocumentCount Then
        With tiko_Documents(tiko_ActiveDocument)
            If .bookmark_count < 0 OrElse .bookmark_count > TIKO_MAX_BOOKMARKS Then Return 0
            If .breakpoint_count < 0 OrElse .breakpoint_count > TIKO_MAX_BREAKPOINTS Then Return 0
            If .fold_count < 0 OrElse .fold_count > TIKO_MAX_FOLD_POINTS Then Return 0
            If .fold_header_count < 0 OrElse .fold_header_count > TIKO_MAX_FOLD_POINTS Then Return 0
        End With
    End If
    Return -1
End Function

Private Function tiko_EditorRenderHeader(ByVal w As Widget Ptr) As String
    If tiko_EditorObservationCountsValid() = 0 Then
        gui_InvalidateAll
        Return ""
    End If
    Dim As String result = MKLongInt(tiko_ActiveDocument) & _
        MKLongInt(tiko_SyntaxHighlightingEnabled) & MKLongInt(tiko_KeywordCase) & _
        MKLongInt(tiko_BraceHighlightEnabled) & MKLongInt(tiko_OccurrenceHighlightEnabled) & _
        MKLongInt(tiko_BracePositionA) & MKLongInt(tiko_BracePositionB) & _
        MKLongInt(tiko_BracePositionAIsBad) & MKLongInt(tiko_DebuggerActive) & _
        MKLongInt(tiko_DebuggerCurrentDocument) & MKLongInt(tiko_DebuggerCurrentLine)
    For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
        result &= MKLongInt(Len(tiko_KeywordLists(listIndex))) & tiko_KeywordLists(listIndex)
    Next listIndex
    result &= MKLongInt(Len(tiko_FindHighlightMap)) & tiko_FindHighlightMap
    result &= MKLongInt(tiko_OccurrenceRangeCount)
    For rangeIndex As Integer = 0 To tiko_OccurrenceRangeCount - 1
        With tiko_OccurrenceRanges(rangeIndex)
            result &= MKLongInt(.startPosition) & MKLongInt(.endPosition)
        End With
    Next rangeIndex
    If tiko_ActiveDocument >= 0 AndAlso tiko_ActiveDocument < tiko_DocumentCount Then
        With tiko_Documents(tiko_ActiveDocument)
            result &= MKLongInt(.bookmark_count) & MKLongInt(.breakpoint_count) & _
                MKLongInt(.fold_count) & MKLongInt(.fold_header_count)
            For markerIndex As Integer = 0 To .bookmark_count - 1
                result &= MKLongInt(.bookmark_offsets(markerIndex))
            Next markerIndex
            For markerIndex As Integer = 0 To .breakpoint_count - 1
                result &= MKLongInt(.breakpoint_offsets(markerIndex))
            Next markerIndex
            For markerIndex As Integer = 0 To .fold_count - 1
                result &= MKLongInt(.fold_offsets(markerIndex)) & MKLongInt(.fold_end_offsets(markerIndex))
            Next markerIndex
            For markerIndex As Integer = 0 To .fold_header_count - 1
                result &= MKLongInt(.fold_header_offsets(markerIndex)) & _
                    MKLongInt(.fold_header_end_offsets(markerIndex))
            Next markerIndex
        End With
    End If
    ' Fold exposure can change when the caret enters a collapsed range.
    ' Keep it in the stable visual prefix before permitting row-only damage.
    Return result & tiko_EditorMetricsObservation(w)
End Function

Private Function tiko_EditorRenderObservation(ByVal w As Widget Ptr) As String
    Return tiko_EditorRenderHeader(w) & textbox_GetRenderObservation(w)
End Function

' -------------------------------------------------------------------------
' Read-only editor observation matching
' -------------------------------------------------------------------------
' Every field retains the previous MKLongInt representation. The cursor moves
' only after a checked comparison, so encoded lengths cannot direct reads.
' GUI-thread state and borrowed string/array addresses remain stable until
' the matcher returns. No callback or registry mutation occurs here.
Private Type Tiko_EditorHeaderFields
    As LongInt values(0 To 10)
End Type
#assert SizeOf(Tiko_EditorHeaderFields) = 11 * SizeOf(LongInt)

Private Function tiko_EditorMatchBytes(ByRef key As Const String, ByRef position As Integer, _
    ByVal expectedBytes As Const Any Ptr, ByVal byteCount As Integer) As Integer
    If position < 0 OrElse position > Len(key) OrElse byteCount < 0 Then Return 0
    If byteCount > Len(key) - position Then Return 0
    If byteCount > 0 Then
        If expectedBytes = 0 Then Return 0
        Dim As Const UByte Ptr sourceBytes = _
            Cast(Const UByte Ptr, StrPtr(key) + position)
        Dim As Const UByte Ptr compareBytes = Cast(Const UByte Ptr, expectedBytes)
        Dim As Integer comparedBytes = 0
        ' Keyword lists can make these spans tens of thousands of bytes.
        ' Keep each platform byte-comparison operation within one documented
        ' block so large or unaligned reads never cross a borrowed span.
#If (Defined(__FB_ARM__) And Not Defined(__FB_64BIT__)) Or _
    (__FB_ARCH__ = "s390x")
        ' The 32-bit ARM and s390x emulated libc paths can fault in wide
        ' comparisons of the long keyword tables. Read each byte inside the
        ' already validated span on these targets.
        For comparedBytes = 0 To byteCount - 1
            If sourceBytes[comparedBytes] <> compareBytes[comparedBytes] Then _
                Return 0
        Next comparedBytes
#Else
        If oma_BytesEqual(sourceBytes, compareBytes, byteCount) = 0 Then _
            Return 0
#EndIf
    End If
    position += byteCount
    Return -1
End Function

Private Function tiko_EditorMatchValue(ByRef key As Const String, ByRef position As Integer, _
    ByVal expectedValue As LongInt) As Integer
    If position < 0 OrElse position > Len(key) Then Return 0
    If SizeOf(LongInt) > Len(key) - position Then Return 0
    ' memcpy permits unaligned observations on every target. Compare the
    ' complete scalar without setting up a span comparison for eight bytes.
    Dim As LongInt recordedValue
    memcpy @recordedValue, StrPtr(key) + position, SizeOf(LongInt)
    If recordedValue <> expectedValue Then Return 0
    position += SizeOf(LongInt)
    Return -1
End Function

Private Function tiko_EditorMatchString(ByRef key As Const String, ByRef position As Integer, _
    ByRef expectedText As Const String) As Integer
    If position < 0 OrElse position > Len(key) Then Return 0
    If SizeOf(LongInt) > Len(key) - position Then Return 0
    Dim As LongInt recordedLength
    memcpy @recordedLength, StrPtr(key) + position, SizeOf(LongInt)
    If recordedLength <> CLngInt(Len(expectedText)) Then Return 0
    position += SizeOf(LongInt)
    Return tiko_EditorMatchBytes(key, position, StrPtr(expectedText), Len(expectedText))
End Function

Private Function tiko_EditorRenderHeaderMatches(ByVal w As Widget Ptr, _
    ByRef previousKey As Const String, ByRef position As Integer) As Integer
    If w = 0 OrElse w->data = 0 Then Return 0
    If tiko_EditorObservationCountsValid() = 0 Then Return 0
    Dim As Tiko_EditorHeaderFields fields
    fields.values(0) = tiko_ActiveDocument
    fields.values(1) = tiko_SyntaxHighlightingEnabled
    fields.values(2) = tiko_KeywordCase
    fields.values(3) = tiko_BraceHighlightEnabled
    fields.values(4) = tiko_OccurrenceHighlightEnabled
    fields.values(5) = tiko_BracePositionA
    fields.values(6) = tiko_BracePositionB
    fields.values(7) = tiko_BracePositionAIsBad
    fields.values(8) = tiko_DebuggerActive
    fields.values(9) = tiko_DebuggerCurrentDocument
    fields.values(10) = tiko_DebuggerCurrentLine
    If tiko_EditorMatchBytes(previousKey, position, @fields.values(0), SizeOf(fields)) = 0 Then Return 0
    For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
        If tiko_EditorMatchString(previousKey, position, tiko_KeywordLists(listIndex)) = 0 Then Return 0
    Next listIndex
    If tiko_EditorMatchString(previousKey, position, tiko_FindHighlightMap) = 0 Then Return 0
    If tiko_EditorMatchValue(previousKey, position, tiko_OccurrenceRangeCount) = 0 Then Return 0
    Dim As LongInt pair(0 To 1)
    For rangeIndex As Integer = 0 To tiko_OccurrenceRangeCount - 1
        pair(0) = tiko_OccurrenceRanges(rangeIndex).startPosition
        pair(1) = tiko_OccurrenceRanges(rangeIndex).endPosition
        If tiko_EditorMatchBytes(previousKey, position, @pair(0), 2 * SizeOf(LongInt)) = 0 Then Return 0
    Next rangeIndex
    If tiko_ActiveDocument >= 0 AndAlso tiko_ActiveDocument < tiko_DocumentCount Then
        With tiko_Documents(tiko_ActiveDocument)
            Dim As LongInt counts(0 To 3)
            counts(0) = .bookmark_count: counts(1) = .breakpoint_count
            counts(2) = .fold_count: counts(3) = .fold_header_count
            If tiko_EditorMatchBytes(previousKey, position, @counts(0), 4 * SizeOf(LongInt)) = 0 Then Return 0
            For markerIndex As Integer = 0 To .bookmark_count - 1
                If tiko_EditorMatchValue(previousKey, position, .bookmark_offsets(markerIndex)) = 0 Then Return 0
            Next markerIndex
            For markerIndex As Integer = 0 To .breakpoint_count - 1
                If tiko_EditorMatchValue(previousKey, position, .breakpoint_offsets(markerIndex)) = 0 Then Return 0
            Next markerIndex
            For markerIndex As Integer = 0 To .fold_count - 1
                pair(0) = .fold_offsets(markerIndex): pair(1) = .fold_end_offsets(markerIndex)
                If tiko_EditorMatchBytes(previousKey, position, @pair(0), 2 * SizeOf(LongInt)) = 0 Then Return 0
            Next markerIndex
            For markerIndex As Integer = 0 To .fold_header_count - 1
                pair(0) = .fold_header_offsets(markerIndex): pair(1) = .fold_header_end_offsets(markerIndex)
                If tiko_EditorMatchBytes(previousKey, position, @pair(0), 2 * SizeOf(LongInt)) = 0 Then Return 0
            Next markerIndex
        End With
    End If
    ' The metric suffix repeats document/fold identity and adds caret exposure.
    ' Generic textbox users have no application-owned metric suffix.
    If tiko_IsEditorWidget(w) <> 0 Then
        If tiko_EditorMatchValue(previousKey, position, tiko_ActiveDocument) = 0 Then Return 0
        If tiko_ActiveDocument >= 0 AndAlso tiko_ActiveDocument < tiko_DocumentCount Then
            Dim As TextBoxData Ptr d = w->data
            With tiko_Documents(tiko_ActiveDocument)
                If tiko_EditorMatchValue(previousKey, position, .fold_count) = 0 Then Return 0
                Dim As LongInt exposure(0 To 2)
                For foldIndex As Integer = 0 To .fold_count - 1
                    exposure(0) = .fold_offsets(foldIndex)
                    exposure(1) = .fold_end_offsets(foldIndex)
                    exposure(2) = IIf(d->cursor_pos > .fold_offsets(foldIndex) AndAlso _
                        d->cursor_pos < .fold_end_offsets(foldIndex), -1, 0)
                    If tiko_EditorMatchBytes(previousKey, position, @exposure(0), 3 * SizeOf(LongInt)) = 0 Then Return 0
                Next foldIndex
            End With
        End If
    End If
    Return -1
End Function

Private Function tiko_EditorRenderMatches(ByVal w As Widget Ptr, _
    ByRef previousKey As Const String, ByVal observationOffset As Integer) As Integer
    Dim As Integer position = observationOffset
    If tiko_EditorRenderHeaderMatches(w, previousKey, position) = 0 Then Return 0
    Return textbox_RenderObservationMatches(w, previousKey, position)
End Function

' Tiko owns these editor callbacks. A focus transition with a collapsed
' selection changes the caret row, provided the complete observed state agrees.
Private Function tiko_EditorFocusDamage(ByVal w As Widget Ptr, _
    ByRef previousKey As Const String, ByRef nextKey As Const String, _
    ByRef x As Integer, ByRef y As Integer, ByRef widthValue As Integer, _
    ByRef heightValue As Integer) As Integer
    If w = 0 OrElse w->data = 0 OrElse gui_KeyboardFocusVisible <> 0 Then Return 0
    Dim As TextBoxData Ptr d = w->data
    If d->wordwrap <> 0 OrElse Len(d->text) = 0 OrElse d->rendered_caret_h <= 0 OrElse _
       d->sel_start <> d->sel_end OrElse d->sel_start_virtual_space <> d->sel_end_virtual_space OrElse _
       (d->text_display_handler <> 0 AndAlso d->text_display_handler <> @tiko_TextDisplayCharacter) OrElse _
       d->text_color_handler <> 0 OrElse _
       d->text_style_handler <> @tiko_TextCharacterStyle OrElse _
       d->render_state_handler <> @tiko_PrepareTextRenderState Then Return 0
    Dim As Integer keyLength = Len(previousKey)
    If Len(nextKey) <> keyLength Then Return 0
    Dim As Integer observationOffset = w->retained_observation_offset
    If observationOffset < 32 OrElse observationOffset > keyLength Then Return 0
    Dim As String appHeader = tiko_EditorRenderHeader(w)
    If Len(appHeader) > keyLength - observationOffset Then Return 0
    Dim As Integer activeOffset = observationOffset + Len(appHeader)
    If keyLength - activeOffset < 9 Then Return 0
    ' The manager prefix ends in enabled, focus, keyboard-focus visibility and
    ' painter identity (four 8-byte fields). The textbox starts with active.
    ' Ignore only focus, active and the final blink byte. All geometry, source,
    ' selection, callbacks and application decorations must still match exactly.
    Dim As Integer focusOffset = observationOffset - 24
    If oma_BytesEqual(StrPtr(previousKey), StrPtr(nextKey), focusOffset) = 0 Then Return 0
    If oma_BytesEqual(StrPtr(previousKey) + focusOffset + 8, StrPtr(nextKey) + focusOffset + 8, _
        activeOffset - focusOffset - 8) = 0 Then Return 0
    If oma_BytesEqual(StrPtr(previousKey) + activeOffset + 8, StrPtr(nextKey) + activeOffset + 8, _
        keyLength - activeOffset - 9) = 0 Then Return 0
    ' A collapsed selection and nonempty source have no blur-dependent text
    ' decoration. Replay the caret row to remove or restore its visible cursor.
    x = w->ax: y = d->rendered_caret_y
    widthValue = w->w: heightValue = d->rendered_caret_h
    Return IIf(widthValue > 0 AndAlso heightValue > 0, -1, 0)
End Function

' A local row edit can replay just that row when source ends, viewport state
' and syntax state after the row are identical. The shared movement handler
' remains the fallback. This contract belongs to Tiko's row-based lexer, whose
' keyword lists and external indicators are already included in the visual key.
Private Function tiko_EditorRenderDamage(ByVal w As Widget Ptr, _
    ByRef previousKey As Const String, ByRef nextKey As Const String, _
    ByRef x As Integer, ByRef y As Integer, ByRef widthValue As Integer, _
    ByRef heightValue As Integer) As Integer
    If textbox_GetCursorRowRenderDamage(w, previousKey, nextKey, x, y, widthValue, heightValue) <> 0 Then Return -1
    If tiko_EditorFocusDamage(w, previousKey, nextKey, x, y, widthValue, heightValue) <> 0 Then Return -1
    If w = 0 OrElse w->data = 0 Then Return 0
    Dim As TextBoxData Ptr d = Cast(TextBoxData Ptr, w->data)
    If d->wordwrap <> 0 OrElse d->rendered_caret_h <= 0 OrElse d->text_display_handler <> 0 OrElse _
       d->text_style_handler <> @tiko_TextCharacterStyle OrElse d->text_color_handler <> 0 OrElse _
       d->render_state_handler <> @tiko_PrepareTextRenderState Then Return 0
    ' The textbox key ends in source length (8), six movement fields (48) and
    ' blink (1). All offsets below are checked before any borrowed-byte access.
    Const suffixBytes As Integer = 57
    Dim As Integer oldKeyLength = Len(previousKey), newKeyLength = Len(nextKey)
    If oldKeyLength < suffixBytes + 8 OrElse newKeyLength < suffixBytes + 8 Then Return 0
    Dim As LongInt oldLength64 = CVLongInt(Mid(previousKey, oldKeyLength - suffixBytes + 1, 8))
    Dim As LongInt newLength64 = CVLongInt(Mid(nextKey, newKeyLength - suffixBytes + 1, 8))
    If oldLength64 < 0 OrElse oldLength64 > TIKO_MAX_SOURCE_BYTES OrElse newLength64 > TIKO_MAX_SOURCE_BYTES OrElse _
       oldLength64 > oldKeyLength - suffixBytes - 8 OrElse _
       newLength64 <> Len(d->text) OrElse newLength64 > newKeyLength - suffixBytes - 8 Then Return 0
    Dim As Integer oldLength = CInt(oldLength64), newLength = CInt(newLength64)
    Dim As Integer oldOffset = oldKeyLength - suffixBytes - oldLength
    Dim As Integer newOffset = newKeyLength - suffixBytes - newLength
    If oldOffset <> newOffset Then Return 0
    ' The shared textbox header ends in its change serial and tracking flag.
    ' A serial change alone is not visual damage: the checked source rows and
    ' lexer states below decide whether the edit can stay on the caret row.
    ' Keep every other visual field, cue and application-owned prefix equal.
    Dim As Integer textboxOffset = w->retained_observation_offset
    If textboxOffset < 0 OrElse textboxOffset > oldKeyLength Then Return 0
    If tiko_EditorRenderHeaderMatches(w, previousKey, textboxOffset) = 0 Then Return 0
    Dim As Integer serialOffset = textboxOffset + SizeOf(Textbox_RenderFields) - 2 * SizeOf(LongInt)
    Dim As Integer prefixLength = oldOffset - 8
    If serialOffset < 0 OrElse serialOffset > prefixLength - SizeOf(LongInt) Then Return 0
    If oma_BytesEqual(StrPtr(previousKey), StrPtr(nextKey), serialOffset) = 0 OrElse _
       oma_BytesEqual(StrPtr(previousKey) + serialOffset + SizeOf(LongInt), _
           StrPtr(nextKey) + serialOffset + SizeOf(LongInt), _
           prefixLength - serialOffset - SizeOf(LongInt)) = 0 Then Return 0
    Dim As Integer oldMovement = oldKeyLength - 49 + 1
    Dim As LongInt oldCursor64 = CVLongInt(Mid(previousKey, oldMovement, 8))
    Dim As LongInt oldSelectionStart = CVLongInt(Mid(previousKey, oldMovement + 8, 8))
    Dim As LongInt oldSelectionEnd = CVLongInt(Mid(previousKey, oldMovement + 16, 8))
    If oldCursor64 < 0 OrElse oldCursor64 > oldLength OrElse d->cursor_pos < 0 OrElse _
       d->cursor_pos > newLength OrElse oldSelectionStart <> oldCursor64 OrElse _
       oldSelectionEnd <> oldCursor64 OrElse d->sel_start <> d->cursor_pos OrElse d->sel_end <> d->cursor_pos OrElse _
       d->cursor_virtual_space <> 0 OrElse d->sel_start_virtual_space <> 0 OrElse d->sel_end_virtual_space <> 0 Then Return 0
    If CVLongInt(Mid(previousKey, oldMovement + 24, 8)) <> 0 OrElse _
       CVLongInt(Mid(previousKey, oldMovement + 32, 8)) <> 0 OrElse _
       CVLongInt(Mid(previousKey, oldMovement + 40, 8)) <> 0 Then Return 0
    Dim As Const UByte Ptr oldBytes = StrPtr(previousKey) + oldOffset
    Dim As Integer oldStart = CInt(oldCursor64), oldEnd = CInt(oldCursor64)
    While oldStart > 0
        If oldBytes[oldStart - 1] = 10 OrElse oldBytes[oldStart - 1] = 13 Then Exit While
        oldStart -= 1
    Wend
    While oldEnd < oldLength
        If oldBytes[oldEnd] = 10 OrElse oldBytes[oldEnd] = 13 Then Exit While
        oldEnd += 1
    Wend
    Dim As Integer newStart = textbox_LineStart(d->text, d->cursor_pos)
    Dim As Integer newEnd = textbox_LineEnd(d->text, d->cursor_pos)
    If oldStart <> newStart OrElse oldLength - oldEnd <> newLength - newEnd Then Return 0
    If oma_BytesEqual(oldBytes, StrPtr(d->text), oldStart) = 0 OrElse _
       oma_BytesEqual(oldBytes + oldEnd, StrPtr(d->text) + newEnd, oldLength - oldEnd) = 0 Then Return 0
    Dim As Integer oldState, newState, colorState
    If tiko_PrepareTextRenderState(w, newStart, colorState, newState) = 0 Then Return 0
    oldState = newState
    Dim As String oldRow = Mid(previousKey, oldOffset + oldStart + 1, oldEnd - oldStart)
    Dim As String newRow = Mid(d->text, newStart + 1, newEnd - newStart)
    Dim As Integer keywordCharacter, styleCategory
    For characterIndex As Integer = 0 To Len(oldRow) - 1
        tiko_TextStyleColor oldRow, characterIndex, oldState, keywordCharacter, styleCategory
    Next characterIndex
    For characterIndex As Integer = 0 To Len(newRow) - 1
        tiko_TextStyleColor newRow, characterIndex, newState, keywordCharacter, styleCategory
    Next characterIndex
    If oldState = 5 Then oldState = 0
    If newState = 5 Then newState = 0
    If oldState <> newState Then Return 0
    x = w->ax: y = d->rendered_caret_y
    widthValue = w->w: heightValue = d->rendered_caret_h
    Return -1
End Function

' Chrome observations borrow GUI-thread state only for this call. Counts
' are checked before category/document helpers can index their fixed arrays.
Private Function tiko_ChromeCountsValid(ByVal w As Widget Ptr) As Integer
    If w = 0 Then Return 0
    If tiko_DocumentCount < 0 OrElse tiko_DocumentCount > TIKO_MAX_DOCUMENTS Then Return 0
    If w = tiko_Panel Then
        If tiko_ExplorerCategoryCount < 0 OrElse _
           tiko_ExplorerCategoryCount > TIKO_MAX_EXPLORER_CATEGORIES Then Return 0
    End If
    Return -1
End Function

Private Function tiko_ChromeMatchBytes(ByRef key As Const String, ByRef position As Integer, _
    ByVal expectedBytes As Const Any Ptr, ByVal byteCount As Integer) As Integer
    If position < 0 OrElse position > Len(key) OrElse byteCount < 0 Then Return 0
    If byteCount > Len(key) - position Then Return 0
    If byteCount > 0 Then
        If expectedBytes = 0 Then Return 0
        If oma_BytesEqual(StrPtr(key) + position, expectedBytes, byteCount) = 0 Then Return 0
    End If
    position += byteCount
    Return -1
End Function

Private Function tiko_ChromeMatchValue(ByRef key As Const String, ByRef position As Integer, _
    ByVal expectedValue As LongInt) As Integer
    If position < 0 OrElse position > Len(key) Then Return 0
    If SizeOf(LongInt) > Len(key) - position Then Return 0
    ' memcpy permits unaligned observations on every target. Compare the
    ' complete scalar without setting up a span comparison for eight bytes.
    Dim As LongInt recordedValue
    memcpy @recordedValue, StrPtr(key) + position, SizeOf(LongInt)
    If recordedValue <> expectedValue Then Return 0
    position += SizeOf(LongInt)
    Return -1
End Function

Private Function tiko_ChromeMatchString(ByRef key As Const String, ByRef position As Integer, _
    ByRef expectedText As Const String) As Integer
    If position < 0 OrElse position > Len(key) Then Return 0
    If SizeOf(LongInt) > Len(key) - position Then Return 0
    Dim As LongInt recordedLength
    memcpy @recordedLength, StrPtr(key) + position, SizeOf(LongInt)
    If recordedLength <> CLngInt(Len(expectedText)) Then Return 0
    position += SizeOf(LongInt)
    Return tiko_ChromeMatchBytes(key, position, StrPtr(expectedText), Len(expectedText))
End Function

' -------------------------------------------------------------------------
' Direct chrome observation comparison
' -------------------------------------------------------------------------
' Preserve the constructor's native MKLongInt/string stream exactly. Pointer
' hover, source bytes and computed captions remain dependencies. A changed key
' still uses the original constructor; no address or callback escapes here.
' SizeOf(array) returns an element size in FreeBASIC. Packed array spans use
' their declared element count explicitly.
Private Function tiko_ChromeRenderMatches(ByVal w As Widget Ptr, _
    ByRef previousKey As Const String, ByVal observationOffset As Integer) As Integer
    If tiko_ChromeCountsValid(w) = 0 Then Return 0
    Dim As Integer position = observationOffset
    Dim As LongInt hover(0 To 1)
    hover(0) = -1: hover(1) = -1
    If input_MouseX() >= w->ax AndAlso input_MouseX() < w->ax + w->w AndAlso _
       input_MouseY() >= w->ay AndAlso input_MouseY() < w->ay + w->h Then
        hover(0) = input_MouseX(): hover(1) = input_MouseY()
    End If
    If tiko_ChromeMatchBytes(previousKey, position, @hover(0), 2 * SizeOf(LongInt)) = 0 Then Return 0
    If w = tiko_MenuBar Then
        If tiko_ChromeMatchValue(previousKey, position, tiko_ActiveMenuIndex) = 0 Then Return 0
        For itemIndex As Integer = 0 To TIKO_MENU_COUNT - 1
            Dim As String caption = tiko_MenuCaption(itemIndex)
            If tiko_ChromeMatchString(previousKey, position, caption) = 0 Then Return 0
        Next itemIndex
    ElseIf w = tiko_Panel Then
        Dim As LongInt panel(0 To 5)
        panel(0) = tiko_SidePanelPage: panel(1) = tiko_ExplorerScroll
        panel(2) = tiko_ProjectActive: panel(3) = tiko_ActiveDocument
        panel(4) = tiko_DocumentCount: panel(5) = tiko_ExplorerRowHeight()
        If tiko_ChromeMatchBytes(previousKey, position, @panel(0), 6 * SizeOf(LongInt)) = 0 Then Return 0
        Dim As Integer firstCategory = IIf(tiko_ProjectActive <> 0, 1, 0)
        Dim As Integer categoryCount = IIf(tiko_ProjectActive <> 0, tiko_ExplorerCategoryCount, 1)
        For categoryIndex As Integer = firstCategory To categoryCount - 1
            If tiko_ChromeMatchString(previousKey, position, tiko_ExplorerCategories(categoryIndex).description) = 0 Then Return 0
            Dim As LongInt category(0 To 1)
            category(0) = tiko_CategoryHasDocuments(categoryIndex)
            category(1) = tiko_CategoryExpanded(categoryIndex)
            If tiko_ChromeMatchBytes(previousKey, position, @category(0), 2 * SizeOf(LongInt)) = 0 Then Return 0
        Next categoryIndex
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            With tiko_Documents(documentIndex)
                If tiko_ChromeMatchString(previousKey, position, .title) = 0 Then Return 0
                Dim As LongInt documentFields(0 To 2)
                documentFields(0) = .dirty: documentFields(1) = .is_missing
                documentFields(2) = tiko_DocumentCategory(documentIndex)
                If tiko_ChromeMatchBytes(previousKey, position, @documentFields(0), 3 * SizeOf(LongInt)) = 0 Then Return 0
            End With
        Next documentIndex
        For captionIndex As Integer = 0 To 2
            Dim As String caption
            Select Case captionIndex
            Case 0: caption = tiko_TranslateUI("EXPLORER")
            Case 1: caption = tiko_TranslateUI("Function List")
            Case 2: caption = tiko_TranslateUI("Bookmarks")
            End Select
            If tiko_ChromeMatchString(previousKey, position, caption) = 0 Then Return 0
        Next captionIndex
    ElseIf w = tiko_TabStrip Then
        Dim As LongInt tabs(0 To 2)
        tabs(0) = tiko_TabFirstVisible: tabs(1) = tiko_ActiveDocument
        tabs(2) = tiko_DocumentCount
        If tiko_ChromeMatchBytes(previousKey, position, @tabs(0), 3 * SizeOf(LongInt)) = 0 Then Return 0
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            With tiko_Documents(documentIndex)
                If tiko_ChromeMatchString(previousKey, position, .title) = 0 Then Return 0
                Dim As LongInt documentFields(0 To 2)
                documentFields(0) = .dirty: documentFields(1) = .tab_visible
                documentFields(2) = .is_missing
                If tiko_ChromeMatchBytes(previousKey, position, @documentFields(0), 3 * SizeOf(LongInt)) = 0 Then Return 0
            End With
        Next documentIndex
    ElseIf w = tiko_StatusBar Then
        If tiko_ChromeMatchString(previousKey, position, tiko_StatusText) = 0 Then Return 0
        Dim As LongInt status(0 To 2)
        status(0) = tiko_StatusNotFound: status(1) = tiko_BuildResultState
        status(2) = tiko_DocumentCount
        If tiko_ChromeMatchBytes(previousKey, position, @status(0), 3 * SizeOf(LongInt)) = 0 Then Return 0
        If tiko_Editor <> 0 AndAlso tiko_Editor->data <> 0 Then
            Dim As TextBoxData Ptr d = Cast(TextBoxData Ptr, tiko_Editor->data)
            Dim As LongInt editorFields(0 To 3)
            editorFields(0) = d->cursor_pos: editorFields(1) = d->sel_start
            editorFields(2) = d->sel_end: editorFields(3) = d->indent_width
            If tiko_ChromeMatchBytes(previousKey, position, @editorFields(0), 4 * SizeOf(LongInt)) = 0 Then Return 0
            If tiko_ChromeMatchString(previousKey, position, d->text) = 0 Then Return 0
        End If
        For fieldIndex As Integer = 0 To 6
            Dim As String caption = tiko_StatusBarFieldText(fieldIndex)
            If tiko_ChromeMatchString(previousKey, position, caption) = 0 Then Return 0
        Next fieldIndex
    End If
    Return IIf(position = Len(previousKey), -1, 0)
End Function

Private Function tiko_ChromeRenderObservation(ByVal w As Widget Ptr) As String
    If tiko_ChromeCountsValid(w) = 0 Then
        gui_InvalidateAll
        Return ""
    End If
    Dim As String result
    ' These renderers only inspect the pointer while it is inside their own
    ' rectangle. Movement over source text does not repaint the menu or tabs.
    If input_MouseX() >= w->ax AndAlso input_MouseX() < w->ax + w->w AndAlso _
       input_MouseY() >= w->ay AndAlso input_MouseY() < w->ay + w->h Then
        result = MKLongInt(input_MouseX()) & MKLongInt(input_MouseY())
    Else
        result = MKLongInt(-1) & MKLongInt(-1)
    End If
    If w = tiko_MenuBar Then
        result &= MKLongInt(tiko_ActiveMenuIndex)
        For itemIndex As Integer = 0 To TIKO_MENU_COUNT - 1
            Dim As String caption = tiko_MenuCaption(itemIndex)
            result &= MKLongInt(Len(caption)) & caption
        Next itemIndex
    ElseIf w = tiko_Panel Then
        ' Only the Explorer page opts into observation. Function-list and
        ' bookmark pages retain conservative repainting of their panel.
        result &= MKLongInt(tiko_SidePanelPage) & MKLongInt(tiko_ExplorerScroll) & _
            MKLongInt(tiko_ProjectActive) & MKLongInt(tiko_ActiveDocument) & _
            MKLongInt(tiko_DocumentCount) & MKLongInt(tiko_ExplorerRowHeight())
        Dim As Integer firstCategory = IIf(tiko_ProjectActive <> 0, 1, 0)
        Dim As Integer categoryCount = IIf(tiko_ProjectActive <> 0, tiko_ExplorerCategoryCount, 1)
        For categoryIndex As Integer = firstCategory To categoryCount - 1
            With tiko_ExplorerCategories(categoryIndex)
                result &= MKLongInt(Len(.description)) & .description
            End With
            result &= MKLongInt(tiko_CategoryHasDocuments(categoryIndex)) & _
                MKLongInt(tiko_CategoryExpanded(categoryIndex))
        Next categoryIndex
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            With tiko_Documents(documentIndex)
                result &= MKLongInt(Len(.title)) & .title & MKLongInt(.dirty) & _
                    MKLongInt(.is_missing) & MKLongInt(tiko_DocumentCategory(documentIndex))
            End With
        Next documentIndex
        For captionIndex As Integer = 0 To 2
            Dim As String caption
            Select Case captionIndex
            Case 0: caption = tiko_TranslateUI("EXPLORER")
            Case 1: caption = tiko_TranslateUI("Function List")
            Case 2: caption = tiko_TranslateUI("Bookmarks")
            End Select
            result &= MKLongInt(Len(caption)) & caption
        Next captionIndex
    ElseIf w = tiko_TabStrip Then
        result &= MKLongInt(tiko_TabFirstVisible) & MKLongInt(tiko_ActiveDocument) & _
            MKLongInt(tiko_DocumentCount)
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            With tiko_Documents(documentIndex)
                result &= MKLongInt(Len(.title)) & .title & MKLongInt(.dirty) & MKLongInt(.tab_visible) & MKLongInt(.is_missing)
            End With
        Next documentIndex
    ElseIf w = tiko_StatusBar Then
        result &= MKLongInt(Len(tiko_StatusText)) & tiko_StatusText & _
            MKLongInt(tiko_StatusNotFound) & MKLongInt(tiko_BuildResultState) & _
            MKLongInt(tiko_DocumentCount)
        If tiko_Editor <> 0 AndAlso tiko_Editor->data <> 0 Then
            Dim As TextBoxData Ptr d = Cast(TextBoxData Ptr, tiko_Editor->data)
            result &= MKLongInt(d->cursor_pos) & MKLongInt(d->sel_start) & _
                MKLongInt(d->sel_end) & MKLongInt(d->indent_width) & _
                MKLongInt(Len(d->text)) & d->text
        End If
        For fieldIndex As Integer = 0 To 6
            Dim As String caption = tiko_StatusBarFieldText(fieldIndex)
            result &= MKLongInt(Len(caption)) & caption
        Next fieldIndex
    End If
    Return result
End Function


Private Sub tiko_InitRetainedRendering()
    textbox_SetMetricsStateHandler tiko_EditorPrimary, @tiko_EditorMetricsObservation
    textbox_SetMetricsStateHandler tiko_EditorSecondary, @tiko_EditorMetricsObservation
    tiko_EditorPrimary->render_observation = @tiko_EditorRenderObservation
    tiko_EditorSecondary->render_observation = @tiko_EditorRenderObservation
    tiko_EditorPrimary->render_damage = @tiko_EditorRenderDamage
    tiko_EditorSecondary->render_damage = @tiko_EditorRenderDamage
    tiko_Output->render_observation = @textbox_GetRenderObservation
    tiko_FindBox->render_observation = @textbox_GetRenderObservation
    tiko_ReplaceBox->render_observation = @textbox_GetRenderObservation
    gui_SetRenderObservationMatcher tiko_EditorPrimary, @tiko_EditorRenderMatches
    gui_SetRenderObservationMatcher tiko_EditorSecondary, @tiko_EditorRenderMatches
    gui_SetRenderObservationMatcher tiko_Output, @textbox_RenderObservationMatches
    gui_SetRenderObservationMatcher tiko_FindBox, @textbox_RenderObservationMatches
    gui_SetRenderObservationMatcher tiko_ReplaceBox, @textbox_RenderObservationMatches
    tiko_MenuBar->render_observation = @tiko_ChromeRenderObservation
#ifdef __FB_DOS__
    gui_SetRenderObservationMatcher tiko_MenuBar, @tiko_ChromeRenderMatches
#endif
    tiko_TabStrip->render_observation = @tiko_ChromeRenderObservation
#ifdef __FB_DOS__
    gui_SetRenderObservationMatcher tiko_TabStrip, @tiko_ChromeRenderMatches
#endif
    tiko_StatusBar->render_observation = @tiko_ChromeRenderObservation
#ifdef __FB_DOS__
    gui_SetRenderObservationMatcher tiko_StatusBar, @tiko_ChromeRenderMatches
#endif
#ifdef __FB_DOS__
    ' DOS benefits from avoiding temporary chrome keys. Native targets retain
    ' construction: their measured comparisons did not establish a saving.
    ' Bind the Explorer matcher once. RenderFrame clears the observer for
    ' unobserved pages, preserving their conservative redraw behavior.
    tiko_Panel->render_observation = @tiko_ChromeRenderObservation
    gui_SetRenderObservationMatcher tiko_Panel, @tiko_ChromeRenderMatches
#endif
    gui_InvalidateAll
End Sub

#endif

' end of tiko_native_render.bi
