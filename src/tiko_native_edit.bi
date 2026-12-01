/'
    Project: Tiko Editor Native Edit Commands
    ------------------------------------------

    File: tiko_native_edit.bi

    Purpose:

        Implement Tiko editing commands on the native omaGUI text buffer.

    Responsibilities:

        - provide selection-aware clipboard and source editing operations
        - use the textbox's bounded undo history for compound edits
        - track source bookmarks as document text changes
        - toggle gutter bookmarks and debugger breakpoints by source line
        - apply Tiko's character and block completion rules to editor input

    This file intentionally does NOT contain:

        - generic textbox behavior owned by omaGUI
        - file persistence or compiler invocation
        - platform-specific clipboard implementations
'/

Declare Function tiko_LineStartAt( _
    ByRef textValue As Const String, ByVal position As Integer _
) As Integer
Declare Sub tiko_GetLineRange( _
    ByRef textValue As Const String, ByVal lineStart As Integer, _
    ByRef lineEnd As Integer, ByRef lineAfter As Integer _
)
Declare Function tiko_LineNumberAt( _
    ByRef textValue As Const String, ByVal position As Integer _
) As Integer
Declare Function tiko_ApplyEditorText( _
    ByVal replacementText As String, _
    ByVal selectionStart As Integer, ByVal selectionEnd As Integer, _
    ByVal cursorPosition As Integer _
) As Integer

' -------------------------------------------------------------------------
' Position and line helpers
' -------------------------------------------------------------------------

Private Function tiko_ClampEditPosition( _
    ByRef textValue As Const String, ByVal position As Integer _
) As Integer

    If position < 0 Then Return 0
    If position > Len(textValue) Then Return Len(textValue)
    Return position

End Function


Private Function tiko_IsAutoPairBlank(ByVal characterCode As Integer) As Integer

    Return IIf( _
        characterCode = 0 OrElse characterCode = 32 OrElse _
        characterCode = 9 OrElse characterCode = 10 OrElse _
        characterCode = 13, -1, 0 _
    )

End Function


Private Function tiko_IsRemCommentWord( _
    ByRef textValue As Const String, ByVal position As Integer _
) As Integer
    ' REM is an ASCII keyword. Check its bounded bytes directly so lexical
    ' scans do not allocate and uppercase a substring for each source byte.
    If position < 0 OrElse position > Len(textValue) - 3 Then Return 0
    Return IIf((textValue[position] = Asc("R") OrElse textValue[position] = Asc("r")) AndAlso _
        (textValue[position + 1] = Asc("E") OrElse textValue[position + 1] = Asc("e")) AndAlso _
        (textValue[position + 2] = Asc("M") OrElse textValue[position + 2] = Asc("m")), -1, 0)
End Function


#include once "tiko_native_lexical_cache.bi"

Private Function tiko_CursorIsInComment( _
    ByRef textValue As Const String, ByVal position As Integer _
) As Integer

    Dim As Integer lexicalState
    Dim As Integer scanPosition
    Dim As Integer characterCode
    Dim As Integer nextCode
    Dim As Integer textLength = Len(textValue)

    If position < 0 Then Return 0
    If position > textLength Then position = textLength

    Static As TikoLexicalScanCache lexicalCache
    Static As String cachedSource
    tiko_LexicalCacheRestore lexicalCache, cachedSource, textValue, position, scanPosition, lexicalState

    While scanPosition < position
        characterCode = textValue[scanPosition]
        nextCode = 0
        If scanPosition + 1 < textLength Then _
            nextCode = textValue[scanPosition + 1]

        Select Case lexicalState
        Case 1
            If characterCode = 39 AndAlso nextCode = 47 Then
                lexicalState = 0
                scanPosition += 2
                Continue While
            End If
        Case 2
            If characterCode = 10 Then lexicalState = 0
        Case 3
            If characterCode = 34 Then
                If nextCode = 34 Then
                    scanPosition += 2
                    Continue While
                End If
                lexicalState = 0
            End If
        Case Else
            If characterCode = 47 AndAlso nextCode = 39 Then
                lexicalState = 1
                scanPosition += 2
                Continue While
            Elseif characterCode = 39 Then
                lexicalState = 2
            Elseif characterCode = 34 Then
                lexicalState = 3
            Elseif (characterCode = 82 OrElse characterCode = 114) AndAlso _
                   tiko_IsRemCommentWord(textValue, scanPosition) <> 0 Then
                Dim As Integer priorCode
                Dim As Integer afterCode
                If scanPosition > 0 Then _
                    priorCode = textValue[scanPosition - 1]
                If scanPosition + 3 < textLength Then _
                    afterCode = textValue[scanPosition + 3]
                If tiko_IsAutoPairBlank(priorCode) <> 0 OrElse _
                   priorCode = 58 Then
                    If tiko_IsAutoPairBlank(afterCode) <> 0 Then _
                        lexicalState = 2
                End If
            End If
        End Select

        scanPosition += 1
        If characterCode = 10 OrElse characterCode = 13 Then _
            tiko_LexicalCacheStore lexicalCache, cachedSource, scanPosition, lexicalState
    Wend

    Return IIf(lexicalState = 1 OrElse lexicalState = 2, -1, 0)

End Function


Private Sub tiko_AfterTypedEditorText( _
    ByVal w As Widget Ptr, ByRef insertedText As Const String _
)

    Dim As TextBoxData Ptr textData
    Dim As Integer insertionStart
    Dim As Integer previousCode
    Dim As Integer nextCode
    Dim As Integer previousBlank
    Dim As Integer nextBlank
    Dim As Integer characterCode
    Dim As String closingText

    If tiko_CharacterAutoCompleteEnabled = 0 OrElse _
       tiko_IsEditorWidget(w) = 0 OrElse w->data = 0 OrElse _
       Len(insertedText) <> 1 Then Exit Sub

    tiko_Editor = w
    tiko_LastEditorFocus = w
    textData = Cast(TextBoxData Ptr, w->data)
    insertionStart = textData->cursor_pos - Len(insertedText)
    If insertionStart < 0 OrElse insertionStart >= Len(textData->text) Then _
        Exit Sub
    If tiko_CursorIsInComment(textData->text, insertionStart) <> 0 Then _
        Exit Sub

    characterCode = Asc(insertedText)
    previousCode = 0
    nextCode = 0
    If insertionStart > 0 Then _
        previousCode = Asc(Mid(textData->text, insertionStart, 1))
    If insertionStart + 1 < Len(textData->text) Then _
        nextCode = Asc(Mid(textData->text, insertionStart + 2, 1))
    previousBlank = tiko_IsAutoPairBlank(previousCode)
    nextBlank = tiko_IsAutoPairBlank(nextCode)

    Select Case characterCode
    Case 40
        closingText = ")"
    Case 123
        closingText = "}"
    Case 91
        closingText = "]"
    Case 34
        If previousCode = 34 AndAlso nextCode = 34 Then
            textData->text = Left(textData->text, insertionStart + 1) & _
                Mid(textData->text, insertionStart + 3)
            textData->change_serial += 1
            textData->viewport_dirty = -1
            Exit Sub
        End If

        If (previousBlank <> 0 AndAlso nextBlank <> 0) OrElse _
           (previousCode = 40 AndAlso nextCode = 41) OrElse _
           (previousCode = 123 AndAlso nextCode = 125) OrElse _
           (previousCode = 91 AndAlso nextCode = 93) OrElse _
           (previousCode = 40 AndAlso nextBlank <> 0) OrElse _
           (previousBlank <> 0 AndAlso nextCode = 41) OrElse _
           (previousCode = 123 AndAlso nextBlank <> 0) OrElse _
           (previousBlank <> 0 AndAlso nextCode = 125) OrElse _
           (previousCode = 91 AndAlso nextBlank <> 0) OrElse _
           (previousBlank <> 0 AndAlso nextCode = 93) Then
            closingText = Chr(34)
        End If
    Case Else
        Exit Sub
    End Select

    If closingText = "" Then Exit Sub
    If (characterCode = 40 OrElse characterCode = 123 OrElse _
        characterCode = 91) AndAlso _
       (nextCode = 34 OrElse nextCode = 92) Then Exit Sub
    If textData->max_text_bytes > 0 AndAlso _
       Len(textData->text) >= textData->max_text_bytes Then Exit Sub

    textData->text = Left(textData->text, textData->cursor_pos) & _
        closingText & Mid(textData->text, textData->cursor_pos + 1)
    textData->change_serial += 1
    textData->viewport_dirty = -1

End Sub


Private Function tiko_NormalizeAutoCompleteLine( _
    ByRef sourceLine As Const String _
) As String

    Dim As Integer pendingSpace
    Dim As Integer characterCode
    Dim As String normalizedLine

    For characterIndex As Integer = 1 To Len(sourceLine)
        characterCode = Asc(Mid(sourceLine, characterIndex, 1))
        If characterCode = 32 OrElse characterCode = 9 Then
            If normalizedLine <> "" Then pendingSpace = -1
        Else
            If pendingSpace <> 0 Then normalizedLine &= " "
            normalizedLine &= UCase(Mid(sourceLine, characterIndex, 1))
            pendingSpace = 0
        End If
    Next characterIndex

    Return normalizedLine

End Function


Private Function tiko_AutoCompleteVisibleLine( _
    ByRef sourceLine As Const String, ByRef inBlockComment As Integer _
) As String

    Dim As Integer characterCode
    Dim As Integer nextCode
    Dim As Integer scanPosition = 1
    Dim As Integer inString
    Dim As String visibleLine

    While scanPosition <= Len(sourceLine)
        If inBlockComment <> 0 Then
            Dim As Integer commentEnd = InStr(scanPosition, sourceLine, "'/")
            If commentEnd = 0 Then Return visibleLine
            inBlockComment = 0
            scanPosition = commentEnd + 2
            Continue While
        End If

        characterCode = Asc(Mid(sourceLine, scanPosition, 1))
        nextCode = 0
        If scanPosition < Len(sourceLine) Then _
            nextCode = Asc(Mid(sourceLine, scanPosition + 1, 1))

        If inString <> 0 Then
            visibleLine &= Chr(characterCode)
            If characterCode = 34 Then
                If nextCode = 34 Then
                    visibleLine &= Chr(34)
                    scanPosition += 2
                    Continue While
                End If
                inString = 0
            End If
            scanPosition += 1
            Continue While
        End If

        If characterCode = 47 AndAlso nextCode = 39 Then
            inBlockComment = -1
            scanPosition += 2
            Continue While
        Elseif characterCode = 39 Then
            Exit While
        Elseif characterCode = 34 Then
            inString = -1
            visibleLine &= Chr(characterCode)
        Elseif (characterCode = 82 OrElse characterCode = 114) AndAlso _
               UCase(Mid(sourceLine, scanPosition, 3)) = "REM" Then
            Dim As Integer priorCode
            Dim As Integer afterCode
            If scanPosition > 1 Then _
                priorCode = Asc(Mid(sourceLine, scanPosition - 1, 1))
            If scanPosition + 3 <= Len(sourceLine) Then _
                afterCode = Asc(Mid(sourceLine, scanPosition + 3, 1))
            If tiko_IsAutoPairBlank(priorCode) <> 0 OrElse _
               priorCode = 58 Then
                If tiko_IsAutoPairBlank(afterCode) <> 0 Then Exit While
            End If
            visibleLine &= Chr(characterCode)
        Else
            visibleLine &= Chr(characterCode)
        End If
        scanPosition += 1
    Wend

    Return visibleLine

End Function


Private Function tiko_AutoCompleteBlockIsUnmatched( _
    ByRef sourceText As Const String, _
    ByRef startPhrase As Const String, _
    ByRef endPhrase As Const String, _
    ByVal blockKind As Integer _
) As Integer

    Dim As Integer lineStart
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer startCount
    Dim As Integer endCount
    Dim As Integer inBlockComment
    Dim As String lineText

    While lineStart <= Len(sourceText)
        tiko_GetLineRange(sourceText, lineStart, lineEnd, lineAfter)
        lineText = Mid( _
            sourceText, lineStart + 1, lineEnd - lineStart _
        )
        lineText = tiko_AutoCompleteVisibleLine(lineText, inBlockComment)
        lineText = tiko_NormalizeAutoCompleteLine(lineText)

        If blockKind = 2 OrElse blockKind = 3 Then
            If Left(lineText, 8) = "PRIVATE " Then
                lineText = LTrim(Mid(lineText, 9))
            Elseif Left(lineText, 7) = "PUBLIC " Then
                lineText = LTrim(Mid(lineText, 8))
            End If
            If blockKind = 2 AndAlso Left(lineText, 9) = "FUNCTION " Then
                Dim As Integer parameterPosition = InStr(lineText, "(")
                If parameterPosition > 0 Then _
                    lineText = Left(lineText, parameterPosition - 1)
                If InStr(lineText, "=") > 0 Then lineText = ""
            End If
        End If

        If blockKind = 1 Then
            If Left(lineText, 3) = "IF " AndAlso _
               Right(lineText, 5) = " THEN" Then
                startCount += 1
            End If
        Elseif Left(lineText, Len(startPhrase)) = startPhrase Then
            If blockKind = 4 AndAlso InStr(lineText, " AS ") > 0 Then
                ' TYPE ... AS declares a variable rather than a TYPE block.
            Else
                startCount += 1
            End If
        End If

        If Left(lineText, Len(endPhrase)) = endPhrase Then endCount += 1
        If lineAfter <= lineStart Then Exit While
        lineStart = lineAfter
    Wend

    Return IIf(startCount > endCount, -1, 0)

End Function


Private Function tiko_AutoCompleteForLoopVariable( _
    ByRef sourceLine As Const String _
) As String

    Dim As Integer scanPosition = 1
    Dim As Integer nameStart
    Dim As Integer characterCode
    Dim As Integer firstCode
    Dim As String loopVariable

    While scanPosition <= Len(sourceLine)
        characterCode = Asc(Mid(sourceLine, scanPosition, 1))
        If characterCode <> 32 AndAlso characterCode <> 9 Then Exit While
        scanPosition += 1
    Wend

    If UCase(Mid(sourceLine, scanPosition, 4)) <> "FOR " AndAlso _
       UCase(Mid(sourceLine, scanPosition, 4)) <> "FOR" & Chr(9) Then _
        Return ""
    scanPosition += 3

    While scanPosition <= Len(sourceLine)
        characterCode = Asc(Mid(sourceLine, scanPosition, 1))
        If characterCode <> 32 AndAlso characterCode <> 9 Then Exit While
        scanPosition += 1
    Wend
    nameStart = scanPosition

    While scanPosition <= Len(sourceLine)
        characterCode = Asc(Mid(sourceLine, scanPosition, 1))
        If (characterCode >= 48 AndAlso characterCode <= 57) OrElse _
           (characterCode >= 65 AndAlso characterCode <= 90) OrElse _
           (characterCode >= 97 AndAlso characterCode <= 122) OrElse _
           characterCode = 95 Then
            scanPosition += 1
        Else
            Exit While
        End If
    Wend

    If scanPosition = nameStart Then Return ""
    firstCode = Asc(Mid(sourceLine, nameStart, 1))
    If (firstCode >= 48 AndAlso firstCode <= 57) Then Return ""

    If scanPosition <= Len(sourceLine) Then
        characterCode = Asc(Mid(sourceLine, scanPosition, 1))
        If characterCode = 33 OrElse characterCode = 35 OrElse _
           characterCode = 36 OrElse characterCode = 37 OrElse _
           characterCode = 38 Then scanPosition += 1
    End If

    loopVariable = Mid(sourceLine, nameStart, scanPosition - nameStart)
    ' FOR EACH does not close with a numeric NEXT variable.
    If UCase(loopVariable) = "EACH" Then Return ""

    If scanPosition <= Len(sourceLine) Then
        characterCode = Asc(Mid(sourceLine, scanPosition, 1))
        If characterCode <> 32 AndAlso characterCode <> 9 AndAlso _
           characterCode <> 61 Then Return ""
    End If

    Return loopVariable

End Function


Private Sub tiko_AutoCompleteBlockAfterReturn()

    /'
        Return inserts a newline and copies the previous line's indentation in
        omaGUI. This step deepens the body indentation and adds a matching
        terminator when the source still contains an unmatched block opener.
    '/

    Dim As TextBoxData Ptr textData
    Dim As Integer currentLineStart
    Dim As Integer currentLineEnd
    Dim As Integer currentLineAfter
    Dim As Integer previousLineStart
    Dim As Integer previousLineEnd
    Dim As Integer cursorPosition
    Dim As Integer blockKind
    Dim As Integer hasUnmatchedEnd
    Dim As String loopVariable
    Dim As String previousLine
    Dim As String normalizedLine
    Dim As String startPhrase
    Dim As String endPhrase
    Dim As String endText
    Dim As String baseIndent
    Dim As String deepIndent
    Dim As String currentRemainder
    Dim As String currentLineText
    Dim As String trailingText
    Dim As String newText

    If tiko_AutoCompleteEnabled = 0 OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    If textData->active = 0 OrElse textData->read_only <> 0 Then Exit Sub
    If textData->cursor_pos <= 0 Then Exit Sub

    currentLineStart = tiko_LineStartAt( _
        textData->text, textData->cursor_pos _
    )
    If currentLineStart <= 0 Then Exit Sub
    previousLineStart = tiko_LineStartAt( _
        textData->text, currentLineStart - 1 _
    )
    previousLineEnd = currentLineStart - 1
    previousLine = Mid( _
        textData->text, previousLineStart + 1, _
        previousLineEnd - previousLineStart _
    )
    normalizedLine = tiko_NormalizeAutoCompleteLine(previousLine)
    If tiko_CursorIsInComment( _
        textData->text, currentLineStart - 1 _
    ) <> 0 Then Exit Sub

    If Left(normalizedLine, 3) = "IF " AndAlso _
       Right(normalizedLine, 5) = " THEN" Then
        blockKind = 1
        startPhrase = "IF "
        endPhrase = "END IF"
        endText = "end if"
    Elseif Left(normalizedLine, 12) = "SELECT CASE " Then
        startPhrase = "SELECT CASE "
        endPhrase = "END SELECT"
        endText = "end select"
    Elseif Left(normalizedLine, 4) = "FOR " Then
        startPhrase = "FOR "
        endPhrase = "NEXT"
        endText = "next"
        If tiko_ForNextVariableEnabled <> 0 Then
            loopVariable = tiko_AutoCompleteForLoopVariable(previousLine)
            If loopVariable <> "" Then endText &= " " & loopVariable
        End If
    Elseif Left(normalizedLine, 6) = "WHILE " OrElse _
           normalizedLine = "WHILE" Then
        startPhrase = "WHILE "
        endPhrase = "WEND"
        endText = "wend"
    Elseif Left(normalizedLine, 3) = "DO " OrElse _
           normalizedLine = "DO" Then
        startPhrase = "DO "
        endPhrase = "LOOP"
        endText = "loop"
    Elseif Left(normalizedLine, 17) = "PRIVATE FUNCTION " OrElse _
         Left(normalizedLine, 16) = "PUBLIC FUNCTION " OrElse _
         Left(normalizedLine, 9) = "FUNCTION " Then
        blockKind = 2
        startPhrase = "FUNCTION "
        endPhrase = "END FUNCTION"
        endText = "end function"
    Elseif Left(normalizedLine, 12) = "PRIVATE SUB " OrElse _
         Left(normalizedLine, 11) = "PUBLIC SUB " OrElse _
         Left(normalizedLine, 4) = "SUB " Then
        blockKind = 3
        startPhrase = "SUB "
        endPhrase = "END SUB"
        endText = "end sub"
    Elseif Left(normalizedLine, 9) = "PROPERTY " Then
        startPhrase = "PROPERTY "
        endPhrase = "END PROPERTY"
        endText = "end property"
    Elseif Left(normalizedLine, 9) = "OPERATOR " Then
        startPhrase = "OPERATOR "
        endPhrase = "END OPERATOR"
        endText = "end operator"
    Elseif Left(normalizedLine, 12) = "CONSTRUCTOR " Then
        startPhrase = "CONSTRUCTOR "
        endPhrase = "END CONSTRUCTOR"
        endText = "end constructor"
    Elseif Left(normalizedLine, 11) = "DESTRUCTOR " Then
        startPhrase = "DESTRUCTOR "
        endPhrase = "END DESTRUCTOR"
        endText = "end destructor"
    Elseif Left(normalizedLine, 5) = "TYPE " Then
        blockKind = 4
        startPhrase = "TYPE "
        endPhrase = "END TYPE"
        endText = "end type"
    Elseif Left(normalizedLine, 4) = "WITH " OrElse _
           normalizedLine = "WITH" Then
        startPhrase = "WITH "
        endPhrase = "END WITH"
        endText = "end with"
    Elseif Left(normalizedLine, 4) = "ENUM" AndAlso _
           (Len(normalizedLine) = 4 OrElse _
            Mid(normalizedLine, 5, 1) = " ") Then
        startPhrase = "ENUM "
        endPhrase = "END ENUM"
        endText = "end enum"
    Elseif Left(normalizedLine, 6) = "UNION " Then
        startPhrase = "UNION "
        endPhrase = "END UNION"
        endText = "end union"
    Else
        Exit Sub
    End If

    If startPhrase = "" OrElse endPhrase = "" Then Exit Sub
    hasUnmatchedEnd = tiko_AutoCompleteBlockIsUnmatched( _
        textData->text, startPhrase, endPhrase, blockKind _
    )

    For indentPosition As Integer = previousLineStart To previousLineEnd - 1
        Dim As Integer characterCode = Asc(Mid( _
            textData->text, indentPosition + 1, 1 _
        ))
        If characterCode <> 32 AndAlso characterCode <> 9 Then Exit For
        baseIndent &= Chr(characterCode)
    Next indentPosition
    If tiko_AutoIndentEnabled = 0 Then baseIndent = ""
    deepIndent = baseIndent
    If tiko_AutoIndentEnabled <> 0 Then
        If tiko_TabIndentSpacesEnabled <> 0 Then
            deepIndent &= Space(textData->indent_width)
        Else
            deepIndent &= Chr(9)
        End If
    End If

    cursorPosition = textData->cursor_pos
    tiko_GetLineRange( _
        textData->text, currentLineStart, currentLineEnd, currentLineAfter _
    )
    If cursorPosition > currentLineEnd Then cursorPosition = currentLineEnd
    currentRemainder = Mid( _
        textData->text, cursorPosition + 1, currentLineEnd - cursorPosition _
    )
    trailingText = Mid(textData->text, currentLineEnd + 1)

    If Left(startPhrase, 12) = "SELECT CASE " AndAlso _
       hasUnmatchedEnd <> 0 Then
        currentLineText = deepIndent & "case " & currentRemainder
        cursorPosition = currentLineStart + Len(deepIndent) + 5
    Else
        currentLineText = deepIndent & currentRemainder
        cursorPosition = currentLineStart + Len(deepIndent)
    End If

    newText = Left(textData->text, currentLineStart) & currentLineText
    If hasUnmatchedEnd <> 0 Then
        newText &= Chr(10) & baseIndent & endText & trailingText
        If trailingText = "" Then newText &= Chr(10)
    Else
        newText &= trailingText
    End If
    If Len(newText) > textData->max_text_bytes AndAlso _
       textData->max_text_bytes > 0 Then Exit Sub
    If Len(newText) > TIKO_MAX_SOURCE_BYTES Then Exit Sub

    If tiko_ApplyEditorText( _
        newText, cursorPosition, cursorPosition, cursorPosition _
    ) = 0 Then Exit Sub
    tiko_RebuildFunctionList

End Sub


Private Function tiko_LineStartAt( _
    ByRef textValue As Const String, ByVal position As Integer _
) As Integer

    position = tiko_ClampEditPosition(textValue, position)
    For scanPosition As Integer = position To 1 Step -1
        If Mid(textValue, scanPosition, 1) = Chr(10) Then _
            Return scanPosition
    Next scanPosition
    Return 0

End Function


Private Sub tiko_GetLineRange( _
    ByRef textValue As Const String, ByVal lineStart As Integer, _
    ByRef lineEnd As Integer, ByRef lineAfter As Integer _
)

    Dim As Integer newlinePosition = Instr(lineStart + 1, textValue, Chr(10))
    If newlinePosition = 0 Then
        lineEnd = Len(textValue)
        lineAfter = lineEnd
    Else
        lineEnd = newlinePosition - 1
        lineAfter = newlinePosition
    End If

End Sub


Private Sub tiko_ClearFindSelection()

    tiko_FindSelectionActive = 0
    tiko_FindSelectionStart = 0
    tiko_FindSelectionEnd = 0
    tiko_FindSelectionDocument = -1
    tiko_FindSelectionChangeSerial = 0
    If tiko_FindSelectionButton <> 0 Then _
        button_SetSelected(tiko_FindSelectionButton, 0)
    textbox_SetLineRangeHighlight(tiko_EditorPrimary, 0, 0, 0)
    textbox_SetLineRangeHighlight(tiko_EditorSecondary, 0, 0, 0)

End Sub


/'
    The native selection scope stores byte offsets from the captured document
    snapshot. Manual edits or a document switch invalidate that snapshot; the
    replace commands update the offsets and serial after their own edits.
'/
Private Function tiko_FindSelectionIsValid() As Integer

    Dim As TextBoxData Ptr textData

    If tiko_FindSelectionActive = 0 Then Return 0
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then
        tiko_ClearFindSelection
        Return 0
    End If

    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    If tiko_FindSelectionDocument <> tiko_ActiveDocument OrElse _
       tiko_FindSelectionChangeSerial <> textData->change_serial OrElse _
       tiko_FindSelectionStart < 0 OrElse _
       tiko_FindSelectionEnd < tiko_FindSelectionStart OrElse _
       tiko_FindSelectionEnd > Len(textData->text) Then
        tiko_ClearFindSelection
        Return 0
    End If

    Return -1

End Function


Private Function tiko_CaptureFindSelection() As Integer

    Dim As Integer selectionStart
    Dim As Integer selectionEnd
    Dim As Integer selectionFirstLine
    Dim As Integer selectionLastLine
    Dim As Integer firstLineNumber
    Dim As Integer lastLineNumber
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As TextBoxData Ptr textData

    tiko_CaptureFindSelection = 0
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return 0

    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    selectionStart = tiko_ClampEditPosition( _
        textData->text, textData->sel_start _
    )
    selectionEnd = tiko_ClampEditPosition( _
        textData->text, textData->sel_end _
    )
    If selectionEnd < selectionStart Then _
        Swap selectionStart, selectionEnd
    If selectionEnd <= selectionStart Then Return 0

    selectionFirstLine = tiko_LineStartAt(textData->text, selectionStart)
    selectionLastLine = tiko_LineStartAt(textData->text, selectionEnd)
    If selectionLastLine <= selectionFirstLine Then Return 0
    tiko_GetLineRange( _
        textData->text, selectionLastLine, lineEnd, lineAfter _
    )

    ' Match the legacy marker range: complete first and last selected lines,
    ' with the final line ending at its text boundary.
    tiko_FindSelectionStart = selectionFirstLine
    tiko_FindSelectionEnd = lineEnd
    firstLineNumber = tiko_LineNumberAt( _
        textData->text, selectionFirstLine _
    ) - 1
    lastLineNumber = tiko_LineNumberAt( _
        textData->text, selectionLastLine _
    ) - 1
    textbox_SetLineRangeHighlight( _
        tiko_EditorPrimary, firstLineNumber, lastLineNumber, -1 _
    )
    textbox_SetLineRangeHighlight( _
        tiko_EditorSecondary, firstLineNumber, lastLineNumber, -1 _
    )
    tiko_FindSelectionDocument = tiko_ActiveDocument
    tiko_FindSelectionChangeSerial = textData->change_serial
    tiko_FindSelectionActive = -1
    If tiko_FindSelectionButton <> 0 Then _
        button_SetSelected(tiko_FindSelectionButton, -1)
    tiko_CaptureFindSelection = -1

End Function


Private Sub tiko_CurrentLineRange( _
    ByRef textData As TextBoxData, _
    ByRef lineStart As Integer, ByRef lineEnd As Integer, _
    ByRef lineAfter As Integer _
)

    lineStart = tiko_LineStartAt(textData.text, textData.cursor_pos)
    tiko_GetLineRange textData.text, lineStart, lineEnd, lineAfter

End Sub


Private Function tiko_ApplyEditorText( _
    ByVal replacementText As String, _
    ByVal selectionStart As Integer, ByVal selectionEnd As Integer, _
    ByVal cursorPosition As Integer _
) As Integer

    Dim As TextBoxData Ptr textData
    Dim As Integer oldHorizontalScroll
    Dim As Integer oldVerticalScroll

    tiko_ApplyEditorText = 0
    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return 0
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    If textData->read_only <> 0 Then
        tiko_SetStatus("The current document is read only")
        Return 0
    End If
    If Len(replacementText) > TIKO_MAX_SOURCE_BYTES Then
        tiko_SetStatus("Edit exceeds the 2 MiB source limit")
        Return 0
    End If
    If replacementText = textData->text Then Return 0

    oldHorizontalScroll = textData->scroll_offset
    oldVerticalScroll = textData->v_scroll
    If textbox_SetText(tiko_Editor, replacementText, 0) = 0 Then
        tiko_SetStatus("Could not update the source buffer")
        Return 0
    End If

    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    textData->sel_start = tiko_ClampEditPosition(textData->text, selectionStart)
    textData->sel_end = tiko_ClampEditPosition(textData->text, selectionEnd)
    If textData->sel_end < textData->sel_start Then _
        Swap textData->sel_start, textData->sel_end
    textData->selection_anchor = textData->sel_start
    textData->cursor_pos = tiko_ClampEditPosition( _
        textData->text, cursorPosition _
    )
    textbox_ClearVirtualSpace(tiko_Editor)
    textData->scroll_offset = oldHorizontalScroll
    textData->v_scroll = oldVerticalScroll
    textData->viewport_dirty = -1
    textData->active = -1
    gui_SetFocus(tiko_Editor)
    tiko_CaptureActiveDocument
    tiko_ApplyEditorText = -1

End Function


Private Function tiko_LineNumberAt( _
    ByRef textValue As Const String, ByVal position As Integer _
) As Integer

    Dim As Integer lineNumber = 1

    position = tiko_ClampEditPosition(textValue, position)
    For scanPosition As Integer = 1 To position
        If Mid(textValue, scanPosition, 1) = Chr(10) Then _
            lineNumber += 1
    Next scanPosition
    Return lineNumber

End Function

' -------------------------------------------------------------------------
' Clipboard and edit commands
' -------------------------------------------------------------------------

Sub tiko_ChangeSelectionCase(ByVal caseMode As Integer)

    Dim As Integer selectionStart
    Dim As Integer selectionEnd
    Dim As Integer characterCode
    Dim As Integer previousCode
    Dim As TextBoxData Ptr textData
    Dim As String replacementText

    If caseMode < 1 OrElse caseMode > 3 Then Return
    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    selectionStart = tiko_ClampEditPosition(textData->text, textData->sel_start)
    selectionEnd = tiko_ClampEditPosition(textData->text, textData->sel_end)
    If selectionEnd < selectionStart Then Swap selectionStart, selectionEnd
    If selectionEnd <= selectionStart Then
        tiko_SetStatus("Select source text before changing its case")
        Return
    End If

    replacementText = Mid( _
        textData->text, selectionStart + 1, selectionEnd - selectionStart _
    )
    ' Source buffers are UTF-8 byte strings, so case conversion changes only
    ' ASCII letters and leaves multibyte sequences intact.
    For charPosition As Integer = 0 To Len(replacementText) - 1
        characterCode = replacementText[charPosition]
        If caseMode = 1 AndAlso characterCode >= 97 AndAlso _
           characterCode <= 122 Then
            replacementText[charPosition] = characterCode - 32
        Elseif caseMode >= 2 AndAlso characterCode >= 65 AndAlso _
              characterCode <= 90 Then
            replacementText[charPosition] = characterCode + 32
        End If
    Next charPosition

    If caseMode = 3 Then
        For charPosition As Integer = 0 To Len(replacementText) - 1
            If charPosition = 0 Then
                previousCode = 32
            Else
                previousCode = replacementText[charPosition - 1]
            End If
            If previousCode = 32 OrElse previousCode = 10 OrElse _
               previousCode = 13 Then
                characterCode = replacementText[charPosition]
                If characterCode >= 97 AndAlso characterCode <= 122 Then _
                    replacementText[charPosition] = characterCode - 32
            End If
        Next charPosition
    End If

    If tiko_ApplyEditorText( _
        Left(textData->text, selectionStart) & replacementText & _
            Mid(textData->text, selectionEnd + 1), _
        selectionStart + Len(replacementText), _
        selectionStart + Len(replacementText), _
        selectionStart + Len(replacementText) _
    ) <> 0 Then
        Select Case caseMode
        Case 1: tiko_SetStatus("Changed selection to uppercase")
        Case 2: tiko_SetStatus("Changed selection to lowercase")
        Case 3: tiko_SetStatus("Changed selection to mixed case")
        End Select
    End If

End Sub


Sub tiko_NewLineBelowCurrent()

    Dim As Integer lineStart
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer insertPosition
    Dim As TextBoxData Ptr textData
    Dim As String replacementText

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    If Len(textData->text) >= TIKO_MAX_SOURCE_BYTES Then
        tiko_SetStatus("New line exceeds the 2 MiB source limit")
        Return
    End If

    tiko_CurrentLineRange *textData, lineStart, lineEnd, lineAfter
    insertPosition = lineEnd
    replacementText = Left(textData->text, insertPosition) & Chr(10) & _
        Mid(textData->text, insertPosition + 1)
    If tiko_ApplyEditorText( _
        replacementText, insertPosition + 1, insertPosition + 1, _
        insertPosition + 1 _
    ) <> 0 Then tiko_SetStatus("Inserted a line below the current line")

End Sub


Sub tiko_ApplyIndentWidth()

    If tiko_IndentWidth < 0 Then tiko_IndentWidth = 0
    If tiko_IndentWidth > 16 Then tiko_IndentWidth = 16
    If tiko_IndentWidth = 0 Then tiko_TabIndentSpacesEnabled = 0
    If tiko_EditorPrimary <> 0 Then _
        textbox_SetIndentBehavior( _
            tiko_EditorPrimary, tiko_IndentWidth, tiko_AutoIndentEnabled, _
            IIf(tiko_TabIndentSpacesEnabled = 0, -1, 0) _
        )
    If tiko_EditorSecondary <> 0 Then _
        textbox_SetIndentBehavior( _
            tiko_EditorSecondary, tiko_IndentWidth, tiko_AutoIndentEnabled, _
            IIf(tiko_TabIndentSpacesEnabled = 0, -1, 0) _
        )

End Sub


Sub tiko_SetIndentWidth(ByVal indentWidth As Integer)

    If indentWidth < 0 Then indentWidth = 0
    If indentWidth > 16 Then indentWidth = 16
    If indentWidth = tiko_IndentWidth Then
        If indentWidth = 0 AndAlso tiko_TabIndentSpacesEnabled <> 0 Then
            tiko_TabIndentSpacesEnabled = 0
            tiko_ApplyIndentWidth
            tiko_SaveNativeSettings
        End If
        Return
    End If

    tiko_IndentWidth = indentWidth
    If indentWidth = 0 Then tiko_TabIndentSpacesEnabled = 0
    tiko_ApplyIndentWidth
    tiko_SaveNativeSettings
    tiko_SetStatus("Indent width: " & LTrim(Str(indentWidth)))

End Sub


Sub tiko_SetTabIndentSpaces(ByVal useSpaces As Integer)

    Dim As Integer nextState = IIf(useSpaces <> 0, -1, 0)
    If tiko_IndentWidth = 0 AndAlso nextState <> 0 Then
        tiko_SetStatus("Zero indent width inserts literal tab characters")
        Return
    End If
    If nextState = tiko_TabIndentSpacesEnabled Then Return

    tiko_TabIndentSpacesEnabled = nextState
    tiko_ApplyIndentWidth
    tiko_SaveNativeSettings
    tiko_SetStatus(IIf( _
        nextState <> 0, "Tab inserts spaces", "Tab inserts a tab character" _
    ))

End Sub


Sub tiko_SetCurrentLineEnding(ByVal lineEnding As Integer)

    Dim As Integer previousDirty

    If lineEnding <> 0 AndAlso lineEnding <> 1 Then Return
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return
    tiko_CaptureActiveDocument
    previousDirty = tiko_Documents(tiko_ActiveDocument).dirty
    tiko_Documents(tiko_ActiveDocument).line_ending = lineEnding
    tiko_Documents(tiko_ActiveDocument).dirty = IIf( _
        tiko_Documents(tiko_ActiveDocument).text <> _
            tiko_Documents(tiko_ActiveDocument).saved_text OrElse _
        tiko_Documents(tiko_ActiveDocument).line_ending <> _
            tiko_Documents(tiko_ActiveDocument).saved_line_ending OrElse _
        tiko_Documents(tiko_ActiveDocument).file_encoding <> _
            tiko_Documents(tiko_ActiveDocument).saved_file_encoding, _
        -1, 0 _
    )
    If previousDirty <> tiko_Documents(tiko_ActiveDocument).dirty Then
        tiko_RefreshDocumentList
        tiko_UpdateWindowTitle
    End If
    If lineEnding = 1 Then
        tiko_SetStatus("Line endings set to CRLF")
    Else
        tiko_SetStatus("Line endings set to LF")
    End If

End Sub


Sub tiko_SetFileEncoding(ByVal fileEncoding As Integer)

    Dim As Integer previousDirty

    If fileEncoding < TIKO_FILE_ENCODING_ANSI OrElse _
       fileEncoding > TIKO_FILE_ENCODING_UTF16_BOM Then Return
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return
    tiko_CaptureActiveDocument
    If tiko_Documents(tiko_ActiveDocument).file_encoding = fileEncoding Then _
        Return

    previousDirty = tiko_Documents(tiko_ActiveDocument).dirty
    tiko_Documents(tiko_ActiveDocument).file_encoding = fileEncoding
    tiko_Documents(tiko_ActiveDocument).dirty = IIf( _
        tiko_Documents(tiko_ActiveDocument).text <> _
            tiko_Documents(tiko_ActiveDocument).saved_text OrElse _
        tiko_Documents(tiko_ActiveDocument).line_ending <> _
            tiko_Documents(tiko_ActiveDocument).saved_line_ending OrElse _
        tiko_Documents(tiko_ActiveDocument).file_encoding <> _
            tiko_Documents(tiko_ActiveDocument).saved_file_encoding, _
        -1, 0 _
    )
    If previousDirty <> tiko_Documents(tiko_ActiveDocument).dirty Then
        tiko_RefreshDocumentList
        tiko_UpdateWindowTitle
    End If

    tiko_SetStatus("File encoding set to " & tiko_EncodingName(fileEncoding))

End Sub


Sub tiko_ConvertTabsToSpaces()

    Dim As Integer cursorPosition
    Dim As Integer selectionStart
    Dim As Integer selectionEnd
    Dim As Integer mappedCursor
    Dim As Integer mappedSelectionStart
    Dim As Integer mappedSelectionEnd
    Dim As Integer tabCount
    Dim As Integer outputPosition
    Dim As Integer indentationWidth
    Dim As Integer newLength
    Dim As TextBoxData Ptr textData
    Dim As String replacementText

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    indentationWidth = textData->indent_width
    If indentationWidth < 1 Then
        tiko_SetStatus("Choose a space indentation width before converting tabs")
        Return
    End If
    For charPosition As Integer = 0 To Len(textData->text) - 1
        If textData->text[charPosition] = 9 Then tabCount += 1
    Next charPosition
    If tabCount = 0 Then
        tiko_SetStatus("No tab characters in the current document")
        Return
    End If

    newLength = Len(textData->text) + tabCount * (indentationWidth - 1)
    If newLength > TIKO_MAX_SOURCE_BYTES Then
        tiko_SetStatus("Tab conversion exceeds the 2 MiB source limit")
        Return
    End If
    cursorPosition = tiko_ClampEditPosition( _
        textData->text, textData->cursor_pos _
    )
    selectionStart = tiko_ClampEditPosition( _
        textData->text, textData->sel_start _
    )
    selectionEnd = tiko_ClampEditPosition( _
        textData->text, textData->sel_end _
    )
    If selectionEnd < selectionStart Then Swap selectionStart, selectionEnd

    replacementText = String(newLength, Chr(0))
    For sourcePosition As Integer = 0 To Len(textData->text)
        If sourcePosition = cursorPosition Then mappedCursor = outputPosition
        If sourcePosition = selectionStart Then _
            mappedSelectionStart = outputPosition
        If sourcePosition = selectionEnd Then _
            mappedSelectionEnd = outputPosition
        If sourcePosition >= Len(textData->text) Then Exit For

        If textData->text[sourcePosition] = 9 Then
            For spacePosition As Integer = 1 To indentationWidth
                replacementText[outputPosition] = 32
                outputPosition += 1
            Next spacePosition
        Else
            replacementText[outputPosition] = textData->text[sourcePosition]
            outputPosition += 1
        End If
    Next sourcePosition

    If tiko_ApplyEditorText( _
        replacementText, mappedSelectionStart, mappedSelectionEnd, mappedCursor _
    ) <> 0 Then tiko_SetStatus("Converted tabs to spaces")

End Sub

Sub tiko_CopySelection()

    Dim As String selectionText

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    selectionText = textbox_GetSelectedText(tiko_Editor)
    If selectionText = "" Then
        tiko_SetStatus("Select source text before copying")
        Exit Sub
    End If

    clipboard_SetText(selectionText)
    tiko_SetStatus("Copied selection")

End Sub


Sub tiko_CutSelection()

    Dim As String selectionText

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    If Cast(TextBoxData Ptr, tiko_Editor->data)->read_only <> 0 Then
        tiko_SetStatus("The current document is read only")
        Exit Sub
    End If
    selectionText = textbox_GetSelectedText(tiko_Editor)
    If selectionText = "" Then
        tiko_SetStatus("Select source text before cutting")
        Exit Sub
    End If
    If textbox_ReplaceSelection(tiko_Editor, "") = 0 Then Return
    clipboard_SetText(selectionText)
    tiko_CaptureActiveDocument
    tiko_SetStatus("Cut selection")

End Sub


Sub tiko_PasteSelection()

    Dim As TextBoxData Ptr textData
    Dim As Integer insertVirtualSpace
    Dim As Integer selectionStart
    Dim As Integer selectionEnd
    Dim As Integer selectionStartVirtualSpace
    Dim As Integer selectionEndVirtualSpace
    Dim As Integer selectionActive
    Dim As String clipboardText

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    clipboardText = clipboard_GetText()
    If clipboardText = "" Then
        tiko_SetStatus("The clipboard has no text")
        Exit Sub
    End If
    selectionStart = tiko_ClampEditPosition(textData->text, textData->sel_start)
    selectionEnd = tiko_ClampEditPosition(textData->text, textData->sel_end)
    selectionStartVirtualSpace = textData->sel_start_virtual_space
    selectionEndVirtualSpace = textData->sel_end_virtual_space
    If selectionStartVirtualSpace < 0 Then selectionStartVirtualSpace = 0
    If selectionEndVirtualSpace < 0 Then selectionEndVirtualSpace = 0
    If selectionStartVirtualSpace > TEXTBOX_MAX_VIRTUAL_SPACE Then _
        selectionStartVirtualSpace = TEXTBOX_MAX_VIRTUAL_SPACE
    If selectionEndVirtualSpace > TEXTBOX_MAX_VIRTUAL_SPACE Then _
        selectionEndVirtualSpace = TEXTBOX_MAX_VIRTUAL_SPACE
    If selectionEnd < selectionStart OrElse _
       (selectionEnd = selectionStart AndAlso _
        selectionEndVirtualSpace < selectionStartVirtualSpace) Then
        Swap selectionStart, selectionEnd
        Swap selectionStartVirtualSpace, selectionEndVirtualSpace
    End If
    selectionActive = IIf( _
        selectionStart <> selectionEnd OrElse _
        selectionStartVirtualSpace <> selectionEndVirtualSpace, _
        -1, 0 _
    )
    insertVirtualSpace = IIf( _
        selectionActive <> 0, selectionStartVirtualSpace, _
        textData->cursor_virtual_space _
    )
    If insertVirtualSpace < 0 Then insertVirtualSpace = 0
    If insertVirtualSpace > TEXTBOX_MAX_VIRTUAL_SPACE Then _
        insertVirtualSpace = TEXTBOX_MAX_VIRTUAL_SPACE
    If Len(textData->text) - (selectionEnd - selectionStart) + _
       insertVirtualSpace + Len(clipboardText) > TIKO_MAX_SOURCE_BYTES Then
        tiko_SetStatus("Clipboard text exceeds the 2 MiB source limit")
        Exit Sub
    End If

    If textbox_ReplaceSelection(tiko_Editor, clipboardText) = 0 Then
        tiko_SetStatus("Could not paste clipboard text")
        Exit Sub
    End If
    tiko_CaptureActiveDocument
    tiko_SetStatus("Pasted clipboard text")

End Sub


Sub tiko_DeleteCurrentLine()

    Dim As TextBoxData Ptr textData
    Dim As Integer lineStart
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer deleteStart
    Dim As Integer deleteEnd
    Dim As String replacementText

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    tiko_CurrentLineRange *textData, lineStart, lineEnd, lineAfter
    deleteStart = lineStart
    deleteEnd = lineAfter
    If deleteEnd = lineEnd AndAlso deleteStart > 0 Then deleteStart -= 1
    replacementText = Left(textData->text, deleteStart) & _
        Mid(textData->text, deleteEnd + 1)
    If tiko_ApplyEditorText( _
        replacementText, deleteStart, deleteStart, deleteStart _
    ) <> 0 Then tiko_SetStatus("Deleted current line")

End Sub


Sub tiko_DuplicateLineOrSelection()

    Dim As TextBoxData Ptr textData
    Dim As Integer selectionStart
    Dim As Integer selectionEnd
    Dim As Integer lineStart
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer insertPosition
    Dim As String duplicateText
    Dim As String replacementText

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    selectionStart = tiko_ClampEditPosition(textData->text, textData->sel_start)
    selectionEnd = tiko_ClampEditPosition(textData->text, textData->sel_end)
    If selectionEnd < selectionStart Then Swap selectionStart, selectionEnd

    If selectionEnd > selectionStart Then
        duplicateText = Mid( _
            textData->text, selectionStart + 1, selectionEnd - selectionStart _
        )
        insertPosition = selectionEnd
    Else
        tiko_CurrentLineRange *textData, lineStart, lineEnd, lineAfter
        If lineAfter > lineEnd Then
            duplicateText = Mid( _
                textData->text, lineStart + 1, lineAfter - lineStart _
            )
            insertPosition = lineAfter
        Else
            duplicateText = Chr(10) & Mid( _
                textData->text, lineStart + 1, lineEnd - lineStart _
            )
            insertPosition = lineEnd
        End If
    End If

    replacementText = Left(textData->text, insertPosition) & _
        duplicateText & Mid(textData->text, insertPosition + 1)
    If tiko_ApplyEditorText( _
        replacementText, insertPosition, insertPosition + Len(duplicateText), _
        insertPosition + Len(duplicateText) _
    ) <> 0 Then tiko_SetStatus("Duplicated line or selection")

End Sub


Sub tiko_MoveCurrentLine(ByVal direction As Integer)

    Dim As TextBoxData Ptr textData
    Dim As Integer lineStart
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer adjacentStart
    Dim As Integer adjacentEnd
    Dim As Integer adjacentAfter
    Dim As Integer newLineStart
    Dim As Integer newCursor
    Dim As Integer cursorColumn
    Dim As String currentText
    Dim As String adjacentText
    Dim As String newSegment
    Dim As String replacementText

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    tiko_CurrentLineRange *textData, lineStart, lineEnd, lineAfter
    cursorColumn = textData->cursor_pos - lineStart
    currentText = Mid(textData->text, lineStart + 1, lineEnd - lineStart)

    If direction < 0 Then
        If lineStart <= 0 Then Exit Sub
        adjacentStart = tiko_LineStartAt(textData->text, lineStart - 1)
        tiko_GetLineRange textData->text, adjacentStart, adjacentEnd, adjacentAfter
        adjacentText = Mid( _
            textData->text, adjacentStart + 1, adjacentEnd - adjacentStart _
        )
        newSegment = currentText & Chr(10) & adjacentText & _
            IIf(lineAfter > lineEnd, Chr(10), "")
        replacementText = Left(textData->text, adjacentStart) & _
            newSegment & Mid(textData->text, lineAfter + 1)
        newLineStart = adjacentStart
    Else
        If lineAfter >= Len(textData->text) Then Exit Sub
        adjacentStart = lineAfter
        tiko_GetLineRange textData->text, adjacentStart, adjacentEnd, adjacentAfter
        adjacentText = Mid( _
            textData->text, adjacentStart + 1, adjacentEnd - adjacentStart _
        )
        newSegment = adjacentText & Chr(10) & currentText & _
            IIf(adjacentAfter > adjacentEnd, Chr(10), "")
        replacementText = Left(textData->text, lineStart) & _
            newSegment & Mid(textData->text, adjacentAfter + 1)
        newLineStart = lineStart + Len(adjacentText) + 1
    End If

    newCursor = newLineStart + cursorColumn
    If tiko_ApplyEditorText( _
        replacementText, newCursor, newCursor, newCursor _
    ) <> 0 Then
        tiko_SetStatus(IIf(direction < 0, "Moved line up", "Moved line down"))
    End If

End Sub


Sub tiko_SelectCurrentLine()

    Dim As TextBoxData Ptr textData
    Dim As Integer lineStart
    Dim As Integer lineEnd
    Dim As Integer lineAfter

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    tiko_CurrentLineRange *textData, lineStart, lineEnd, lineAfter
    textbox_ClearVirtualSpace(tiko_Editor)
    textData->sel_start = lineStart
    textData->sel_end = lineEnd
    textData->selection_anchor = lineStart
    textData->cursor_pos = lineEnd
    textData->viewport_dirty = -1
    gui_SetFocus(tiko_Editor)

End Sub


Sub tiko_CommentSelectedLines(ByVal addComment As Integer)

    Dim As TextBoxData Ptr textData
    Dim As Integer selectionStart
    Dim As Integer selectionEnd
    Dim As Integer lineStart
    Dim As Integer firstLineStart
    Dim As Integer lastLineStart
    Dim As Integer lastLineEnd
    Dim As Integer lastLineAfter
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer oldPosition
    Dim As Integer totalAdded
    Dim As Integer totalRemoved
    Dim As Integer cursorPosition
    Dim As Integer firstCommentPosition
    Dim As String commentText
    Dim As String lineText
    Dim As String newText

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 OrElse _
       tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Exit Sub
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    selectionStart = tiko_ClampEditPosition(textData->text, textData->sel_start)
    selectionEnd = tiko_ClampEditPosition(textData->text, textData->sel_end)
    If selectionEnd < selectionStart Then Swap selectionStart, selectionEnd
    firstLineStart = tiko_LineStartAt(textData->text, selectionStart)
    lastLineStart = tiko_LineStartAt(textData->text, selectionEnd)
    If selectionEnd > selectionStart AndAlso selectionEnd > 0 AndAlso _
       Mid(textData->text, selectionEnd, 1) = Chr(10) Then _
        lastLineStart = tiko_LineStartAt(textData->text, selectionEnd - 1)
    tiko_GetLineRange textData->text, lastLineStart, lastLineEnd, lastLineAfter

    commentText = "'"
    If LCase(Right(tiko_Documents(tiko_ActiveDocument).path, 3)) = ".rc" Then _
        commentText = "//"

    oldPosition = 0
    lineStart = firstLineStart
    firstCommentPosition = -1
    Do
        tiko_GetLineRange textData->text, lineStart, lineEnd, lineAfter
        newText &= Mid(textData->text, oldPosition + 1, lineStart - oldPosition)
        lineText = Mid(textData->text, lineStart + 1, lineEnd - lineStart)

        If addComment <> 0 Then
            If Trim(lineText) <> "" Then
                If firstCommentPosition < 0 Then _
                    firstCommentPosition = lineStart + totalAdded
                newText &= commentText
                totalAdded += Len(commentText)
            End If
            newText &= lineText
        Else
            Dim As Integer firstTextPosition = 0
            While firstTextPosition < Len(lineText)
                Dim As String firstCharacter = Mid( _
                    lineText, firstTextPosition + 1, 1 _
                )
                If firstCharacter <> " " AndAlso firstCharacter <> Chr(9) Then _
                    Exit While
                firstTextPosition += 1
            Wend

            If firstTextPosition < Len(lineText) AndAlso _
               Mid(lineText, firstTextPosition + 1, Len(commentText)) = commentText Then
                newText &= Left(lineText, firstTextPosition)
                newText &= Mid( _
                    lineText, firstTextPosition + Len(commentText) + 1 _
                )
                totalRemoved += Len(commentText)
            Else
                newText &= lineText
            End If
        End If

        If lineAfter > lineEnd Then newText &= Chr(10)
        oldPosition = lineAfter
        If lineStart = lastLineStart Then Exit Do
        lineStart = lineAfter
    Loop
    newText &= Mid(textData->text, oldPosition + 1)

    If newText = textData->text Then
        tiko_SetStatus(IIf( _
            addComment <> 0, "No lines to comment", "No comments to remove" _
        ))
        Exit Sub
    End If

    cursorPosition = textData->cursor_pos + totalAdded - totalRemoved
    If selectionStart = selectionEnd AndAlso addComment <> 0 AndAlso _
       firstCommentPosition >= 0 Then _
        cursorPosition = firstCommentPosition + Len(commentText)
    If selectionStart = selectionEnd Then
        selectionStart = cursorPosition
        selectionEnd = cursorPosition
    Else
        selectionEnd += totalAdded - totalRemoved
    End If

    If tiko_ApplyEditorText( _
        newText, selectionStart, selectionEnd, cursorPosition _
    ) <> 0 Then
        tiko_SetStatus(IIf( _
            addComment <> 0, "Commented selected lines", _
            "Uncommented selected lines" _
        ))
    End If

End Sub


Sub tiko_IndentSelectedLines(ByVal direction As Integer)

    Dim As TextBoxData Ptr textData
    Dim As Integer selectionStart
    Dim As Integer selectionEnd
    Dim As Integer cursorPosition
    Dim As Integer firstLineStart
    Dim As Integer lastLineStart
    Dim As Integer lineStart
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer oldPosition
    Dim As Integer indentWidth
    Dim As Integer indentTextLength
    Dim As Integer removeCount
    Dim As Integer addedBytes
    Dim As Integer removedBytes
    Dim As Integer newLineStart
    Dim As Integer relativePosition
    Dim As Integer mappedSelectionStart
    Dim As Integer mappedSelectionEnd
    Dim As Integer mappedCursor
    Dim As Integer haveMappedSelectionStart
    Dim As Integer haveMappedSelectionEnd
    Dim As Integer haveMappedCursor
    Dim As String lineText
    Dim As String indentText
    Dim As String newText

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    If textData->read_only <> 0 Then
        tiko_SetStatus("The current document is read only")
        Exit Sub
    End If

    selectionStart = tiko_ClampEditPosition( _
        textData->text, textData->sel_start _
    )
    selectionEnd = tiko_ClampEditPosition( _
        textData->text, textData->sel_end _
    )
    If selectionEnd < selectionStart Then _
        Swap selectionStart, selectionEnd
    cursorPosition = tiko_ClampEditPosition( _
        textData->text, textData->cursor_pos _
    )
    firstLineStart = tiko_LineStartAt(textData->text, selectionStart)
    lastLineStart = tiko_LineStartAt(textData->text, selectionEnd)
    If selectionEnd > selectionStart AndAlso selectionEnd > 0 AndAlso _
       Mid(textData->text, selectionEnd, 1) = Chr(10) Then _
        lastLineStart = tiko_LineStartAt(textData->text, selectionEnd - 1)

    indentWidth = textData->indent_width
    If indentWidth < 1 OrElse indentWidth > 16 Then indentWidth = 4
    If direction > 0 Then
        If tiko_TabIndentSpacesEnabled <> 0 Then
            indentText = Space(indentWidth)
        Else
            indentText = Chr(9)
        End If
        indentTextLength = Len(indentText)
    End If
    lineStart = firstLineStart

    Do
        tiko_GetLineRange textData->text, lineStart, lineEnd, lineAfter
        newText &= Mid( _
            textData->text, oldPosition + 1, lineStart - oldPosition _
        )
        newLineStart = Len(newText)
        lineText = Mid( _
            textData->text, lineStart + 1, lineEnd - lineStart _
        )

        If direction > 0 Then
            newText &= indentText & lineText
            addedBytes += indentTextLength
            removeCount = 0
        Else
            removeCount = 0
            While removeCount < indentWidth AndAlso _
                  removeCount < Len(lineText) AndAlso _
                  Mid(lineText, removeCount + 1, 1) = " "
                removeCount += 1
            Wend
            If removeCount = 0 AndAlso Left(lineText, 1) = Chr(9) Then _
                removeCount = 1
            newText &= Mid(lineText, removeCount + 1)
            removedBytes += removeCount
        End If

        If selectionStart >= lineStart AndAlso _
           selectionStart <= lineAfter Then
            relativePosition = selectionStart - lineStart
            If direction > 0 Then
                mappedSelectionStart = _
                    newLineStart + indentTextLength + relativePosition
            Else
                If relativePosition < removeCount Then
                    relativePosition = 0
                Else
                    relativePosition -= removeCount
                End If
                mappedSelectionStart = newLineStart + relativePosition
            End If
            haveMappedSelectionStart = -1
        End If
        If selectionEnd >= lineStart AndAlso selectionEnd <= lineAfter Then
            relativePosition = selectionEnd - lineStart
            If direction > 0 Then
                mappedSelectionEnd = _
                    newLineStart + indentTextLength + relativePosition
            Else
                If relativePosition < removeCount Then
                    relativePosition = 0
                Else
                    relativePosition -= removeCount
                End If
                mappedSelectionEnd = newLineStart + relativePosition
            End If
            haveMappedSelectionEnd = -1
        End If
        If cursorPosition >= lineStart AndAlso cursorPosition <= lineAfter Then
            relativePosition = cursorPosition - lineStart
            If direction > 0 Then
                mappedCursor = _
                    newLineStart + indentTextLength + relativePosition
            Else
                If relativePosition < removeCount Then
                    relativePosition = 0
                Else
                    relativePosition -= removeCount
                End If
                mappedCursor = newLineStart + relativePosition
            End If
            haveMappedCursor = -1
        End If

        If lineAfter > lineEnd Then newText &= Chr(10)
        oldPosition = lineAfter
        If lineStart = lastLineStart Then Exit Do
        If lineAfter <= lineStart Then Exit Do
        lineStart = lineAfter
    Loop
    newText &= Mid(textData->text, oldPosition + 1)

    If newText = textData->text Then
        tiko_SetStatus(IIf( _
            direction > 0, "No lines to indent", "No indentation to remove" _
        ))
        Exit Sub
    End If

    If haveMappedSelectionStart = 0 Then _
        mappedSelectionStart = selectionStart + addedBytes - removedBytes
    If haveMappedSelectionEnd = 0 Then _
        mappedSelectionEnd = selectionEnd + addedBytes - removedBytes
    If haveMappedCursor = 0 Then _
        mappedCursor = cursorPosition + addedBytes - removedBytes

    If tiko_ApplyEditorText( _
        newText, mappedSelectionStart, mappedSelectionEnd, mappedCursor _
    ) <> 0 Then
        tiko_SetStatus(IIf( _
            direction > 0, "Indented selected lines", _
            "Unindented selected lines" _
        ))
    End If

End Sub

' -------------------------------------------------------------------------
' Bookmark state
' -------------------------------------------------------------------------

Sub tiko_AdjustBookmarks( _
    ByRef document As TikoDocument, _
    ByRef oldText As Const String, _
    ByRef newText As Const String _
)

    Dim As Integer commonPrefix = 0
    Dim As Integer commonSuffix = 0
    Dim As Integer oldChangeEnd
    Dim As Integer newChangeEnd
    Dim As Integer changeLength
    Dim As Integer bookmarkIndex
    Dim As Integer breakpointIndex
    Dim As Integer foldIndex

    ' Fold headers are cached separately because expanded procedures are
    ' absent from the document's serialized collapsed-fold list.
    document.fold_header_cache_valid = 0
    If document.bookmark_count <= 0 AndAlso _
       document.breakpoint_count <= 0 AndAlso _
       document.fold_count <= 0 Then Exit Sub

    While commonPrefix < Len(oldText) AndAlso _
          commonPrefix < Len(newText) AndAlso _
          Mid(oldText, commonPrefix + 1, 1) = Mid(newText, commonPrefix + 1, 1)
        commonPrefix += 1
    Wend
    While commonSuffix < Len(oldText) - commonPrefix AndAlso _
          commonSuffix < Len(newText) - commonPrefix AndAlso _
          Mid(oldText, Len(oldText) - commonSuffix, 1) = _
          Mid(newText, Len(newText) - commonSuffix, 1)
        commonSuffix += 1
    Wend

    oldChangeEnd = Len(oldText) - commonSuffix
    newChangeEnd = Len(newText) - commonSuffix
    changeLength = newChangeEnd - oldChangeEnd
    For bookmarkIndex = 0 To document.bookmark_count - 1
        If document.bookmark_offsets(bookmarkIndex) >= oldChangeEnd Then
            document.bookmark_offsets(bookmarkIndex) += changeLength
        Elseif document.bookmark_offsets(bookmarkIndex) > commonPrefix Then
            document.bookmark_offsets(bookmarkIndex) = commonPrefix
        End If
        document.bookmark_offsets(bookmarkIndex) = tiko_LineStartAt( _
            newText, document.bookmark_offsets(bookmarkIndex) _
        )
    Next bookmarkIndex

    For firstIndex As Integer = 0 To document.bookmark_count - 1
        For secondIndex As Integer = firstIndex + 1 To document.bookmark_count - 1
            If document.bookmark_offsets(secondIndex) < _
               document.bookmark_offsets(firstIndex) Then
                Swap document.bookmark_offsets(firstIndex), _
                    document.bookmark_offsets(secondIndex)
            End If
        Next secondIndex
    Next firstIndex

    bookmarkIndex = 0
    While bookmarkIndex < document.bookmark_count - 1
        If document.bookmark_offsets(bookmarkIndex) = _
           document.bookmark_offsets(bookmarkIndex + 1) Then
            For moveIndex As Integer = bookmarkIndex + 1 To _
                document.bookmark_count - 2
                document.bookmark_offsets(moveIndex) = _
                    document.bookmark_offsets(moveIndex + 1)
            Next moveIndex
            document.bookmark_count -= 1
        Else
            bookmarkIndex += 1
        End If
    Wend

    For breakpointIndex = 0 To document.breakpoint_count - 1
        If document.breakpoint_offsets(breakpointIndex) >= oldChangeEnd Then
            document.breakpoint_offsets(breakpointIndex) += changeLength
        Elseif document.breakpoint_offsets(breakpointIndex) > commonPrefix Then
            document.breakpoint_offsets(breakpointIndex) = commonPrefix
        End If
        document.breakpoint_offsets(breakpointIndex) = tiko_LineStartAt( _
            newText, document.breakpoint_offsets(breakpointIndex) _
        )
    Next breakpointIndex

    For firstIndex As Integer = 0 To document.breakpoint_count - 1
        For secondIndex As Integer = firstIndex + 1 To _
            document.breakpoint_count - 1
            If document.breakpoint_offsets(secondIndex) < _
               document.breakpoint_offsets(firstIndex) Then
                Swap document.breakpoint_offsets(firstIndex), _
                    document.breakpoint_offsets(secondIndex)
            End If
        Next secondIndex
    Next firstIndex

    breakpointIndex = 0
    While breakpointIndex < document.breakpoint_count - 1
        If document.breakpoint_offsets(breakpointIndex) = _
           document.breakpoint_offsets(breakpointIndex + 1) Then
            For moveIndex As Integer = breakpointIndex To _
                document.breakpoint_count - 2
                document.breakpoint_offsets(moveIndex) = _
                    document.breakpoint_offsets(moveIndex + 1)
            Next moveIndex
            document.breakpoint_count -= 1
        Else
            breakpointIndex += 1
        End If
    Wend

    For foldIndex = 0 To document.fold_count - 1
        If document.fold_offsets(foldIndex) >= oldChangeEnd Then
            document.fold_offsets(foldIndex) += changeLength
        Elseif document.fold_offsets(foldIndex) > commonPrefix Then
            document.fold_offsets(foldIndex) = commonPrefix
        End If
        document.fold_offsets(foldIndex) = tiko_LineStartAt( _
            newText, document.fold_offsets(foldIndex) _
        )
    Next foldIndex
    tiko_RebuildFoldPoints(document, newText)

End Sub


Function tiko_BreakpointListText( _
    ByRef document As TikoDocument _
) As String

    Dim As String breakpointText

    For breakpointIndex As Integer = 0 To document.breakpoint_count - 1
        If breakpointIndex > 0 Then breakpointText &= ","
        breakpointText &= LTrim(Str( _
            tiko_LineNumberAt( _
                document.text, document.breakpoint_offsets(breakpointIndex) _
            ) - 1 _
        ))
    Next breakpointIndex

    Return breakpointText

End Function


Function tiko_GutterMarkerStyle( _
    ByVal w As Widget Ptr, _
    ByVal lineNumber As Integer, _
    ByVal lineStart As Integer, _
    ByRef foregroundColor As ULong, _
    ByRef backgroundColor As ULong _
) As Integer

    If tiko_IsEditorWidget(w) = 0 OrElse tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return 0

    If tiko_DebuggerActive <> 0 AndAlso _
       tiko_ActiveDocument = tiko_DebuggerCurrentDocument AndAlso _
       lineNumber = tiko_DebuggerCurrentLine Then
        foregroundColor = tiko_ColorDebugLine
        backgroundColor = tiko_ColorDebugLineBackground
        Return -1
    End If

    For breakpointIndex As Integer = 0 To _
        tiko_Documents(tiko_ActiveDocument).breakpoint_count - 1
        If tiko_Documents(tiko_ActiveDocument).breakpoint_offsets( _
            breakpointIndex _
        ) = lineStart Then
            foregroundColor = tiko_ColorBreakpoint
            backgroundColor = tiko_ColorBreakpointBackground
            Return -1
        End If
    Next breakpointIndex

    For bookmarkIndex As Integer = 0 To _
        tiko_Documents(tiko_ActiveDocument).bookmark_count - 1
        If tiko_Documents(tiko_ActiveDocument).bookmark_offsets( _
            bookmarkIndex _
        ) = lineStart Then
            foregroundColor = tiko_ColorBookmark
            backgroundColor = tiko_ColorBookmarkBackground
            Return -1
        End If
    Next bookmarkIndex

    Return 0

End Function


Sub tiko_ToggleBreakpointAt( _
    ByVal requestedLineStart As Integer, _
    ByVal requestedLineNumber As Integer _
)

    Dim As Integer lineStart
    Dim As Integer lineNumber
    Dim As Integer breakpointIndex

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Exit Sub
    If requestedLineStart < 0 OrElse _
       requestedLineStart > Len(tiko_Documents(tiko_ActiveDocument).text) Then _
        Exit Sub
    lineStart = tiko_LineStartAt( _
        tiko_Documents(tiko_ActiveDocument).text, requestedLineStart _
    )
    lineNumber = tiko_LineNumberAt( _
        tiko_Documents(tiko_ActiveDocument).text, lineStart _
    )
    If requestedLineNumber > 0 AndAlso _
       requestedLineNumber <> lineNumber Then Exit Sub

    For breakpointIndex = 0 To _
        tiko_Documents(tiko_ActiveDocument).breakpoint_count - 1
        If tiko_Documents(tiko_ActiveDocument).breakpoint_offsets( _
            breakpointIndex _
        ) = lineStart Then
            For moveIndex As Integer = breakpointIndex To _
                tiko_Documents(tiko_ActiveDocument).breakpoint_count - 2
                tiko_Documents(tiko_ActiveDocument).breakpoint_offsets( _
                    moveIndex _
                ) = tiko_Documents(tiko_ActiveDocument).breakpoint_offsets( _
                    moveIndex + 1 _
                )
            Next moveIndex
            tiko_Documents(tiko_ActiveDocument).breakpoint_count -= 1
            tiko_Documents(tiko_ActiveDocument).breakpoints = _
                tiko_BreakpointListText( _
                    tiko_Documents(tiko_ActiveDocument) _
                )
            tiko_DebuggerRemoveBreakpoint( _
                tiko_Documents(tiko_ActiveDocument).path, _
                lineNumber _
            )
            tiko_SetStatus("Removed breakpoint from line " & _
                LTrim(Str(lineNumber)))
            Return
        End If
    Next breakpointIndex

    If tiko_Documents(tiko_ActiveDocument).breakpoint_count >= _
       TIKO_MAX_BREAKPOINTS Then
        tiko_SetStatus("The document breakpoint limit is 256")
        Exit Sub
    End If
    breakpointIndex = tiko_Documents(tiko_ActiveDocument).breakpoint_count
    tiko_Documents(tiko_ActiveDocument).breakpoint_offsets(breakpointIndex) = _
        lineStart
    tiko_Documents(tiko_ActiveDocument).breakpoint_count += 1
    For firstIndex As Integer = 0 To breakpointIndex - 1
        For secondIndex As Integer = firstIndex + 1 To breakpointIndex
            If tiko_Documents(tiko_ActiveDocument).breakpoint_offsets( _
                secondIndex _
            ) < tiko_Documents(tiko_ActiveDocument).breakpoint_offsets( _
                firstIndex _
            ) Then
                Swap tiko_Documents(tiko_ActiveDocument).breakpoint_offsets( _
                    firstIndex _
                ), tiko_Documents(tiko_ActiveDocument).breakpoint_offsets( _
                    secondIndex _
                )
            End If
        Next secondIndex
    Next firstIndex
    tiko_Documents(tiko_ActiveDocument).breakpoints = _
        tiko_BreakpointListText(tiko_Documents(tiko_ActiveDocument))
    tiko_DebuggerSetBreakpoint( _
        tiko_Documents(tiko_ActiveDocument).path, _
        lineNumber _
    )
    tiko_SetStatus("Added breakpoint to line " & _
        LTrim(Str(lineNumber)))

End Sub


Sub tiko_ToggleBreakpoint()

    Dim As TextBoxData Ptr textData
    Dim As Integer lineStart

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    tiko_CaptureActiveDocument
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    lineStart = tiko_LineStartAt(textData->text, textData->cursor_pos)
    tiko_ToggleBreakpointAt( _
        lineStart, tiko_LineNumberAt(textData->text, lineStart) _
    )

End Sub


Sub tiko_DeleteAllBreakpoints()

    Dim As Integer removedCount

    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        removedCount += tiko_Documents(documentIndex).breakpoint_count
        tiko_Documents(documentIndex).breakpoint_count = 0
        tiko_Documents(documentIndex).breakpoints = ""
    Next documentIndex
    tiko_DebuggerRemoveAllBreakpoints
    If removedCount = 0 Then
        tiko_SetStatus("There are no breakpoints to clear")
    Else
        tiko_SetStatus("Cleared " & LTrim(Str(removedCount)) & _
            " breakpoint(s)")
    End If

End Sub


Sub tiko_RequestDeleteAllBreakpoints()

    Dim As Integer dialogHeight = 150
    Dim As Integer dialogWidth = 420
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer breakpointCount

    If tiko_ActiveDialog <> 0 Then Return
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        breakpointCount += tiko_Documents(documentIndex).breakpoint_count
    Next documentIndex
    If breakpointCount = 0 Then
        tiko_SetStatus("There are no breakpoints to clear")
        Return
    End If

    backend_GetSize screenWidth, screenHeight
    tiko_ConfirmAction = TIKO_CONFIRM_DELETE_BREAKPOINTS
    tiko_ActiveDialog = confirmdialog_Create( _
        "tiko_delete_breakpoints_confirm", _
        tiko_TranslateUI("Breakpoints"), _
        tiko_TranslateUI("Delete all breakpoints from open documents?"), _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, tiko_TranslateUI("Delete All") _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_CONFIRM
        gui_AddWidget(tiko_ActiveDialog)
    Else
        tiko_ConfirmAction = TIKO_CONFIRM_NONE
        tiko_SetStatus("Could not open Breakpoint confirmation")
    End If

End Sub


Sub tiko_ToggleBookmarkAt( _
    ByVal requestedLineStart As Integer, _
    ByVal requestedLineNumber As Integer _
)

    Dim As Integer lineStart
    Dim As Integer lineNumber
    Dim As Integer bookmarkIndex
    Dim As Integer moveIndex

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Exit Sub
    If requestedLineStart < 0 OrElse _
       requestedLineStart > Len(tiko_Documents(tiko_ActiveDocument).text) Then _
        Exit Sub
    lineStart = tiko_LineStartAt( _
        tiko_Documents(tiko_ActiveDocument).text, requestedLineStart _
    )
    lineNumber = tiko_LineNumberAt( _
        tiko_Documents(tiko_ActiveDocument).text, lineStart _
    )
    If requestedLineNumber > 0 AndAlso _
       requestedLineNumber <> lineNumber Then Exit Sub

    For bookmarkIndex = 0 To _
        tiko_Documents(tiko_ActiveDocument).bookmark_count - 1
        If tiko_Documents(tiko_ActiveDocument).bookmark_offsets(bookmarkIndex) = _
           lineStart Then
            For moveIndex = bookmarkIndex To _
                tiko_Documents(tiko_ActiveDocument).bookmark_count - 2
                tiko_Documents(tiko_ActiveDocument).bookmark_offsets(moveIndex) = _
                    tiko_Documents(tiko_ActiveDocument).bookmark_offsets(moveIndex + 1)
            Next moveIndex
            tiko_Documents(tiko_ActiveDocument).bookmark_count -= 1
            tiko_SetStatus("Removed bookmark from line " & _
                LTrim(Str(lineNumber)))
            Return
        End If
    Next bookmarkIndex

    If tiko_Documents(tiko_ActiveDocument).bookmark_count >= _
       TIKO_MAX_BOOKMARKS Then
        tiko_SetStatus("The document bookmark limit is 64")
        Exit Sub
    End If
    bookmarkIndex = tiko_Documents(tiko_ActiveDocument).bookmark_count
    tiko_Documents(tiko_ActiveDocument).bookmark_offsets(bookmarkIndex) = lineStart
    tiko_Documents(tiko_ActiveDocument).bookmark_count += 1

    For firstIndex As Integer = 0 To bookmarkIndex - 1
        For secondIndex As Integer = firstIndex + 1 To bookmarkIndex
            If tiko_Documents(tiko_ActiveDocument).bookmark_offsets(secondIndex) < _
               tiko_Documents(tiko_ActiveDocument).bookmark_offsets(firstIndex) Then
                Swap tiko_Documents(tiko_ActiveDocument).bookmark_offsets(firstIndex), _
                    tiko_Documents(tiko_ActiveDocument).bookmark_offsets(secondIndex)
            End If
        Next secondIndex
    Next firstIndex

    tiko_SetStatus("Added bookmark to line " & _
        LTrim(Str(lineNumber)))

End Sub


Sub tiko_ToggleBookmark()

    Dim As TextBoxData Ptr textData
    Dim As Integer lineStart

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    tiko_CaptureActiveDocument
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    lineStart = tiko_LineStartAt(textData->text, textData->cursor_pos)
    tiko_ToggleBookmarkAt( _
        lineStart, tiko_LineNumberAt(textData->text, lineStart) _
    )

End Sub


Sub tiko_GutterClickHandler( _
    ByVal w As Widget Ptr, _
    ByVal lineNumber As Integer, _
    ByVal lineStart As Integer _
)

    Dim As Widget Ptr previousEditor

    If tiko_IsEditorWidget(w) = 0 OrElse lineNumber < 0 OrElse _
       tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return

    previousEditor = tiko_Editor
    tiko_Editor = w
    tiko_CaptureActiveDocument
    tiko_Editor = previousEditor

    If tiko_ClickToggleBreakpoint <> 0 Then
        tiko_ToggleBreakpointAt(lineStart, lineNumber + 1)
    Else
        tiko_ToggleBookmarkAt(lineStart, lineNumber + 1)
    End If

End Sub


Sub tiko_GotoBookmarkByIndex(ByVal bookmarkIndex As Integer)

    Dim As TextBoxData Ptr textData
    Dim As Integer targetPosition

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    If bookmarkIndex < 0 OrElse bookmarkIndex >= _
       tiko_Documents(tiko_ActiveDocument).bookmark_count Then Exit Sub
    tiko_CaptureActiveDocument
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    targetPosition = tiko_ClampEditPosition( _
        textData->text, _
        tiko_Documents(tiko_ActiveDocument).bookmark_offsets(bookmarkIndex) _
    )
    textbox_ClearVirtualSpace(tiko_Editor)
    textData->cursor_pos = targetPosition
    textData->sel_start = targetPosition
    textData->sel_end = targetPosition
    textData->selection_anchor = targetPosition
    textData->viewport_dirty = -1
    textData->active = -1
    gui_SetFocus(tiko_Editor)
    tiko_SetStatus("Bookmark line " & _
        LTrim(Str(tiko_LineNumberAt(textData->text, targetPosition))))

End Sub


Sub tiko_MoveToBookmark(ByVal direction As Integer)

    Dim As TextBoxData Ptr textData
    Dim As Integer currentLineStart
    Dim As Integer chosenIndex = -1

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    tiko_CaptureActiveDocument
    If tiko_Documents(tiko_ActiveDocument).bookmark_count <= 0 Then
        tiko_SetStatus("No bookmarks in the current document")
        Exit Sub
    End If

    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    currentLineStart = tiko_LineStartAt(textData->text, textData->cursor_pos)
    If direction >= 0 Then
        For bookmarkIndex As Integer = 0 To _
            tiko_Documents(tiko_ActiveDocument).bookmark_count - 1
            If tiko_Documents(tiko_ActiveDocument).bookmark_offsets(bookmarkIndex) > _
               currentLineStart Then
                chosenIndex = bookmarkIndex
                Exit For
            End If
        Next bookmarkIndex
        If chosenIndex < 0 Then chosenIndex = 0
    Else
        For bookmarkIndex As Integer = _
            tiko_Documents(tiko_ActiveDocument).bookmark_count - 1 To 0 Step -1
            If tiko_Documents(tiko_ActiveDocument).bookmark_offsets(bookmarkIndex) < _
               currentLineStart Then
                chosenIndex = bookmarkIndex
                Exit For
            End If
        Next bookmarkIndex
        If chosenIndex < 0 Then _
            chosenIndex = tiko_Documents(tiko_ActiveDocument).bookmark_count - 1
    End If
    tiko_GotoBookmarkByIndex(chosenIndex)
    If tiko_PositionMiddle <> 0 AndAlso _
       tiko_Documents(tiko_ActiveDocument).bookmark_offsets(chosenIndex) <> _
           currentLineStart Then _
        textbox_CenterPosition( _
            tiko_Editor, _
            tiko_Documents(tiko_ActiveDocument).bookmark_offsets(chosenIndex) _
        )

End Sub


Sub tiko_ClearBookmarks()

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Exit Sub
    tiko_ClearBookmarksAt(tiko_ActiveDocument)

End Sub


Sub tiko_ClearBookmarksAt(ByVal documentIndex As Integer)

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then Exit Sub
    tiko_Documents(documentIndex).bookmark_count = 0
    tiko_SetStatus( _
        "Cleared bookmarks in " & tiko_Documents(documentIndex).title _
    )

End Sub


Sub tiko_RemoveBookmarkAt( _
    ByVal documentIndex As Integer, ByVal bookmarkIndex As Integer _
)

    Dim As Integer lineNumber

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then Exit Sub
    If tiko_Documents(documentIndex).bookmark_count < 0 OrElse _
       tiko_Documents(documentIndex).bookmark_count > TIKO_MAX_BOOKMARKS Then _
        Exit Sub
    If bookmarkIndex < 0 OrElse _
       bookmarkIndex >= tiko_Documents(documentIndex).bookmark_count Then _
        Exit Sub

    lineNumber = tiko_LineNumberAt( _
        tiko_Documents(documentIndex).text, _
        tiko_Documents(documentIndex).bookmark_offsets(bookmarkIndex) _
    )
    For moveIndex As Integer = bookmarkIndex To _
        tiko_Documents(documentIndex).bookmark_count - 2
        tiko_Documents(documentIndex).bookmark_offsets(moveIndex) = _
            tiko_Documents(documentIndex).bookmark_offsets(moveIndex + 1)
    Next moveIndex
    tiko_Documents(documentIndex).bookmark_count -= 1
    tiko_SetStatus( _
        "Removed bookmark from line " & LTrim(Str(lineNumber)) _
    )

End Sub


Sub tiko_AdjustEditorZoom(ByVal adjustment As Integer)

    Dim As TextBoxData Ptr textData
    Dim As Integer newZoom

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    newZoom = textData->zoom_percent + adjustment
    If newZoom < 50 Then newZoom = 50
    If newZoom > 300 Then newZoom = 300
    If newZoom = textData->zoom_percent Then
        tiko_SetStatus("Editor zoom is " & LTrim(Str(newZoom)) & "%")
        Exit Sub
    End If

    textbox_SetZoomPercent(tiko_Editor, newZoom)
    tiko_SetStatus("Editor zoom: " & LTrim(Str(newZoom)) & "%")

End Sub


Sub tiko_ResetEditorZoom()

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    textbox_SetZoomPercent(tiko_Editor, 100)
    tiko_SetStatus("Editor zoom: 100%")

End Sub


Sub tiko_ToggleEditorSplit(ByVal splitMode As Integer)

    Dim As Integer keepSecondaryFocus

    If splitMode <> TIKO_SPLIT_LEFT_RIGHT AndAlso _
       splitMode <> TIKO_SPLIT_TOP_BOTTOM Then Exit Sub
    If tiko_EditorPrimary = 0 OrElse tiko_EditorSecondary = 0 Then
        tiko_SetStatus("The split editor could not be created")
        Return
    End If

    tiko_CaptureActiveDocument
    If tiko_EditorSplitMode = splitMode Then
    tiko_EditorSplitMode = TIKO_SPLIT_NONE
        tiko_EditorSecondary->visible = 0
        tiko_Editor = tiko_EditorPrimary
        tiko_LastEditorFocus = tiko_EditorPrimary
        gui_SetFocus(tiko_EditorPrimary)
        tiko_ResizeWidgets
        tiko_SetStatus("Split editor closed")
        Return
    End If

    keepSecondaryFocus = IIf( _
        tiko_EditorSplitMode <> TIKO_SPLIT_NONE AndAlso _
        gui_GetFocus() = tiko_EditorSecondary, -1, 0 _
    )
    If tiko_EditorSplitMode = TIKO_SPLIT_NONE Then
        tiko_CopyEditorState( _
            tiko_EditorPrimary, tiko_EditorSecondary, -1 _
        )
    End If

    tiko_EditorSplitMode = splitMode
    tiko_EditorSecondary->visible = -1
    If keepSecondaryFocus <> 0 Then
        tiko_Editor = tiko_EditorSecondary
        tiko_LastEditorFocus = tiko_EditorSecondary
        gui_SetFocus(tiko_EditorSecondary)
    Else
        tiko_Editor = tiko_EditorPrimary
        tiko_LastEditorFocus = tiko_EditorPrimary
        gui_SetFocus(tiko_EditorPrimary)
    End If
    tiko_ResizeWidgets

    If splitMode = TIKO_SPLIT_LEFT_RIGHT Then
        tiko_SetStatus("Left/right editor split")
    Else
        tiko_SetStatus("Top/bottom editor split")
    End If

    Dim As TextBoxData Ptr primaryData = _
        Cast(TextBoxData Ptr, tiko_EditorPrimary->data)
    Dim As TextBoxData Ptr secondaryData = _
        Cast(TextBoxData Ptr, tiko_EditorSecondary->data)
    tiko_SplitPrimarySerial = primaryData->change_serial
    tiko_SplitSecondarySerial = secondaryData->change_serial

End Sub


Function tiko_BookmarkPanelRowCount() As Integer

    Dim As Integer rowCount

    tiko_CaptureActiveDocument
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).bookmark_count <= 0 Then Continue For
        rowCount += 1
        If tiko_Documents(documentIndex).bookmarks_collapsed = 0 Then _
            rowCount += tiko_Documents(documentIndex).bookmark_count
    Next documentIndex

    Return rowCount

End Function


Function tiko_BookmarkEntryAtPanelRow( _
    ByVal localY As Integer, ByRef documentIndex As Integer, _
    ByRef bookmarkIndex As Integer _
) As Integer

    Dim As Integer targetRow
    Dim As Integer visibleRow

    documentIndex = -1
    bookmarkIndex = -1
    If tiko_SidePanelPage <> 2 OrElse localY < 88 Then Return 0
    targetRow = tiko_BookmarkScroll + _
        ((localY - 88) \ tiko_ExplorerRowHeight())
    tiko_CaptureActiveDocument

    For currentDocument As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(currentDocument).bookmark_count <= 0 Then Continue For
        If visibleRow = targetRow Then
            documentIndex = currentDocument
            Return 1
        End If
        visibleRow += 1

        If tiko_Documents(currentDocument).bookmarks_collapsed <> 0 Then _
            Continue For
        For currentBookmark As Integer = 0 To _
            tiko_Documents(currentDocument).bookmark_count - 1
            If visibleRow = targetRow Then
                documentIndex = currentDocument
                bookmarkIndex = currentBookmark
                Return 2
            End If
            visibleRow += 1
        Next currentBookmark
    Next currentDocument

    Return 0

End Function


Private Function tiko_ReadProcedureToken( _
    ByRef sourceText As Const String, ByRef textPosition As Integer _
) As String

    Dim As Integer tokenStart
    Dim As Integer tokenEnd

    While textPosition <= Len(sourceText) AndAlso _
          (Asc(Mid(sourceText, textPosition, 1)) = 32 OrElse _
           Asc(Mid(sourceText, textPosition, 1)) = 9)
        textPosition += 1
    Wend
    If textPosition > Len(sourceText) Then Return ""

    tokenStart = textPosition
    If Mid(sourceText, textPosition, 1) = Chr(34) Then
        textPosition += 1
        tokenStart = textPosition
        While textPosition <= Len(sourceText)
            If Mid(sourceText, textPosition, 1) = Chr(34) Then
                If textPosition < Len(sourceText) AndAlso _
                   Mid(sourceText, textPosition + 1, 1) = Chr(34) Then
                    textPosition += 2
                    Continue While
                End If
                tokenEnd = textPosition
                textPosition += 1
                Return Mid(sourceText, tokenStart, tokenEnd - tokenStart)
            End If
            textPosition += 1
        Wend
        Return ""
    End If

    While textPosition <= Len(sourceText)
        Dim As Integer charCode = Asc(Mid(sourceText, textPosition, 1))
        If (charCode >= 48 AndAlso charCode <= 57) OrElse _
           (charCode >= 65 AndAlso charCode <= 90) OrElse _
           (charCode >= 97 AndAlso charCode <= 122) OrElse _
           charCode = 95 OrElse charCode = 46 Then
            textPosition += 1
        Else
            Exit While
        End If
    Wend

    tokenEnd = textPosition
    If tokenEnd = tokenStart Then
        textPosition += 1
        Return Mid(sourceText, tokenStart, 1)
    End If
    Return Mid(sourceText, tokenStart, tokenEnd - tokenStart)

End Function


Private Function tiko_GetFunctionNameWithState( _
    ByRef lineText As Const String, ByRef inBlockComment As Integer _
) As String

    Dim As Integer characterCode
    Dim As Integer textPosition = 1
    Dim As Integer externPosition
    Dim As String visibleText
    Dim As String tokenText
    Dim As String nameText
    Dim As String upperText

    While textPosition <= Len(lineText)
        If inBlockComment <> 0 Then
            Dim As Integer commentEnd = InStr(textPosition, lineText, "'/")
            If commentEnd = 0 Then Return ""
            inBlockComment = 0
            textPosition = commentEnd + 2
            Continue While
        End If

        characterCode = Asc(Mid(lineText, textPosition, 1))
        If characterCode = 34 Then
            visibleText &= Chr(characterCode)
            textPosition += 1
            While textPosition <= Len(lineText)
                visibleText &= Mid(lineText, textPosition, 1)
                If Mid(lineText, textPosition, 1) = Chr(34) Then
                    If textPosition < Len(lineText) AndAlso _
                       Mid(lineText, textPosition + 1, 1) = Chr(34) Then
                        visibleText &= Chr(34)
                        textPosition += 2
                        Continue While
                    End If
                    textPosition += 1
                    Exit While
                End If
                textPosition += 1
            Wend
        Elseif characterCode = 47 AndAlso _
               textPosition < Len(lineText) AndAlso _
               Mid(lineText, textPosition + 1, 1) = "'" Then
            inBlockComment = -1
            textPosition += 2
        Elseif characterCode = 39 Then
            Exit While
        Else
            visibleText &= Mid(lineText, textPosition, 1)
            textPosition += 1
        End If
    Wend

    visibleText = Trim(visibleText)
    If visibleText = "" Then Return ""
    upperText = UCase(visibleText)
    If Left(upperText, 3) = "REM" AndAlso _
       (Len(upperText) = 3 OrElse _
        Asc(Mid(upperText, 4, 1)) = 32 OrElse _
        Asc(Mid(upperText, 4, 1)) = 9) Then Return ""

    textPosition = 1
    For modifierIndex As Integer = 0 To 7
        tokenText = tiko_ReadProcedureToken(visibleText, textPosition)
        upperText = UCase(tokenText)
        Select Case upperText
        Case "PRIVATE", "PUBLIC", "STATIC", "DECLARE", _
             "VIRTUAL", "ABSTRACT", "OVERRIDE"
            Continue For
        Case "EXTERN"
            externPosition = textPosition
            While textPosition <= Len(visibleText) AndAlso _
                  (Asc(Mid(visibleText, textPosition, 1)) = 32 OrElse _
                   Asc(Mid(visibleText, textPosition, 1)) = 9)
                textPosition += 1
            Wend
            If textPosition <= Len(visibleText) AndAlso _
               Mid(visibleText, textPosition, 1) = Chr(34) Then
                tiko_ReadProcedureToken(visibleText, textPosition)
            Else
                textPosition = externPosition
            End If
            Continue For
        Case Else
            Select Case upperText
            Case "FUNCTION", "SUB", "PROPERTY", _
                 "CONSTRUCTOR", "DESTRUCTOR", "OPERATOR"
                nameText = tiko_ReadProcedureToken(visibleText, textPosition)
                If nameText = "" Then Return ""
                If UCase(tokenText) = "OPERATOR" Then _
                    Return "Operator " & nameText
                Return nameText
            Case Else
                Return ""
            End Select
        End Select
    Next modifierIndex

    Return ""

End Function


Function tiko_GetFunctionName(ByRef lineText As Const String) As String

    Dim As Integer inBlockComment
    Return tiko_GetFunctionNameWithState(lineText, inBlockComment)

End Function


Private Function tiko_ProcedureCodeLine( _
    ByRef lineText As Const String, _
    ByRef inBlockComment As Integer _
) As String

    Dim As Integer characterCode
    Dim As Integer textPosition = 1
    Dim As String codeText

    While textPosition <= Len(lineText)
        If inBlockComment <> 0 Then
            Dim As Integer commentEnd = InStr(textPosition, lineText, "'/")
            If commentEnd = 0 Then Return codeText
            inBlockComment = 0
            textPosition = commentEnd + 2
            Continue While
        End If

        characterCode = Asc(Mid(lineText, textPosition, 1))
        If characterCode = 47 AndAlso _
           textPosition < Len(lineText) AndAlso _
           Mid(lineText, textPosition + 1, 1) = Chr(39) Then
            inBlockComment = -1
            textPosition += 2
        Elseif characterCode = 39 Then
            Exit While
        Elseif characterCode = 34 Then
            codeText &= " "
            textPosition += 1
            While textPosition <= Len(lineText)
                If Mid(lineText, textPosition, 1) = Chr(34) Then
                    If textPosition < Len(lineText) AndAlso _
                       Mid(lineText, textPosition + 1, 1) = Chr(34) Then
                        textPosition += 2
                        Continue While
                    End If
                    textPosition += 1
                    Exit While
                End If
                textPosition += 1
            Wend
        Else
            codeText &= Mid(lineText, textPosition, 1)
            textPosition += 1
        End If
    Wend

    Return codeText

End Function


Private Function tiko_ProcedureKindFromCode( _
    ByRef codeText As Const String _
) As String

    Dim As Integer textPosition = 1
    Dim As Integer isDeclaration
    Dim As String tokenText
    Dim As String upperToken

    While textPosition <= Len(codeText)
        tokenText = tiko_ReadProcedureToken(codeText, textPosition)
        upperToken = UCase(tokenText)
        Select Case upperToken
        Case "PRIVATE", "PUBLIC", "STATIC", "VIRTUAL", "OVERRIDE"
            Continue While
        Case "DECLARE", "ABSTRACT"
            isDeclaration = -1
            Continue While
        Case "EXTERN"
            Continue While
        Case "FUNCTION", "SUB", "PROPERTY", _
             "CONSTRUCTOR", "DESTRUCTOR", "OPERATOR"
            If isDeclaration <> 0 Then Return ""
            Return upperToken
        Case Else
            Return ""
        End Select
    Wend

    Return ""

End Function


Private Function tiko_ProcedureEndOffset( _
    ByRef sourceText As Const String, _
    ByVal headerOffset As Integer, _
    ByVal expectedKind As String _
) As Integer

    Dim As Integer headerEnd
    Dim As Integer headerAfter
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer lineStart
    Dim As Integer inBlockComment
    Dim As Integer textPosition
    Dim As String lineText
    Dim As String codeText
    Dim As String tokenText
    Dim As String upperExpected = UCase(expectedKind)

    headerOffset = tiko_LineStartAt(sourceText, headerOffset)
    tiko_GetLineRange sourceText, headerOffset, headerEnd, headerAfter
    lineText = Mid( _
        sourceText, headerOffset + 1, headerEnd - headerOffset _
    )
    codeText = tiko_ProcedureCodeLine(lineText, inBlockComment)
    If tiko_ProcedureKindFromCode(codeText) <> upperExpected Then Return -1
    If tiko_GetFunctionName(lineText) = "" Then Return -1

    lineStart = headerAfter
    While lineStart <= Len(sourceText)
        tiko_GetLineRange sourceText, lineStart, lineEnd, lineAfter
        lineText = Mid(sourceText, lineStart + 1, lineEnd - lineStart)
        codeText = tiko_ProcedureCodeLine(lineText, inBlockComment)

        textPosition = 1
        tokenText = UCase(tiko_ReadProcedureToken(codeText, textPosition))
        If tokenText = "END" Then
            tokenText = UCase(tiko_ReadProcedureToken(codeText, textPosition))
            If tokenText = upperExpected Then Return lineAfter
        Elseif tiko_ProcedureKindFromCode(codeText) <> "" Then
            ' FreeBASIC procedures cannot contain nested procedure bodies.
            ' A new declaration means this candidate has no matching end yet.
            Return -1
        End If

        If lineAfter <= lineStart Then Exit While
        lineStart = lineAfter
    Wend

    Return -1

End Function


Function tiko_FoldListText( _
    ByRef document As TikoDocument, ByRef sourceText As Const String _
) As String

    Dim As String foldText

    For foldIndex As Integer = 0 To document.fold_count - 1
        If foldIndex > 0 Then foldText &= ","
        foldText &= LTrim(Str( _
            tiko_LineNumberAt( _
                sourceText, document.fold_offsets(foldIndex) _
            ) - 1 _
        ))
    Next foldIndex

    Return foldText

End Function


Sub tiko_RebuildFoldPoints( _
    ByRef document As TikoDocument, ByRef sourceText As Const String _
)

    Dim As Integer foldIndex
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer lineStart
    Dim As Integer inBlockComment
    Dim As String lineText
    Dim As String codeText
    Dim As String procedureKind

    foldIndex = 0
    While foldIndex < document.fold_count
        document.fold_offsets(foldIndex) = tiko_LineStartAt( _
            sourceText, document.fold_offsets(foldIndex) _
        )
        lineStart = document.fold_offsets(foldIndex)
        tiko_GetLineRange sourceText, lineStart, lineEnd, lineAfter
        lineText = Mid(sourceText, lineStart + 1, lineEnd - lineStart)
        inBlockComment = 0
        codeText = tiko_ProcedureCodeLine(lineText, inBlockComment)
        procedureKind = tiko_ProcedureKindFromCode(codeText)
        If tiko_GetFunctionName(lineText) = "" Then procedureKind = ""
        document.fold_end_offsets(foldIndex) = tiko_ProcedureEndOffset( _
            sourceText, lineStart, procedureKind _
        )
        If document.fold_end_offsets(foldIndex) <= _
           document.fold_offsets(foldIndex) Then
            For moveIndex As Integer = foldIndex To _
                document.fold_count - 2
                document.fold_offsets(moveIndex) = _
                    document.fold_offsets(moveIndex + 1)
                document.fold_end_offsets(moveIndex) = _
                    document.fold_end_offsets(moveIndex + 1)
            Next moveIndex
            document.fold_count -= 1
        Else
            foldIndex += 1
        End If
    Wend

    For firstIndex As Integer = 0 To document.fold_count - 1
        For secondIndex As Integer = firstIndex + 1 To document.fold_count - 1
            If document.fold_offsets(secondIndex) < _
               document.fold_offsets(firstIndex) Then
                Swap document.fold_offsets(firstIndex), _
                    document.fold_offsets(secondIndex)
                Swap document.fold_end_offsets(firstIndex), _
                    document.fold_end_offsets(secondIndex)
            End If
        Next secondIndex
    Next firstIndex

    foldIndex = 0
    While foldIndex < document.fold_count - 1
        If document.fold_offsets(foldIndex) = _
           document.fold_offsets(foldIndex + 1) Then
            For moveIndex As Integer = foldIndex To _
                document.fold_count - 2
                document.fold_offsets(moveIndex) = _
                    document.fold_offsets(moveIndex + 1)
                document.fold_end_offsets(moveIndex) = _
                    document.fold_end_offsets(moveIndex + 1)
            Next moveIndex
            document.fold_count -= 1
        Else
            foldIndex += 1
        End If
    Wend

    document.foldpoints = tiko_FoldListText(document, sourceText)

End Sub


Private Function tiko_FoldIndexAt( _
    ByRef document As TikoDocument, ByVal headerOffset As Integer _
) As Integer

    For foldIndex As Integer = 0 To document.fold_count - 1
        If document.fold_offsets(foldIndex) = headerOffset Then _
            Return foldIndex
    Next foldIndex
    Return -1

End Function


Private Function tiko_FoldHeaderIndexAt( _
    ByRef document As TikoDocument, ByVal headerOffset As Integer _
) As Integer

    Dim As Integer lowIndex = 0
    Dim As Integer highIndex = document.fold_header_count - 1

    While lowIndex <= highIndex
        Dim As Integer middleIndex = _
            lowIndex + (highIndex - lowIndex) \ 2
        If document.fold_header_offsets(middleIndex) < headerOffset Then
            lowIndex = middleIndex + 1
        Elseif document.fold_header_offsets(middleIndex) > headerOffset Then
            highIndex = middleIndex - 1
        Else
            Return middleIndex
        End If
    Wend

    Return -1

End Function


Sub tiko_RebuildFoldHeaders( _
    ByRef document As TikoDocument, ByRef sourceText As Const String _
)

    /'
        Expanded procedures are missing from the serialized folded-point list.
        Keep their bounded header ranges separately so painting the gutter
        performs a bounded header lookup for each visible source line.
    '/
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer lineStart
    Dim As Integer inBlockComment = 0
    Dim As Integer parseCommentState
    Dim As Integer procedureEnd
    Dim As String lineText
    Dim As String codeText
    Dim As String procedureKind

    document.fold_header_count = 0
    lineStart = 0

    While lineStart <= Len(sourceText) AndAlso _
          document.fold_header_count < TIKO_MAX_FOLD_POINTS
        tiko_GetLineRange sourceText, lineStart, lineEnd, lineAfter
        lineText = Mid(sourceText, lineStart + 1, lineEnd - lineStart)
        parseCommentState = inBlockComment

        If tiko_GetFunctionNameWithState( _
            lineText, parseCommentState _
        ) <> "" Then
            codeText = tiko_ProcedureCodeLine(lineText, inBlockComment)
            procedureKind = tiko_ProcedureKindFromCode(codeText)
            If procedureKind <> "" Then
                procedureEnd = tiko_ProcedureEndOffset( _
                    sourceText, lineStart, procedureKind _
                )
                If procedureEnd > lineStart Then
                    document.fold_header_offsets( _
                        document.fold_header_count _
                    ) = lineStart
                    document.fold_header_end_offsets( _
                        document.fold_header_count _
                    ) = procedureEnd
                    document.fold_header_count += 1
                End If
            End If
        Else
            codeText = tiko_ProcedureCodeLine(lineText, inBlockComment)
        End If

        If lineAfter <= lineStart Then Exit While
        lineStart = lineAfter
    Wend

    document.fold_header_cache_valid = -1

End Sub


Function tiko_GutterFoldMarkerState( _
    ByVal w As Widget Ptr, _
    ByVal lineNumber As Integer, _
    ByVal lineStart As Integer _
) As Integer

    Dim As TikoDocument Ptr document
    Dim As Integer headerIndex

    If lineNumber < 0 OrElse tiko_IsEditorWidget(w) = 0 OrElse _
       tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return 0

    document = @tiko_Documents(tiko_ActiveDocument)
    If document->fold_header_cache_valid = 0 Then _
        tiko_RebuildFoldHeaders(*document, document->text)
    headerIndex = tiko_FoldHeaderIndexAt(*document, lineStart)
    If headerIndex < 0 Then Return 0

    If tiko_FoldIndexAt(*document, lineStart) >= 0 Then Return -1
    Return 1

End Function


Private Sub tiko_RemoveFoldAt( _
    ByRef document As TikoDocument, ByVal foldIndex As Integer _
)

    If foldIndex < 0 OrElse foldIndex >= document.fold_count Then Exit Sub
    For moveIndex As Integer = foldIndex To document.fold_count - 2
        document.fold_offsets(moveIndex) = document.fold_offsets(moveIndex + 1)
        document.fold_end_offsets(moveIndex) = _
            document.fold_end_offsets(moveIndex + 1)
    Next moveIndex
    document.fold_count -= 1

End Sub


Private Sub tiko_AddFoldPoint( _
    ByRef document As TikoDocument, _
    ByVal headerOffset As Integer, _
    ByVal endOffset As Integer _
)

    If document.fold_count >= TIKO_MAX_FOLD_POINTS Then Exit Sub
    If tiko_FoldIndexAt(document, headerOffset) >= 0 Then Exit Sub

    document.fold_offsets(document.fold_count) = headerOffset
    document.fold_end_offsets(document.fold_count) = endOffset
    document.fold_count += 1

End Sub


Private Sub tiko_FindFoldAtPosition( _
    ByRef sourceText As Const String, _
    ByVal cursorPosition As Integer, _
    ByRef headerOffset As Integer, _
    ByRef endOffset As Integer, _
    ByRef procedureKind As String _
)

    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer lineStart
    Dim As Integer inBlockComment
    Dim As Integer parseCommentState
    Dim As String lineText
    Dim As String codeText

    headerOffset = -1
    endOffset = -1
    procedureKind = ""
    cursorPosition = tiko_ClampEditPosition(sourceText, cursorPosition)

    lineStart = 0
    While lineStart <= cursorPosition AndAlso lineStart <= Len(sourceText)
        tiko_GetLineRange sourceText, lineStart, lineEnd, lineAfter
        lineText = Mid(sourceText, lineStart + 1, lineEnd - lineStart)
        parseCommentState = inBlockComment
        If tiko_GetFunctionNameWithState( _
            lineText, parseCommentState _
        ) <> "" Then
            codeText = tiko_ProcedureCodeLine(lineText, inBlockComment)
            procedureKind = tiko_ProcedureKindFromCode(codeText)
            If procedureKind <> "" Then
                Dim As Integer candidateEnd = tiko_ProcedureEndOffset( _
                    sourceText, lineStart, procedureKind _
                )
                If candidateEnd > lineStart AndAlso _
                   cursorPosition >= lineStart AndAlso _
                   cursorPosition < candidateEnd Then
                    headerOffset = lineStart
                    endOffset = candidateEnd
                    Return
                End If
            End If
        Else
            codeText = tiko_ProcedureCodeLine(lineText, inBlockComment)
        End If

        If lineAfter <= lineStart Then Exit While
        lineStart = lineAfter
    Wend

End Sub


Function tiko_LineVisibility( _
    ByVal w As Widget Ptr, _
    ByVal lineNumber As Integer, _
    ByVal lineStart As Integer _
) As Integer

    Dim As TextBoxData Ptr textData
    Dim As TikoDocument Ptr document
    Dim As Integer lowIndex
    Dim As Integer highIndex
    Dim As Integer middleIndex

    If tiko_IsEditorWidget(w) = 0 OrElse tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse w->data = 0 Then _
        Return -1

    textData = Cast(TextBoxData Ptr, w->data)
    document = @tiko_Documents(tiko_ActiveDocument)
    lowIndex = 0
    highIndex = document->fold_count - 1
    While lowIndex <= highIndex
        middleIndex = lowIndex + (highIndex - lowIndex) \ 2
        If lineStart <= document->fold_offsets(middleIndex) Then
            highIndex = middleIndex - 1
        Elseif lineStart >= document->fold_end_offsets(middleIndex) Then
            lowIndex = middleIndex + 1
        Else
            If textData->cursor_pos > document->fold_offsets(middleIndex) AndAlso _
               textData->cursor_pos < _
                   document->fold_end_offsets(middleIndex) Then Return -1
            Return 0
        End If
    Wend

    Return -1

End Function


Private Sub tiko_RefreshFoldView()

    If tiko_EditorPrimary <> 0 AndAlso tiko_EditorPrimary->data <> 0 Then
        Cast(TextBoxData Ptr, tiko_EditorPrimary->data)->viewport_dirty = -1
    End If
    If tiko_EditorSecondary <> 0 AndAlso _
       tiko_EditorSecondary->data <> 0 Then
        Cast(TextBoxData Ptr, tiko_EditorSecondary->data)->viewport_dirty = -1
    End If

End Sub


Sub tiko_GutterFoldClickHandler( _
    ByVal w As Widget Ptr, _
    ByVal lineNumber As Integer, _
    ByVal lineStart As Integer _
)

    Dim As Widget Ptr previousEditor
    Dim As TextBoxData Ptr textData
    Dim As TikoDocument Ptr document
    Dim As Integer headerIndex = -1
    Dim As Integer foldIndex = -1
    Dim As Integer foldChanged = 0
    Dim As Integer wasCollapsed = 0

    If lineNumber < 0 OrElse tiko_IsEditorWidget(w) = 0 OrElse _
       tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       w->data = 0 Then Exit Sub

    previousEditor = tiko_Editor
    tiko_Editor = w
    tiko_CaptureActiveDocument
    textData = Cast(TextBoxData Ptr, w->data)
    document = @tiko_Documents(tiko_ActiveDocument)

    If document->fold_header_cache_valid = 0 Then _
        tiko_RebuildFoldHeaders(*document, textData->text)
    headerIndex = tiko_FoldHeaderIndexAt(*document, lineStart)

    If headerIndex >= 0 Then
        foldIndex = tiko_FoldIndexAt(*document, lineStart)
        If foldIndex >= 0 Then
            tiko_RemoveFoldAt(*document, foldIndex)
            wasCollapsed = -1
            foldChanged = -1
        Elseif document->fold_count >= TIKO_MAX_FOLD_POINTS Then
            tiko_SetStatus("The document fold limit is 256")
        Else
            tiko_AddFoldPoint( _
                *document, lineStart, _
                document->fold_header_end_offsets(headerIndex) _
            )
            foldChanged = -1
            If textData->cursor_pos > lineStart AndAlso _
               textData->cursor_pos < _
                   document->fold_header_end_offsets(headerIndex) Then
                textbox_ClearVirtualSpace(tiko_Editor)
                textData->cursor_pos = lineStart
                textData->sel_start = lineStart
                textData->sel_end = lineStart
                textData->selection_anchor = lineStart
            End If
        End If

        If foldChanged <> 0 Then
            tiko_RebuildFoldPoints(*document, textData->text)
            tiko_RefreshFoldView
            tiko_CaptureActiveDocument
            tiko_SetStatus(IIf(wasCollapsed <> 0, _
                "Expanded procedure", "Folded procedure"))
        End If
    End If

    tiko_Editor = previousEditor

End Sub


Sub tiko_ToggleCurrentFold()

    Dim As Integer foldIndex
    Dim As Integer headerOffset
    Dim As Integer endOffset
    Dim As String procedureKind
    Dim As TextBoxData Ptr textData
    Dim As TikoDocument Ptr document

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    tiko_CaptureActiveDocument
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    document = @tiko_Documents(tiko_ActiveDocument)
    tiko_FindFoldAtPosition( _
        textData->text, textData->cursor_pos, headerOffset, endOffset, _
        procedureKind _
    )
    If headerOffset < 0 OrElse endOffset <= headerOffset Then
        tiko_SetStatus("No procedure fold point at the current line")
        Exit Sub
    End If

    foldIndex = tiko_FoldIndexAt(*document, headerOffset)
    If foldIndex >= 0 Then
        tiko_RemoveFoldAt(*document, foldIndex)
        tiko_RebuildFoldPoints(*document, textData->text)
        tiko_RefreshFoldView
        tiko_SetStatus("Expanded " & LCase(procedureKind))
        Return
    End If

    If document->fold_count >= TIKO_MAX_FOLD_POINTS Then
        tiko_SetStatus("The document fold limit is 256")
        Exit Sub
    End If
    tiko_AddFoldPoint(*document, headerOffset, endOffset)
    tiko_RebuildFoldPoints(*document, textData->text)
    textbox_ClearVirtualSpace(tiko_Editor)
    textData->cursor_pos = headerOffset
    textData->sel_start = headerOffset
    textData->sel_end = headerOffset
    textData->selection_anchor = headerOffset
    tiko_RefreshFoldView
    tiko_CaptureActiveDocument
    tiko_SetStatus("Folded " & LCase(procedureKind))

End Sub


Sub tiko_ToggleFoldsBelow()

    Dim As Integer currentFoldIndex
    Dim As Integer headerOffset
    Dim As Integer endOffset
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer lineStart
    Dim As Integer inBlockComment
    Dim As Integer parseCommentState
    Dim As Integer foldBelow
    Dim As String lineText
    Dim As String codeText
    Dim As String procedureKind
    Dim As TextBoxData Ptr textData
    Dim As TikoDocument Ptr document

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    tiko_CaptureActiveDocument
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    document = @tiko_Documents(tiko_ActiveDocument)
    tiko_FindFoldAtPosition( _
        textData->text, textData->cursor_pos, headerOffset, endOffset, _
        procedureKind _
    )
    If headerOffset < 0 Then
        tiko_SetStatus("No procedure fold point at the current line")
        Exit Sub
    End If

    currentFoldIndex = tiko_FoldIndexAt(*document, headerOffset)
    foldBelow = IIf(currentFoldIndex < 0, -1, 0)
    lineStart = 0
    While lineStart <= Len(textData->text)
        tiko_GetLineRange textData->text, lineStart, lineEnd, lineAfter
        lineText = Mid(textData->text, lineStart + 1, lineEnd - lineStart)
        parseCommentState = inBlockComment
        If tiko_GetFunctionNameWithState( _
            lineText, parseCommentState _
        ) <> "" Then
            codeText = tiko_ProcedureCodeLine(lineText, inBlockComment)
            procedureKind = tiko_ProcedureKindFromCode(codeText)
            If procedureKind <> "" AndAlso lineStart >= headerOffset Then
                endOffset = tiko_ProcedureEndOffset( _
                    textData->text, lineStart, procedureKind _
                )
                If endOffset > lineStart Then
                    currentFoldIndex = tiko_FoldIndexAt(*document, lineStart)
                    If foldBelow <> 0 Then
                        tiko_AddFoldPoint(*document, lineStart, endOffset)
                    Elseif currentFoldIndex >= 0 Then
                        tiko_RemoveFoldAt(*document, currentFoldIndex)
                    End If
                End If
            End If
        Else
            codeText = tiko_ProcedureCodeLine(lineText, inBlockComment)
        End If
        If lineAfter <= lineStart Then Exit While
        lineStart = lineAfter
    Wend

    If foldBelow <> 0 Then
        textbox_ClearVirtualSpace(tiko_Editor)
        textData->cursor_pos = headerOffset
        textData->sel_start = headerOffset
        textData->sel_end = headerOffset
        textData->selection_anchor = headerOffset
    End If
    tiko_RebuildFoldPoints(*document, textData->text)
    tiko_RefreshFoldView
    tiko_CaptureActiveDocument
    tiko_SetStatus(IIf(foldBelow <> 0, "Folded procedures below", _
        "Expanded procedures below"))

End Sub


Sub tiko_FoldAll()

    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer lineStart
    Dim As Integer inBlockComment
    Dim As Integer parseCommentState
    Dim As String lineText
    Dim As String codeText
    Dim As String procedureKind
    Dim As TextBoxData Ptr textData
    Dim As TikoDocument Ptr document

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub
    tiko_CaptureActiveDocument
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    document = @tiko_Documents(tiko_ActiveDocument)
    document->fold_count = 0
    lineStart = 0

    While lineStart <= Len(textData->text)
        tiko_GetLineRange textData->text, lineStart, lineEnd, lineAfter
        lineText = Mid(textData->text, lineStart + 1, lineEnd - lineStart)
        parseCommentState = inBlockComment
        If tiko_GetFunctionNameWithState( _
            lineText, parseCommentState _
        ) <> "" Then
            codeText = tiko_ProcedureCodeLine(lineText, inBlockComment)
            procedureKind = tiko_ProcedureKindFromCode(codeText)
            If procedureKind <> "" Then
                Dim As Integer procedureEnd = tiko_ProcedureEndOffset( _
                    textData->text, lineStart, procedureKind _
                )
                If procedureEnd > lineStart Then _
                    tiko_AddFoldPoint(*document, lineStart, procedureEnd)
            End If
        Else
            codeText = tiko_ProcedureCodeLine(lineText, inBlockComment)
        End If
        If lineAfter <= lineStart Then Exit While
        lineStart = lineAfter
    Wend

    If document->fold_count >= TIKO_MAX_FOLD_POINTS AndAlso _
       lineStart < Len(textData->text) Then
        tiko_SetStatus("Fold limit reached at 256 procedures")
    End If
    For foldIndex As Integer = 0 To document->fold_count - 1
        If textData->cursor_pos > document->fold_offsets(foldIndex) AndAlso _
           textData->cursor_pos < document->fold_end_offsets(foldIndex) Then
            textbox_ClearVirtualSpace(tiko_Editor)
            textData->cursor_pos = document->fold_offsets(foldIndex)
            textData->sel_start = textData->cursor_pos
            textData->sel_end = textData->cursor_pos
            textData->selection_anchor = textData->cursor_pos
            Exit For
        End If
    Next foldIndex
    tiko_RebuildFoldPoints(*document, textData->text)
    tiko_RefreshFoldView
    tiko_CaptureActiveDocument
    If document->fold_count = 0 Then
        tiko_SetStatus("No procedure fold points in this document")
    Else
        tiko_SetStatus("Folded " & LTrim(Str(document->fold_count)) & _
            " procedures")
    End If

End Sub


Sub tiko_UnfoldAll()

    Dim As TikoDocument Ptr document

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Exit Sub
    document = @tiko_Documents(tiko_ActiveDocument)
    If document->fold_count = 0 Then
        tiko_SetStatus("There are no folded procedures")
        Return
    End If

    document->fold_count = 0
    document->foldpoints = ""
    tiko_RefreshFoldView
    tiko_SetStatus("Expanded all procedures")

End Sub


Sub tiko_RebuildFunctionList()

    Dim As Integer documentOrder(0 To TIKO_MAX_DOCUMENTS - 1)
    Dim As Integer orderedDocumentCount
    Dim As ULong currentSerial
    Dim As Integer cacheIsStale
    Dim As TextBoxData Ptr textData

    tiko_CaptureActiveDocument
    If tiko_ActiveDocument >= 0 AndAlso _
       tiko_ActiveDocument < tiko_DocumentCount AndAlso _
       tiko_Editor <> 0 AndAlso tiko_Editor->data <> 0 Then
        textData = Cast(TextBoxData Ptr, tiko_Editor->data)
        currentSerial = textData->change_serial
    End If

    If tiko_FunctionDocument = tiko_ActiveDocument AndAlso _
       tiko_FunctionChangeSerial = currentSerial AndAlso _
       tiko_FunctionCacheDocumentCount = tiko_DocumentCount AndAlso _
       tiko_FunctionCacheViewMode = tiko_FunctionViewMode Then
        cacheIsStale = 0
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_FunctionCacheTitles(documentIndex) <> _
                   tiko_Documents(documentIndex).title OrElse _
               tiko_FunctionCachePaths(documentIndex) <> _
                   tiko_Documents(documentIndex).path OrElse _
               tiko_FunctionCacheMissing(documentIndex) <> _
                   tiko_Documents(documentIndex).is_missing OrElse _
               tiko_FunctionCacheCollapsed(documentIndex) <> _
                   tiko_Documents(documentIndex).functions_collapsed Then
                cacheIsStale = -1
                Exit For
            End If
        Next documentIndex
        If cacheIsStale = 0 Then Return
    End If

    tiko_FunctionCount = 0

    ' The tree view keeps files alphabetized, while the list view sorts every
    ' discovered procedure together after scanning all open source documents.
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).is_missing <> 0 Then Continue For
        If tiko_Documents(documentIndex).path = "" AndAlso _
           tiko_Documents(documentIndex).text = "" Then Continue For
        documentOrder(orderedDocumentCount) = documentIndex
        orderedDocumentCount += 1
    Next documentIndex

    For orderIndex As Integer = 1 To orderedDocumentCount - 1
        Dim As Integer documentKey = documentOrder(orderIndex)
        Dim As String documentName = tiko_Documents(documentKey).path
        Dim As Integer insertIndex = orderIndex
        If documentName = "" Then _
            documentName = tiko_Documents(documentKey).title
        While insertIndex > 0
            Dim As Integer previousDocument = documentOrder(insertIndex - 1)
            Dim As String previousName = tiko_Documents(previousDocument).path
            If previousName = "" Then _
                previousName = tiko_Documents(previousDocument).title
            If UCase(previousName) <= UCase(documentName) Then Exit While
            documentOrder(insertIndex) = previousDocument
            insertIndex -= 1
        Wend
        documentOrder(insertIndex) = documentKey
    Next orderIndex

    For orderIndex As Integer = 0 To orderedDocumentCount - 1
        Dim As Integer documentIndex = documentOrder(orderIndex)
        Dim As Integer lineEnd
        Dim As Integer lineAfter
        Dim As Integer lineNumber = 1
        Dim As Integer lineStart
        Dim As Integer inBlockComment
        Dim As Integer procedureStart = tiko_FunctionCount
        Dim As Integer procedureCommentState
        Dim As Integer blockStateBefore
        Dim As String codeText
        Dim As String functionName
        Dim As String lineText
        Dim As String procedureKind
        Dim As String documentName = tiko_Documents(documentIndex).title
        Dim As String sourceText = tiko_Documents(documentIndex).text

        If documentName = "" Then _
            documentName = tiko_Documents(documentIndex).path
        If tiko_FunctionCount >= TIKO_MAX_FUNCTIONS Then Exit For

        If tiko_FunctionViewMode = TIKO_FUNCTIONS_VIEW_TREE Then
            With tiko_FunctionEntries(tiko_FunctionCount)
                .document_index = documentIndex
                .is_document_header = -1
                .line_number = 0
                .position = 0
                .name = documentName
            End With
            tiko_FunctionCount += 1
        End If
        procedureStart = tiko_FunctionCount

        If tiko_FunctionViewMode = TIKO_FUNCTIONS_VIEW_TREE AndAlso _
           tiko_Documents(documentIndex).functions_collapsed <> 0 Then _
            Continue For

        While lineStart <= Len(sourceText) AndAlso _
              tiko_FunctionCount < TIKO_MAX_FUNCTIONS
            tiko_GetLineRange(sourceText, lineStart, lineEnd, lineAfter)
            lineText = Mid(sourceText, lineStart + 1, lineEnd - lineStart)
            blockStateBefore = inBlockComment
            functionName = tiko_GetFunctionNameWithState( _
                lineText, inBlockComment _
            )
            procedureCommentState = blockStateBefore
            codeText = tiko_ProcedureCodeLine(lineText, procedureCommentState)
            procedureKind = tiko_ProcedureKindFromCode(codeText)
            If functionName <> "" AndAlso procedureKind <> "" Then
                With tiko_FunctionEntries(tiko_FunctionCount)
                    .document_index = documentIndex
                    .is_document_header = 0
                    .line_number = lineNumber
                    .position = lineStart
                    .name = functionName
                End With
                tiko_FunctionCount += 1
            End If

            lineNumber += 1
            If lineAfter <= lineStart Then Exit While
            lineStart = lineAfter
        Wend

        ' The legacy function tree alphabetizes procedures inside each file.
        For firstIndex As Integer = procedureStart To tiko_FunctionCount - 2
            For secondIndex As Integer = firstIndex + 1 To tiko_FunctionCount - 1
                If UCase(tiko_FunctionEntries(firstIndex).name) > _
                   UCase(tiko_FunctionEntries(secondIndex).name) Then
                    Dim As TikoFunctionEntry swapEntry = _
                        tiko_FunctionEntries(firstIndex)
                    tiko_FunctionEntries(firstIndex) = _
                        tiko_FunctionEntries(secondIndex)
                    tiko_FunctionEntries(secondIndex) = swapEntry
                End If
            Next secondIndex
        Next firstIndex
    Next orderIndex

    If tiko_FunctionViewMode = TIKO_FUNCTIONS_VIEW_LIST Then
        For firstIndex As Integer = 0 To tiko_FunctionCount - 2
            For secondIndex As Integer = firstIndex + 1 To tiko_FunctionCount - 1
                If UCase(tiko_FunctionEntries(firstIndex).name) > _
                   UCase(tiko_FunctionEntries(secondIndex).name) Then
                    Dim As TikoFunctionEntry swapEntry = _
                        tiko_FunctionEntries(firstIndex)
                    tiko_FunctionEntries(firstIndex) = _
                        tiko_FunctionEntries(secondIndex)
                    tiko_FunctionEntries(secondIndex) = swapEntry
                End If
            Next secondIndex
        Next firstIndex
    End If

    tiko_FunctionDocument = tiko_ActiveDocument
    tiko_FunctionChangeSerial = currentSerial
    tiko_FunctionCacheDocumentCount = tiko_DocumentCount
    tiko_FunctionCacheViewMode = tiko_FunctionViewMode
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        tiko_FunctionCacheTitles(documentIndex) = _
            tiko_Documents(documentIndex).title
        tiko_FunctionCachePaths(documentIndex) = _
            tiko_Documents(documentIndex).path
        tiko_FunctionCacheMissing(documentIndex) = _
            tiko_Documents(documentIndex).is_missing
        tiko_FunctionCacheCollapsed(documentIndex) = _
            tiko_Documents(documentIndex).functions_collapsed
    Next documentIndex
    If tiko_FunctionCount = 0 Then
        tiko_FunctionScroll = 0
    Elseif tiko_FunctionScroll >= tiko_FunctionCount Then
        tiko_FunctionScroll = tiko_FunctionCount - 1
    End If

End Sub


Sub tiko_FunctionsSetExpanded(ByVal expanded As Integer)

    Dim As Integer collapsedState = IIf(expanded <> 0, 0, -1)

    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        tiko_Documents(documentIndex).functions_collapsed = collapsedState
    Next documentIndex
    tiko_RebuildFunctionList

End Sub


Sub tiko_FunctionsSetViewMode(ByVal viewMode As Integer)

    If viewMode <> TIKO_FUNCTIONS_VIEW_TREE AndAlso _
       viewMode <> TIKO_FUNCTIONS_VIEW_LIST Then Return
    If tiko_FunctionViewMode = viewMode Then Return

    tiko_FunctionViewMode = viewMode
    tiko_FunctionScroll = 0
    tiko_RebuildFunctionList

End Sub


Sub tiko_BookmarksSetExpanded(ByVal expanded As Integer)

    Dim As Integer collapsedState = IIf(expanded <> 0, 0, -1)

    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        tiko_Documents(documentIndex).bookmarks_collapsed = collapsedState
    Next documentIndex
    tiko_BookmarkScroll = 0

End Sub


Sub tiko_RequestClearAllBookmarks()

    Dim As Integer dialogHeight = 150
    Dim As Integer dialogWidth = 420
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer bookmarkCount

    If tiko_ActiveDialog <> 0 Then Return
    tiko_CaptureActiveDocument
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        bookmarkCount += tiko_Documents(documentIndex).bookmark_count
    Next documentIndex
    If bookmarkCount = 0 Then
        tiko_SetStatus("There are no bookmarks to clear")
        Return
    End If

    backend_GetSize screenWidth, screenHeight
    tiko_ConfirmAction = TIKO_CONFIRM_CLEAR_BOOKMARKS
    tiko_ActiveDialog = confirmdialog_Create( _
        "tiko_clear_bookmarks_confirm", tiko_TranslateUI("Confirm"), _
        tiko_TranslateUI("Do you want to delete all bookmarks?"), _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, tiko_TranslateUI("Delete All") _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_CONFIRM
        gui_AddWidget(tiko_ActiveDialog)
    Else
        tiko_ConfirmAction = TIKO_CONFIRM_NONE
        tiko_SetStatus("Could not open bookmark confirmation")
    End If

End Sub


Sub tiko_DeleteAllBookmarks()

    tiko_CaptureActiveDocument
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        tiko_Documents(documentIndex).bookmark_count = 0
    Next documentIndex
    tiko_SetStatus("Cleared bookmarks in open documents")

End Sub


Sub tiko_GotoFunctionIndex(ByVal functionIndex As Integer)

    Dim As Integer targetDocument
    Dim As Integer targetLine
    Dim As Integer targetPosition
    Dim As TextBoxData Ptr textData

    tiko_RebuildFunctionList
    If functionIndex < 0 OrElse functionIndex >= tiko_FunctionCount Then Return
    targetDocument = tiko_FunctionEntries(functionIndex).document_index
    targetLine = tiko_FunctionEntries(functionIndex).line_number
    targetPosition = tiko_FunctionEntries(functionIndex).position
    If targetDocument < 0 OrElse targetDocument >= tiko_DocumentCount Then Return
    If tiko_FunctionEntries(functionIndex).is_document_header <> 0 Then
        tiko_ActivateDocument(targetDocument)
        Return
    End If
    If targetDocument <> tiko_ActiveDocument Then _
        tiko_ActivateDocument(targetDocument)
    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return

    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    textbox_ClearVirtualSpace(tiko_Editor)
    textData->cursor_pos = targetPosition
    textData->sel_start = textData->cursor_pos
    textData->sel_end = textData->cursor_pos
    textData->selection_anchor = textData->cursor_pos
    textData->v_scroll = targetLine - 1
    textData->viewport_dirty = -1
    textData->active = -1
    tiko_CaptureActiveDocument
    gui_SetFocus(tiko_Editor)
    tiko_SetStatus(tiko_FunctionEntries(functionIndex).name & " in " & _
        tiko_Documents(targetDocument).title & " at line " & _
        LTrim(Str(targetLine)))

End Sub


Private Sub tiko_GotoFunctionLine(ByVal targetLine As Integer)

    Dim As TextBoxData Ptr textData

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    textbox_ClearVirtualSpace(tiko_Editor)
    textData->cursor_pos = tiko_ClampEditPosition( _
        textData->text, targetLine _
    )
    textData->sel_start = textData->cursor_pos
    textData->sel_end = textData->cursor_pos
    textData->selection_anchor = textData->cursor_pos
    textData->v_scroll = tiko_LineNumberAt(textData->text, targetLine) - 1
    textData->viewport_dirty = -1
    textData->active = -1
    tiko_CaptureActiveDocument
    gui_SetFocus(tiko_Editor)

End Sub


Sub tiko_GotoNextFunction()

    Dim As Integer currentLine
    Dim As Integer chosenIndex = -1

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return
    tiko_RebuildFunctionList
    currentLine = tiko_LineNumberAt( _
        Cast(TextBoxData Ptr, tiko_Editor->data)->text, _
        Cast(TextBoxData Ptr, tiko_Editor->data)->cursor_pos _
    )
    For functionIndex As Integer = 0 To tiko_FunctionCount - 1
        If tiko_FunctionEntries(functionIndex).is_document_header = 0 AndAlso _
           tiko_FunctionEntries(functionIndex).document_index = _
               tiko_ActiveDocument AndAlso _
           tiko_FunctionEntries(functionIndex).line_number > currentLine Then
            If chosenIndex < 0 OrElse _
               tiko_FunctionEntries(functionIndex).line_number < _
                   tiko_FunctionEntries(chosenIndex).line_number Then _
                chosenIndex = functionIndex
        End If
    Next functionIndex

    If chosenIndex < 0 Then
        tiko_SetStatus("No later Sub or Function in this file")
        Return
    End If
    tiko_GotoFunctionIndex(chosenIndex)

End Sub


Sub tiko_GotoPreviousFunction()

    Dim As Integer currentLine
    Dim As Integer chosenIndex = -1

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return
    tiko_RebuildFunctionList
    currentLine = tiko_LineNumberAt( _
        Cast(TextBoxData Ptr, tiko_Editor->data)->text, _
        Cast(TextBoxData Ptr, tiko_Editor->data)->cursor_pos _
    )
    For functionIndex As Integer = tiko_FunctionCount - 1 To 0 Step -1
        If tiko_FunctionEntries(functionIndex).is_document_header = 0 AndAlso _
           tiko_FunctionEntries(functionIndex).document_index = _
               tiko_ActiveDocument AndAlso _
           tiko_FunctionEntries(functionIndex).line_number < currentLine Then
            If chosenIndex < 0 OrElse _
               tiko_FunctionEntries(functionIndex).line_number > _
                   tiko_FunctionEntries(chosenIndex).line_number Then _
                chosenIndex = functionIndex
        End If
    Next functionIndex

    If chosenIndex < 0 Then
        tiko_SetStatus("No earlier Sub or Function in this file")
        Return
    End If
    tiko_GotoFunctionIndex(chosenIndex)

End Sub


Sub tiko_ActivateRelativeDocument(ByVal direction As Integer)

    If tiko_ActiveDocument < 0 OrElse tiko_DocumentCount < 2 Then Return
    For attempt As Integer = 1 To tiko_DocumentCount
        Dim As Integer candidate = tiko_ActiveDocument + direction * attempt
        While candidate < 0
            candidate += tiko_DocumentCount
        Wend
        While candidate >= tiko_DocumentCount
            candidate -= tiko_DocumentCount
        Wend
        If tiko_Documents(candidate).tab_visible <> 0 Then
            tiko_ActivateDocument(candidate)
            Return
        End If
    Next attempt

End Sub


Private Function tiko_IsNameCharacter(ByVal charCode As Integer) As Integer
    Return IIf( _
        (charCode >= 48 AndAlso charCode <= 57) OrElse _
        (charCode >= 65 AndAlso charCode <= 90) OrElse _
        (charCode >= 97 AndAlso charCode <= 122) OrElse _
        charCode = 95 OrElse charCode = 46, _
        -1, 0 _
    )
End Function


Private Function tiko_CurrentWord() As String

    Dim As Integer firstCharacter
    Dim As Integer lastCharacter
    Dim As TextBoxData Ptr textData

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return ""
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    If textData->sel_end > textData->sel_start Then
        Return Mid(textData->text, textData->sel_start + 1, _
            textData->sel_end - textData->sel_start)
    End If

    firstCharacter = tiko_ClampEditPosition( _
        textData->text, textData->cursor_pos _
    )
    If firstCharacter = Len(textData->text) AndAlso firstCharacter > 0 Then _
        firstCharacter -= 1
    If firstCharacter < Len(textData->text) AndAlso _
       tiko_IsNameCharacter(Asc(Mid(textData->text, firstCharacter + 1, 1))) = 0 Then
        If firstCharacter = 0 OrElse _
           tiko_IsNameCharacter(Asc(Mid(textData->text, firstCharacter, 1))) = 0 Then _
            Return ""
        firstCharacter -= 1
    End If

    While firstCharacter > 0 AndAlso _
          tiko_IsNameCharacter(Asc(Mid(textData->text, firstCharacter, 1))) <> 0
        firstCharacter -= 1
    Wend
    firstCharacter += 1

    lastCharacter = firstCharacter
    While lastCharacter <= Len(textData->text) AndAlso _
          tiko_IsNameCharacter(Asc(Mid(textData->text, lastCharacter, 1))) <> 0
        lastCharacter += 1
    Wend
    If lastCharacter <= firstCharacter Then Return ""
    Return Mid(textData->text, firstCharacter, lastCharacter - firstCharacter)

End Function


Sub tiko_GotoDefinition()

    Dim As Integer originalDocument
    Dim As Integer originalPosition
    Dim As Integer inBlockComment
    Dim As Integer blockStateBefore
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer lineStart
    Dim As Integer lineNumber
    Dim As Integer procedureCommentState
    Dim As String searchName
    Dim As String candidateName
    Dim As String codeText
    Dim As String lineText
    Dim As String procedureKind
    Dim As TextBoxData Ptr textData

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return
    tiko_CaptureActiveDocument
    searchName = Trim(tiko_CurrentWord())
    If searchName = "" Then
        tiko_SetStatus("Select a Sub or Function name first")
        Return
    End If

    originalDocument = tiko_ActiveDocument
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    originalPosition = textData->cursor_pos
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).is_missing <> 0 Then Continue For
        lineStart = 0
        lineNumber = 1
        inBlockComment = 0
        While lineStart <= Len(tiko_Documents(documentIndex).text)
            tiko_GetLineRange( _
                tiko_Documents(documentIndex).text, lineStart, lineEnd, lineAfter _
            )
            lineText = Mid( _
                tiko_Documents(documentIndex).text, _
                lineStart + 1, lineEnd - lineStart _
            )
            blockStateBefore = inBlockComment
            candidateName = tiko_GetFunctionNameWithState( _
                lineText, inBlockComment _
            )
            If UCase(candidateName) = UCase(searchName) Then
                procedureCommentState = blockStateBefore
                codeText = tiko_ProcedureCodeLine( _
                    lineText, procedureCommentState _
                )
                procedureKind = tiko_ProcedureKindFromCode(codeText)
                If procedureKind <> "" Then
                    tiko_LastPositionDocument = originalDocument
                    tiko_LastPositionCursor = originalPosition
                    tiko_ActivateDocument(documentIndex)
                    tiko_GotoFunctionLine(lineStart)
                    tiko_SetStatus( _
                        "Definition: " & searchName & " at line " & _
                        LTrim(Str(lineNumber)) _
                    )
                    Return
                End If
            End If
            If lineAfter <= lineStart Then Exit While
            lineStart = lineAfter
            lineNumber += 1
        Wend
    Next documentIndex

    tiko_GotoDefinitionInIncludes( _
        searchName, originalDocument, originalPosition _
    )

End Sub

Sub tiko_GotoLastPosition()

    Dim As Integer savedPosition
    Dim As Integer savedDocument

    If tiko_LastPositionDocument < 0 OrElse _
       tiko_LastPositionDocument >= tiko_DocumentCount Then
        tiko_SetStatus("There is no previous editor position")
        Return
    End If
    savedDocument = tiko_LastPositionDocument
    savedPosition = tiko_LastPositionCursor
    tiko_ActivateDocument(savedDocument)
    tiko_GotoFunctionLine(savedPosition)
    tiko_SetStatus("Returned to previous editor position")

End Sub


/'
    Legacy Preserve Case changes replacement text only when every matched
    character is an ASCII letter with the same case. Punctuation, digits,
    and non-ASCII bytes leave the replacement unchanged.
'/
Private Function tiko_EditIsUppercaseText( _
    ByRef textValue As Const String _
) As Integer

    If textValue = "" Then Return 0
    For charPosition As Integer = 1 To Len(textValue)
        Dim As Integer characterCode = Asc(Mid(textValue, charPosition, 1))
        If characterCode < Asc("A") OrElse characterCode > Asc("Z") Then _
            Return 0
    Next charPosition
    Return -1

End Function


Private Function tiko_EditIsLowercaseText( _
    ByRef textValue As Const String _
) As Integer

    If textValue = "" Then Return 0
    For charPosition As Integer = 1 To Len(textValue)
        Dim As Integer characterCode = Asc(Mid(textValue, charPosition, 1))
        If characterCode < Asc("a") OrElse characterCode > Asc("z") Then _
            Return 0
    Next charPosition
    Return -1

End Function


Private Function tiko_EditReplacementText( _
    ByRef matchText As Const String, _
    ByRef replacementText As Const String _
) As String

    If tiko_FindPreserveCase = 0 Then Return replacementText
    If tiko_EditIsUppercaseText(matchText) <> 0 Then _
        Return UCase(replacementText)
    If tiko_EditIsLowercaseText(matchText) <> 0 Then _
        Return LCase(replacementText)
    Return replacementText

End Function


/'
    Replace the current match and continue in the same search direction.
    A negative direction selects the previous occurrence; other values use
    the next occurrence, matching the native Find bar's directional keys.
'/
Sub tiko_ReplaceCurrent(ByVal direction As Integer)

    Dim As Integer selectionStart
    Dim As Integer selectionEnd
    Dim As String searchText
    Dim As String replacementText
    Dim As String selectedText
    Dim As String replacementOutput
    Dim As String newText
    Dim As Integer selectionMatches
    Dim As Integer selectionScopeActive
    Dim As TextBoxData Ptr editorData
    Dim As TextBoxData Ptr findData
    Dim As TextBoxData Ptr replaceData

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 OrElse _
       tiko_FindBox = 0 OrElse tiko_FindBox->data = 0 OrElse _
       tiko_ReplaceBox = 0 OrElse tiko_ReplaceBox->data = 0 Then Exit Sub

    findData = Cast(TextBoxData Ptr, tiko_FindBox->data)
    replaceData = Cast(TextBoxData Ptr, tiko_ReplaceBox->data)
    searchText = findData->text
    replacementText = replaceData->text
    If searchText = "" Then
        tiko_SetStatus("Type text in Find before replacing")
        Return
    End If

    editorData = Cast(TextBoxData Ptr, tiko_Editor->data)
    selectionStart = tiko_ClampEditPosition( _
        editorData->text, editorData->sel_start _
    )
    selectionEnd = tiko_ClampEditPosition( _
        editorData->text, editorData->sel_end _
    )
    If selectionEnd < selectionStart Then _
        Swap selectionStart, selectionEnd
    selectionScopeActive = tiko_FindSelectionIsValid()

    selectedText = Mid( _
        editorData->text, selectionStart + 1, selectionEnd - selectionStart _
    )
    If tiko_FindMatchCase <> 0 Then
        selectionMatches = IIf(selectedText = searchText, -1, 0)
    Else
        selectionMatches = IIf( _
            UCase(selectedText) = UCase(searchText), -1, 0 _
        )
    End If
    If selectionEnd - selectionStart <> Len(searchText) Then _
        selectionMatches = 0
    If selectionMatches <> 0 AndAlso selectionScopeActive <> 0 AndAlso _
       (selectionStart < tiko_FindSelectionStart OrElse _
        selectionEnd > tiko_FindSelectionEnd) Then selectionMatches = 0
    If selectionMatches <> 0 AndAlso tiko_FindWholeWord <> 0 Then
        If tiko_FindWholeWordAt( _
            editorData->text, selectionStart + 1, Len(searchText) _
        ) = 0 Then selectionMatches = 0
    End If
    If selectionMatches = 0 Then
        If direction < 0 Then
            tiko_FindPrevious
        Else
            tiko_FindNext
        End If
        Return
    End If

    replacementOutput = tiko_EditReplacementText( _
        selectedText, replacementText _
    )
    newText = Left(editorData->text, selectionStart) & replacementOutput & _
        Mid(editorData->text, selectionEnd + 1)
    If tiko_ApplyEditorText( _
        newText, selectionStart, selectionStart + Len(replacementOutput), _
        selectionStart + Len(replacementOutput) _
    ) = 0 Then Return
    If selectionScopeActive <> 0 Then
        tiko_FindSelectionEnd += Len(replacementOutput) - Len(selectedText)
        tiko_FindSelectionChangeSerial = _
            Cast(TextBoxData Ptr, tiko_Editor->data)->change_serial
    End If

    tiko_SetStatus("Replaced one occurrence")
    If direction < 0 Then
        tiko_FindPrevious
    Else
        tiko_FindNext
    End If

End Sub


Sub tiko_ReplaceAll()

    Dim As Integer foundPosition
    Dim As Integer replacedCount
    Dim As Integer searchPosition
    Dim As Integer rangeStart
    Dim As Integer rangeEnd
    Dim As Integer lastAllowedPosition
    Dim As Integer remainingSourceBytes
    Dim As Integer resultScopeEnd
    Dim As Integer selectionScopeActive
    Dim As String searchText
    Dim As String replacementText
    Dim As String sourceText
    Dim As String searchSource
    Dim As String searchNeedle
    Dim As String replacementResult
    Dim As String untouchedText
    Dim As String gapText
    Dim As String outsideScopeText
    Dim As String matchText
    Dim As String replacementOutput
    Dim As TextBoxData Ptr editorData

    foundPosition = 0
    replacedCount = 0
    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 OrElse _
       tiko_FindBox = 0 OrElse tiko_FindBox->data = 0 OrElse _
       tiko_ReplaceBox = 0 OrElse tiko_ReplaceBox->data = 0 Then Exit Sub

    searchText = Cast(TextBoxData Ptr, tiko_FindBox->data)->text
    replacementText = Cast(TextBoxData Ptr, tiko_ReplaceBox->data)->text
    If searchText = "" Then
        tiko_SetStatus("Type text in Find before replacing")
        Return
    End If

    editorData = Cast(TextBoxData Ptr, tiko_Editor->data)
    sourceText = editorData->text
    selectionScopeActive = tiko_FindSelectionIsValid()
    rangeStart = 0
    rangeEnd = Len(sourceText)
    If selectionScopeActive <> 0 Then
        rangeStart = tiko_FindSelectionStart
        rangeEnd = tiko_FindSelectionEnd
    End If
    searchSource = sourceText
    searchNeedle = searchText
    If tiko_FindMatchCase = 0 Then
        searchSource = UCase(searchSource)
        searchNeedle = UCase(searchNeedle)
    End If

    replacementResult = Left(sourceText, rangeStart)
    searchPosition = rangeStart + 1
    lastAllowedPosition = rangeEnd - Len(searchText) + 1
    While searchPosition <= rangeEnd AndAlso _
          lastAllowedPosition >= rangeStart + 1
        foundPosition = Instr(searchPosition, searchSource, searchNeedle)
        If foundPosition = 0 OrElse _
           foundPosition > lastAllowedPosition Then Exit While

        If tiko_FindWholeWord <> 0 AndAlso _
           tiko_FindWholeWordAt( _
               sourceText, foundPosition, Len(searchText) _
           ) = 0 Then
            untouchedText = Mid( _
                sourceText, searchPosition, _
                foundPosition + Len(searchText) - searchPosition _
            )
            If tiko_FindCanAppendText( _
                replacementResult, "", untouchedText, TIKO_MAX_SOURCE_BYTES _
            ) = 0 Then
                tiko_SetStatus("Replace result exceeds the 2 MiB source limit")
                Return
            End If
            replacementResult &= untouchedText
            searchPosition = foundPosition + Len(searchText)
            Continue While
        End If

        matchText = Mid(sourceText, foundPosition, Len(searchText))
        replacementOutput = tiko_EditReplacementText( _
            matchText, replacementText _
        )
        gapText = Mid( _
            sourceText, searchPosition, foundPosition - searchPosition _
        )
        If tiko_FindCanAppendText( _
            replacementResult, "", gapText, TIKO_MAX_SOURCE_BYTES _
        ) = 0 Then
            tiko_SetStatus("Replace result exceeds the 2 MiB source limit")
            Return
        End If
        replacementResult &= gapText
        remainingSourceBytes = rangeEnd - foundPosition - _
            Len(searchText) + 1 + Len(sourceText) - rangeEnd
        If Len(replacementResult) + Len(replacementOutput) + _
           remainingSourceBytes > TIKO_MAX_SOURCE_BYTES Then
            tiko_SetStatus("Replace result exceeds the 2 MiB source limit")
            Return
        End If
        replacementResult &= replacementOutput
        searchPosition = foundPosition + Len(searchText)
        replacedCount += 1
    Wend

    If searchPosition <= rangeEnd Then
        untouchedText = Mid( _
            sourceText, searchPosition, rangeEnd - searchPosition + 1 _
        )
    Else
        untouchedText = ""
    End If
    If tiko_FindCanAppendText( _
        replacementResult, "", untouchedText, TIKO_MAX_SOURCE_BYTES _
    ) = 0 Then
        tiko_SetStatus("Replace result exceeds the 2 MiB source limit")
        Return
    End If
    replacementResult &= untouchedText
    resultScopeEnd = Len(replacementResult)
    outsideScopeText = Mid(sourceText, rangeEnd + 1)
    If tiko_FindCanAppendText( _
        replacementResult, "", outsideScopeText, TIKO_MAX_SOURCE_BYTES _
    ) = 0 Then
        tiko_SetStatus("Replace result exceeds the 2 MiB source limit")
        Return
    End If
    replacementResult &= outsideScopeText

    If replacedCount = 0 Then
        tiko_SetStatus("Not found: " & searchText)
        Return
    End If

    If tiko_ApplyEditorText( _
        replacementResult, Len(replacementResult), Len(replacementResult), _
        Len(replacementResult) _
    ) <> 0 Then
        If selectionScopeActive <> 0 Then
            tiko_FindSelectionEnd = resultScopeEnd
            tiko_FindSelectionChangeSerial = _
                Cast(TextBoxData Ptr, tiko_Editor->data)->change_serial
        End If
        tiko_SetStatus("Replaced " & LTrim(Str(replacedCount)) & _
            " occurrence(s)")
    End If

End Sub


Sub tiko_GotoLine()

    Dim As Integer targetLine
    Dim As Integer currentLine = 1
    Dim As Integer targetPosition
    Dim As TextBoxData Ptr editorData
    Dim As TextBoxData Ptr findData

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 OrElse _
       tiko_FindBox = 0 OrElse tiko_FindBox->data = 0 Then Exit Sub

    findData = Cast(TextBoxData Ptr, tiko_FindBox->data)
    If Trim(findData->text) = "" Then Return
    targetLine = Val(findData->text)
    If targetLine < 1 Then
        tiko_SetStatus("Line numbers start at 1")
        Return
    End If

    editorData = Cast(TextBoxData Ptr, tiko_Editor->data)
    If targetLine > tiko_LineNumberAt(editorData->text, Len(editorData->text)) Then
        tiko_SetStatus("Line number is past the end of this file")
        Return
    End If

    targetPosition = 0
    While currentLine < targetLine
        Dim As Integer newlinePosition = _
            Instr(targetPosition + 1, editorData->text, Chr(10))
        If newlinePosition = 0 Then Exit While
        targetPosition = newlinePosition
        currentLine += 1
    Wend

    textbox_ClearVirtualSpace(tiko_Editor)
    editorData->cursor_pos = targetPosition
    editorData->sel_start = targetPosition
    editorData->sel_end = targetPosition
    editorData->selection_anchor = targetPosition
    editorData->v_scroll = targetLine - 1
    editorData->viewport_dirty = -1
    editorData->active = -1
    tiko_CaptureActiveDocument
    gui_SetFocus(tiko_Editor)
    tiko_SetStatus("Line " & LTrim(Str(targetLine)))
    tiko_HideFindBar

End Sub


Sub tiko_FindInFiles()
    tiko_OpenFindInFilesDialog

End Sub

/' end of tiko_native_edit.bi '/
