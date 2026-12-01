/'
    Project: Tiko Editor Native Indicators
    ---------------------------------------

    File: tiko_native_indicators.bi

    Purpose:

        Compute search, brace, and repeated-word indicators for the native
        editor.

    Responsibilities:

        - identify source words using Tiko's native word rules
        - ignore comments and strings while indexing FreeBASIC braces
        - cache bounded find highlights and source ranges until their inputs
          change
        - provide theme-colored marks to omaGUI's generic textbox renderer

    This file intentionally does NOT contain:

        - text drawing or editor widget behavior
        - Windows APIs, Scintilla calls, or platform-specific code
        - source editing or document persistence
'/

Const TIKO_INDICATOR_CHAR_APOSTROPHE As Integer = 39
Const TIKO_INDICATOR_CHAR_QUOTE As Integer = 34
Const TIKO_INDICATOR_CHAR_CR As Integer = 13
Const TIKO_INDICATOR_CHAR_LF As Integer = 10
Const TIKO_INDICATOR_CHAR_TAB As Integer = 9
Const TIKO_INDICATOR_CHAR_SPACE As Integer = 32


Private Function tiko_IndicatorIsWordCharacter( _
    ByVal characterCode As Integer _
) As Integer

    If characterCode >= 48 AndAlso characterCode <= 57 Then Return -1
    If characterCode >= 65 AndAlso characterCode <= 90 Then Return -1
    If characterCode >= 97 AndAlso characterCode <= 122 Then Return -1
    If characterCode = 95 Then Return -1
    Return 0

End Function


Private Function tiko_IndicatorWordIsValid( _
    ByRef wordText As Const String _
) As Integer

    If wordText = "" Then Return 0
    For characterIndex As Integer = 0 To Len(wordText) - 1
        If tiko_IsNameCharacter(wordText[characterIndex]) = 0 Then Return 0
    Next characterIndex
    Return -1

End Function


Private Function tiko_IndicatorWordMatchesAt( _
    ByRef sourceText As Const String, _
    ByRef wordText As Const String, _
    ByVal startPosition As Integer _
) As Integer

    Dim As Integer wordLength = Len(wordText)
    Dim As Integer afterPosition

    If wordLength <= 0 OrElse startPosition < 0 OrElse _
       startPosition + wordLength > Len(sourceText) Then Return 0

    For wordIndex As Integer = 0 To wordLength - 1
        If sourceText[startPosition + wordIndex] <> wordText[wordIndex] Then _
            Return 0
    Next wordIndex

    If startPosition > 0 AndAlso _
       tiko_IsNameCharacter(sourceText[startPosition - 1]) <> 0 Then _
        Return 0

    afterPosition = startPosition + wordLength
    If afterPosition < Len(sourceText) AndAlso _
       tiko_IsNameCharacter(sourceText[afterPosition]) <> 0 Then Return 0

    Return -1

End Function


Private Sub tiko_AddOccurrenceRange( _
    ByVal startPosition As Integer, ByVal endPosition As Integer _
)

    Dim As Integer newCapacity

    If startPosition < 0 OrElse endPosition <= startPosition Then Exit Sub
    If tiko_OccurrenceRangeCount >= tiko_OccurrenceRangeCapacity Then
        If tiko_OccurrenceRangeCapacity = 0 Then
            newCapacity = 64
            ReDim tiko_OccurrenceRanges(0 To newCapacity - 1)
        Else
            If tiko_OccurrenceRangeCapacity >= TIKO_MAX_SOURCE_BYTES Then _
                Exit Sub
            newCapacity = tiko_OccurrenceRangeCapacity * 2
            If newCapacity > TIKO_MAX_SOURCE_BYTES Then _
                newCapacity = TIKO_MAX_SOURCE_BYTES
            ReDim Preserve tiko_OccurrenceRanges(0 To newCapacity - 1)
        End If
        tiko_OccurrenceRangeCapacity = newCapacity
    End If

    tiko_OccurrenceRanges(tiko_OccurrenceRangeCount).startPosition = _
        startPosition
    tiko_OccurrenceRanges(tiko_OccurrenceRangeCount).endPosition = _
        endPosition
    tiko_OccurrenceRangeCount += 1

End Sub


Private Sub tiko_RebuildOccurrenceRanges( _
    ByRef sourceText As Const String, ByRef wordText As Const String _
)

    Dim As Integer matchCount
    Dim As Integer scanPosition
    Dim As Integer wordLength = Len(wordText)

    tiko_OccurrenceRangeCount = 0
    If tiko_IndicatorWordIsValid(wordText) = 0 Then Exit Sub
    If wordLength > Len(sourceText) Then Exit Sub

    scanPosition = 0
    While scanPosition <= Len(sourceText) - wordLength
        If tiko_IndicatorWordMatchesAt( _
            sourceText, wordText, scanPosition _
        ) <> 0 Then
            matchCount += 1
            scanPosition += wordLength
        Else
            scanPosition += 1
        End If
    Wend

    If matchCount <= 1 Then Exit Sub

    scanPosition = 0
    While scanPosition <= Len(sourceText) - wordLength
        If tiko_IndicatorWordMatchesAt( _
            sourceText, wordText, scanPosition _
        ) <> 0 Then
            tiko_AddOccurrenceRange( _
                scanPosition, scanPosition + wordLength _
            )
            scanPosition += wordLength
        Else
            scanPosition += 1
        End If
    Wend

End Sub


Private Sub tiko_EnsureBraceTokenCapacity(ByVal requiredCount As Integer)

    Dim As Integer newCapacity

    If requiredCount <= tiko_BraceTokenCapacity Then Exit Sub
    If tiko_BraceTokenCapacity = 0 Then
        newCapacity = 64
        ReDim tiko_BraceTokens(0 To newCapacity - 1)
    Else
        newCapacity = tiko_BraceTokenCapacity * 2
        If newCapacity < requiredCount Then newCapacity = requiredCount
        If newCapacity > TIKO_MAX_SOURCE_BYTES Then _
            newCapacity = TIKO_MAX_SOURCE_BYTES
        ReDim Preserve tiko_BraceTokens(0 To newCapacity - 1)
    End If
    tiko_BraceTokenCapacity = newCapacity

End Sub


Private Sub tiko_AddBraceToken( _
    ByVal sourcePosition As Integer, ByVal characterCode As Integer _
)

    tiko_EnsureBraceTokenCapacity(tiko_BraceTokenCount + 1)
    If tiko_BraceTokenCount >= tiko_BraceTokenCapacity Then Exit Sub
    tiko_BraceTokens(tiko_BraceTokenCount).position = sourcePosition
    tiko_BraceTokens(tiko_BraceTokenCount).characterCode = characterCode
    tiko_BraceTokenCount += 1

End Sub


Private Sub tiko_MarkBraceIgnored(ByVal sourcePosition As Integer)

    If sourcePosition < 0 OrElse _
       sourcePosition >= Len(tiko_BraceIgnoredMap) Then Exit Sub
    Mid(tiko_BraceIgnoredMap, sourcePosition + 1, 1) = Chr(1)

End Sub


Private Function tiko_IndicatorAsciiEquals( _
    ByVal characterCode As Integer, ByVal uppercaseCode As Integer _
) As Integer

    If characterCode = uppercaseCode OrElse _
       characterCode = uppercaseCode + 32 Then Return -1
    Return 0

End Function


Private Sub tiko_BuildBraceIndex(ByRef sourceText As Const String)

    Dim As Integer lexicalState
    Dim As Integer sourceLength = Len(sourceText)
    Dim As Integer characterCode
    Dim As Integer nextCode
    Dim As Integer previousCode
    Dim As Integer afterWordCode

    tiko_BraceTokenCount = 0
    tiko_BraceIgnoredMap = String(sourceLength, Chr(0))
    If sourceLength = 0 Then Exit Sub

    Dim As Integer scanPosition = 0
    While scanPosition < sourceLength
        characterCode = sourceText[scanPosition]
        nextCode = 0
        If scanPosition + 1 < sourceLength Then _
            nextCode = sourceText[scanPosition + 1]

        If characterCode = TIKO_INDICATOR_CHAR_CR OrElse _
           characterCode = TIKO_INDICATOR_CHAR_LF Then
            tiko_MarkBraceIgnored(scanPosition)
            If lexicalState = 2 OrElse lexicalState = 5 Then lexicalState = 0
            scanPosition += 1
            Continue While
        End If

        Select Case lexicalState
        Case 1
            tiko_MarkBraceIgnored(scanPosition)
            If characterCode = TIKO_INDICATOR_CHAR_APOSTROPHE AndAlso _
               nextCode = Asc("/") Then
                tiko_MarkBraceIgnored(scanPosition + 1)
                lexicalState = 0
                scanPosition += 2
                Continue While
            End If
        Case 2
            tiko_MarkBraceIgnored(scanPosition)
            If characterCode = TIKO_INDICATOR_CHAR_QUOTE Then
                If nextCode = TIKO_INDICATOR_CHAR_QUOTE Then
                    tiko_MarkBraceIgnored(scanPosition + 1)
                    scanPosition += 2
                    Continue While
                End If
                lexicalState = 0
            End If
        Case 5
            tiko_MarkBraceIgnored(scanPosition)
        Case Else
            If characterCode = Asc("/") AndAlso _
               nextCode = TIKO_INDICATOR_CHAR_APOSTROPHE Then
                tiko_MarkBraceIgnored(scanPosition)
                tiko_MarkBraceIgnored(scanPosition + 1)
                lexicalState = 1
                scanPosition += 2
                Continue While
            Elseif characterCode = TIKO_INDICATOR_CHAR_APOSTROPHE Then
                tiko_MarkBraceIgnored(scanPosition)
                lexicalState = 5
            Elseif characterCode = TIKO_INDICATOR_CHAR_QUOTE Then
                tiko_MarkBraceIgnored(scanPosition)
                lexicalState = 2
            Elseif tiko_IndicatorAsciiEquals( _
                characterCode, Asc("R") _
            ) <> 0 AndAlso scanPosition + 2 < sourceLength AndAlso _
               tiko_IndicatorAsciiEquals( _
                   sourceText[scanPosition + 1], Asc("E") _
               ) <> 0 AndAlso _
               tiko_IndicatorAsciiEquals( _
                   sourceText[scanPosition + 2], Asc("M") _
               ) <> 0 Then
                previousCode = 0
                afterWordCode = 0
                If scanPosition > 0 Then _
                    previousCode = sourceText[scanPosition - 1]
                If scanPosition + 3 < sourceLength Then _
                    afterWordCode = sourceText[scanPosition + 3]
                If (scanPosition = 0 OrElse _
                    tiko_IndicatorIsWordCharacter(previousCode) = 0) AndAlso _
                   (scanPosition + 3 >= sourceLength OrElse _
                    tiko_IndicatorIsWordCharacter(afterWordCode) = 0) Then
                    tiko_MarkBraceIgnored(scanPosition)
                    lexicalState = 5
                End If
            Else
                Select Case characterCode
                Case Asc("("), Asc(")"), Asc("["), Asc("]"), _
                     Asc("{"), Asc("}")
                    tiko_AddBraceToken(scanPosition, characterCode)
                End Select
            End If
        End Select

        scanPosition += 1
    Wend

End Sub


Private Function tiko_FindBraceToken(ByVal sourcePosition As Integer) As Integer

    Dim As Integer firstIndex = 0
    Dim As Integer lastIndex = tiko_BraceTokenCount - 1

    While firstIndex <= lastIndex
        Dim As Integer middleIndex = firstIndex + _
            (lastIndex - firstIndex) \ 2
        If tiko_BraceTokens(middleIndex).position = sourcePosition Then _
            Return middleIndex
        If tiko_BraceTokens(middleIndex).position < sourcePosition Then
            firstIndex = middleIndex + 1
        Else
            lastIndex = middleIndex - 1
        End If
    Wend

    Return -1

End Function


Private Function tiko_FindBraceMate( _
    ByVal tokenIndex As Integer, ByRef matePosition As Integer _
) As Integer

    Dim As Integer direction
    Dim As Integer matchingCode
    Dim As Integer depth = 1
    Dim As Integer scanIndex
    Dim As Integer sourceCode

    matePosition = -1
    If tokenIndex < 0 OrElse tokenIndex >= tiko_BraceTokenCount Then _
        Return 0

    Select Case tiko_BraceTokens(tokenIndex).characterCode
    Case Asc("("): direction = 1 : matchingCode = Asc(")")
    Case Asc(")"): direction = -1 : matchingCode = Asc("(")
    Case Asc("["): direction = 1 : matchingCode = Asc("]")
    Case Asc("]"): direction = -1 : matchingCode = Asc("[")
    Case Asc("{"): direction = 1 : matchingCode = Asc("}")
    Case Asc("}"): direction = -1 : matchingCode = Asc("{")
    Case Else: Return 0
    End Select

    scanIndex = tokenIndex + direction
    While scanIndex >= 0 AndAlso scanIndex < tiko_BraceTokenCount
        sourceCode = tiko_BraceTokens(scanIndex).characterCode
        If sourceCode = tiko_BraceTokens(tokenIndex).characterCode Then
            depth += 1
        Elseif sourceCode = matchingCode Then
            depth -= 1
            If depth = 0 Then
                matePosition = tiko_BraceTokens(scanIndex).position
                Return -1
            End If
        End If
        scanIndex += direction
    Wend

    Return 0

End Function


Private Sub tiko_SetBraceIndicator(ByVal sourcePosition As Integer)

    Dim As Integer tokenIndex = tiko_FindBraceToken(sourcePosition)
    Dim As Integer matePosition = -1

    If tokenIndex < 0 Then Exit Sub
    tiko_BracePositionA = sourcePosition
    tiko_BracePositionB = -1
    tiko_BracePositionAIsBad = -1
    If tiko_FindBraceMate(tokenIndex, matePosition) <> 0 Then
        tiko_BracePositionB = matePosition
        tiko_BracePositionAIsBad = 0
    End If

End Sub


Private Function tiko_FindStartingBrace( _
    ByRef sourceText As Const String, ByVal cursorPosition As Integer _
) As Integer

    Dim As Integer curlyStack
    Dim As Integer lineStart = tiko_LineStartAt(sourceText, cursorPosition)
    Dim As Integer roundStack
    Dim As Integer scanPosition = cursorPosition - 1
    Dim As Integer squareStack
    Dim As Integer characterCode

    While scanPosition >= 0
        If tiko_BraceIgnoredMap[scanPosition] <> 0 Then
            scanPosition -= 1
            Continue While
        End If

        characterCode = sourceText[scanPosition]
        If scanPosition < lineStart Then
            If characterCode = TIKO_INDICATOR_CHAR_SPACE OrElse _
               characterCode = TIKO_INDICATOR_CHAR_TAB Then
                scanPosition -= 1
                Continue While
            End If
            If characterCode <> Asc("_") Then Exit While
            lineStart = tiko_LineStartAt(sourceText, scanPosition)
            scanPosition -= 1
            Continue While
        End If

        Select Case characterCode
        Case Asc("("): roundStack -= 1
        Case Asc(")"): roundStack += 1
        Case Asc("["): squareStack -= 1
        Case Asc("]"): squareStack += 1
        Case Asc("{"): curlyStack -= 1
        Case Asc("}"): curlyStack += 1
        End Select

        If roundStack < 0 OrElse squareStack < 0 OrElse _
           curlyStack < 0 Then Return scanPosition
        scanPosition -= 1
    Wend

    Return -1

End Function


Private Sub tiko_UpdateBraceIndicators( _
    ByRef sourceText As Const String, ByVal cursorPosition As Integer _
)

    Dim As Integer candidatePosition
    Dim As Integer tokenIndex

    tiko_BracePositionA = -1
    tiko_BracePositionB = -1
    tiko_BracePositionAIsBad = 0

    candidatePosition = tiko_FindStartingBrace(sourceText, cursorPosition)
    If candidatePosition >= 0 Then tiko_SetBraceIndicator(candidatePosition)

    If cursorPosition > 0 Then
        tokenIndex = tiko_FindBraceToken(cursorPosition - 1)
        If tokenIndex >= 0 Then _
            tiko_SetBraceIndicator(cursorPosition - 1)
    End If

    tokenIndex = tiko_FindBraceToken(cursorPosition)
    If tokenIndex >= 0 Then tiko_SetBraceIndicator(cursorPosition)

End Sub


Private Function tiko_FindOccurrenceAt( _
    ByVal sourcePosition As Integer _
) As Integer

    Dim As Integer firstIndex = 0
    Dim As Integer lastIndex = tiko_OccurrenceRangeCount - 1

    While firstIndex <= lastIndex
        Dim As Integer middleIndex = firstIndex + _
            (lastIndex - firstIndex) \ 2
        If sourcePosition < _
           tiko_OccurrenceRanges(middleIndex).startPosition Then
            lastIndex = middleIndex - 1
        Elseif sourcePosition >= _
               tiko_OccurrenceRanges(middleIndex).endPosition Then
            firstIndex = middleIndex + 1
        Else
            Return middleIndex
        End If
    Wend

    Return -1

End Function


Private Sub tiko_UpdateFindHighlights()

    Dim As Integer findHighlightEnabled
    Dim As Integer findScopeStart
    Dim As Integer findScopeEnd
    Dim As Integer lastAllowedPosition
    Dim As Integer searchPosition
    Dim As Integer foundPosition
    Dim As Integer matchIsValid
    Dim As String searchText
    Dim As String searchSource
    Dim As String searchNeedle
    Dim As TextBoxData Ptr editorData

    findHighlightEnabled = IIf( _
        tiko_ShowFindBar <> 0 AndAlso _
        (tiko_FindMode = TIKO_FIND_MODE_FIND OrElse _
         tiko_FindMode = TIKO_FIND_MODE_REPLACE) AndAlso _
        tiko_Editor <> 0 AndAlso tiko_Editor->data <> 0 AndAlso _
        tiko_FindBox <> 0 AndAlso tiko_FindBox->data <> 0, -1, 0 _
    )
    If findHighlightEnabled = 0 Then
        If tiko_FindHighlightCacheInitialized = 0 OrElse _
           tiko_FindHighlightEnabledCache <> 0 Then
            tiko_FindHighlightMap = ""
            tiko_FindHighlightText = ""
            tiko_FindHighlightCacheInitialized = -1
            tiko_FindHighlightEnabledCache = 0
        End If
        Return
    End If

    editorData = Cast(TextBoxData Ptr, tiko_Editor->data)
    searchText = Cast(TextBoxData Ptr, tiko_FindBox->data)->text
    findScopeStart = 0
    findScopeEnd = Len(editorData->text)
    If tiko_FindSelectionIsValid() <> 0 Then
        findScopeStart = tiko_FindSelectionStart
        findScopeEnd = tiko_FindSelectionEnd
    End If

    If tiko_FindHighlightCacheInitialized <> 0 AndAlso _
       tiko_FindHighlightEnabledCache <> 0 AndAlso _
       tiko_FindHighlightDocument = tiko_ActiveDocument AndAlso _
       tiko_FindHighlightTextSerial = editorData->change_serial AndAlso _
       tiko_FindHighlightText = searchText AndAlso _
       tiko_FindHighlightMatchCase = tiko_FindMatchCase AndAlso _
       tiko_FindHighlightWholeWord = tiko_FindWholeWord AndAlso _
       tiko_FindHighlightStart = findScopeStart AndAlso _
       tiko_FindHighlightEnd = findScopeEnd Then Return

    ' One byte per source byte keeps lookup constant-time while placing a
    ' strict upper bound on the cache size.
    tiko_FindHighlightMap = String(Len(editorData->text), Chr(0))
    searchSource = editorData->text
    searchNeedle = searchText
    If tiko_FindMatchCase = 0 Then
        searchSource = UCase(searchSource)
        searchNeedle = UCase(searchNeedle)
    End If

    lastAllowedPosition = findScopeEnd - Len(searchText) + 1
    searchPosition = findScopeStart + 1
    While searchText <> "" AndAlso _
          searchPosition <= lastAllowedPosition
        foundPosition = InStr(searchPosition, searchSource, searchNeedle)
        If foundPosition = 0 OrElse _
           foundPosition > lastAllowedPosition Then Exit While

        matchIsValid = -1
        If tiko_FindWholeWord <> 0 Then
            matchIsValid = tiko_FindWholeWordAt( _
                editorData->text, foundPosition, Len(searchText) _
            )
        End If
        If matchIsValid <> 0 Then
            Mid(tiko_FindHighlightMap, foundPosition, Len(searchText)) = _
                String(Len(searchText), Chr(1))
            searchPosition = foundPosition + Len(searchText)
        Else
            searchPosition = foundPosition + 1
        End If
    Wend

    tiko_FindHighlightText = searchText
    tiko_FindHighlightDocument = tiko_ActiveDocument
    tiko_FindHighlightTextSerial = editorData->change_serial
    tiko_FindHighlightMatchCase = tiko_FindMatchCase
    tiko_FindHighlightWholeWord = tiko_FindWholeWord
    tiko_FindHighlightStart = findScopeStart
    tiko_FindHighlightEnd = findScopeEnd
    tiko_FindHighlightEnabledCache = -1
    tiko_FindHighlightCacheInitialized = -1

End Sub


Private Function tiko_FindHighlightAt( _
    ByVal sourcePosition As Integer _
) As Integer

    If sourcePosition < 0 OrElse _
       sourcePosition >= Len(tiko_FindHighlightMap) Then Return 0
    Return IIf(tiko_FindHighlightMap[sourcePosition] <> 0, -1, 0)

End Function


Function tiko_TextIndicator( _
    ByVal w As Widget Ptr, ByVal sourcePosition As Integer, _
    ByRef indicatorColor As ULong, ByRef indicatorAlpha As Integer, _
    ByRef indicatorStyle As Integer _
) As Integer

    indicatorColor = 0
    indicatorAlpha = 255
    indicatorStyle = TEXTBOX_INDICATOR_STYLE_BOX
    If w <> tiko_EditorPrimary AndAlso w <> tiko_EditorSecondary Then _
        Return 0

    If tiko_BraceHighlightEnabled <> 0 Then
        If sourcePosition = tiko_BracePositionA Then
            If tiko_BracePositionAIsBad <> 0 Then
                indicatorColor = tiko_ColorBraceBad
            Else
                indicatorColor = tiko_ColorBraceGood
            End If
            Return -1
        Elseif sourcePosition = tiko_BracePositionB Then
            indicatorColor = tiko_ColorBraceGood
            Return -1
        End If
    End If

    If tiko_FindHighlightAt(sourcePosition) <> 0 Then
        indicatorColor = tiko_ColorOccurrence
        indicatorAlpha = 60
        Return -1
    End If

    If tiko_OccurrenceHighlightEnabled <> 0 AndAlso _
       tiko_FindOccurrenceAt(sourcePosition) >= 0 Then
        indicatorColor = tiko_ColorOccurrence
        indicatorAlpha = 80
        Return -1
    End If

    Return 0

End Function


Sub tiko_UpdateTextIndicators()

    Dim As Integer braceMapChanged
    Dim As Integer braceEnabled = IIf(tiko_BraceHighlightEnabled <> 0, -1, 0)
    Dim As Integer cursorPosition
    Dim As Integer occurrenceEnabled = _
        IIf(tiko_OccurrenceHighlightEnabled <> 0, -1, 0)
    Dim As String currentWord
    Dim As TextBoxData Ptr textData

    tiko_UpdateFindHighlights
    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then
        tiko_OccurrenceRangeCount = 0
        tiko_BraceTokenCount = 0
        tiko_BraceIgnoredMap = ""
        tiko_BracePositionA = -1
        tiko_BracePositionB = -1
        tiko_OccurrenceCacheInitialized = 0
        tiko_BraceCacheInitialized = 0
        Exit Sub
    End If

    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    cursorPosition = textData->cursor_pos
    If cursorPosition < 0 Then cursorPosition = 0
    If cursorPosition > Len(textData->text) Then _
        cursorPosition = Len(textData->text)

    If occurrenceEnabled <> 0 Then currentWord = tiko_CurrentWord()
    If tiko_OccurrenceCacheInitialized = 0 OrElse _
       tiko_OccurrenceEditor <> tiko_Editor OrElse _
       tiko_OccurrenceTextSerial <> textData->change_serial OrElse _
       tiko_OccurrenceWord <> currentWord OrElse _
       tiko_OccurrenceEnabledCache <> occurrenceEnabled Then
        tiko_OccurrenceRangeCount = 0
        If occurrenceEnabled <> 0 Then _
            tiko_RebuildOccurrenceRanges(textData->text, currentWord)
        tiko_OccurrenceEditor = tiko_Editor
        tiko_OccurrenceTextSerial = textData->change_serial
        tiko_OccurrenceWord = currentWord
        tiko_OccurrenceEnabledCache = occurrenceEnabled
        tiko_OccurrenceCacheInitialized = -1
    End If

    braceMapChanged = 0
    If tiko_BraceCacheInitialized = 0 OrElse _
       tiko_BraceEditor <> tiko_Editor OrElse _
       tiko_BraceTextSerial <> textData->change_serial OrElse _
       tiko_BraceEnabledCache <> braceEnabled Then
        braceMapChanged = -1
        If braceEnabled <> 0 Then
            tiko_BuildBraceIndex(textData->text)
        Else
            tiko_BraceTokenCount = 0
            tiko_BraceIgnoredMap = ""
        End If
        tiko_BraceEditor = tiko_Editor
        tiko_BraceTextSerial = textData->change_serial
        tiko_BraceEnabledCache = braceEnabled
        tiko_BraceCacheInitialized = -1
    End If

    If braceEnabled = 0 Then
        tiko_BracePositionA = -1
        tiko_BracePositionB = -1
        tiko_BracePositionAIsBad = 0
        tiko_BraceCursorCache = cursorPosition
    Elseif braceMapChanged <> 0 OrElse _
           tiko_BraceCursorCache <> cursorPosition Then
        tiko_UpdateBraceIndicators(textData->text, cursorPosition)
        tiko_BraceCursorCache = cursorPosition
    End If

End Sub

/' end of tiko_native_indicators.bi '/
