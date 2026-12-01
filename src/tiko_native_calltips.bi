/'
    Project: Tiko Editor Native Call Tips
    -------------------------------------

    File: tiko_native_calltips.bi

    Purpose:

        Show procedure signatures for calls in the native FreeBASIC editor.

    Responsibilities:

        - index procedure declarations in open source documents
        - find the active call from the editor's unmatched parentheses
        - display a bounded signature popup using the omaGUI backend

    This file intentionally does NOT contain:

        - compiler symbol or overload analysis
        - FreeBASIC runtime library documentation databases
        - Windows API or Scintilla call tip behavior
'/

#pragma once

Const TIKO_CALLTIP_MAX_PROCEDURES As Integer = 4096
Const TIKO_CALLTIP_MAX_SCAN_BYTES As Integer = 16777216
Const TIKO_CALLTIP_MAX_SIGNATURE_BYTES As Integer = 2048
Const TIKO_CALLTIP_MAX_DECLARATION_LINES As Integer = 8
Const TIKO_CALLTIP_MAX_PAREN_DEPTH As Integer = 64
Const TIKO_CALLTIP_MAX_LINES As Integer = 6
Const TIKO_CALLTIP_MAX_WIDTH As Integer = 560
Const TIKO_CALLTIP_MIN_WIDTH As Integer = 220
Const TIKO_CALLTIP_LINE_HEIGHT As Integer = 16

Type TikoCallTipProcedure
    As String full_name
    As String short_name
    As String parent_name
    As String signature
    As Integer parameter_count
    As Integer document_index
End Type

Type TikoCallTipData
    As String lines(0 To TIKO_CALLTIP_MAX_LINES - 1)
    As Integer line_count
End Type

Dim Shared As Widget Ptr tiko_CallTipPopup
Dim Shared As TikoCallTipProcedure tiko_CallTipProcedures( _
    0 To TIKO_CALLTIP_MAX_PROCEDURES - 1 _
)
Dim Shared As Integer tiko_CallTipProcedureCount
Dim Shared As Integer tiko_CallTipCacheValid
Dim Shared As Integer tiko_CallTipLastDocument = -1
Dim Shared As Integer tiko_CallTipLastOpen = -1
Dim Shared As Integer tiko_CallTipLastCursor = -1
Dim Shared As ULong tiko_CallTipLastChange

Declare Function tiko_CreateCallTipPopup() As Widget Ptr
Declare Sub tiko_CallTipInvalidate()
Declare Sub tiko_CallTipClose()
Declare Sub tiko_UpdateCallTip()


' -------------------------------------------------------------------------
' Procedure declaration signatures
' -------------------------------------------------------------------------

Private Function tiko_CallTipNameParts( _
    ByRef fullName As Const String, _
    ByRef parentName As String, _
    ByRef shortName As String _
) As Integer

    Dim As Integer separatorPosition = InStr(fullName, ".")

    parentName = ""
    shortName = fullName
    If separatorPosition > 1 Then
        parentName = Left(fullName, separatorPosition - 1)
        shortName = Mid(fullName, separatorPosition + 1)
    End If
    If shortName = "" OrElse InStr(shortName, " ") <> 0 Then Return 0
    Return -1

End Function


Private Function tiko_CallTipSignature( _
    ByRef sourceText As Const String, _
    ByVal declarationStart As Integer, _
    ByRef procedureName As Const String _
) As String

    Dim As Integer declarationLineEnd
    Dim As Integer declarationLineAfter
    Dim As Integer lineStart = declarationStart
    Dim As Integer firstNamePosition
    Dim As Integer openingPosition
    Dim As Integer parenthesisDepth
    Dim As Integer inString
    Dim As Integer firstLineCommentState
    Dim As Integer closedParameters
    Dim As Integer declarationLineCount
    Dim As Integer scanPosition
    Dim As String signature
    Dim As String visibleLine
    Dim As String rawLine

    tiko_GetLineRange( _
        sourceText, lineStart, declarationLineEnd, declarationLineAfter _
    )
    rawLine = Mid( _
        sourceText, lineStart + 1, declarationLineEnd - lineStart _
    )
    Dim As Integer localCommentState
    visibleLine = tiko_AutoCompleteVisibleLine( _
        rawLine, firstLineCommentState _
    )
    firstNamePosition = InStr(UCase(visibleLine), UCase(procedureName))
    If firstNamePosition = 0 Then Return ""
    openingPosition = InStr( _
        firstNamePosition + Len(procedureName), visibleLine, "(" _
    )
    If openingPosition = 0 Then Return ""

    signature = procedureName
    lineStart = declarationStart
    declarationLineCount = 0
    localCommentState = 0
    Do While declarationLineCount < TIKO_CALLTIP_MAX_DECLARATION_LINES
        tiko_GetLineRange( _
            sourceText, lineStart, declarationLineEnd, declarationLineAfter _
        )
        rawLine = Mid( _
            sourceText, lineStart + 1, declarationLineEnd - lineStart _
        )
        visibleLine = tiko_AutoCompleteVisibleLine(rawLine, localCommentState)
        scanPosition = 1
        If declarationLineCount = 0 Then
            scanPosition = openingPosition
        Else
            While scanPosition <= Len(visibleLine)
                If Asc(Mid(visibleLine, scanPosition, 1)) <> 32 AndAlso _
                   Asc(Mid(visibleLine, scanPosition, 1)) <> 9 Then Exit While
                scanPosition += 1
            Wend
            If scanPosition <= Len(visibleLine) Then signature &= " "
        End If

        While scanPosition <= Len(visibleLine)
            Dim As Integer characterCode = _
                Asc(Mid(visibleLine, scanPosition, 1))
            Dim As Integer nextCode
            If scanPosition < Len(visibleLine) Then _
                nextCode = Asc(Mid(visibleLine, scanPosition + 1, 1))
            If inString <> 0 Then
                signature &= Chr(characterCode)
                If characterCode = 34 Then
                    If nextCode = 34 Then
                        signature &= Chr(34)
                        scanPosition += 2
                        Continue While
                    End If
                    inString = 0
                End If
            Else
                Select Case characterCode
                Case 34
                    inString = -1
                    signature &= Chr(characterCode)
                Case 40
                    parenthesisDepth += 1
                    signature &= Chr(characterCode)
                Case 41
                    parenthesisDepth -= 1
                    signature &= Chr(characterCode)
                    If parenthesisDepth = 0 Then
                        closedParameters = -1
                        Dim As String trailingText = _
                            LTrim(Mid(visibleLine, scanPosition + 1))
                        If InStr(trailingText, ":") > 0 Then _
                            trailingText = Left( _
                                trailingText, InStr(trailingText, ":") - 1 _
                            )
                        If trailingText <> "" Then _
                            signature &= " " & trailingText
                        Exit While
                    End If
                Case Else
                    signature &= Chr(characterCode)
                End Select
            End If
            If Len(signature) > TIKO_CALLTIP_MAX_SIGNATURE_BYTES Then _
                Return Left(signature, TIKO_CALLTIP_MAX_SIGNATURE_BYTES)
            scanPosition += 1
        Wend

        If closedParameters <> 0 OrElse declarationLineAfter <= lineStart Then _
            Exit Do
        lineStart = declarationLineAfter
        declarationLineCount += 1
    Loop

    If closedParameters = 0 Then Return ""
    Return Trim(signature)

End Function


Private Function tiko_CallTipCountParameters( _
    ByRef signature As Const String _
) As Integer

    Dim As Integer openingPosition = InStr(signature, "(")
    Dim As Integer parenthesisDepth
    Dim As Integer inString
    Dim As Integer commaCount
    Dim As Integer foundValue

    If openingPosition = 0 Then Return 0
    For scanPosition As Integer = openingPosition To Len(signature)
        Dim As Integer characterCode = Asc(Mid(signature, scanPosition, 1))
        Dim As Integer nextCode
        If scanPosition < Len(signature) Then _
            nextCode = Asc(Mid(signature, scanPosition + 1, 1))
        If inString <> 0 Then
            If characterCode = 34 Then
                If nextCode = 34 Then
                    scanPosition += 1
                Else
                    inString = 0
                End If
            End If
            Continue For
        End If
        Select Case characterCode
        Case 34
            inString = -1
            foundValue = -1
        Case 40
            parenthesisDepth += 1
        Case 41
            parenthesisDepth -= 1
            If parenthesisDepth = 0 Then Exit For
        Case 44
            If parenthesisDepth = 1 Then commaCount += 1
        Case Else
            If parenthesisDepth = 1 AndAlso characterCode <> 32 AndAlso _
               characterCode <> 9 Then foundValue = -1
        End Select
    Next scanPosition

    If foundValue = 0 Then Return 0
    Return commaCount + 1

End Function


Private Sub tiko_CallTipBuildCache()

    Dim As Integer scannedBytes
    Dim As Integer documentIndex

    If tiko_CallTipCacheValid <> 0 Then Return
    tiko_CallTipProcedureCount = 0

    For passIndex As Integer = 0 To tiko_DocumentCount - 1
        If passIndex = 0 Then
            documentIndex = tiko_ActiveDocument
        Else
            documentIndex = passIndex - 1
            If documentIndex >= tiko_ActiveDocument Then documentIndex += 1
        End If
        If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then _
            Continue For
        If tiko_Documents(documentIndex).is_missing <> 0 Then Continue For

        Dim As String sourceText = tiko_Documents(documentIndex).text
        Dim As Integer remainingBytes = _
            TIKO_CALLTIP_MAX_SCAN_BYTES - scannedBytes
        If remainingBytes <= 0 Then Exit For
        If Len(sourceText) > remainingBytes Then
            sourceText = Left(sourceText, remainingBytes)
            While Len(sourceText) > 0
                If sourceText[Len(sourceText) - 1] = 10 Then Exit While
                sourceText = Left(sourceText, Len(sourceText) - 1)
            Wend
        End If

        Dim As Integer lineStart
        Dim As Integer inBlockComment
        While lineStart <= Len(sourceText)
            Dim As Integer lineEnd
            Dim As Integer lineAfter
            Dim As String lineText
            Dim As String procedureName

            tiko_GetLineRange(sourceText, lineStart, lineEnd, lineAfter)
            lineText = Mid(sourceText, lineStart + 1, lineEnd - lineStart)
            procedureName = tiko_GetFunctionNameWithState( _
                lineText, inBlockComment _
            )
            If procedureName <> "" AndAlso _
               tiko_CallTipProcedureCount < TIKO_CALLTIP_MAX_PROCEDURES Then
                Dim As String parentName
                Dim As String shortName
                If tiko_CallTipNameParts( _
                    procedureName, parentName, shortName _
                ) <> 0 Then
                    Dim As String signature = tiko_CallTipSignature( _
                        sourceText, lineStart, procedureName _
                    )
                    If signature <> "" Then
                        With tiko_CallTipProcedures(tiko_CallTipProcedureCount)
                            .full_name = procedureName
                            .short_name = shortName
                            .parent_name = parentName
                            .signature = signature
                            .parameter_count = _
                                tiko_CallTipCountParameters(signature)
                            .document_index = documentIndex
                        End With
                        tiko_CallTipProcedureCount += 1
                    End If
                End If
            End If

            scannedBytes += lineAfter - lineStart
            If scannedBytes >= TIKO_CALLTIP_MAX_SCAN_BYTES OrElse _
               lineAfter <= lineStart Then Exit While
            lineStart = lineAfter
        Wend
        If scannedBytes >= TIKO_CALLTIP_MAX_SCAN_BYTES Then Exit For
    Next passIndex

    tiko_CallTipCacheValid = -1

End Sub


' -------------------------------------------------------------------------
' Current call expression and active parameter
' -------------------------------------------------------------------------

Type TikoCallTipScanCache
    As Integer position, lexical_state, stack_depth, overflow_depth
    As Integer open_positions(0 To TIKO_CALLTIP_MAX_PAREN_DEPTH - 1)
End Type

Private Function tiko_CallTipContext( _
    ByRef sourceText As Const String, _
    ByVal cursorPosition As Integer, _
    ByRef openPosition As Integer, _
    ByRef shortName As String, _
    ByRef receiverName As String, _
    ByRef argumentIndex As Integer _
) As Integer

    Dim As Integer openPositions(0 To TIKO_CALLTIP_MAX_PAREN_DEPTH - 1)
    Dim As Integer stackDepth
    Dim As Integer overflowDepth
    Dim As Integer lexicalState

    openPosition = -1
    shortName = ""
    receiverName = ""
    argumentIndex = 0
    Dim As Integer sourceLength = Len(sourceText)
    If cursorPosition < 0 Then Return 0
    If cursorPosition > sourceLength Then cursorPosition = sourceLength
    If tiko_CursorIsInComment(sourceText, cursorPosition) <> 0 OrElse _
       tiko_CompletionCursorIsInString(sourceText, cursorPosition) <> 0 Then _
        Return 0

    Static As TikoCallTipScanCache scanCache
    Static As String cachedPrefix
    Dim As Integer scanStart, cacheEnabled
#Ifndef TIKO_DISABLE_LEXICAL_CACHE
    cacheEnabled = IIf(sourceLength >= TIKO_LEXICAL_CACHE_MIN_BYTES AndAlso _
        sourceLength <= TIKO_MAX_SOURCE_BYTES, -1, 0)
    ' Only the most recent logical-row boundary is needed for adjacent caret
    ' queries. The prefix is owned here; no source pointer survives a call.
    If cacheEnabled <> 0 AndAlso scanCache.position > 0 AndAlso _
       scanCache.position <= cursorPosition AndAlso _
       Len(cachedPrefix) = scanCache.position Then
        If oma_BytesEqual(StrPtr(sourceText), StrPtr(cachedPrefix), scanCache.position) <> 0 Then
            scanStart = scanCache.position
            lexicalState = scanCache.lexical_state
            stackDepth = scanCache.stack_depth
            overflowDepth = scanCache.overflow_depth
            For stackIndex As Integer = 0 To stackDepth - 1
                openPositions(stackIndex) = scanCache.open_positions(stackIndex)
            Next stackIndex
        End If
    End If
    If scanStart = 0 Then
        scanCache.position = 0
        cachedPrefix = ""
    End If
#EndIf

    For scanPosition As Integer = scanStart To cursorPosition - 1
        Dim As Integer characterCode = sourceText[scanPosition]
        Dim As Integer nextCode
        If scanPosition + 1 < sourceLength Then _
            nextCode = sourceText[scanPosition + 1]
        Select Case lexicalState
        Case 1
            If characterCode = 39 AndAlso nextCode = 47 Then
                lexicalState = 0
                scanPosition += 1
            End If
        Case 2
            If characterCode = 10 Then lexicalState = 0
        Case 3
            If characterCode = 34 Then
                If nextCode = 34 Then
                    scanPosition += 1
                Else
                    lexicalState = 0
                End If
            End If
        Case Else
            If characterCode = 47 AndAlso nextCode = 39 Then
                lexicalState = 1
                scanPosition += 1
            Elseif characterCode = 39 Then
                lexicalState = 2
            Elseif characterCode = 34 Then
                lexicalState = 3
            Elseif (characterCode = Asc("R") OrElse characterCode = Asc("r")) AndAlso _
                   tiko_IsRemCommentWord(sourceText, scanPosition) <> 0 Then
                Dim As Integer previousCode
                Dim As Integer afterCode
                If scanPosition > 0 Then _
                    previousCode = sourceText[scanPosition - 1]
                If scanPosition + 3 < sourceLength Then _
                    afterCode = sourceText[scanPosition + 3]
                If (previousCode = 0 OrElse previousCode = 32 OrElse _
                    previousCode = 9 OrElse previousCode = 58) AndAlso _
                   (afterCode = 0 OrElse afterCode = 32 OrElse _
                    afterCode = 9 OrElse afterCode = 10) Then lexicalState = 2
            Elseif characterCode = 40 Then
                If stackDepth < TIKO_CALLTIP_MAX_PAREN_DEPTH Then
                    openPositions(stackDepth) = scanPosition
                    stackDepth += 1
                Else
                    overflowDepth += 1
                End If
            Elseif characterCode = 41 Then
                If overflowDepth > 0 Then
                    overflowDepth -= 1
                Elseif stackDepth > 0 Then
                    stackDepth -= 1
                End If
            End If
        End Select
#Ifndef TIKO_DISABLE_LEXICAL_CACHE
        If (characterCode = 10 OrElse characterCode = 13) AndAlso cacheEnabled <> 0 Then
            scanCache.position = scanPosition + 1
            scanCache.lexical_state = lexicalState
            scanCache.stack_depth = stackDepth
            scanCache.overflow_depth = overflowDepth
            For stackIndex As Integer = 0 To stackDepth - 1
                scanCache.open_positions(stackIndex) = openPositions(stackIndex)
            Next stackIndex
        End If
#EndIf
    Next scanPosition
#Ifndef TIKO_DISABLE_LEXICAL_CACHE
    If Len(cachedPrefix) <> scanCache.position Then _
        cachedPrefix = Left(sourceText, scanCache.position)
#EndIf

    If stackDepth = 0 OrElse overflowDepth <> 0 Then Return 0
    openPosition = openPositions(stackDepth - 1)

    Dim As Integer nameEnd = openPosition
    While nameEnd > 0
        Dim As Integer charCode = Asc(Mid(sourceText, nameEnd, 1))
        If charCode <> 32 AndAlso charCode <> 9 Then Exit While
        nameEnd -= 1
    Wend
    Dim As Integer nameStart = nameEnd
    While nameStart > 0
        Dim As Integer charCode = Asc(Mid(sourceText, nameStart, 1))
        If Not ((charCode >= 48 AndAlso charCode <= 57) OrElse _
                (charCode >= 65 AndAlso charCode <= 90) OrElse _
                (charCode >= 97 AndAlso charCode <= 122) OrElse _
                charCode = 95) Then Exit While
        nameStart -= 1
    Wend
    If nameEnd <= nameStart Then Return 0
    shortName = Mid(sourceText, nameStart + 1, nameEnd - nameStart)

    Dim As Integer memberEnd = nameStart
    While memberEnd > 0
        Dim As Integer charCode = Asc(Mid(sourceText, memberEnd, 1))
        If charCode <> 32 AndAlso charCode <> 9 Then Exit While
        memberEnd -= 1
    Wend
    If memberEnd > 0 AndAlso Mid(sourceText, memberEnd, 1) = "." Then
        memberEnd -= 1
        If memberEnd > 0 AndAlso Mid(sourceText, memberEnd, 1) = ">" Then _
            memberEnd -= 1
        Dim As Integer receiverEnd = memberEnd
        While receiverEnd > 0
            Dim As Integer charCode = Asc(Mid(sourceText, receiverEnd, 1))
            If charCode <> 32 AndAlso charCode <> 9 Then Exit While
            receiverEnd -= 1
        Wend
        Dim As Integer receiverStart = receiverEnd
        While receiverStart > 0
            Dim As Integer charCode = Asc(Mid(sourceText, receiverStart, 1))
            If Not ((charCode >= 48 AndAlso charCode <= 57) OrElse _
                    (charCode >= 65 AndAlso charCode <= 90) OrElse _
                    (charCode >= 97 AndAlso charCode <= 122) OrElse _
                    charCode = 95) Then Exit While
            receiverStart -= 1
        Wend
        receiverName = Mid( _
            sourceText, receiverStart + 1, receiverEnd - receiverStart _
        )
    Elseif memberEnd > 1 AndAlso _
           Mid(sourceText, memberEnd - 1, 2) = "->" Then
        Dim As Integer receiverEnd = memberEnd - 2
        While receiverEnd > 0
            Dim As Integer charCode = Asc(Mid(sourceText, receiverEnd, 1))
            If charCode <> 32 AndAlso charCode <> 9 Then Exit While
            receiverEnd -= 1
        Wend
        Dim As Integer receiverStart = receiverEnd
        While receiverStart > 0
            Dim As Integer charCode = Asc(Mid(sourceText, receiverStart, 1))
            If Not ((charCode >= 48 AndAlso charCode <= 57) OrElse _
                    (charCode >= 65 AndAlso charCode <= 90) OrElse _
                    (charCode >= 97 AndAlso charCode <= 122) OrElse _
                    charCode = 95) Then Exit While
            receiverStart -= 1
        Wend
        receiverName = Mid( _
            sourceText, receiverStart + 1, receiverEnd - receiverStart _
        )
    End If

    Dim As Integer nestedDepth
    lexicalState = 0
    For scanPosition As Integer = openPosition + 1 To cursorPosition - 1
        Dim As Integer characterCode = sourceText[scanPosition]
        Dim As Integer nextCode
        If scanPosition + 1 < Len(sourceText) Then _
            nextCode = sourceText[scanPosition + 1]
        Select Case lexicalState
        Case 1
            If characterCode = 39 AndAlso nextCode = 47 Then
                lexicalState = 0
                scanPosition += 1
            End If
        Case 2
            If characterCode = 10 Then lexicalState = 0
        Case 3
            If characterCode = 34 Then
                If nextCode = 34 Then
                    scanPosition += 1
                Else
                    lexicalState = 0
                End If
            End If
        Case Else
            If characterCode = 47 AndAlso nextCode = 39 Then
                lexicalState = 1
                scanPosition += 1
            Elseif characterCode = 39 Then
                lexicalState = 2
            Elseif characterCode = 34 Then
                lexicalState = 3
            Elseif (characterCode = Asc("R") OrElse characterCode = Asc("r")) AndAlso _
                   tiko_IsRemCommentWord(sourceText, scanPosition) <> 0 Then
                Dim As Integer previousCode
                Dim As Integer afterCode
                If scanPosition > openPosition + 1 Then _
                    previousCode = sourceText[scanPosition - 1]
                If scanPosition + 3 < Len(sourceText) Then _
                    afterCode = sourceText[scanPosition + 3]
                If (previousCode = 32 OrElse previousCode = 9 OrElse _
                    previousCode = 58) AndAlso _
                   (afterCode = 0 OrElse afterCode = 32 OrElse _
                    afterCode = 9 OrElse afterCode = 10) Then lexicalState = 2
            Elseif characterCode = 40 Then
                nestedDepth += 1
            Elseif characterCode = 41 AndAlso nestedDepth > 0 Then
                nestedDepth -= 1
            Elseif characterCode = 44 AndAlso nestedDepth = 0 Then
                argumentIndex += 1
            End If
        End Select
    Next scanPosition

    If receiverName = "" Then _
        receiverName = tiko_CompletionWithReceiver(sourceText, openPosition)
    Return -1

End Function


Private Function tiko_CallTipLookup( _
    ByRef sourceText As Const String, _
    ByVal receiverName As String, _
    ByVal shortName As String, _
    ByVal argumentIndex As Integer, _
    ByVal cursorPosition As Integer _
) As String

    Dim As Integer preferredIndex = -1
    Dim As Integer fallbackIndex = -1
    Dim As String receiverType

    If receiverName <> "" Then _
        receiverType = tiko_CompletionReceiverType( _
            sourceText, receiverName, cursorPosition _
        )
    tiko_CallTipBuildCache

    For procedureIndex As Integer = 0 To tiko_CallTipProcedureCount - 1
        With tiko_CallTipProcedures(procedureIndex)
            If UCase(.short_name) <> UCase(shortName) Then Continue For
            If receiverType <> "" Then
                If UCase(.parent_name) = UCase(receiverType) Then
                    If .parameter_count > argumentIndex OrElse _
                       .parameter_count = 0 Then Return .signature
                    If preferredIndex < 0 Then preferredIndex = procedureIndex
                Elseif fallbackIndex < 0 Then
                    fallbackIndex = procedureIndex
                End If
            Elseif .parent_name = "" Then
                If .parameter_count > argumentIndex OrElse _
                   .parameter_count = 0 Then Return .signature
                If preferredIndex < 0 Then preferredIndex = procedureIndex
            Elseif fallbackIndex < 0 Then
                fallbackIndex = procedureIndex
            End If
        End With
    Next procedureIndex

    If preferredIndex >= 0 Then _
        Return tiko_CallTipProcedures(preferredIndex).signature
    If fallbackIndex >= 0 Then _
        Return tiko_CallTipProcedures(fallbackIndex).signature
    Return ""

End Function


' -------------------------------------------------------------------------
' Popup creation, layout, and rendering
' -------------------------------------------------------------------------

Private Sub tiko_CallTipDestroy(ByVal w As Widget Ptr)

    If w <> 0 AndAlso w->data <> 0 Then _
        Delete Cast(TikoCallTipData Ptr, w->data)

End Sub


Private Sub tiko_CallTipRender(ByVal w As Widget Ptr)

    Dim As TikoCallTipData Ptr callTipData

    If w = 0 OrElse w->data = 0 Then Exit Sub
    callTipData = Cast(TikoCallTipData Ptr, w->data)
    backend_Rect(w->ax, w->ay, w->w, w->h, RGB(250, 248, 226), -1)
    backend_Rect(w->ax, w->ay, w->w, w->h, RGB(92, 86, 57), 0)
    For lineIndex As Integer = 0 To callTipData->line_count - 1
        backend_Print( _
            w->ax + 8, w->ay + 6 + lineIndex * TIKO_CALLTIP_LINE_HEIGHT, _
            RGB(32, 34, 39), callTipData->lines(lineIndex) _
        )
    Next lineIndex

End Sub


Function tiko_CreateCallTipPopup() As Widget Ptr

    Dim As Widget Ptr popup = New Widget
    Dim As TikoCallTipData Ptr callTipData = New TikoCallTipData

    If popup = 0 OrElse callTipData = 0 Then
        If popup <> 0 Then Delete popup
        If callTipData <> 0 Then Delete callTipData
        Return 0
    End If

    popup->name = "tiko_calltip_popup"
    popup->x = 0
    popup->y = 0
    popup->w = TIKO_CALLTIP_MIN_WIDTH
    popup->h = TIKO_CALLTIP_LINE_HEIGHT + 12
    popup->visible = 0
    popup->enabled = 0
    popup->accepts_focus = 0
    popup->data = callTipData
    popup->render = @tiko_CallTipRender
    popup->update = 0
    popup->destroy = @tiko_CallTipDestroy
    gui_AddWidget(popup)
    Return popup

End Function


Sub tiko_CallTipInvalidate()

    tiko_CallTipCacheValid = 0

End Sub


Sub tiko_CallTipClose()

    If tiko_CallTipPopup <> 0 Then tiko_CallTipPopup->visible = 0
    tiko_CallTipLastOpen = -1

End Sub


Private Sub tiko_CallTipSetLines(ByRef signature As Const String)

    Dim As TikoCallTipData Ptr callTipData
    Dim As String currentLine
    Dim As Integer sourcePosition = 1

    If tiko_CallTipPopup = 0 OrElse tiko_CallTipPopup->data = 0 Then Exit Sub
    callTipData = Cast(TikoCallTipData Ptr, tiko_CallTipPopup->data)
    callTipData->line_count = 0
    For lineIndex As Integer = 0 To TIKO_CALLTIP_MAX_LINES - 1
        callTipData->lines(lineIndex) = ""
    Next lineIndex

    While sourcePosition <= Len(signature) AndAlso _
          callTipData->line_count < TIKO_CALLTIP_MAX_LINES
        Dim As Integer charCode = Asc(Mid(signature, sourcePosition, 1))
        If charCode = 32 AndAlso currentLine = "" Then
            sourcePosition += 1
            Continue While
        End If
        currentLine &= Chr(charCode)
        sourcePosition += 1
        If backend_GetTextWidth(currentLine) <= TIKO_CALLTIP_MAX_WIDTH - 16 Then _
            Continue While

        Dim As Integer breakPosition = InStrRev(currentLine, " ")
        If breakPosition <= 1 Then breakPosition = Len(currentLine) - 1
        callTipData->lines(callTipData->line_count) = _
            RTrim(Left(currentLine, breakPosition))
        callTipData->line_count += 1
        currentLine = "  " & LTrim(Mid(currentLine, breakPosition + 1))
    Wend

    If currentLine <> "" AndAlso _
       callTipData->line_count < TIKO_CALLTIP_MAX_LINES Then
        callTipData->lines(callTipData->line_count) = currentLine
        callTipData->line_count += 1
    End If
    If callTipData->line_count = 0 Then
        callTipData->lines(0) = signature
        callTipData->line_count = 1
    End If

End Sub


Private Sub tiko_CallTipPosition(ByRef textData As TextBoxData)

    If tiko_Editor = 0 OrElse tiko_CallTipPopup = 0 OrElse _
       tiko_CallTipPopup->data = 0 Then Exit Sub

    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer cursorLine = tiko_LineNumberAt( _
        textData.text, textData.cursor_pos _
    ) - 1
    Dim As Integer lineStart = tiko_LineStartAt( _
        textData.text, textData.cursor_pos _
    )
    Dim As String linePrefix = Mid( _
        textData.text, lineStart + 1, textData.cursor_pos - lineStart _
    )
    Dim As TikoCallTipData Ptr callTipData = _
        Cast(TikoCallTipData Ptr, tiko_CallTipPopup->data)
    Dim As Integer popupWidth = TIKO_CALLTIP_MIN_WIDTH
    Dim As Integer popupHeight = callTipData->line_count * _
        TIKO_CALLTIP_LINE_HEIGHT + 12
    Dim As Integer popupX = tiko_Editor->ax + 5 + _
        textData.line_number_gutter_width + backend_GetTextWidth(linePrefix) - _
        textData.scroll_offset
    Dim As Integer cursorY = tiko_Editor->ay + 5 + _
        (cursorLine - textData.v_scroll) * 14
    Dim As Integer popupY = cursorY + 16

    For lineIndex As Integer = 0 To callTipData->line_count - 1
        Dim As Integer measuredWidth = _
            backend_GetTextWidth(callTipData->lines(lineIndex)) + 16
        If measuredWidth > popupWidth Then popupWidth = measuredWidth
    Next lineIndex
    If popupWidth > TIKO_CALLTIP_MAX_WIDTH Then _
        popupWidth = TIKO_CALLTIP_MAX_WIDTH
    backend_GetSize screenWidth, screenHeight
    If popupWidth > screenWidth Then popupWidth = screenWidth
    If popupX + popupWidth > screenWidth Then popupX = screenWidth - popupWidth
    If popupX < 0 Then popupX = 0
    If popupY + popupHeight > screenHeight Then popupY = cursorY - popupHeight
    If popupY < 0 Then popupY = 0

    tiko_CallTipPopup->x = popupX
    tiko_CallTipPopup->y = popupY
    tiko_CallTipPopup->w = popupWidth
    tiko_CallTipPopup->h = popupHeight

End Sub


' -------------------------------------------------------------------------
' Editor call tip update
' -------------------------------------------------------------------------

Sub tiko_UpdateCallTip()

    If tiko_CallTipPopup = 0 OrElse _
       tiko_CallTipPopup->data = 0 Then Exit Sub

    Dim As TextBoxData Ptr textData
    Dim As String shortName
    Dim As String receiverName
    Dim As String signature
    Dim As Integer openPosition
    Dim As Integer argumentIndex
    Dim As Integer isTrigger
    Dim As Integer typedCharacter

    If tiko_CodeTipsEnabled = 0 OrElse gui_IsModalOpen() <> 0 OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 OrElse _
       tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       gui_GetFocus() <> tiko_Editor Then
        tiko_CallTipClose
        Return
    End If

    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    If tiko_CallTipLastDocument <> tiko_ActiveDocument Then
        tiko_CallTipClose
        tiko_CallTipLastDocument = tiko_ActiveDocument
        tiko_CallTipLastChange = textData->change_serial
        tiko_CallTipLastCursor = textData->cursor_pos
        Return
    End If

    If textData->change_serial = tiko_CallTipLastChange AndAlso _
       textData->cursor_pos = tiko_CallTipLastCursor Then
        If tiko_CallTipPopup <> 0 AndAlso _
           tiko_CallTipPopup->visible <> 0 Then _
            tiko_CallTipPosition(*textData)
        Return
    End If

    ' Call-tip lookup only reads the editor during this synchronous update.
    ' Borrow its source after the unchanged-caret check rather than copy it.
    Dim ByRef sourceText As Const String = textData->text

    If textData->change_serial <> tiko_CallTipLastChange AndAlso _
       textData->cursor_pos > 0 AndAlso _
       textData->cursor_pos <= Len(sourceText) Then
        typedCharacter = Asc(Mid(sourceText, textData->cursor_pos, 1))
        If typedCharacter = 40 OrElse typedCharacter = 44 Then isTrigger = -1
        If typedCharacter = 41 Then tiko_CallTipClose
    End If

    If tiko_CallTipContext( _
        sourceText, textData->cursor_pos, openPosition, shortName, _
        receiverName, argumentIndex _
    ) = 0 Then
        tiko_CallTipClose
    Elseif typedCharacter = 41 Then
        tiko_CallTipClose
    Elseif isTrigger <> 0 Then
        signature = tiko_CallTipLookup( _
            sourceText, receiverName, shortName, argumentIndex, _
            textData->cursor_pos _
        )
        If signature = "" Then
            tiko_CallTipClose
        Else
            tiko_CallTipSetLines(signature)
            tiko_CallTipPosition(*textData)
            tiko_CallTipPopup->visible = -1
            tiko_CallTipLastOpen = openPosition
            gui_BringToFront(tiko_CallTipPopup)
        End If
    Elseif tiko_CallTipPopup = 0 OrElse _
           tiko_CallTipPopup->visible = 0 OrElse _
           tiko_CallTipLastOpen <> openPosition Then
        tiko_CallTipClose
    Else
        tiko_CallTipPosition(*textData)
    End If

    tiko_CallTipLastDocument = tiko_ActiveDocument
    tiko_CallTipLastChange = textData->change_serial
    tiko_CallTipLastCursor = textData->cursor_pos

End Sub

/' end of tiko_native_calltips.bi '/
