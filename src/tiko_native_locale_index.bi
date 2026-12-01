/'
    Project: Tiko Editor Native Localization
    File: tiko_native_locale_index.bi
    Purpose: Index repeated caption lookups during controlled GUI construction.
    Responsibilities: Validate English slots, sort bounded entry indexes and
        preserve exact-match precedence and ambiguous fallback rules.
    This file does not load catalogs, cache translated results or draw widgets.

    Read scopes belong to the GUI thread. The English catalog must remain
    unchanged until the matching EndRead. Selected translations remain live.
    Menu construction invokes no commands or language editors within a scope.
    Outside a scope, TranslateUI retains its legacy mutation-aware scan.
'/
#pragma once

' Three orderings share the existing normalized strings. Fixed entry indexes
' use 12 KiB on DOS and 24 KiB on 64-bit hosts, with no heap or recursive sort.
Private Const TIKO_LOCALE_INDEX_EXACT As Integer = 0
Private Const TIKO_LOCALE_INDEX_LOWER As Integer = 1
Private Const TIKO_LOCALE_INDEX_ELLIPSIS As Integer = 2
Private Const TIKO_LOCALE_MAX_READ_DEPTH As Integer = 32
Private Dim Shared As Integer tiko_LocaleIndexEntries(0 To 2, 0 To TIKO_LOCALE_ENTRY_COUNT - 1)
Private Dim Shared As Integer tiko_LocaleIndexCount, tiko_LocaleIndexValid, tiko_LocaleReadDepth

' -------------------------------------------------------------------------
' Bounded index ordering
' -------------------------------------------------------------------------

Private Function tiko_LocaleIndexLess(ByVal kind As Integer, ByVal leftEntry As Integer, _
    ByVal rightEntry As Integer) As Integer
    Select Case kind
    Case TIKO_LOCALE_INDEX_EXACT
        If tiko_LocaleCacheSource(leftEntry) < tiko_LocaleCacheSource(rightEntry) Then Return -1
        If tiko_LocaleCacheSource(leftEntry) > tiko_LocaleCacheSource(rightEntry) Then Return 0
    Case TIKO_LOCALE_INDEX_LOWER
        If tiko_LocaleCacheLower(leftEntry) < tiko_LocaleCacheLower(rightEntry) Then Return -1
        If tiko_LocaleCacheLower(leftEntry) > tiko_LocaleCacheLower(rightEntry) Then Return 0
    Case TIKO_LOCALE_INDEX_ELLIPSIS
        If tiko_LocaleCacheEllipsis(leftEntry) < tiko_LocaleCacheEllipsis(rightEntry) Then Return -1
        If tiko_LocaleCacheEllipsis(leftEntry) > tiko_LocaleCacheEllipsis(rightEntry) Then Return 0
    Case Else
        Return 0
    End Select
    ' Exact duplicates must keep the first catalog entry as the winner.
    Return IIf(leftEntry < rightEntry, -1, 0)
End Function

Private Sub tiko_LocaleIndexSift(ByVal kind As Integer, ByVal root As Integer, ByVal lastEntry As Integer)
    If lastEntry < 1 Then Exit Sub
    While root <= (lastEntry - 1) \ 2
        Dim As Integer child = root * 2 + 1
        If child < lastEntry AndAlso tiko_LocaleIndexLess(kind, _
           tiko_LocaleIndexEntries(kind, child), tiko_LocaleIndexEntries(kind, child + 1)) <> 0 Then child += 1
        If tiko_LocaleIndexLess(kind, tiko_LocaleIndexEntries(kind, root), _
           tiko_LocaleIndexEntries(kind, child)) = 0 Then Exit While
        Swap tiko_LocaleIndexEntries(kind, root), tiko_LocaleIndexEntries(kind, child)
        root = child
    Wend
End Sub

Private Sub tiko_LocaleIndexSort(ByVal kind As Integer)
    If tiko_LocaleIndexCount < 2 Then Exit Sub
    ' Heapsort bounds worst-case work and stack use even for duplicate keys.
    For root As Integer = tiko_LocaleIndexCount \ 2 - 1 To 0 Step -1
        tiko_LocaleIndexSift kind, root, tiko_LocaleIndexCount - 1
    Next root
    For lastEntry As Integer = tiko_LocaleIndexCount - 1 To 1 Step -1
        Swap tiko_LocaleIndexEntries(kind, 0), tiko_LocaleIndexEntries(kind, lastEntry)
        tiko_LocaleIndexSift kind, 0, lastEntry - 1
    Next lastEntry
End Sub

Private Function tiko_LocaleIndexCompareText(ByVal kind As Integer, ByVal entryIndex As Integer, _
    ByRef text As Const String) As Integer
    Select Case kind
    Case TIKO_LOCALE_INDEX_EXACT
        If tiko_LocaleCacheSource(entryIndex) < text Then Return -1
        If tiko_LocaleCacheSource(entryIndex) > text Then Return 1
    Case TIKO_LOCALE_INDEX_LOWER
        If tiko_LocaleCacheLower(entryIndex) < text Then Return -1
        If tiko_LocaleCacheLower(entryIndex) > text Then Return 1
    Case TIKO_LOCALE_INDEX_ELLIPSIS
        If tiko_LocaleCacheEllipsis(entryIndex) < text Then Return -1
        If tiko_LocaleCacheEllipsis(entryIndex) > text Then Return 1
    End Select
    Return 0
End Function

Private Function tiko_LocaleIndexLowerBound(ByVal kind As Integer, ByRef text As Const String) As Integer
    Dim As Integer firstEntry = 0
    Dim As Integer afterLast = tiko_LocaleIndexCount
    While firstEntry < afterLast
        Dim As Integer middle = firstEntry + (afterLast - firstEntry) \ 2
        If tiko_LocaleIndexCompareText(kind, tiko_LocaleIndexEntries(kind, middle), text) < 0 Then
            firstEntry = middle + 1
        Else
            afterLast = middle
        End If
    Wend
    Return firstEntry
End Function

' -------------------------------------------------------------------------
' GUI-thread read scopes
' -------------------------------------------------------------------------

Private Function tiko_LocaleBeginRead() As Integer
    If tiko_LocaleReadDepth < 0 OrElse tiko_LocaleReadDepth >= TIKO_LOCALE_MAX_READ_DEPTH Then Return 0
    If tiko_LocaleReadDepth > 0 Then
        tiko_LocaleReadDepth += 1
        Return -1
    End If
    Dim As Integer changed = IIf(tiko_LocaleIndexValid = 0 OrElse tiko_LocaleCacheIndexDirty <> 0, -1, 0)
    For entryIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
        ' Validate every exact source once, including cleared and empty slots.
        ' A failed string allocation declines the scope and keeps linear lookup.
        If tiko_LocaleCacheValid(entryIndex) = 0 OrElse _
           tiko_LocaleCacheSource(entryIndex) <> tiko_EnglishLocale(entryIndex) Then changed = -1
        If tiko_LocaleCacheRefresh(entryIndex) = 0 Then
            tiko_LocaleIndexValid = 0
            Return 0
        End If
    Next entryIndex
    If changed <> 0 Then
        tiko_LocaleIndexValid = 0
        tiko_LocaleIndexCount = 0
        For entryIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
            If tiko_LocaleCacheSource(entryIndex) = "" Then Continue For
            For kind As Integer = TIKO_LOCALE_INDEX_EXACT To TIKO_LOCALE_INDEX_ELLIPSIS
                tiko_LocaleIndexEntries(kind, tiko_LocaleIndexCount) = entryIndex
            Next kind
            tiko_LocaleIndexCount += 1
        Next entryIndex
        For kind As Integer = TIKO_LOCALE_INDEX_EXACT To TIKO_LOCALE_INDEX_ELLIPSIS
            tiko_LocaleIndexSort kind
        Next kind
        tiko_LocaleIndexValid = -1
        tiko_LocaleCacheIndexDirty = 0
    End If
    tiko_LocaleReadDepth = 1
    Return -1
End Function

Private Function tiko_LocaleEndRead() As Integer
    If tiko_LocaleReadDepth <= 0 Then Return 0
    tiko_LocaleReadDepth -= 1
    Return -1
End Function

' -------------------------------------------------------------------------
' Indexed translation with live selected text
' -------------------------------------------------------------------------

Private Function tiko_LocaleTranslateIndexed(ByRef text As Const String) As String
    Dim As Integer position = tiko_LocaleIndexLowerBound(TIKO_LOCALE_INDEX_EXACT, text)
    If position < tiko_LocaleIndexCount Then
        Dim As Integer entryIndex = tiko_LocaleIndexEntries(TIKO_LOCALE_INDEX_EXACT, position)
        If tiko_LocaleCacheSource(entryIndex) = text Then
            If tiko_SelectedLocale(entryIndex) <> "" Then _
                Return tiko_LocalePreserveDialogCue(text, tiko_SelectedLocale(entryIndex))
            Return text
        End If
    End If
    For kind As Integer = TIKO_LOCALE_INDEX_LOWER To TIKO_LOCALE_INDEX_ELLIPSIS
        Dim As String normalizedText
        If kind = TIKO_LOCALE_INDEX_LOWER Then
            normalizedText = LCase(text)
        Else
            normalizedText = tiko_LocaleNormalizeEllipsis(text)
            If normalizedText = "" Then Return text
        End If
        Dim As Integer foundMatch, ambiguousMatch
        Dim As String translation
        position = tiko_LocaleIndexLowerBound(kind, normalizedText)
        While position < tiko_LocaleIndexCount
            Dim As Integer entryIndex = tiko_LocaleIndexEntries(kind, position)
            If tiko_LocaleIndexCompareText(kind, entryIndex, normalizedText) <> 0 Then Exit While
            Dim As String candidate = tiko_SelectedLocale(entryIndex)
            If candidate = "" Then candidate = text
            If foundMatch = 0 Then
                translation = candidate
                foundMatch = -1
            ElseIf candidate <> translation Then
                ambiguousMatch = -1
            End If
            position += 1
        Wend
        If foundMatch <> 0 AndAlso ambiguousMatch = 0 Then Return tiko_LocalePreserveDialogCue(text, translation)
    Next kind
    Return text
End Function

/' end of tiko_native_locale_index.bi '/
