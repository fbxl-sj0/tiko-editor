/'
    Project: Tiko tests. File: tiko_editor_observation_smoke.bas.
    Purpose: Verify allocation-free matching of application editor state.
    Responsibilities: Compare exact old bytes and reject malformed keys/counts.
    This file does not draw widgets, dispatch input or write user documents.
    All widgets and arrays are owned by this single-thread test run.
'/
#lang "fb"
#define TIKO_NO_MAIN
#define TIKO_TEST_SETTINGS
#include once "../src/tiko.bas"
' -------------------------------------------------------------------------
' Independent previous serialization
' -------------------------------------------------------------------------
Private Function referenceMetrics(ByVal w As Widget Ptr) As String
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

Private Function referenceHeader(ByVal w As Widget Ptr) As String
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
    Return result & referenceMetrics(w)
End Function

Private Function referenceEditorMatches(ByVal w As Widget Ptr, _
    ByRef previousKey As Const String, ByVal observationOffset As Integer) As Integer
    If observationOffset < 0 OrElse observationOffset > Len(previousKey) Then Return 0
    Dim As String header = referenceHeader(w)
    If Len(header) > Len(previousKey) - observationOffset Then Return 0
    If oma_BytesEqual(StrPtr(previousKey) + observationOffset, StrPtr(header), Len(header)) = 0 Then Return 0
    Return textbox_RenderObservationMatches(w, previousKey, observationOffset + Len(header))
End Function
Private Dim Shared As Integer checks
Private Dim Shared As Widget testWidget
Private Dim Shared As TextBoxData testData
Private Sub require(ByVal condition As Integer, ByVal lineValue As Integer)
    checks += 1
    If condition = 0 Then
        Print "EDITOR_HEADER_FAIL "; lineValue
        End 1
    End If
End Sub
Private Function referenceKey(ByRef prefixText As Const String) As String
    Return prefixText & referenceHeader(@testWidget) & textbox_GetRenderObservation(@testWidget)
End Function
Private Sub compareMatchers(ByRef key As Const String, ByVal offset As Integer)
    Dim As Integer expected = referenceEditorMatches(@testWidget, key, offset)
    require tiko_EditorRenderMatches(@testWidget, key, offset) = expected, __LINE__
End Sub
Private Sub checkExact()
    Dim As String prefixText = "q" & Chr(0) & "xy"
    Dim As String key = referenceKey(prefixText)
    Dim As Integer position = Len(prefixText)
    require tiko_EditorRenderHeader(@testWidget) = referenceHeader(@testWidget), __LINE__
    require tiko_EditorRenderHeaderMatches(@testWidget, key, position), __LINE__
    require position = Len(prefixText) + Len(referenceHeader(@testWidget)), __LINE__
    require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)), __LINE__
    compareMatchers key, Len(prefixText)
End Sub
Private Sub seedRanges()
    ReDim tiko_OccurrenceRanges(0 To 1)
    tiko_OccurrenceRangeCount = 2
    tiko_OccurrenceRanges(0).startPosition = 1
    tiko_OccurrenceRanges(0).endPosition = 3
    tiko_OccurrenceRanges(1).startPosition = 7
    tiko_OccurrenceRanges(1).endPosition = 9
End Sub
' -------------------------------------------------------------------------
' Valid field and key variations
' -------------------------------------------------------------------------
testWidget.data = @testData
testData.text = "first" & Chr(0) & "line" & Chr(10) & "second"
testData.active = 0
testWidget.has_focus = 0
tiko_EditorPrimary = @testWidget
tiko_DocumentCount = 2
tiko_ActiveDocument = 0
For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
    tiko_KeywordLists(listIndex) = Chr(65 + listIndex) & "word" & Chr(0) & "end"
Next
tiko_FindHighlightMap = Chr(0) & Chr(1) & Chr(2) & Chr(0)
seedRanges
With tiko_Documents(0)
    .bookmark_count = 2
    .breakpoint_count = 2
    .fold_count = 2
    .fold_header_count = 2
    For markerIndex As Integer = 0 To 1
        .bookmark_offsets(markerIndex) = markerIndex + 1
        .breakpoint_offsets(markerIndex) = markerIndex + 2
        .fold_offsets(markerIndex) = markerIndex * 8
        .fold_end_offsets(markerIndex) = markerIndex * 8 + 5
        .fold_header_offsets(markerIndex) = markerIndex * 8
        .fold_header_end_offsets(markerIndex) = markerIndex * 8 + 4
    Next
End With
checkExact
Dim As String prefixText = "p" & Chr(0) & "abc", key, savedText
Dim As LongInt savedValue
key = referenceKey(prefixText)
savedValue = tiko_ActiveDocument
tiko_ActiveDocument Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_ActiveDocument = savedValue
key = referenceKey(prefixText)
savedValue = tiko_SyntaxHighlightingEnabled
tiko_SyntaxHighlightingEnabled Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_SyntaxHighlightingEnabled = savedValue
key = referenceKey(prefixText)
savedValue = tiko_KeywordCase
tiko_KeywordCase Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_KeywordCase = savedValue
key = referenceKey(prefixText)
savedValue = tiko_BraceHighlightEnabled
tiko_BraceHighlightEnabled Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_BraceHighlightEnabled = savedValue
key = referenceKey(prefixText)
savedValue = tiko_OccurrenceHighlightEnabled
tiko_OccurrenceHighlightEnabled Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_OccurrenceHighlightEnabled = savedValue
key = referenceKey(prefixText)
savedValue = tiko_BracePositionA
tiko_BracePositionA Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_BracePositionA = savedValue
key = referenceKey(prefixText)
savedValue = tiko_BracePositionB
tiko_BracePositionB Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_BracePositionB = savedValue
key = referenceKey(prefixText)
savedValue = tiko_BracePositionAIsBad
tiko_BracePositionAIsBad Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_BracePositionAIsBad = savedValue
key = referenceKey(prefixText)
savedValue = tiko_DebuggerActive
tiko_DebuggerActive Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_DebuggerActive = savedValue
key = referenceKey(prefixText)
savedValue = tiko_DebuggerCurrentDocument
tiko_DebuggerCurrentDocument Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_DebuggerCurrentDocument = savedValue
key = referenceKey(prefixText)
savedValue = tiko_DebuggerCurrentLine
tiko_DebuggerCurrentLine Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_DebuggerCurrentLine = savedValue
For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
    key = referenceKey(prefixText)
    savedText = tiko_KeywordLists(listIndex)
    tiko_KeywordLists(listIndex)[0] Xor= 1
    require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
    compareMatchers key, Len(prefixText)
    checkExact
    tiko_KeywordLists(listIndex) = savedText & Chr(0)
    require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
    compareMatchers key, Len(prefixText)
    checkExact
    tiko_KeywordLists(listIndex) = savedText
Next
key = referenceKey(prefixText)
savedText = tiko_FindHighlightMap
tiko_FindHighlightMap[0] Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_FindHighlightMap = savedText
key = referenceKey(prefixText)
savedValue = tiko_OccurrenceRanges(0).startPosition
tiko_OccurrenceRanges(0).startPosition Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_OccurrenceRanges(0).startPosition = savedValue
key = referenceKey(prefixText)
savedValue = tiko_OccurrenceRanges(1).endPosition
tiko_OccurrenceRanges(1).endPosition Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_OccurrenceRanges(1).endPosition = savedValue
key = referenceKey(prefixText)
savedValue = tiko_Documents(0).bookmark_offsets(1)
tiko_Documents(0).bookmark_offsets(1) Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_Documents(0).bookmark_offsets(1) = savedValue
key = referenceKey(prefixText)
savedValue = tiko_Documents(0).breakpoint_offsets(1)
tiko_Documents(0).breakpoint_offsets(1) Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_Documents(0).breakpoint_offsets(1) = savedValue
key = referenceKey(prefixText)
savedValue = tiko_Documents(0).fold_offsets(1)
tiko_Documents(0).fold_offsets(1) Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_Documents(0).fold_offsets(1) = savedValue
key = referenceKey(prefixText)
savedValue = tiko_Documents(0).fold_end_offsets(1)
tiko_Documents(0).fold_end_offsets(1) Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_Documents(0).fold_end_offsets(1) = savedValue
key = referenceKey(prefixText)
savedValue = tiko_Documents(0).fold_header_offsets(1)
tiko_Documents(0).fold_header_offsets(1) Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_Documents(0).fold_header_offsets(1) = savedValue
key = referenceKey(prefixText)
savedValue = tiko_Documents(0).fold_header_end_offsets(1)
tiko_Documents(0).fold_header_end_offsets(1) Xor= 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_Documents(0).fold_header_end_offsets(1) = savedValue
key = referenceKey(prefixText)
savedValue = tiko_Documents(0).bookmark_count
tiko_Documents(0).bookmark_count = 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_Documents(0).bookmark_count = savedValue
key = referenceKey(prefixText)
savedValue = tiko_Documents(0).breakpoint_count
tiko_Documents(0).breakpoint_count = 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_Documents(0).breakpoint_count = savedValue
key = referenceKey(prefixText)
savedValue = tiko_Documents(0).fold_count
tiko_Documents(0).fold_count = 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_Documents(0).fold_count = savedValue
key = referenceKey(prefixText)
savedValue = tiko_Documents(0).fold_header_count
tiko_Documents(0).fold_header_count = 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_Documents(0).fold_header_count = savedValue
key = referenceKey(prefixText)
savedValue = tiko_OccurrenceRangeCount
tiko_OccurrenceRangeCount = 1
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
tiko_OccurrenceRangeCount = savedValue
key = referenceKey(prefixText)
testData.cursor_pos = 1
Dim As Integer position = Len(prefixText)
require tiko_EditorRenderHeaderMatches(@testWidget, key, position) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
key = referenceKey(prefixText)
testData.cursor_pos = 2
position = Len(prefixText)
require tiko_EditorRenderHeaderMatches(@testWidget, key, position), __LINE__
compareMatchers key, Len(prefixText)
checkExact
testData.cursor_pos = 5
position = Len(prefixText)
require tiko_EditorRenderHeaderMatches(@testWidget, key, position) = 0, __LINE__
checkExact
testData.cursor_pos = 0
tiko_EditorPrimary = 0
checkExact
tiko_EditorSecondary = @testWidget
checkExact
tiko_EditorSecondary = 0
tiko_EditorPrimary = @testWidget
tiko_ActiveDocument = 1
checkExact
tiko_ActiveDocument = -1
checkExact
tiko_DocumentCount = 0
tiko_ActiveDocument = 0
checkExact
tiko_DocumentCount = 2
key = referenceKey(prefixText)
For cut As Integer = 0 To Len(key) - 1
    Dim As String broken = Left(key, cut)
    require tiko_EditorRenderMatches(@testWidget, broken, Len(prefixText)) = 0, __LINE__
    compareMatchers broken, Len(prefixText)
Next
For index As Integer = Len(prefixText) To Len(key) - 1
    Dim As String broken = key
    broken[index] Xor= 1
    require tiko_EditorRenderMatches(@testWidget, broken, Len(prefixText)) = 0, __LINE__
    compareMatchers broken, Len(prefixText)
Next
Dim As String extra = key & "x"
require tiko_EditorRenderMatches(@testWidget, extra, Len(prefixText)) = 0, __LINE__
compareMatchers extra, Len(prefixText)
For invalidOffset As Integer = -1 To Len(key) + 1
    If invalidOffset = Len(prefixText) Then Continue For
    compareMatchers key, invalidOffset
Next
require tiko_EditorRenderMatches(@testWidget, key, 2147483647) = 0, __LINE__
require tiko_EditorRenderMatches(0, key, 0) = 0, __LINE__
testWidget.data = 0
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
testWidget.data = @testData
' -------------------------------------------------------------------------
' Boundaries and malformed live array counts
' -------------------------------------------------------------------------
With tiko_Documents(0)
    .bookmark_count = TIKO_MAX_BOOKMARKS
    .breakpoint_count = TIKO_MAX_BREAKPOINTS
    .fold_count = TIKO_MAX_FOLD_POINTS
    .fold_header_count = TIKO_MAX_FOLD_POINTS
End With
checkExact
key = referenceKey(prefixText)
tiko_Documents(0).bookmark_offsets(TIKO_MAX_BOOKMARKS - 1) = -2147483647
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
compareMatchers key, Len(prefixText)
checkExact
savedValue = tiko_Documents(0).bookmark_count
tiko_Documents(0).bookmark_count = -1
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
tiko_Documents(0).bookmark_count = TIKO_MAX_BOOKMARKS + 1
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
tiko_Documents(0).bookmark_count = savedValue
savedValue = tiko_Documents(0).breakpoint_count
tiko_Documents(0).breakpoint_count = -1
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
tiko_Documents(0).breakpoint_count = TIKO_MAX_BREAKPOINTS + 1
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
tiko_Documents(0).breakpoint_count = savedValue
savedValue = tiko_Documents(0).fold_count
tiko_Documents(0).fold_count = -1
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
tiko_Documents(0).fold_count = TIKO_MAX_FOLD_POINTS + 1
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
tiko_Documents(0).fold_count = savedValue
savedValue = tiko_Documents(0).fold_header_count
tiko_Documents(0).fold_header_count = -1
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
tiko_Documents(0).fold_header_count = TIKO_MAX_FOLD_POINTS + 1
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
tiko_Documents(0).fold_header_count = savedValue
savedValue = tiko_DocumentCount
tiko_DocumentCount = -1
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
tiko_DocumentCount = TIKO_MAX_DOCUMENTS + 1
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
tiko_DocumentCount = savedValue
tiko_OccurrenceRangeCount = -1
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
tiko_OccurrenceRangeCount = 3
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
Erase tiko_OccurrenceRanges
tiko_OccurrenceRangeCount = 1
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
ReDim tiko_OccurrenceRanges(1 To 2)
tiko_OccurrenceRangeCount = 2
require tiko_EditorRenderHeader(@testWidget) = "", __LINE__
require tiko_EditorRenderMatches(@testWidget, key, Len(prefixText)) = 0, __LINE__
seedRanges
checkExact
' -------------------------------------------------------------------------
' Fixed-work isolated matcher timing
' -------------------------------------------------------------------------
' This measures only the observation algorithms. It does not time a GUI frame.
' Alternate the caret and its corresponding key to keep each iteration live.
With tiko_Documents(0)
    .bookmark_count = 2
    .breakpoint_count = 2
    .fold_count = 2
    .fold_header_count = 2
End With
Dim As String timingKeys(0 To 1)
For index As Integer = 0 To 1
    testData.cursor_pos = index
    timingKeys(index) = referenceKey(prefixText)
Next
Dim As Long benchmarkTotal
For phase As Integer = 0 To 2
    Dim As Double started = Timer
    For iteration As Integer = 0 To 3999
        Dim As Integer keyIndex = iteration And 1
        testData.cursor_pos = keyIndex
        If phase = 1 Then
            benchmarkTotal += IIf(tiko_EditorRenderMatches(@testWidget, timingKeys(keyIndex), Len(prefixText)) <> 0, 1, 0)
        Else
            benchmarkTotal += IIf(referenceEditorMatches(@testWidget, timingKeys(keyIndex), Len(prefixText)) <> 0, 1, 0)
        End If
    Next
    Dim As Double elapsed = Timer - started
    If elapsed < 0 Then elapsed += 86400
    Print "EDITOR_HEADER_ALGORITHM_SECONDS "; phase; ";"; elapsed
Next
require benchmarkTotal = 12000, __LINE__
Print "EDITOR_HEADER_PASS "; checks
End 0
' end of tiko_editor_observation_smoke.bas
