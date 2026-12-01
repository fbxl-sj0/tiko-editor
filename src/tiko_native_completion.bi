/'
    Project: Tiko Editor
    -------------------

    File: tiko_native_completion.bi

    Purpose:

        Provide source-based code completion for the native FreeBASIC editor.

    Responsibilities:

        - discover FreeBASIC and open-source TYPE names
        - resolve local, global, and parameter types for member completion
        - follow TYPE fields and aliases through member chains
        - resolve explicit return types from unambiguous function calls
        - rank overloads by accepted argument count and known argument types
        - infer result types for supported FreeBASIC casts and intrinsics
        - display bounded choices in an omaGUI listbox
        - route completion input back to the editor

    This file intentionally does NOT contain:

        - Windows API or WinFBX completion data
        - complete compiler semantic analysis or user-defined conversions
        - call tip parsing or debugger support
'/

Const TIKO_COMPLETION_TYPE As Integer = 1
Const TIKO_COMPLETION_MEMBER As Integer = 2
' The source scan cap prevents completion from monopolizing the UI on a large workspace.
Const TIKO_COMPLETION_MAX_SCAN_BYTES As Integer = 16777216
' A malformed inheritance cycle must not recurse indefinitely.
Const TIKO_COMPLETION_MAX_INHERITANCE As Integer = 8
' A malformed TYPE alias cycle must not recurse indefinitely.
Const TIKO_COMPLETION_MAX_TYPE_ALIAS_DEPTH As Integer = 8
Const TIKO_COMPLETION_MAX_WITH_DEPTH As Integer = 32
' Bound the delimiter stack when a source line contains an incomplete call.
Const TIKO_COMPLETION_MAX_CALL_NESTING As Integer = 64
' Bound member-expression work and stack storage for malformed source lines.
Const TIKO_COMPLETION_MAX_MEMBER_CHAIN As Integer = 32
Const TIKO_COMPLETION_MAX_EXPRESSION_BYTES As Integer = 4096
Const TIKO_COMPLETION_MAX_NAME_BYTES As Integer = 128
Const TIKO_COMPLETION_VISIBLE_ROWS As Integer = 9
Const TIKO_COMPLETION_ROW_HEIGHT As Integer = 16
Const TIKO_COMPLETION_SCROLLBAR_WIDTH As Integer = 15
' Keep popup anchoring aligned with textbox_Render's text inset and line height.
Const TIKO_COMPLETION_TEXT_PADDING_X As Integer = 5
Const TIKO_COMPLETION_TEXT_PADDING_Y As Integer = 5
Const TIKO_COMPLETION_EDITOR_LINE_HEIGHT As Integer = 14
' A fixed width range keeps short lists legible without covering most of the editor.
Const TIKO_COMPLETION_MIN_POPUP_WIDTH As Integer = 180
Const TIKO_COMPLETION_MAX_POPUP_WIDTH As Integer = 420
' The extra width allows for listbox text inset and its integrated scrollbar.
Const TIKO_COMPLETION_POPUP_WIDTH_PADDING As Integer = 28
Const TIKO_COMPLETION_POPUP_CARET_GAP As Integer = 2

Type TikoCompletionList
    As String items(0 To LISTBOX_MAX_ITEMS - 1)
    As Integer count
End Type

Dim Shared As Integer tiko_CompletionPrefixStart
Dim Shared As Integer tiko_CompletionPrefixEnd
Dim Shared As TikoCompletionList tiko_CompletionTypeCache
Dim Shared As Integer tiko_CompletionTypeCacheValid
Dim Shared As TikoCompletionList tiko_CompletionMemberCache
Dim Shared As Integer tiko_CompletionMemberCacheValid
Dim Shared As String tiko_CompletionMemberCacheType
Dim Shared As Integer tiko_CompletionReturnCacheValid
Dim Shared As String tiko_CompletionReturnCacheName
Dim Shared As String tiko_CompletionReturnCacheType
Dim Shared As Integer tiko_CompletionMethodReturnCacheValid
Dim Shared As String tiko_CompletionMethodReturnCacheKey
Dim Shared As String tiko_CompletionMethodReturnCacheType
Dim Shared As Integer tiko_CompletionFieldReturnCacheValid
Dim Shared As String tiko_CompletionFieldReturnCacheKey
Dim Shared As String tiko_CompletionFieldReturnCacheType
Dim Shared As Integer tiko_CompletionFieldReturnCacheFound
Dim Shared As Integer tiko_CompletionTypeAliasCacheValid
Dim Shared As Integer tiko_CompletionTypeAliasCacheAllowsIndirect
Dim Shared As String tiko_CompletionTypeAliasCacheName
Dim Shared As String tiko_CompletionTypeAliasCacheType

Declare Sub tiko_DefinitionGraphEnsure()
Declare Sub tiko_DefinitionGraphInvalidate()
Declare Function tiko_DefinitionGraphCount() As Integer
Declare Function tiko_DefinitionGraphReadSource( _
    ByVal fileIndex As Integer, ByRef sourceText As String _
) As Integer
Declare Function tiko_CompletionNavigationHandler( _
    ByVal w As Widget Ptr, ByVal keyCode As Integer _
) As Integer
Declare Function tiko_CompletionReceiverType( _
    ByRef sourceText As Const String, _
    ByRef receiver As Const String, _
    ByVal cursorPosition As Integer _
) As String
Declare Function tiko_CompletionResolveTypeAlias( _
    ByRef typeName As Const String, ByVal aliasDepth As Integer, _
    ByVal allowIndirectAliases As Integer _
) As String
Declare Function tiko_CompletionFunctionReturnType( _
    ByRef callExpression As Const String, _
    ByRef contextSource As Const String, _
    ByVal cursorPosition As Integer _
) As String
Declare Function tiko_CompletionUnwrapParentheses( _
    ByVal expressionText As String _
) As String
Declare Function tiko_CompletionExpressionStart( _
    ByRef expressionText As Const String _
) As Integer
Declare Function tiko_CompletionExpressionType( _
    ByRef sourceText As Const String, ByVal expressionText As String, _
    ByVal cursorPosition As Integer, ByVal allowIndirectAliases As Integer _
) As String
Declare Sub tiko_ProcessCompletionPointer()
Declare Sub tiko_UpdateAutocomplete()
Declare Sub tiko_CompletionClose()

' -------------------------------------------------------------------------
' Source parsing and candidate caches
' -------------------------------------------------------------------------

Private Function tiko_CompletionIsIdentifierCharacter( _
    ByVal characterCode As Integer _
) As Integer

    ' FreeBASIC identifiers use these ASCII letter, digit, and underscore ranges.
    If (characterCode >= 65 AndAlso characterCode <= 90) OrElse _
       (characterCode >= 97 AndAlso characterCode <= 122) OrElse _
       (characterCode >= 48 AndAlso characterCode <= 57) OrElse _
       characterCode = 95 Then Return -1
    Return 0

End Function


Private Function tiko_CompletionReadIdentifier( _
    ByRef sourceText As Const String, ByVal startPosition As Integer _
) As String

    Dim As Integer endPosition

    If startPosition < 1 OrElse startPosition > Len(sourceText) Then Return ""
    If tiko_CompletionIsIdentifierCharacter( _
        Asc(Mid(sourceText, startPosition, 1)) _
    ) = 0 Then Return ""

    endPosition = startPosition
    While endPosition <= Len(sourceText)
        If tiko_CompletionIsIdentifierCharacter( _
            Asc(Mid(sourceText, endPosition, 1)) _
        ) = 0 Then Exit While
        endPosition += 1
    Wend

    Return Mid(sourceText, startPosition, endPosition - startPosition)

End Function


Private Sub tiko_CompletionSkipWhitespace( _
    ByRef sourceText As Const String, ByRef position As Integer _
)

    While position <= Len(sourceText)
        Dim As Integer characterCode = Asc(Mid(sourceText, position, 1))
        If characterCode <> 32 AndAlso characterCode <> 9 Then Exit While
        position += 1
    Wend

End Sub


Private Function tiko_CompletionLastWord( _
    ByRef sourceText As Const String _
) As String

    Dim As Integer startPosition = Len(sourceText)
    While startPosition > 0
        If Asc(Mid(sourceText, startPosition, 1)) <> 32 AndAlso _
           Asc(Mid(sourceText, startPosition, 1)) <> 9 Then Exit While
        startPosition -= 1
    Wend
    If startPosition = 0 Then Return ""

    Dim As Integer endPosition = startPosition
    While startPosition > 0
        If tiko_CompletionIsIdentifierCharacter( _
            Asc(Mid(sourceText, startPosition, 1)) _
        ) = 0 Then Exit While
        startPosition -= 1
    Wend

    Return UCase(Mid(sourceText, startPosition + 1, endPosition - startPosition))

End Function


Private Function tiko_CompletionCursorIsInString( _
    ByRef sourceText As Const String, ByVal position As Integer _
) As Integer

    Dim As Integer lexicalState
    Dim As Integer scanPosition
    Dim As Integer sourceLength = Len(sourceText)

    If position < 0 Then Return 0
    If position > sourceLength Then position = sourceLength

    Static As TikoLexicalScanCache lexicalCache
    Static As String cachedSource
    tiko_LexicalCacheRestore lexicalCache, cachedSource, sourceText, position, scanPosition, lexicalState

    While scanPosition < position
        Dim As Integer characterCode = sourceText[scanPosition]
        Dim As Integer nextCode
        If scanPosition + 1 < sourceLength Then _
            nextCode = sourceText[scanPosition + 1]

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
            Elseif (characterCode = Asc("R") OrElse characterCode = Asc("r")) AndAlso _
                   tiko_IsRemCommentWord(sourceText, scanPosition) <> 0 Then
                Dim As Integer previousCode, afterCode
                If scanPosition > 0 Then _
                    previousCode = sourceText[scanPosition - 1]
                If scanPosition + 3 < sourceLength Then _
                    afterCode = sourceText[scanPosition + 3]
                If (previousCode = 0 OrElse previousCode = 32 OrElse _
                    previousCode = 9 OrElse _
                    previousCode = 58) AndAlso _
                   (afterCode = 0 OrElse afterCode = 32 OrElse _
                    afterCode = 9 OrElse afterCode = 10) Then _
                    lexicalState = 2
            End If
        End Select

        scanPosition += 1
        If characterCode = 10 OrElse characterCode = 13 Then _
            tiko_LexicalCacheStore lexicalCache, cachedSource, scanPosition, lexicalState
    Wend

    Return IIf(lexicalState = 3, -1, 0)

End Function


Private Function tiko_CompletionTypeName( _
    ByRef sourceLine As Const String _
) As String

    Dim As Integer tokenPosition = 1
    tiko_CompletionSkipWhitespace(sourceLine, tokenPosition)
    Dim As String firstToken = tiko_CompletionReadIdentifier( _
        sourceLine, tokenPosition _
    )
    If firstToken = "" Then Return ""

    tokenPosition += Len(firstToken)
    If UCase(firstToken) = "PRIVATE" OrElse UCase(firstToken) = "PUBLIC" Then
        tiko_CompletionSkipWhitespace(sourceLine, tokenPosition)
        firstToken = tiko_CompletionReadIdentifier(sourceLine, tokenPosition)
        tokenPosition += Len(firstToken)
    End If
    If UCase(firstToken) <> "TYPE" Then Return ""

    tiko_CompletionSkipWhitespace(sourceLine, tokenPosition)
    Return tiko_CompletionReadIdentifier(sourceLine, tokenPosition)

End Function


Private Function tiko_CompletionExtendsName( _
    ByRef sourceLine As Const String _
) As String

    Dim As Integer tokenPosition = 1

    While tokenPosition <= Len(sourceLine)
        Dim As String tokenText = tiko_CompletionReadIdentifier( _
            sourceLine, tokenPosition _
        )
        If tokenText = "" Then
            tokenPosition += 1
        Elseif UCase(tokenText) = "EXTENDS" Then
            tokenPosition += Len(tokenText)
            tiko_CompletionSkipWhitespace(sourceLine, tokenPosition)
            Return tiko_CompletionReadIdentifier(sourceLine, tokenPosition)
        Else
            tokenPosition += Len(tokenText)
        End If
    Wend

    Return ""

End Function


' -------------------------------------------------------------------------
' Candidate ordering and source indexes
' -------------------------------------------------------------------------

Private Sub tiko_CompletionAddCandidate( _
    ByRef candidates As TikoCompletionList, _
    ByRef candidateName As Const String, _
    ByRef prefix As Const String _
)

    Dim As String foldedCandidate = LCase(candidateName)
    Dim As String foldedPrefix = LCase(prefix)
    Dim As Integer insertPosition

    If candidateName = "" OrElse _
       Len(candidateName) > TIKO_COMPLETION_MAX_NAME_BYTES Then Exit Sub
    If Left(foldedCandidate, Len(foldedPrefix)) <> foldedPrefix Then Exit Sub

    For itemIndex As Integer = 0 To candidates.count - 1
        If LCase(candidates.items(itemIndex)) = foldedCandidate Then Exit Sub
        If foldedCandidate < LCase(candidates.items(itemIndex)) Then
            insertPosition = itemIndex
            Exit For
        End If
        insertPosition = itemIndex + 1
    Next itemIndex

    If candidates.count >= LISTBOX_MAX_ITEMS Then Exit Sub
    For itemIndex As Integer = candidates.count To insertPosition + 1 Step -1
        candidates.items(itemIndex) = candidates.items(itemIndex - 1)
    Next itemIndex
    candidates.items(insertPosition) = candidateName
    candidates.count += 1

End Sub


Private Sub tiko_CompletionCollectTypes( _
    ByRef candidates As TikoCompletionList, _
    ByRef prefix As Const String, _
    ByVal includeBuiltins As Integer _
)

    ' TRUE and FALSE are values, while ANY is valid in generic pointer declarations.
    Dim As String builtinTypes(0 To 16) = _
        {"any", "boolean", "byte", "ubyte", "short", "ushort", "integer", _
         "uinteger", "long", "ulong", "longint", "ulongint", _
         "single", "double", "string", "wstring", "zstring"}
    Dim As Integer scannedBytes

    If includeBuiltins <> 0 Then
        For itemIndex As Integer = LBound(builtinTypes) To UBound(builtinTypes)
            tiko_CompletionAddCandidate( _
                candidates, builtinTypes(itemIndex), prefix _
            )
        Next itemIndex
    End If

    If tiko_CompletionTypeCacheValid = 0 Then
        tiko_CompletionTypeCache.count = 0
        tiko_DefinitionGraphEnsure
        For fileIndex As Integer = 0 To _
            tiko_DefinitionGraphCount() - 1
        Dim As String sourceText
        If tiko_DefinitionGraphReadSource(fileIndex, sourceText) = 0 Then _
            Continue For
        If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then Exit For
        scannedBytes += Len(sourceText)

        Dim As Integer inBlockComment
        Dim As Integer lineStart
        While lineStart <= Len(sourceText)
            Dim As Integer lineEnd, lineAfter
            tiko_GetLineRange(sourceText, lineStart, lineEnd, lineAfter)
            Dim As String lineText = Mid( _
                sourceText, lineStart + 1, lineEnd - lineStart _
            )
            lineText = tiko_AutoCompleteVisibleLine(lineText, inBlockComment)
            Dim As String typeName = tiko_CompletionTypeName(lineText)
            If typeName <> "" Then
                tiko_CompletionAddCandidate( _
                    tiko_CompletionTypeCache, typeName, "" _
                )
            End If
            If lineAfter <= lineStart Then Exit While
            lineStart = lineAfter
        Wend
        Next fileIndex
        tiko_CompletionTypeCacheValid = -1
    End If

    For itemIndex As Integer = 0 To tiko_CompletionTypeCache.count - 1
        tiko_CompletionAddCandidate( _
            candidates, tiko_CompletionTypeCache.items(itemIndex), prefix _
        )
    Next itemIndex

End Sub


Private Function tiko_CompletionAsPosition( _
    ByRef sourceLine As Const String _
) As Integer

    For scanPosition As Integer = 2 To Len(sourceLine) - 2
        If UCase(Mid(sourceLine, scanPosition, 2)) = "AS" Then
            Dim As Integer beforeCode = Asc(Mid(sourceLine, scanPosition - 1, 1))
            Dim As Integer afterCode = Asc(Mid(sourceLine, scanPosition + 2, 1))
            If (beforeCode = 32 OrElse beforeCode = 9) AndAlso _
               (afterCode = 32 OrElse afterCode = 9) Then Return scanPosition
        End If
    Next scanPosition

    Return 0

End Function


Private Function tiko_CompletionTypeAliasTarget( _
    ByRef typeLine As Const String _
) As String

    Dim As Integer asPosition = tiko_CompletionAsPosition(typeLine)
    Dim As Integer tokenPosition
    Dim As String tokenText

    If tiko_CompletionTypeName(typeLine) = "" OrElse asPosition = 0 Then _
        Return ""

    tokenPosition = asPosition + 2
    While tokenPosition <= Len(typeLine)
        tiko_CompletionSkipWhitespace(typeLine, tokenPosition)
        tokenText = tiko_CompletionReadIdentifier(typeLine, tokenPosition)
        If tokenText = "" Then
            tokenPosition += 1
            Continue While
        End If

        Select Case UCase(tokenText)
        Case "CONST", "BYREF", "BYVAL", "PTR", "POINTER"
            tokenPosition += Len(tokenText)
        Case Else
            Return tokenText
        End Select
    Wend

    Return ""

End Function


Private Function tiko_CompletionTypeAliasHasIndirectTarget( _
    ByRef typeLine As Const String _
) As Integer

    Dim As Integer asPosition = tiko_CompletionAsPosition(typeLine)
    Dim As String normalizedTypeClause

    If tiko_CompletionTypeName(typeLine) = "" OrElse asPosition = 0 Then _
        Return 0

    normalizedTypeClause = " " & UCase(Mid(typeLine, asPosition + 2)) & " "
    For characterPosition As Integer = 0 To Len(normalizedTypeClause) - 1
        If normalizedTypeClause[characterPosition] = 9 Then _
            normalizedTypeClause[characterPosition] = 32
    Next characterPosition

    If InStr(normalizedTypeClause, " PTR ") <> 0 OrElse _
       InStr(normalizedTypeClause, " POINTER ") <> 0 OrElse _
       InStr(normalizedTypeClause, "(") <> 0 OrElse _
       InStr(normalizedTypeClause, ")") <> 0 Then Return -1

    Return 0

End Function


Private Sub tiko_CompletionAddFieldNames( _
    ByRef candidates As TikoCompletionList, _
    ByRef declarationText As Const String, _
    ByRef prefix As Const String _
)

    Dim As String lineText = LTrim(declarationText)
    Dim As Integer asPosition = tiko_CompletionAsPosition(lineText)
    If asPosition = 0 Then Exit Sub
    lineText = LTrim(Left(lineText, asPosition - 1))

    For prefixIndex As Integer = 0 To 3
        Dim As String upperText = UCase(lineText)
        If Left(upperText, 8) = "PRIVATE " Then
            lineText = LTrim(Mid(lineText, 9))
        Elseif Left(upperText, 7) = "PUBLIC " Then
            lineText = LTrim(Mid(lineText, 8))
        Elseif Left(upperText, 4) = "DIM " Then
            lineText = LTrim(Mid(lineText, 5))
        Elseif Left(upperText, 7) = "STATIC " Then
            lineText = LTrim(Mid(lineText, 8))
        Elseif Left(upperText, 6) = "CONST " Then
            lineText = LTrim(Mid(lineText, 7))
        Else
            Exit For
        End If
    Next prefixIndex

    Dim As Integer segmentStart = 1
    While segmentStart <= Len(lineText)
        Dim As Integer commaPosition = InStr(segmentStart, lineText, ",")
        Dim As Integer segmentEnd = Len(lineText) + 1
        If commaPosition > 0 Then segmentEnd = commaPosition
        Dim As String fieldName = tiko_CompletionReadIdentifier( _
            LTrim(Mid(lineText, segmentStart, segmentEnd - segmentStart)), 1 _
        )
        If fieldName <> "" Then
            tiko_CompletionAddCandidate( _
                candidates, fieldName, prefix _
            )
        End If
        If commaPosition = 0 Then Exit While
        segmentStart = commaPosition + 1
    Wend

End Sub


Private Sub tiko_CompletionCollectMembers( _
    ByRef typeName As Const String, _
    ByRef prefix As Const String, _
    ByRef candidates As TikoCompletionList, _
    ByVal inheritanceDepth As Integer, _
    ByRef scannedBytes As Integer, _
    ByRef visitedTypes As String _
)

    Dim As String foldedType = LCase(typeName)
    Dim As String baseType
    Dim As Integer foundType

    If typeName = "" OrElse _
       inheritanceDepth >= TIKO_COMPLETION_MAX_INHERITANCE OrElse _
       scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then Exit Sub
    If InStr("," & LCase(visitedTypes) & ",", "," & foldedType & ",") > 0 Then _
        Exit Sub
    visitedTypes &= typeName & ","

    tiko_DefinitionGraphEnsure
    For fileIndex As Integer = 0 To tiko_DefinitionGraphCount() - 1
        Dim As String sourceText
        If tiko_DefinitionGraphReadSource(fileIndex, sourceText) = 0 Then _
            Continue For
        If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then Exit For

        Dim As Integer inBlockComment
        Dim As Integer inTargetType
        Dim As Integer lineStart
        While lineStart <= Len(sourceText)
            Dim As Integer lineEnd, lineAfter
            tiko_GetLineRange(sourceText, lineStart, lineEnd, lineAfter)
            Dim As String lineText = Mid( _
                sourceText, lineStart + 1, lineEnd - lineStart _
            )
            lineText = tiko_AutoCompleteVisibleLine(lineText, inBlockComment)
            scannedBytes += lineAfter - lineStart
            Dim As String normalizedLine = tiko_NormalizeAutoCompleteLine(lineText)
            Dim As String declaredType = tiko_CompletionTypeName(lineText)

            If Left(normalizedLine, 8) = "END TYPE" Then
                If inTargetType <> 0 Then
                    foundType = -1
                    Exit While
                End If
                inTargetType = 0
            Elseif declaredType <> "" Then
                If tiko_CompletionTypeAliasTarget(lineText) <> "" Then
                    inTargetType = 0
                Else
                    inTargetType = IIf( _
                        LCase(declaredType) = foldedType, -1, 0 _
                    )
                    If inTargetType <> 0 Then _
                        baseType = tiko_CompletionExtendsName(lineText)
                End If
            Elseif inTargetType <> 0 Then
                Dim As String methodName = tiko_GetFunctionName(lineText)
                If methodName <> "" Then
                    tiko_CompletionAddCandidate( _
                        candidates, methodName, prefix _
                    )
                Else
                    tiko_CompletionAddFieldNames( _
                        candidates, lineText, prefix _
                    )
                End If
            End If

            If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES OrElse _
               lineAfter <= lineStart Then Exit While
            lineStart = lineAfter
        Wend
        If foundType <> 0 Then Exit For
        If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then Exit For
    Next fileIndex

    If baseType <> "" Then
        tiko_CompletionCollectMembers( _
            baseType, prefix, candidates, _
            inheritanceDepth + 1, scannedBytes, visitedTypes _
        )
    End If

End Sub


Private Sub tiko_CompletionInvalidateCaches()

    tiko_CompletionTypeCacheValid = 0
    tiko_CompletionMemberCacheValid = 0
    tiko_CompletionMemberCacheType = ""
    tiko_CompletionReturnCacheValid = 0
    tiko_CompletionReturnCacheName = ""
    tiko_CompletionReturnCacheType = ""
    tiko_CompletionMethodReturnCacheValid = 0
    tiko_CompletionMethodReturnCacheKey = ""
    tiko_CompletionMethodReturnCacheType = ""
    tiko_CompletionFieldReturnCacheValid = 0
    tiko_CompletionFieldReturnCacheKey = ""
    tiko_CompletionFieldReturnCacheType = ""
    tiko_CompletionFieldReturnCacheFound = 0
    tiko_CompletionTypeAliasCacheValid = 0
    tiko_CompletionTypeAliasCacheName = ""
    tiko_CompletionTypeAliasCacheType = ""
    tiko_DefinitionGraphInvalidate

End Sub


Private Sub tiko_CompletionBuildMemberCache( _
    ByRef receiverType As Const String _
)

    Dim As Integer scannedBytes
    Dim As String visitedTypes
    Dim As String allNamesPrefix

    tiko_CompletionMemberCache.count = 0
    tiko_CompletionCollectMembers( _
        receiverType, allNamesPrefix, tiko_CompletionMemberCache, _
        0, scannedBytes, visitedTypes _
    )
    tiko_CompletionMemberCacheType = LCase(receiverType)
    tiko_CompletionMemberCacheValid = -1

End Sub


Private Function tiko_CompletionDeclaredTypeAfterAs( _
    ByRef typeClause As Const String, ByRef nameTail As String _
) As String

    Dim As Integer tokenPosition = 1
    Dim As String tokenText
    Dim As String declaredType

    nameTail = ""
    While tokenPosition <= Len(typeClause)
        tiko_CompletionSkipWhitespace(typeClause, tokenPosition)
        tokenText = tiko_CompletionReadIdentifier(typeClause, tokenPosition)
        If tokenText = "" Then
            tokenPosition += 1
            Continue While
        End If

        Select Case UCase(tokenText)
        Case "CONST", "BYREF", "BYVAL"
            tokenPosition += Len(tokenText)
        Case Else
            declaredType = tokenText
            tokenPosition += Len(tokenText)
            tiko_CompletionSkipWhitespace(typeClause, tokenPosition)
            While tokenPosition <= Len(typeClause)
                tokenText = tiko_CompletionReadIdentifier( _
                    typeClause, tokenPosition _
                )
                If UCase(tokenText) <> "PTR" AndAlso _
                   UCase(tokenText) <> "POINTER" Then Exit While
                tokenPosition += Len(tokenText)
                tiko_CompletionSkipWhitespace(typeClause, tokenPosition)
            Wend
            nameTail = Mid(typeClause, tokenPosition)
            Return declaredType
        End Select
    Wend

    Return ""

End Function


Private Function tiko_CompletionDeclarationHasName( _
    ByRef nameList As Const String, ByRef receiver As Const String _
) As Integer

    Dim As Integer segmentStart = 1
    Dim As Integer parenDepth
    Dim As Integer characterCode

    While segmentStart <= Len(nameList)
        Dim As Integer segmentEnd = Len(nameList) + 1
        parenDepth = 0
        For scanPosition As Integer = segmentStart To Len(nameList)
            characterCode = Asc(Mid(nameList, scanPosition, 1))
            If characterCode = 40 Then
                parenDepth += 1
            Elseif characterCode = 41 AndAlso parenDepth > 0 Then
                parenDepth -= 1
            Elseif characterCode = 44 AndAlso parenDepth = 0 Then
                segmentEnd = scanPosition
                Exit For
            End If
        Next scanPosition

        Dim As String segmentText = Trim(Mid( _
            nameList, segmentStart, segmentEnd - segmentStart _
        ))
        Dim As Integer tokenPosition = 1
        Dim As String tokenText
        While tokenPosition <= Len(segmentText)
            tiko_CompletionSkipWhitespace(segmentText, tokenPosition)
            tokenText = tiko_CompletionReadIdentifier( _
                segmentText, tokenPosition _
            )
            If tokenText = "" Then Exit While
            Select Case UCase(tokenText)
            Case "PTR", "POINTER", "BYREF", "BYVAL", "CONST", "SHARED"
                tokenPosition += Len(tokenText)
            Case Else
                If UCase(tokenText) = UCase(receiver) Then Return -1
                Exit While
            End Select
        Wend

        If segmentEnd > Len(nameList) Then Exit While
        segmentStart = segmentEnd + 1
    Wend

    Return 0

End Function


Private Function tiko_CompletionDeclaredVariableType( _
    ByRef declarationLine As Const String, _
    ByRef receiver As Const String, _
    ByRef declarationFound As Integer, _
    ByRef isShared As Integer _
) As String

    Dim As Integer tokenPosition = 1
    Dim As Integer asPosition
    Dim As Integer segmentStart
    Dim As Integer segmentEnd
    Dim As Integer parenDepth
    Dim As String tokenText
    Dim As String declarationText = Trim(declarationLine)
    Dim As String currentType
    Dim As Integer receiverPending

    ' FreeBASIC permits an AS clause before the variable list or after a
    ' declarator. Keep this lookup limited to names in the declaration itself.
    declarationFound = 0
    isShared = 0
    If declarationText = "" Then Return ""

    tokenText = UCase(tiko_CompletionReadIdentifier( _
        declarationText, tokenPosition _
    ))
    While tokenText = "PRIVATE" OrElse tokenText = "PUBLIC"
        tokenPosition += Len(tokenText)
        tiko_CompletionSkipWhitespace(declarationText, tokenPosition)
        tokenText = UCase(tiko_CompletionReadIdentifier( _
            declarationText, tokenPosition _
        ))
    Wend

    Select Case tokenText
    Case "DIM", "STATIC", "REDIM", "COMMON"
        tokenPosition += Len(tokenText)
    Case Else
        Return ""
    End Select
    tiko_CompletionSkipWhitespace(declarationText, tokenPosition)

    tokenText = UCase(tiko_CompletionReadIdentifier( _
        declarationText, tokenPosition _
    ))
    If tokenText = "SHARED" Then
        isShared = -1
        tokenPosition += Len(tokenText)
        tiko_CompletionSkipWhitespace(declarationText, tokenPosition)
    End If
    declarationText = Mid(declarationText, tokenPosition)
    If declarationText = "" Then Return ""

    ' Ignore initializers so commas or names inside an expression cannot become
    ' declaration candidates.
    asPosition = InStr(declarationText, "=")
    If asPosition > 0 Then declarationText = Left(declarationText, asPosition - 1)
    declarationText = Trim(declarationText)
    If declarationText = "" Then Return ""

    If Left(UCase(declarationText), 3) = "AS " OrElse _
       Left(UCase(declarationText), 3) = "AS" & Chr(9) Then
        Dim As String commonType
        Dim As String nameTail
        commonType = tiko_CompletionDeclaredTypeAfterAs( _
            Mid(declarationText, 3), nameTail _
        )
        If tiko_CompletionDeclarationHasName(nameTail, receiver) <> 0 Then
            declarationFound = -1
            Return commonType
        End If
        Return ""
    End If

    segmentStart = 1
    While segmentStart <= Len(declarationText)
        segmentEnd = Len(declarationText) + 1
        parenDepth = 0
        For scanPosition As Integer = segmentStart To Len(declarationText)
            Dim As Integer characterCode = Asc(Mid( _
                declarationText, scanPosition, 1 _
            ))
            If characterCode = 40 Then
                parenDepth += 1
            Elseif characterCode = 41 AndAlso parenDepth > 0 Then
                parenDepth -= 1
            Elseif characterCode = 44 AndAlso parenDepth = 0 Then
                segmentEnd = scanPosition
                Exit For
            End If
        Next scanPosition

        Dim As String segmentText = Trim(Mid( _
            declarationText, segmentStart, segmentEnd - segmentStart _
        ))
        Dim As String segmentType
        Dim As String typeNameTail
        Dim As String variableNames = segmentText
        asPosition = tiko_CompletionAsPosition(segmentText)
        If asPosition > 0 Then
            variableNames = Trim(Left(segmentText, asPosition - 1))
            segmentType = tiko_CompletionDeclaredTypeAfterAs( _
                Mid(segmentText, asPosition + 2), typeNameTail _
            )
        End If

        If tiko_CompletionDeclarationHasName( _
            variableNames, receiver _
        ) <> 0 Then
            If segmentType <> "" Then
                declarationFound = -1
                Return segmentType
            End If
            If currentType <> "" Then
                declarationFound = -1
                Return currentType
            End If
            receiverPending = -1
        End If

        If segmentType <> "" Then
            If receiverPending <> 0 Then
                declarationFound = -1
                Return segmentType
            End If
            currentType = segmentType
        End If

        If segmentEnd > Len(declarationText) Then Exit While
        segmentStart = segmentEnd + 1
    Wend

    If receiverPending <> 0 Then declarationFound = -1
    Return currentType

End Function


Private Function tiko_CompletionParameterType( _
    ByRef procedureHeader As Const String, _
    ByRef receiver As Const String, _
    ByRef declarationFound As Integer _
) As String

    Dim As Integer commentState
    Dim As Integer openPosition
    Dim As Integer closePosition
    Dim As Integer parenDepth
    Dim As Integer segmentStart
    Dim As Integer segmentEnd
    Dim As String codeText = tiko_ProcedureCodeLine( _
        procedureHeader, commentState _
    )
    Dim As String procedureName = tiko_GetFunctionName(codeText)

    ' Parameters share the procedure scope with DIM variables. Methods also
    ' receive the synthetic THIS variable used by Tiko's legacy parser.
    declarationFound = 0
    If UCase(receiver) = "THIS" Then
        Dim As Integer dotPosition = InStr(procedureName, ".")
        If dotPosition > 1 Then
            declarationFound = -1
            Return Left(procedureName, dotPosition - 1)
        End If
    End If

    openPosition = InStr(codeText, "(")
    If openPosition = 0 Then Return ""
    parenDepth = 1
    For scanPosition As Integer = openPosition + 1 To Len(codeText)
        Select Case Mid(codeText, scanPosition, 1)
        Case "("
            parenDepth += 1
        Case ")"
            parenDepth -= 1
            If parenDepth = 0 Then
                closePosition = scanPosition
                Exit For
            End If
        End Select
    Next scanPosition
    If closePosition <= openPosition Then Return ""

    segmentStart = openPosition + 1
    While segmentStart < closePosition
        segmentEnd = closePosition
        parenDepth = 0
        For scanPosition As Integer = segmentStart To closePosition - 1
            Select Case Mid(codeText, scanPosition, 1)
            Case "("
                parenDepth += 1
            Case ")"
                If parenDepth > 0 Then parenDepth -= 1
            Case ","
                If parenDepth = 0 Then
                    segmentEnd = scanPosition
                    Exit For
                End If
            End Select
        Next scanPosition

        Dim As String parameterText = Trim(Mid( _
            codeText, segmentStart, segmentEnd - segmentStart _
        ))
        Dim As Integer asPosition = tiko_CompletionAsPosition(parameterText)
        If asPosition > 0 Then
            Dim As String parameterName = Trim( _
                Left(parameterText, asPosition - 1) _
            )
            If tiko_CompletionDeclarationHasName( _
                parameterName, receiver _
            ) <> 0 Then
                Dim As String ignoredNameTail
                declarationFound = -1
                Return tiko_CompletionDeclaredTypeAfterAs( _
                    Mid(parameterText, asPosition + 2), ignoredNameTail _
                )
            End If
        End If

        If segmentEnd >= closePosition Then Exit While
        segmentStart = segmentEnd + 1
    Wend

    Return ""

End Function


Private Function tiko_CompletionGlobalReceiverType( _
    ByRef sourceText As Const String, _
    ByRef receiver As Const String, _
    ByRef declarationFound As Integer, _
    ByRef scannedBytes As Integer _
) As String

    Dim As Integer availableBytes = _
        TIKO_COMPLETION_MAX_SCAN_BYTES - scannedBytes
    Dim As Integer inBlockComment
    Dim As Integer inType
    Dim As String procedureKind
    Dim As String sourceToScan = sourceText

    ' The legacy database treats module declarations and DIM SHARED locals as
    ' global. TYPE fields and ordinary procedure locals are not global names.
    declarationFound = 0
    If availableBytes <= 0 Then Return ""
    If Len(sourceToScan) > availableBytes Then
        sourceToScan = Left(sourceToScan, availableBytes)
        While Len(sourceToScan) > 0
            If sourceToScan[Len(sourceToScan) - 1] = 10 Then Exit While
            sourceToScan = Left(sourceToScan, Len(sourceToScan) - 1)
        Wend
    End If

    Dim As Integer lineStart
    While lineStart <= Len(sourceToScan)
        Dim As Integer lineEnd, lineAfter
        tiko_GetLineRange(sourceToScan, lineStart, lineEnd, lineAfter)
        Dim As String lineText = Mid( _
            sourceToScan, lineStart + 1, lineEnd - lineStart _
        )
        Dim As String codeText = tiko_ProcedureCodeLine( _
            lineText, inBlockComment _
        )
        Dim As String normalizedLine = tiko_NormalizeAutoCompleteLine(codeText)
        scannedBytes += lineAfter - lineStart

        If procedureKind <> "" Then
            Dim As Integer declarationPresent
            Dim As Integer declarationIsShared
            Dim As String declaredType = tiko_CompletionDeclaredVariableType( _
                codeText, receiver, declarationPresent, declarationIsShared _
            )
            If declarationPresent <> 0 AndAlso declarationIsShared <> 0 Then
                declarationFound = -1
                Return declaredType
            End If

            Dim As Integer endPosition = 1
            Dim As String firstToken = UCase(tiko_CompletionReadIdentifier( _
                codeText, endPosition _
            ))
            endPosition += Len(firstToken)
            tiko_CompletionSkipWhitespace(codeText, endPosition)
            Dim As String secondToken = UCase(tiko_CompletionReadIdentifier( _
                codeText, endPosition _
            ))
            If firstToken = "END" AndAlso _
               secondToken = UCase(procedureKind) Then procedureKind = ""
        Elseif inType <> 0 Then
            If Left(normalizedLine, 8) = "END TYPE" AndAlso _
               (Len(normalizedLine) = 8 OrElse _
                Asc(Mid(normalizedLine, 9, 1)) = 32) Then
                inType = 0
            Else
                procedureKind = tiko_ProcedureKindFromCode(codeText)
            End If
        Else
            If Left(normalizedLine, 8) = "END TYPE" AndAlso _
               (Len(normalizedLine) = 8 OrElse _
                Asc(Mid(normalizedLine, 9, 1)) = 32) Then
                inType = 0
            Else
                Dim As String declaredTypeName = _
                    tiko_CompletionTypeName(codeText)
                If declaredTypeName <> "" AndAlso _
                   InStr(normalizedLine, " AS ") = 0 Then
                    inType = -1
                Else
                    procedureKind = tiko_ProcedureKindFromCode(codeText)
                    If procedureKind = "" Then
                        Dim As Integer declarationPresent
                        Dim As Integer declarationIsShared
                        Dim As String declaredVariableType = _
                            tiko_CompletionDeclaredVariableType( _
                                codeText, receiver, declarationPresent, _
                                declarationIsShared _
                            )
                        If declarationPresent <> 0 Then
                            declarationFound = -1
                            Return declaredVariableType
                        End If
                    End If
                End If
            End If
        End If

        If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES OrElse _
           lineAfter <= lineStart Then Exit While
        lineStart = lineAfter
    Wend

    Return ""

End Function


Private Function tiko_CompletionCallName( _
    ByRef expressionText As Const String _
) As String

    Dim As Integer openingPosition = InStr(expressionText, "(")
    Dim As Integer closingPosition = InStrRev(expressionText, ")")
    Dim As String functionName

    If openingPosition <= 1 OrElse _
       closingPosition <> Len(Trim(expressionText)) OrElse _
       closingPosition <= openingPosition Then Return ""

    functionName = Trim(Left(expressionText, openingPosition - 1))
    If Len(functionName) > TIKO_COMPLETION_MAX_NAME_BYTES Then Return ""
    If tiko_CompletionReadIdentifier(functionName, 1) <> functionName Then _
        Return ""

    Dim As Integer firstCode = Asc(Left(functionName, 1))
    If (firstCode < 65 OrElse firstCode > 90) AndAlso _
       (firstCode < 97 OrElse firstCode > 122) AndAlso _
       firstCode <> 95 Then Return ""

    Return functionName

End Function


Private Function tiko_CompletionCallArgumentCount( _
    ByRef callExpression As Const String, _
    ByRef argumentCount As Integer _
) As Integer

    Dim As Integer openingPosition
    Dim As Integer closingPosition
    Dim As Integer nestingDepth
    Dim As Integer inString
    Dim As Integer argumentHasText
    Dim As String expressionText = Trim(callExpression)

    argumentCount = 0
    If Len(expressionText) > TIKO_COMPLETION_MAX_EXPRESSION_BYTES Then _
        Return 0
    If tiko_CompletionCallName(expressionText) = "" Then Return 0
    openingPosition = InStr(expressionText, "(")
    closingPosition = InStrRev(expressionText, ")")
    If closingPosition <= openingPosition Then Return 0

    If Trim(Mid( _
        expressionText, openingPosition + 1, _
        closingPosition - openingPosition - 1 _
    )) = "" Then Return -1

    For scanPosition As Integer = openingPosition + 1 To closingPosition - 1
        Dim As Integer characterCode = Asc(Mid( _
            expressionText, scanPosition, 1 _
        ))
        Dim As Integer nextCode
        If scanPosition < closingPosition Then _
            nextCode = Asc(Mid(expressionText, scanPosition + 1, 1))

        If inString <> 0 Then
            If characterCode = 34 Then
                If nextCode = 34 Then
                    scanPosition += 1
                Else
                    inString = 0
                End If
            End If
        Elseif characterCode = 34 Then
            inString = -1
            argumentHasText = -1
        Elseif characterCode = 40 Then
            nestingDepth += 1
            If nestingDepth > TIKO_COMPLETION_MAX_CALL_NESTING Then Return 0
            argumentHasText = -1
        Elseif characterCode = 41 Then
            If nestingDepth <= 0 Then Return 0
            nestingDepth -= 1
        Elseif characterCode = 44 AndAlso nestingDepth = 0 Then
            If argumentHasText = 0 Then Return 0
            argumentCount += 1
            If argumentCount >= TIKO_COMPLETION_MAX_CALL_NESTING Then Return 0
            argumentHasText = 0
        Elseif characterCode <> 32 AndAlso characterCode <> 9 Then
            argumentHasText = -1
        End If
    Next scanPosition

    If inString <> 0 OrElse nestingDepth <> 0 OrElse _
       argumentHasText = 0 Then Return 0
    argumentCount += 1
    Return -1

End Function


Private Function tiko_CompletionCallArgumentAt( _
    ByRef callExpression As Const String, ByVal wantedIndex As Integer, _
    ByRef argumentText As String _
) As Integer

    Dim As Integer openingPosition
    Dim As Integer closingPosition
    Dim As Integer argumentIndex
    Dim As Integer segmentStart
    Dim As Integer nestingDepth
    Dim As Integer inString
    Dim As String expressionText = Trim(callExpression)

    argumentText = ""
    If wantedIndex < 0 OrElse _
       wantedIndex >= TIKO_COMPLETION_MAX_CALL_NESTING OrElse _
       Len(expressionText) > TIKO_COMPLETION_MAX_EXPRESSION_BYTES OrElse _
       tiko_CompletionCallName(expressionText) = "" Then Return 0

    openingPosition = InStr(expressionText, "(")
    closingPosition = InStrRev(expressionText, ")")
    If closingPosition <= openingPosition Then Return 0

    If Trim(Mid( _
        expressionText, openingPosition + 1, _
        closingPosition - openingPosition - 1 _
    )) = "" Then Return 0

    segmentStart = openingPosition + 1
    For scanPosition As Integer = segmentStart To closingPosition - 1
        Dim As Integer characterCode = Asc(Mid( _
            expressionText, scanPosition, 1 _
        ))
        Dim As Integer nextCode
        If scanPosition < closingPosition Then _
            nextCode = Asc(Mid(expressionText, scanPosition + 1, 1))

        If inString <> 0 Then
            If characterCode = 34 Then
                If nextCode = 34 Then
                    scanPosition += 1
                Else
                    inString = 0
                End If
            End If
        Elseif characterCode = 34 Then
            inString = -1
        Elseif characterCode = 40 Then
            nestingDepth += 1
            If nestingDepth > TIKO_COMPLETION_MAX_CALL_NESTING Then _
                Return 0
        Elseif characterCode = 41 Then
            If nestingDepth <= 0 Then Return 0
            nestingDepth -= 1
        Elseif characterCode = 44 AndAlso nestingDepth = 0 Then
            If argumentIndex = wantedIndex Then
                argumentText = Trim(Mid( _
                    expressionText, segmentStart, scanPosition - segmentStart _
                ))
                Return IIf(argumentText <> "", -1, 0)
            End If
            argumentIndex += 1
            segmentStart = scanPosition + 1
        End If
    Next scanPosition

    If inString <> 0 OrElse nestingDepth <> 0 OrElse _
       argumentIndex <> wantedIndex Then Return 0
    argumentText = Trim(Mid( _
        expressionText, segmentStart, closingPosition - segmentStart _
    ))
    Return IIf(argumentText <> "", -1, 0)

End Function


Private Function tiko_CompletionProcedureParameterType( _
    ByRef headerLine As Const String, ByVal wantedIndex As Integer, _
    ByRef parameterIsByRef As Integer _
) As String

    Dim As Integer inBlockComment
    Dim As Integer openingPosition
    Dim As Integer closingPosition
    Dim As Integer nestingDepth
    Dim As Integer segmentStart
    Dim As Integer parameterIndex
    Dim As String codeText = tiko_ProcedureCodeLine( _
        headerLine, inBlockComment _
    )

    parameterIsByRef = 0
    If wantedIndex < 0 OrElse _
       wantedIndex >= TIKO_COMPLETION_MAX_CALL_NESTING Then Return ""
    openingPosition = InStr(codeText, "(")
    If openingPosition = 0 Then Return ""

    Dim As Integer inString
    For scanPosition As Integer = openingPosition To Len(codeText)
        Dim As Integer characterCode = Asc(Mid(codeText, scanPosition, 1))
        Dim As Integer nextCode
        If scanPosition < Len(codeText) Then _
            nextCode = Asc(Mid(codeText, scanPosition + 1, 1))

        If inString <> 0 Then
            If characterCode = 34 Then
                If nextCode = 34 Then
                    scanPosition += 1
                Else
                    inString = 0
                End If
            End If
        Elseif characterCode = 34 Then
            inString = -1
        Elseif characterCode = 40 Then
            nestingDepth += 1
        Elseif characterCode = 41 Then
            nestingDepth -= 1
            If nestingDepth = 0 Then
                closingPosition = scanPosition
                Exit For
            End If
        End If
    Next scanPosition
    If closingPosition <= openingPosition Then Return ""

    segmentStart = openingPosition + 1
    nestingDepth = 0
    inString = 0
    For scanPosition As Integer = segmentStart To closingPosition
        Dim As Integer segmentEnd = closingPosition
        If scanPosition < closingPosition Then
            Dim As Integer characterCode = Asc(Mid(codeText, scanPosition, 1))
            Dim As Integer nextCode
            If scanPosition < closingPosition Then _
                nextCode = Asc(Mid(codeText, scanPosition + 1, 1))

            If inString <> 0 Then
                If characterCode = 34 Then
                    If nextCode = 34 Then
                        scanPosition += 1
                    Else
                        inString = 0
                    End If
                End If
            Elseif characterCode = 34 Then
                inString = -1
            Elseif characterCode = 40 Then
                nestingDepth += 1
            Elseif characterCode = 41 AndAlso nestingDepth > 0 Then
                nestingDepth -= 1
            Elseif characterCode = 44 AndAlso nestingDepth = 0 Then
                segmentEnd = scanPosition
            End If
        End If

        If segmentEnd = closingPosition OrElse _
           segmentEnd < closingPosition Then
            If parameterIndex = wantedIndex Then
                Dim As String parameterText = Trim(Mid( _
                    codeText, segmentStart, segmentEnd - segmentStart _
                ))
                Dim As Integer asPosition = _
                    tiko_CompletionAsPosition(parameterText)
                If asPosition <= 0 Then Return ""

                Dim As String parameterName = _
                    Left(parameterText, asPosition - 1)
                Dim As String typeClause = Mid(parameterText, asPosition + 2)
                Dim As String normalizedTypeClause = _
                    " " & UCase(typeClause) & " "
                Dim As String normalizedParameterName = _
                    " " & UCase(parameterName) & " "
                Dim As String ignoredNameTail

                For characterPosition As Integer = 0 To _
                    Len(normalizedParameterName) - 1
                    If normalizedParameterName[characterPosition] = 9 Then _
                        normalizedParameterName[characterPosition] = 32
                Next characterPosition

                parameterIsByRef = IIf( _
                    InStr(normalizedParameterName, " BYREF ") <> 0, -1, 0 _
                )
                If InStr( _
                    normalizedParameterName, " PARAMARRAY " _
                ) <> 0 OrElse InStr(parameterName, "(") <> 0 OrElse _
                   InStr(normalizedTypeClause, " PTR ") <> 0 OrElse _
                   InStr(normalizedTypeClause, " POINTER ") <> 0 OrElse _
                   InStr(typeClause, "(") <> 0 Then Return ""

                Return tiko_CompletionDeclaredTypeAfterAs( _
                    typeClause, ignoredNameTail _
                )
            End If

            If segmentEnd >= closingPosition Then Exit For
            parameterIndex += 1
            segmentStart = segmentEnd + 1
        End If
    Next scanPosition

    Return ""

End Function


Private Function tiko_CompletionBuiltinType( _
    ByRef typeName As Const String _
) As Integer

    Select Case UCase(Trim(typeName))
    Case "ANY", "BYTE", "UBYTE", "SHORT", "USHORT", "INTEGER", _
         "UINTEGER", "LONG", "ULONG", "LONGINT", "ULONGINT", _
         "SINGLE", "DOUBLE", "STRING", "ZSTRING", "WSTRING", _
         "BOOLEAN"
        Return -1
    End Select

    Return 0

End Function


' The ordinals mirror FreeBASIC's FB_DATATYPE order through DOUBLE.
Const TIKO_COMPLETION_DTYPE_BOOLEAN As Integer = 0
Const TIKO_COMPLETION_DTYPE_BYTE As Integer = 1
Const TIKO_COMPLETION_DTYPE_UBYTE As Integer = 2
Const TIKO_COMPLETION_DTYPE_CHAR As Integer = 3
Const TIKO_COMPLETION_DTYPE_SHORT As Integer = 4
Const TIKO_COMPLETION_DTYPE_USHORT As Integer = 5
Const TIKO_COMPLETION_DTYPE_WCHAR As Integer = 6
Const TIKO_COMPLETION_DTYPE_INTEGER As Integer = 7
Const TIKO_COMPLETION_DTYPE_UINTEGER As Integer = 8
Const TIKO_COMPLETION_DTYPE_ENUM As Integer = 9
Const TIKO_COMPLETION_DTYPE_LONG As Integer = 10
Const TIKO_COMPLETION_DTYPE_ULONG As Integer = 11
Const TIKO_COMPLETION_DTYPE_LONGINT As Integer = 12
Const TIKO_COMPLETION_DTYPE_ULONGINT As Integer = 13
Const TIKO_COMPLETION_DTYPE_SINGLE As Integer = 14
Const TIKO_COMPLETION_DTYPE_DOUBLE As Integer = 15
Const TIKO_COMPLETION_NUMERIC_TYPE_COUNT As Integer = 16
' These match FB_DATATYPES and FB_OVLPROC_MINORSCALE in the compiler source.
Const TIKO_COMPLETION_FB_DATATYPE_COUNT As Integer = 26
Const TIKO_COMPLETION_FB_MINOR_MATCH_SCALE As Integer = 10
Const TIKO_COMPLETION_FB_FULL_MATCH_SCORE As Integer = _
    TIKO_COMPLETION_FB_DATATYPE_COUNT * 5 * _
    TIKO_COMPLETION_FB_MINOR_MATCH_SCALE
Const TIKO_COMPLETION_FB_HALF_MATCH_SCORE As Integer = _
    TIKO_COMPLETION_FB_DATATYPE_COUNT * 3 * _
    TIKO_COMPLETION_FB_MINOR_MATCH_SCALE


Private Function tiko_CompletionNumericTypeIndex( _
    ByRef typeName As Const String _
) As Integer

    Select Case UCase(Trim(typeName))
    Case "BOOLEAN": Return TIKO_COMPLETION_DTYPE_BOOLEAN
    Case "BYTE": Return TIKO_COMPLETION_DTYPE_BYTE
    Case "UBYTE": Return TIKO_COMPLETION_DTYPE_UBYTE
    Case "SHORT": Return TIKO_COMPLETION_DTYPE_SHORT
    Case "USHORT": Return TIKO_COMPLETION_DTYPE_USHORT
    Case "INTEGER": Return TIKO_COMPLETION_DTYPE_INTEGER
    Case "UINTEGER": Return TIKO_COMPLETION_DTYPE_UINTEGER
    Case "LONG": Return TIKO_COMPLETION_DTYPE_LONG
    Case "ULONG": Return TIKO_COMPLETION_DTYPE_ULONG
    Case "LONGINT": Return TIKO_COMPLETION_DTYPE_LONGINT
    Case "ULONGINT": Return TIKO_COMPLETION_DTYPE_ULONGINT
    Case "SINGLE": Return TIKO_COMPLETION_DTYPE_SINGLE
    Case "DOUBLE": Return TIKO_COMPLETION_DTYPE_DOUBLE
    End Select

    Return -1

End Function


Private Function tiko_CompletionNumericTypeSize( _
    ByVal typeIndex As Integer _
) As Integer

    ' INTEGER, UINTEGER, and ENUM use the target pointer width in FreeBASIC.
    Select Case typeIndex
    Case TIKO_COMPLETION_DTYPE_BOOLEAN To TIKO_COMPLETION_DTYPE_CHAR
        Return 1
    Case TIKO_COMPLETION_DTYPE_SHORT To TIKO_COMPLETION_DTYPE_WCHAR
        Return 2
    Case TIKO_COMPLETION_DTYPE_INTEGER To TIKO_COMPLETION_DTYPE_ENUM
        Return SizeOf(Integer)
    Case TIKO_COMPLETION_DTYPE_LONG To TIKO_COMPLETION_DTYPE_ULONG, _
         TIKO_COMPLETION_DTYPE_SINGLE
        Return 4
    Case TIKO_COMPLETION_DTYPE_LONGINT To TIKO_COMPLETION_DTYPE_ULONGINT, _
         TIKO_COMPLETION_DTYPE_DOUBLE
        Return 8
    End Select

    Return 0

End Function


Private Function tiko_CompletionNumericTypeSigned( _
    ByVal typeIndex As Integer _
) As Integer

    Select Case typeIndex
    Case TIKO_COMPLETION_DTYPE_BOOLEAN, TIKO_COMPLETION_DTYPE_BYTE, _
         TIKO_COMPLETION_DTYPE_SHORT, TIKO_COMPLETION_DTYPE_INTEGER, _
         TIKO_COMPLETION_DTYPE_ENUM, TIKO_COMPLETION_DTYPE_LONG, _
         TIKO_COMPLETION_DTYPE_LONGINT, TIKO_COMPLETION_DTYPE_SINGLE, _
         TIKO_COMPLETION_DTYPE_DOUBLE
        Return -1
    End Select

    Return 0

End Function


Private Function tiko_CompletionNumericTypeClass( _
    ByVal typeIndex As Integer _
) As Integer

    If typeIndex = TIKO_COMPLETION_DTYPE_SINGLE OrElse _
       typeIndex = TIKO_COMPLETION_DTYPE_DOUBLE Then Return 1
    Return 0

End Function


Private Function tiko_CompletionNumericTypeSignedKind( _
    ByVal typeIndex As Integer _
) As Integer

    Select Case typeIndex
    Case TIKO_COMPLETION_DTYPE_UBYTE, TIKO_COMPLETION_DTYPE_CHAR
        Return TIKO_COMPLETION_DTYPE_BYTE
    Case TIKO_COMPLETION_DTYPE_USHORT
        Return TIKO_COMPLETION_DTYPE_SHORT
    Case TIKO_COMPLETION_DTYPE_WCHAR
        ' WChar ranks after the supported numeric set and is not matched here.
        Return TIKO_COMPLETION_DTYPE_USHORT
    Case TIKO_COMPLETION_DTYPE_UINTEGER, TIKO_COMPLETION_DTYPE_ENUM
        Return TIKO_COMPLETION_DTYPE_INTEGER
    Case TIKO_COMPLETION_DTYPE_ULONG
        Return TIKO_COMPLETION_DTYPE_LONG
    Case TIKO_COMPLETION_DTYPE_ULONGINT
        Return TIKO_COMPLETION_DTYPE_LONGINT
    End Select

    Return typeIndex

End Function


Private Function tiko_CompletionSignednessResultType( _
    ByRef typeName As Const String, ByVal wantUnsigned As Integer _
) As String

    ' CSIGN and CUNSG use FreeBASIC's typeToSigned/typeToUnsigned mapping.
    Select Case UCase(Trim(typeName))
    Case "UBYTE": Return IIf(wantUnsigned <> 0, "UBYTE", "BYTE")
    Case "BYTE": Return IIf(wantUnsigned <> 0, "UBYTE", "BYTE")
    Case "USHORT": Return IIf(wantUnsigned <> 0, "USHORT", "SHORT")
    Case "SHORT": Return IIf(wantUnsigned <> 0, "USHORT", "SHORT")
    Case "UINTEGER": Return IIf(wantUnsigned <> 0, "UINTEGER", "INTEGER")
    Case "INTEGER": Return IIf(wantUnsigned <> 0, "UINTEGER", "INTEGER")
    Case "ULONG": Return IIf(wantUnsigned <> 0, "ULONG", "LONG")
    Case "LONG": Return IIf(wantUnsigned <> 0, "ULONG", "LONG")
    Case "ULONGINT": Return IIf(wantUnsigned <> 0, "ULONGINT", "LONGINT")
    Case "LONGINT": Return IIf(wantUnsigned <> 0, "ULONGINT", "LONGINT")
    Case "BOOLEAN", "SINGLE", "DOUBLE"
        If tiko_CompletionNumericTypeIndex(typeName) >= 0 Then _
            Return UCase(Trim(typeName))
    End Select

    Return ""

End Function


Private Function tiko_CompletionUnaryPromotedType( _
    ByRef typeName As Const String _
) As String

    /'
        astNewUOP() promotes small integer operands to INTEGER and values
        between INTEGER and UINTEGER rank to UINTEGER before math operations.
        The target's Integer width decides where LONGINT types sit.
    '/
    Select Case UCase(Trim(typeName))
    Case "BYTE", "UBYTE", "SHORT", "USHORT", "LONG"
        Return "INTEGER"
    Case "ULONG"
        Return IIf(SizeOf(Integer) = 4, "UINTEGER", "INTEGER")
    Case "INTEGER", "UINTEGER", "SINGLE", "DOUBLE"
        Return UCase(Trim(typeName))
    Case "LONGINT"
        Return IIf(SizeOf(Integer) = 8, "INTEGER", "LONGINT")
    Case "ULONGINT"
        Return IIf(SizeOf(Integer) = 8, "UINTEGER", "ULONGINT")
    End Select

    Return ""

End Function


Private Function tiko_CompletionUnaryMathResultType( _
    ByRef functionName As Const String, _
    ByRef argumentType As Const String _
) As String

    Dim As String promotedType = _
        tiko_CompletionUnaryPromotedType(argumentType)

    If promotedType = "" Then Return ""

    Select Case UCase(functionName)
    Case "SGN"
        Return tiko_CompletionSignednessResultType(promotedType, 0)
    Case "SIN", "ASIN", "COS", "ACOS", "TAN", "ATN", _
         "SQR", "LOG", "EXP"
        If UCase(promotedType) = "SINGLE" OrElse _
           UCase(promotedType) = "DOUBLE" Then Return promotedType
        Return "DOUBLE"
    Case "ABS", "FIX", "FRAC", "INT"
        Return promotedType
    End Select

    Return ""

End Function


Private Function tiko_CompletionNumericTypeCloser( _
    ByVal targetType As Integer, _
    ByVal firstType As Integer, _
    ByVal secondType As Integer _
) As Integer

    If firstType = secondType Then Return 0

    ' FreeBASIC ranks CHAR, WCHAR, and ENUM after ordinary numeric types.
    If firstType <> TIKO_COMPLETION_DTYPE_ENUM AndAlso _
       secondType = TIKO_COMPLETION_DTYPE_ENUM Then Return -1
    If secondType <> TIKO_COMPLETION_DTYPE_ENUM AndAlso _
       firstType = TIKO_COMPLETION_DTYPE_ENUM Then Return 1
    If firstType <> TIKO_COMPLETION_DTYPE_CHAR AndAlso _
       secondType = TIKO_COMPLETION_DTYPE_CHAR Then Return -1
    If secondType <> TIKO_COMPLETION_DTYPE_CHAR AndAlso _
       firstType = TIKO_COMPLETION_DTYPE_CHAR Then Return 1
    If firstType <> TIKO_COMPLETION_DTYPE_WCHAR AndAlso _
       secondType = TIKO_COMPLETION_DTYPE_WCHAR Then Return -1
    If secondType <> TIKO_COMPLETION_DTYPE_WCHAR AndAlso _
       firstType = TIKO_COMPLETION_DTYPE_WCHAR Then Return 1

    If targetType <> TIKO_COMPLETION_DTYPE_BOOLEAN Then
        If firstType = TIKO_COMPLETION_DTYPE_BOOLEAN AndAlso _
           secondType <> TIKO_COMPLETION_DTYPE_BOOLEAN Then Return 1
        If secondType = TIKO_COMPLETION_DTYPE_BOOLEAN AndAlso _
           firstType <> TIKO_COMPLETION_DTYPE_BOOLEAN Then Return -1
    End If

    Dim As Integer targetClass = _
        tiko_CompletionNumericTypeClass(targetType)
    Dim As Integer firstClass = _
        tiko_CompletionNumericTypeClass(firstType)
    Dim As Integer secondClass = _
        tiko_CompletionNumericTypeClass(secondType)
    If firstClass = targetClass AndAlso secondClass <> targetClass Then _
        Return -1
    If secondClass = targetClass AndAlso firstClass <> targetClass Then _
        Return 1

    Dim As Integer targetSize = _
        tiko_CompletionNumericTypeSize(targetType)
    Dim As Integer firstSize = _
        tiko_CompletionNumericTypeSize(firstType)
    Dim As Integer secondSize = _
        tiko_CompletionNumericTypeSize(secondType)
    Dim As Integer firstIsLarge = IIf(firstSize >= targetSize, -1, 0)
    Dim As Integer secondIsLarge = IIf(secondSize >= targetSize, -1, 0)
    If firstIsLarge <> secondIsLarge Then _
        Return IIf(firstIsLarge <> 0, -1, 1)

    Dim As Integer firstSizeDifference = Abs(firstSize - targetSize)
    Dim As Integer secondSizeDifference = Abs(secondSize - targetSize)
    If firstSizeDifference < secondSizeDifference Then Return -1
    If secondSizeDifference < firstSizeDifference Then Return 1

    Dim As Integer targetIsSigned = _
        tiko_CompletionNumericTypeSigned(targetType)
    Dim As Integer firstIsSigned = _
        tiko_CompletionNumericTypeSigned(firstType)
    Dim As Integer secondIsSigned = _
        tiko_CompletionNumericTypeSigned(secondType)
    Dim As Integer firstHasTargetSign = _
        IIf(firstIsSigned = targetIsSigned, -1, 0)
    Dim As Integer secondHasTargetSign = _
        IIf(secondIsSigned = targetIsSigned, -1, 0)
    If firstHasTargetSign <> secondHasTargetSign Then _
        Return IIf(firstHasTargetSign <> 0, -1, 1)

    Dim As Integer targetSignedKind = _
        tiko_CompletionNumericTypeSignedKind(targetType)
    Dim As Integer firstSignedKind = _
        tiko_CompletionNumericTypeSignedKind(firstType)
    Dim As Integer secondSignedKind = _
        tiko_CompletionNumericTypeSignedKind(secondType)
    Dim As Integer firstHasTargetKind = _
        IIf(firstSignedKind = targetSignedKind, -1, 0)
    Dim As Integer secondHasTargetKind = _
        IIf(secondSignedKind = targetSignedKind, -1, 0)
    If firstHasTargetKind <> secondHasTargetKind Then _
        Return IIf(firstHasTargetKind <> 0, -1, 1)

    ' FreeBASIC prefers INTEGER-family types in remaining same-size ties.
    Dim As Integer firstIsIntegerKind = IIf( _
        firstSignedKind = TIKO_COMPLETION_DTYPE_INTEGER, -1, 0 _
    )
    Dim As Integer secondIsIntegerKind = IIf( _
        secondSignedKind = TIKO_COMPLETION_DTYPE_INTEGER, -1, 0 _
    )
    If firstIsIntegerKind <> secondIsIntegerKind Then _
        Return IIf(firstIsIntegerKind <> 0, -1, 1)

    Return 0

End Function


Private Function tiko_CompletionNumericConversionDistance( _
    ByVal argumentType As Integer, ByVal parameterType As Integer _
) As Integer

    /'
        FreeBASIC scores numeric conversions by the target-aware type order
        built in symbDataInit(). Match the compiler's closestType() tie-breaks
        so completion chooses the same numeric overload on 32- and 64-bit
        builds. The UI thread builds the table once; completion is not run on
        workers.
    '/
    Static As Integer typeDistance( _
        0 To TIKO_COMPLETION_NUMERIC_TYPE_COUNT - 1, _
        0 To TIKO_COMPLETION_NUMERIC_TYPE_COUNT - 1 _
    )
    Static As Integer typeDistanceReady

    If argumentType < 0 OrElse _
       argumentType >= TIKO_COMPLETION_NUMERIC_TYPE_COUNT OrElse _
       parameterType < 0 OrElse _
       parameterType >= TIKO_COMPLETION_NUMERIC_TYPE_COUNT Then _
        Return -1

    If typeDistanceReady = 0 Then
        Dim As Integer rankOrder( _
            0 To TIKO_COMPLETION_NUMERIC_TYPE_COUNT - 1 _
        )

        For targetType As Integer = 0 To _
            TIKO_COMPLETION_NUMERIC_TYPE_COUNT - 1
            If targetType = TIKO_COMPLETION_DTYPE_CHAR OrElse _
               targetType = TIKO_COMPLETION_DTYPE_WCHAR OrElse _
               targetType = TIKO_COMPLETION_DTYPE_ENUM Then Continue For

            For typeIndex As Integer = 0 To _
                TIKO_COMPLETION_NUMERIC_TYPE_COUNT - 1
                rankOrder(typeIndex) = typeIndex
            Next typeIndex

            For firstPosition As Integer = 0 To _
                TIKO_COMPLETION_NUMERIC_TYPE_COUNT - 2
                For secondPosition As Integer = firstPosition + 1 To _
                    TIKO_COMPLETION_NUMERIC_TYPE_COUNT - 1
                    If tiko_CompletionNumericTypeCloser( _
                        targetType, rankOrder(firstPosition), _
                        rankOrder(secondPosition) _
                    ) = 1 Then
                        Swap rankOrder(firstPosition), rankOrder(secondPosition)
                    End If
                Next secondPosition
            Next firstPosition

            For rankPosition As Integer = 0 To _
                TIKO_COMPLETION_NUMERIC_TYPE_COUNT - 1
                typeDistance(targetType, rankOrder(rankPosition)) = _
                    rankPosition * TIKO_COMPLETION_FB_MINOR_MATCH_SCALE
            Next rankPosition
        Next targetType

        typeDistanceReady = -1
    End If

    Return typeDistance(argumentType, parameterType)

End Function


Private Function tiko_CompletionStringTypeIndex( _
    ByRef typeName As Const String _
) As Integer

    Select Case UCase(Trim(typeName))
    Case "STRING": Return 0
    Case "ZSTRING": Return 1
    Case "WSTRING": Return 2
    End Select

    Return -1

End Function


Private Function tiko_CompletionBuiltinConversionScore( _
    ByRef argumentType As Const String, _
    ByRef parameterType As Const String _
) As Integer

    Dim As Integer argumentNumericType = _
        tiko_CompletionNumericTypeIndex(argumentType)
    Dim As Integer parameterNumericType = _
        tiko_CompletionNumericTypeIndex(parameterType)

    If argumentNumericType >= 0 AndAlso parameterNumericType >= 0 Then
        Dim As Integer distance = tiko_CompletionNumericConversionDistance( _
            argumentNumericType, parameterNumericType _
        )
        If distance < 0 Then Return -1
        Return TIKO_COMPLETION_FB_HALF_MATCH_SCORE - distance
    End If

    Dim As Integer argumentStringType = _
        tiko_CompletionStringTypeIndex(argumentType)
    Dim As Integer parameterStringType = _
        tiko_CompletionStringTypeIndex(parameterType)
    If argumentStringType >= 0 AndAlso parameterStringType >= 0 Then
        Select Case argumentStringType
        Case 0
            If parameterStringType = 1 Then _
                Return TIKO_COMPLETION_FB_FULL_MATCH_SCORE - _
                    TIKO_COMPLETION_FB_MINOR_MATCH_SCALE
            If parameterStringType = 2 Then _
                Return TIKO_COMPLETION_FB_HALF_MATCH_SCORE - _
                    (3 * TIKO_COMPLETION_FB_MINOR_MATCH_SCALE)
        Case 1
            If parameterStringType = 0 Then _
                Return TIKO_COMPLETION_FB_FULL_MATCH_SCORE - _
                    (2 * TIKO_COMPLETION_FB_MINOR_MATCH_SCALE)
            If parameterStringType = 2 Then _
                Return TIKO_COMPLETION_FB_HALF_MATCH_SCORE - _
                    (3 * TIKO_COMPLETION_FB_MINOR_MATCH_SCALE)
        Case 2
            If parameterStringType = 0 Then _
                Return TIKO_COMPLETION_FB_HALF_MATCH_SCORE - _
                    (2 * TIKO_COMPLETION_FB_MINOR_MATCH_SCALE)
            If parameterStringType = 1 Then _
                Return TIKO_COMPLETION_FB_HALF_MATCH_SCORE - _
                    (3 * TIKO_COMPLETION_FB_MINOR_MATCH_SCALE)
        End Select
    End If

    If (argumentNumericType >= 0 AndAlso parameterStringType >= 0) OrElse _
       (argumentStringType >= 0 AndAlso parameterNumericType >= 0) Then _
        Return 0

    If tiko_CompletionBuiltinType(argumentType) <> 0 AndAlso _
       tiko_CompletionBuiltinType(parameterType) <> 0 Then
        If argumentStringType >= 0 OrElse parameterStringType >= 0 OrElse _
           argumentNumericType >= 0 OrElse parameterNumericType >= 0 Then _
            Return 0
    End If

    ' Unsupported built-ins and user types can use other FreeBASIC conversions.
    Return -1

End Function


Private Function tiko_CompletionNumericLiteralType( _
    ByRef sourceText As Const String _
) As String

    Dim As Integer hasDecimalPoint
    Dim As Integer hasExponent
    Dim As Integer exponentDigits
    Dim As Integer mantissaDigits
    Dim As String valueText = Trim(sourceText)
    Dim As String suffixType
    Dim As String suffixText
    Dim As String numberText

    If valueText = "" Then Return ""
    If Left(valueText, 1) = "+" OrElse Left(valueText, 1) = "-" Then _
        valueText = Mid(valueText, 2)
    If valueText = "" Then Return ""

    /'
        Integer literals without suffix use FreeBASIC's default Integer type.
        Unsuffixed fractional and exponent literals use Double in -lang fb.
        Large unsuffixed values stay unknown because their literal width can
        affect overload selection on 32-bit and 64-bit targets.
    '/
    If UCase(Left(valueText, 2)) = "&H" OrElse _
       UCase(Left(valueText, 2)) = "&O" OrElse _
       UCase(Left(valueText, 2)) = "&B" OrElse Left(valueText, 1) = "&" Then
        Dim As Integer radix = 8
        If UCase(Left(valueText, 2)) = "&H" Then
            radix = 16
            numberText = Mid(valueText, 3)
        Elseif UCase(Left(valueText, 2)) = "&B" Then
            radix = 2
            numberText = Mid(valueText, 3)
        Elseif UCase(Left(valueText, 2)) = "&O" Then
            radix = 8
            numberText = Mid(valueText, 3)
        Else
            numberText = Mid(valueText, 2)
        End If

        If UCase(Right(numberText, 3)) = "ULL" Then
            suffixText = "ULL": suffixType = "ULONGINT"
        Elseif UCase(Right(numberText, 2)) = "LL" Then
            suffixText = "LL": suffixType = "LONGINT"
        Elseif UCase(Right(numberText, 2)) = "UL" Then
            suffixText = "UL": suffixType = "ULONG"
        Elseif UCase(Right(numberText, 1)) = "U" Then
            suffixText = "U": suffixType = "UINTEGER"
        Elseif UCase(Right(numberText, 1)) = "L" OrElse _
               Right(numberText, 1) = "&" Then
            suffixText = Right(numberText, 1): suffixType = "LONG"
        Elseif Right(numberText, 1) = "%" Then
            suffixText = "%": suffixType = "INTEGER"
        End If
        If suffixText <> "" Then _
            numberText = Left(numberText, Len(numberText) - Len(suffixText))
        If numberText = "" Then Return ""
        For digitPosition As Integer = 1 To Len(numberText)
            Dim As Integer digitCode = Asc(Mid(numberText, digitPosition, 1))
            Dim As Integer digitValue
            If digitCode >= 48 AndAlso digitCode <= 57 Then
                digitValue = digitCode - 48
            Elseif digitCode >= 65 AndAlso digitCode <= 70 Then
                digitValue = digitCode - 55
            Elseif digitCode >= 97 AndAlso digitCode <= 102 Then
                digitValue = digitCode - 87
            Else
                Return ""
            End If
            If digitValue >= radix Then Return ""
        Next digitPosition
        If suffixType <> "" Then Return suffixType
        If Len(numberText) > 7 Then Return ""
        Return "INTEGER"
    End If

    If UCase(Right(valueText, 3)) = "ULL" Then
        suffixText = "ULL": suffixType = "ULONGINT"
    Elseif UCase(Right(valueText, 2)) = "LL" Then
        suffixText = "LL": suffixType = "LONGINT"
    Elseif UCase(Right(valueText, 2)) = "UL" Then
        suffixText = "UL": suffixType = "ULONG"
    Elseif UCase(Right(valueText, 1)) = "U" Then
        suffixText = "U": suffixType = "UINTEGER"
    Elseif UCase(Right(valueText, 1)) = "L" OrElse _
           Right(valueText, 1) = "&" Then
        suffixText = Right(valueText, 1): suffixType = "LONG"
    Elseif Right(valueText, 1) = "%" Then
        suffixText = "%": suffixType = "INTEGER"
    Elseif Right(valueText, 1) = "!" OrElse _
           UCase(Right(valueText, 1)) = "F" Then
        suffixText = Right(valueText, 1): suffixType = "SINGLE"
    Elseif Right(valueText, 1) = "#" OrElse _
           UCase(Right(valueText, 1)) = "D" Then
        suffixText = Right(valueText, 1): suffixType = "DOUBLE"
    End If
    If suffixText <> "" Then _
        valueText = Left(valueText, Len(valueText) - Len(suffixText))
    If valueText = "" Then Return ""

    For characterPosition As Integer = 1 To Len(valueText)
        Dim As Integer characterCode = Asc(Mid(valueText, characterPosition, 1))
        If characterCode >= 48 AndAlso characterCode <= 57 Then
            If hasExponent <> 0 Then
                exponentDigits += 1
            Else
                mantissaDigits += 1
            End If
        Elseif characterCode = 46 AndAlso hasDecimalPoint = 0 AndAlso _
               hasExponent = 0 Then
            hasDecimalPoint = -1
        Elseif (characterCode = 69 OrElse characterCode = 101 OrElse _
               characterCode = 68 OrElse characterCode = 100) AndAlso _
               hasExponent = 0 AndAlso mantissaDigits > 0 Then
            hasExponent = -1
        Elseif (characterCode = 43 OrElse characterCode = 45) AndAlso _
               characterPosition > 1 AndAlso _
               (UCase(Mid(valueText, characterPosition - 1, 1)) = "E" OrElse _
                UCase(Mid(valueText, characterPosition - 1, 1)) = "D") AndAlso _
               exponentDigits = 0 Then
            Continue For
        Else
            Return ""
        End If
    Next characterPosition

    If mantissaDigits = 0 Then Return ""
    If hasExponent <> 0 AndAlso exponentDigits = 0 Then Return ""
    If suffixType <> "" Then
        If suffixType <> "SINGLE" AndAlso suffixType <> "DOUBLE" AndAlso _
           (hasDecimalPoint <> 0 OrElse hasExponent <> 0) Then Return ""
        Return suffixType
    End If
    If hasDecimalPoint <> 0 OrElse hasExponent <> 0 Then Return "DOUBLE"
    If mantissaDigits > 9 Then Return ""
    Return "INTEGER"

End Function


Private Function tiko_CompletionIsStringLiteral( _
    ByRef expressionText As Const String _
) As Integer

    Dim As Integer scanPosition = 2
    Dim As String literalText = expressionText

    If Left(literalText, 1) = "!" OrElse _
       Left(literalText, 1) = "$" Then literalText = Mid(literalText, 2)
    If Len(literalText) < 2 OrElse _
       Left(literalText, 1) <> Chr(34) Then Return 0

    While scanPosition <= Len(literalText)
        If Mid(literalText, scanPosition, 1) = Chr(34) Then
            If scanPosition < Len(literalText) AndAlso _
               Mid(literalText, scanPosition + 1, 1) = Chr(34) Then
                scanPosition += 2
            Else
                Return IIf(scanPosition = Len(literalText), -1, 0)
            End If
        Else
            scanPosition += 1
        End If
    Wend

    Return 0

End Function


Private Function tiko_CompletionStringLiteralType() As String

    If tiko_ActiveDocument >= 0 AndAlso _
       tiko_ActiveDocument < tiko_DocumentCount Then
        Select Case tiko_Documents(tiko_ActiveDocument).file_encoding
        Case TIKO_FILE_ENCODING_UTF8_BOM, TIKO_FILE_ENCODING_UTF16_BOM
            /'
                FreeBASIC reads BOM-marked Unicode source literals as WSTRING;
                BOM-less ASCII, UTF-8, and ANSI literals use ZSTRING.
            '/
            Return "WSTRING"
        End Select
    End If

    Return "ZSTRING"

End Function


Private Function tiko_CompletionTypeSuffix( _
    ByRef nameText As Const String _
) As String

    If Len(nameText) < 2 Then Return ""
    Dim As String identifierText = Left(nameText, Len(nameText) - 1)
    If tiko_CompletionReadIdentifier(identifierText, 1) <> identifierText Then _
        Return ""

    Select Case Right(nameText, 1)
    Case "$": Return "STRING"
    Case "%": Return "INTEGER"
    Case "&": Return "LONG"
    Case "!": Return "SINGLE"
    Case "#": Return "DOUBLE"
    End Select

    Return ""

End Function


Private Function tiko_CompletionFunctionSuffixType( _
    ByRef expressionText As Const String _
) As String

    Dim As Integer openingPosition = InStr(expressionText, "(")
    Dim As Integer closingPosition = InStrRev(expressionText, ")")

    If openingPosition <= 1 OrElse _
       closingPosition <> Len(Trim(expressionText)) OrElse _
       closingPosition <= openingPosition Then Return ""

    Return tiko_CompletionTypeSuffix( _
        Trim(Left(expressionText, openingPosition - 1)) _
    )

End Function


Private Function tiko_CompletionBitSizeCastType( _
    ByRef expressionText As Const String _
) As String

    Dim As Integer openingPosition = InStr(expressionText, "(")
    Dim As Integer closingPosition = InStrRev(expressionText, ")")
    Dim As Integer sizeOpeningPosition
    Dim As Integer sizeClosingPosition
    Dim As String castTypeName

    If openingPosition <= 1 OrElse _
       closingPosition <> Len(Trim(expressionText)) OrElse _
       closingPosition <= openingPosition Then Return ""

    Dim As String castName = UCase(Trim(Left( _
        expressionText, openingPosition - 1 _
    )))

    sizeOpeningPosition = InStr(castName, "<")
    sizeClosingPosition = InStrRev(castName, ">")
    If sizeOpeningPosition = 0 OrElse _
       sizeClosingPosition <> Len(castName) OrElse _
       sizeClosingPosition <= sizeOpeningPosition Then Return ""
    castTypeName = Trim(Left(castName, sizeOpeningPosition - 1))
    If castTypeName <> "CINT" AndAlso castTypeName <> "CUINT" Then _
        Return ""

    Dim As String sizeText = Trim(Mid( _
        castName, sizeOpeningPosition + 1, _
        sizeClosingPosition - sizeOpeningPosition - 1 _
    ))
    If sizeText = "" Then Return ""
    For characterPosition As Integer = 1 To Len(sizeText)
        Dim As Integer digitCode = Asc(Mid(sizeText, characterPosition, 1))
        If digitCode < 48 OrElse digitCode > 57 Then Return ""
    Next characterPosition

    ' CINT<n>/CUINT<n> accept 8, 16, 32, and 64 bits in the compiler.
    Select Case ValInt(sizeText)
    Case 8
        Return IIf(castTypeName = "CUINT", "UBYTE", "BYTE")
    Case 16
        Return IIf(castTypeName = "CUINT", "USHORT", "SHORT")
    Case 32
        Return IIf(castTypeName = "CUINT", "ULONG", "LONG")
    Case 64
        Return IIf(castTypeName = "CUINT", "ULONGINT", "LONGINT")
    End Select

    Return ""

End Function


Private Function tiko_CompletionDecimalIntegerLiteral( _
    ByRef expressionText As Const String, ByRef isZero As Integer _
) As Integer

    Dim As Integer suffixLength
    Dim As String valueText = Trim(expressionText)
    isZero = 0

    If tiko_CompletionNumericLiteralType(valueText) = "" Then Return 0
    If Left(valueText, 1) = "+" OrElse Left(valueText, 1) = "-" Then _
        valueText = Mid(valueText, 2)

    If UCase(Right(valueText, 3)) = "ULL" Then
        suffixLength = 3
    Elseif UCase(Right(valueText, 2)) = "LL" OrElse _
           UCase(Right(valueText, 2)) = "UL" Then
        suffixLength = 2
    Elseif Right(valueText, 1) = "U" OrElse _
           UCase(Right(valueText, 1)) = "L" OrElse _
           Right(valueText, 1) = "&" OrElse _
           Right(valueText, 1) = "%" Then
        suffixLength = 1
    End If
    If suffixLength > 0 Then _
        valueText = Left(valueText, Len(valueText) - suffixLength)

    If valueText = "" OrElse Len(valueText) > 18 Then Return 0
    isZero = -1
    For digitPosition As Integer = 1 To Len(valueText)
        Dim As Integer digitCode = Asc(Mid(valueText, digitPosition, 1))
        If digitCode < 48 OrElse digitCode > 57 Then Return 0
        If digitCode <> 48 Then isZero = 0
    Next digitPosition

    Return -1

End Function


Private Function tiko_CompletionChrResultType( _
    ByRef callExpression As Const String _
) As String

    /'
        cStrCHR() stores all-nonzero constant arguments as a string literal.
        A zero argument forces the dynamic String path; nondecimal and runtime
        expressions remain unknown here.
    '/
    Dim As Integer argumentCount
    If tiko_CompletionCallArgumentCount( _
        callExpression, argumentCount _
    ) = 0 OrElse argumentCount > 32 Then Return ""

    Dim As Integer foundZeroLiteral
    For argumentIndex As Integer = 0 To argumentCount - 1
        Dim As String argumentText
        Dim As Integer argumentIsZero
        If tiko_CompletionCallArgumentAt( _
            callExpression, argumentIndex, argumentText _
        ) = 0 Then Return ""

        If tiko_CompletionDecimalIntegerLiteral( _
            argumentText, argumentIsZero _
        ) = 0 Then Return ""
        If argumentIsZero <> 0 Then foundZeroLiteral = -1
    Next argumentIndex

    If foundZeroLiteral <> 0 Then Return "STRING"
    Return "ZSTRING"

End Function


Private Function tiko_CompletionArgumentType( _
    ByRef sourceText As Const String, ByRef argumentText As Const String, _
    ByVal cursorPosition As Integer _
) As String

    Dim As String expressionText = tiko_CompletionUnwrapParentheses( _
        Trim(argumentText) _
    )
    Dim As String callName
    Dim As String castType
    Dim As String nestedArgumentText
    Dim As String receiverType

    If expressionText = "" OrElse _
       Len(expressionText) > TIKO_COMPLETION_MAX_EXPRESSION_BYTES Then _
        Return ""

    If tiko_CompletionIsStringLiteral(expressionText) <> 0 Then _
        Return tiko_CompletionStringLiteralType()

    castType = tiko_CompletionFunctionSuffixType(expressionText)
    If castType <> "" Then Return castType

    castType = tiko_CompletionBitSizeCastType(expressionText)
    If castType <> "" Then Return castType

    castType = tiko_CompletionNumericLiteralType(expressionText)
    If castType <> "" Then Return castType

    castType = tiko_CompletionTypeSuffix(expressionText)
    If castType <> "" Then Return castType

    callName = UCase(tiko_CompletionCallName(expressionText))
    Select Case callName
    Case "CBOOL": Return "BOOLEAN"
    Case "CBYTE": Return "BYTE"
    Case "CUBYTE": Return "UBYTE"
    Case "CSHORT": Return "SHORT"
    Case "CUSHORT": Return "USHORT"
    Case "CINT": Return "INTEGER"
    Case "CUINT": Return "UINTEGER"
    Case "CLNG": Return "LONG"
    Case "CULNG": Return "ULONG"
    Case "CLNGINT": Return "LONGINT"
    Case "CULNGINT": Return "ULONGINT"
    Case "CSNG": Return "SINGLE"
    Case "CDBL", "VAL": Return "DOUBLE"
    Case "CSTR", "STR", "MID", "TRIM", "RTRIM", "LTRIM", _
         "LCASE", "UCASE", "STRING"
        Return "STRING"
    Case "WSTR", "WCHR", "WSTRING": Return "WSTRING"
    Case "CHR": Return tiko_CompletionChrResultType(expressionText)
    Case "ASC": Return "UINTEGER"
    Case "LEN", "LBOUND", "UBOUND", "INSTR", "INSTRREV"
        Return "INTEGER"
    Case "CSIGN", "CUNSG"
        If tiko_CompletionCallArgumentAt( _
            expressionText, 0, nestedArgumentText _
        ) = 0 Then Return ""
        castType = tiko_CompletionArgumentType( _
            sourceText, nestedArgumentText, cursorPosition _
        )
        Return tiko_CompletionSignednessResultType( _
            castType, IIf(callName = "CUNSG", -1, 0) _
        )
    Case "ABS", "SGN", "FIX", "FRAC", "INT", "SIN", "ASIN", _
         "COS", "ACOS", "TAN", "ATN", "SQR", "LOG", "EXP"
        If tiko_CompletionCallArgumentAt( _
            expressionText, 0, nestedArgumentText _
        ) = 0 Then Return ""
        castType = tiko_CompletionArgumentType( _
            sourceText, nestedArgumentText, cursorPosition _
        )
        Return tiko_CompletionUnaryMathResultType(callName, castType)
    End Select

    If callName <> "" Then
        receiverType = tiko_CompletionFunctionReturnType( _
            expressionText, sourceText, cursorPosition _
        )
        If receiverType <> "" Then _
            Return tiko_CompletionResolveTypeAlias(receiverType, 0, 0)
        Return ""
    End If

    If (Instr(expressionText, ".") <> 0 OrElse _
        Instr(expressionText, "->") <> 0) AndAlso _
       tiko_CompletionExpressionStart(expressionText) = 1 Then
        Return tiko_CompletionExpressionType( _
            sourceText, expressionText, cursorPosition, 0 _
        )
    End If

    If tiko_CompletionReadIdentifier(expressionText, 1) = expressionText Then
        receiverType = tiko_CompletionReceiverType( _
            sourceText, expressionText, cursorPosition _
        )
        Return tiko_CompletionResolveTypeAlias(receiverType, 0, 0)
    End If

    Return ""

End Function


Private Function tiko_CompletionProcedureMatchScore( _
    argumentTypes() As String, ByVal argumentCount As Integer, _
    ByRef callExpression As Const String, _
    ByRef procedureHeader As Const String _
) As LongInt

    ' Negative means unknown, zero means incompatible, and a positive value
    ' is the accumulated FreeBASIC overload score for the supplied arguments.
    If argumentCount < 0 OrElse _
       argumentCount >= TIKO_COMPLETION_MAX_CALL_NESTING Then Return -1

    If argumentCount = 0 Then Return 1

    Dim As LongInt totalMatchScore

    For argumentIndex As Integer = 0 To argumentCount - 1
        Dim As String actualType = tiko_CompletionResolveTypeAlias( _
            Trim(argumentTypes(argumentIndex)), 0, 0 _
        )
        Dim As Integer parameterIsByRef
        Dim As String formalType = tiko_CompletionResolveTypeAlias( _
            tiko_CompletionProcedureParameterType( _
                procedureHeader, argumentIndex, parameterIsByRef _
            ), 0, 0 _
        )
        If actualType = "" OrElse formalType = "" Then Return -1
        If UCase(formalType) = "ANY" Then Return -1

        ' A numeric BYREF parameter needs an addressable argument. Tiko can
        ' prove that from this source alone for a simple identifier.
        If parameterIsByRef <> 0 AndAlso _
           tiko_CompletionNumericTypeIndex(formalType) >= 0 Then
            Dim As String argumentExpression
            If tiko_CompletionCallArgumentAt( _
                callExpression, argumentIndex, argumentExpression _
            ) = 0 Then Return -1
            argumentExpression = tiko_CompletionUnwrapParentheses( _
                Trim(argumentExpression) _
            )
            If tiko_CompletionReadIdentifier( _
                argumentExpression, 1 _
            ) <> argumentExpression Then Return 0
        End If

        If UCase(actualType) = UCase(formalType) Then
            totalMatchScore += TIKO_COMPLETION_FB_FULL_MATCH_SCORE
        Else
            Dim As Integer argumentMatchScore = _
                tiko_CompletionBuiltinConversionScore( _
                    actualType, formalType _
                )
            If argumentMatchScore < 0 Then Return -1
            If argumentMatchScore = 0 Then Return 0
            totalMatchScore += argumentMatchScore
        End If
    Next argumentIndex

    Return totalMatchScore

End Function


Private Function tiko_CompletionHeaderReturnType( _
    ByRef headerLine As Const String _
) As String

    Dim As Integer inBlockComment
    Dim As Integer openingPosition
    Dim As Integer closingPosition
    Dim As Integer parenthesisDepth
    Dim As Integer inString
    Dim As Integer asPosition
    Dim As String codeText = tiko_ProcedureCodeLine( _
        headerLine, inBlockComment _
    )

    openingPosition = InStr(codeText, "(")
    If openingPosition = 0 Then Return ""

    For scanPosition As Integer = openingPosition To Len(codeText)
        Dim As String characterText = Mid(codeText, scanPosition, 1)
        If characterText = Chr(34) Then
            If inString <> 0 AndAlso _
               scanPosition < Len(codeText) AndAlso _
               Mid(codeText, scanPosition + 1, 1) = Chr(34) Then
                scanPosition += 1
            Else
                inString = IIf(inString <> 0, 0, -1)
            End If
        Elseif inString = 0 Then
            If characterText = "(" Then
                parenthesisDepth += 1
            Elseif characterText = ")" Then
                parenthesisDepth -= 1
                If parenthesisDepth = 0 Then
                    closingPosition = scanPosition
                    Exit For
                End If
            End If
        End If
    Next scanPosition
    If closingPosition <= openingPosition Then Return ""

    asPosition = tiko_CompletionAsPosition( _
        Mid(codeText, closingPosition + 1) _
    )
    If asPosition = 0 Then Return ""

    Dim As String ignoredTypeTail
    Return tiko_CompletionDeclaredTypeAfterAs( _
        Mid(codeText, closingPosition + asPosition + 2), ignoredTypeTail _
    )

End Function


Private Function tiko_CompletionProcedureKind( _
    ByRef headerLine As Const String _
) As String

    Dim As Integer inBlockComment
    Dim As Integer tokenPosition = 1
    Dim As String codeText = tiko_ProcedureCodeLine( _
        headerLine, inBlockComment _
    )

    For modifierIndex As Integer = 0 To 8
        Dim As String tokenText = UCase(tiko_ReadProcedureToken( _
            codeText, tokenPosition _
        ))
        Select Case tokenText
        Case "PRIVATE", "PUBLIC", "STATIC", "DECLARE", _
             "VIRTUAL", "ABSTRACT", "OVERRIDE", "EXTERN"
            Continue For
        Case "FUNCTION", "SUB", "PROPERTY", _
             "CONSTRUCTOR", "DESTRUCTOR", "OPERATOR"
            Return tokenText
        Case Else
            Return ""
        End Select
    Next modifierIndex

    Return ""

End Function


Private Function tiko_CompletionProcedureArity( _
    ByRef headerLine As Const String, _
    ByRef minimumArgumentCount As Integer, _
    ByRef maximumArgumentCount As Integer _
) As Integer

    Dim As Integer inBlockComment
    Dim As Integer openingPosition
    Dim As Integer closingPosition
    Dim As Integer nestingDepth
    Dim As Integer parameterCount
    Dim As Integer segmentStart
    Dim As String codeText = tiko_ProcedureCodeLine( _
        headerLine, inBlockComment _
    )
    Dim As String parameters( _
        0 To TIKO_COMPLETION_MAX_CALL_NESTING - 1 _
    )

    minimumArgumentCount = 0
    maximumArgumentCount = 0
    openingPosition = InStr(codeText, "(")
    If openingPosition = 0 Then Return 0

    For scanPosition As Integer = openingPosition To Len(codeText)
        Select Case Mid(codeText, scanPosition, 1)
        Case "("
            nestingDepth += 1
        Case ")"
            nestingDepth -= 1
            If nestingDepth = 0 Then
                closingPosition = scanPosition
                Exit For
            End If
        End Select
    Next scanPosition
    If closingPosition <= openingPosition Then Return 0

    If Trim(Mid( _
        codeText, openingPosition + 1, closingPosition - openingPosition - 1 _
    )) = "" Then Return -1

    segmentStart = openingPosition + 1
    nestingDepth = 0
    For scanPosition As Integer = segmentStart To closingPosition - 1
        Select Case Mid(codeText, scanPosition, 1)
        Case "("
            nestingDepth += 1
        Case ")"
            If nestingDepth > 0 Then nestingDepth -= 1
        Case ","
            If nestingDepth = 0 Then
                If parameterCount >= UBound(parameters) Then Return 0
                parameters(parameterCount) = Trim(Mid( _
                    codeText, segmentStart, scanPosition - segmentStart _
                ))
                If parameters(parameterCount) = "" Then Return 0
                parameterCount += 1
                segmentStart = scanPosition + 1
            End If
        End Select
    Next scanPosition

    If parameterCount >= UBound(parameters) Then Return 0
    parameters(parameterCount) = Trim(Mid( _
        codeText, segmentStart, closingPosition - segmentStart _
    ))
    If parameters(parameterCount) = "" Then Return 0
    parameterCount += 1

    Dim As Integer hasParameterArray
    For parameterIndex As Integer = 0 To parameterCount - 1
        Dim As String normalizedParameter = UCase(parameters(parameterIndex))
        For characterPosition As Integer = 0 To Len(normalizedParameter) - 1
            If normalizedParameter[characterPosition] = 9 Then _
                normalizedParameter[characterPosition] = 32
        Next characterPosition
        If InStr(" " & normalizedParameter & " ", " PARAMARRAY ") <> 0 Then
            hasParameterArray = -1
            Continue For
        End If

        maximumArgumentCount += 1
        If InStr(" " & normalizedParameter & " ", " OPTIONAL ") = 0 AndAlso _
           InStr(parameters(parameterIndex), "=") = 0 Then _
            minimumArgumentCount += 1
    Next parameterIndex

    If hasParameterArray <> 0 Then _
        maximumArgumentCount = TIKO_COMPLETION_MAX_CALL_NESTING
    Return -1

End Function


Function tiko_CompletionResolveTypeAlias( _
    ByRef typeName As Const String, ByVal aliasDepth As Integer, _
    ByVal allowIndirectAliases As Integer _
) As String

    Dim As Integer ambiguousAlias
    Dim As Integer foundAlias
    Dim As Integer foundConcreteType
    Dim As Integer incompleteScan
    Dim As Integer scannedBytes
    Dim As Integer unsupportedIndirectAlias
    Dim As String aliasTarget
    Dim As String candidateTarget
    Dim As String declaredTypeName
    Dim As String resolvedType
    Dim As String sourceText

    If typeName = "" OrElse _
       aliasDepth >= TIKO_COMPLETION_MAX_TYPE_ALIAS_DEPTH Then Return ""
    If tiko_CompletionBuiltinType(typeName) <> 0 Then Return Trim(typeName)
    allowIndirectAliases = IIf(allowIndirectAliases <> 0, -1, 0)
    If aliasDepth = 0 AndAlso tiko_CompletionTypeAliasCacheValid <> 0 AndAlso _
       LCase(tiko_CompletionTypeAliasCacheName) = LCase(typeName) AndAlso _
       tiko_CompletionTypeAliasCacheAllowsIndirect = _
           allowIndirectAliases Then _
        Return tiko_CompletionTypeAliasCacheType

    tiko_DefinitionGraphEnsure
    For fileIndex As Integer = 0 To tiko_DefinitionGraphCount() - 1
        If tiko_DefinitionGraphReadSource(fileIndex, sourceText) = 0 Then _
            Continue For
        If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then
            incompleteScan = -1
            Exit For
        End If

        Dim As Integer availableBytes = _
            TIKO_COMPLETION_MAX_SCAN_BYTES - scannedBytes
        If Len(sourceText) > availableBytes Then
            sourceText = Left(sourceText, availableBytes)
            While Len(sourceText) > 0
                If sourceText[Len(sourceText) - 1] = 10 Then Exit While
                sourceText = Left(sourceText, Len(sourceText) - 1)
            Wend
            incompleteScan = -1
        End If

        Dim As Integer inBlockComment
        Dim As Integer lineStart
        While lineStart <= Len(sourceText)
            Dim As Integer lineEnd, lineAfter
            tiko_GetLineRange(sourceText, lineStart, lineEnd, lineAfter)
            Dim As String lineText = Mid( _
                sourceText, lineStart + 1, lineEnd - lineStart _
            )
            lineText = tiko_AutoCompleteVisibleLine( _
                lineText, inBlockComment _
            )
            scannedBytes += lineAfter - lineStart

            declaredTypeName = tiko_CompletionTypeName(lineText)
            If LCase(declaredTypeName) = LCase(typeName) Then
                candidateTarget = tiko_CompletionTypeAliasTarget(lineText)
                If candidateTarget <> "" Then
                    If allowIndirectAliases = 0 AndAlso _
                       tiko_CompletionTypeAliasHasIndirectTarget(lineText) <> 0 Then
                        unsupportedIndirectAlias = -1
                    Else
                        If foundAlias = 0 Then
                            aliasTarget = candidateTarget
                            foundAlias = -1
                        Elseif LCase(candidateTarget) <> LCase(aliasTarget) Then
                            ambiguousAlias = -1
                        End If
                    End If
                Else
                    foundConcreteType = -1
                End If
            End If

            If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then
                incompleteScan = -1
                Exit While
            End If
            If lineAfter <= lineStart Then Exit While
            lineStart = lineAfter
        Wend
        If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then Exit For
    Next fileIndex

    If unsupportedIndirectAlias <> 0 OrElse ambiguousAlias <> 0 OrElse _
       (foundAlias <> 0 AndAlso foundConcreteType <> 0) OrElse _
       (foundAlias <> 0 AndAlso incompleteScan <> 0) Then
        resolvedType = ""
    Elseif foundAlias <> 0 Then
        resolvedType = tiko_CompletionResolveTypeAlias( _
            aliasTarget, aliasDepth + 1, allowIndirectAliases _
        )
    Else
        resolvedType = typeName
    End If

    If aliasDepth = 0 Then
        tiko_CompletionTypeAliasCacheName = typeName
        tiko_CompletionTypeAliasCacheType = resolvedType
        tiko_CompletionTypeAliasCacheAllowsIndirect = allowIndirectAliases
        tiko_CompletionTypeAliasCacheValid = -1
    End If
    Return resolvedType

End Function


Function tiko_CompletionFunctionReturnType( _
    ByRef callExpression As Const String, _
    ByRef contextSource As Const String, _
    ByVal cursorPosition As Integer _
) As String

    Dim As Integer ambiguousReturnType
    Dim As Integer argumentCount
    Dim As Integer callArityKnown
    Dim As Integer argumentTypesKnown = -1
    Dim As Integer foundReturnType
    Dim As Integer bestCandidateCount
    Dim As Integer bestReturnTypeAmbiguous
    Dim As Integer scannedBytes
    Dim As Integer unknownCandidateTypes
    Dim As Integer unresolvedArity
    Dim As LongInt candidateMatchScore
    Dim As LongInt bestCandidateScore
    Dim As String argumentText
    Dim As String argumentTypes( _
        0 To TIKO_COMPLETION_MAX_CALL_NESTING - 1 _
    )
    Dim As String candidateName
    Dim As String candidateType
    Dim As String candidateProcedureKind
    Dim As String cacheKey
    Dim As String bestReturnType
    Dim As String functionName
    Dim As String returnType
    Dim As String definitionSourceText

    functionName = tiko_CompletionCallName(callExpression)
    If functionName = "" Then Return ""
    callArityKnown = tiko_CompletionCallArgumentCount( _
        callExpression, argumentCount _
    )
    If callArityKnown = 0 Then unresolvedArity = -1
    If callArityKnown <> 0 Then
        For argumentIndex As Integer = 0 To argumentCount - 1
            If tiko_CompletionCallArgumentAt( _
                callExpression, argumentIndex, argumentText _
            ) = 0 Then
                argumentTypesKnown = 0
                Exit For
            End If
            argumentTypes(argumentIndex) = tiko_CompletionArgumentType( _
                contextSource, argumentText, cursorPosition _
            )
            If argumentTypes(argumentIndex) = "" Then _
                argumentTypesKnown = 0
        Next argumentIndex
    End If
    cacheKey = LCase(Trim(callExpression)) & "|" & _
        LTrim(Str(tiko_ActiveDocument)) & ":" & LTrim(Str(cursorPosition))
    If Len(cacheKey) > TIKO_COMPLETION_MAX_EXPRESSION_BYTES + 16 Then _
        Return ""
    If tiko_CompletionReturnCacheValid <> 0 AndAlso _
       tiko_CompletionReturnCacheName = cacheKey Then _
        Return tiko_CompletionReturnCacheType

    tiko_DefinitionGraphEnsure
    For fileIndex As Integer = 0 To tiko_DefinitionGraphCount() - 1
        If tiko_DefinitionGraphReadSource( _
            fileIndex, definitionSourceText _
        ) = 0 Then _
            Continue For
        If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then Exit For

        Dim As Integer availableBytes = _
            TIKO_COMPLETION_MAX_SCAN_BYTES - scannedBytes
        If Len(definitionSourceText) > availableBytes Then
            definitionSourceText = Left(definitionSourceText, availableBytes)
            While Len(definitionSourceText) > 0
                If definitionSourceText[Len(definitionSourceText) - 1] = 10 Then Exit While
                definitionSourceText = Left( _
                    definitionSourceText, Len(definitionSourceText) - 1 _
                )
            Wend
        End If

        Dim As Integer inBlockComment
        Dim As Integer inType
        Dim As Integer lineStart
        While lineStart <= Len(definitionSourceText)
            Dim As Integer lineEnd, lineAfter
            tiko_GetLineRange( _
                definitionSourceText, lineStart, lineEnd, lineAfter _
            )
            Dim As String lineText = Mid( _
                definitionSourceText, lineStart + 1, lineEnd - lineStart _
            )
            lineText = tiko_AutoCompleteVisibleLine( _
                lineText, inBlockComment _
            )
            scannedBytes += lineAfter - lineStart

            If Left(UCase(LTrim(lineText)), 8) = "END TYPE" AndAlso _
               (Len(LTrim(lineText)) = 8 OrElse _
                Asc(Mid(LTrim(lineText), 9, 1)) = 32) Then
                inType = 0
            Elseif tiko_CompletionTypeName(lineText) <> "" Then
                inType = IIf( _
                    tiko_CompletionTypeAliasTarget(lineText) = "", -1, 0 _
                )
            Elseif inType = 0 Then
                candidateName = tiko_GetFunctionName(lineText)
                If LCase(candidateName) = LCase(functionName) Then
                    candidateProcedureKind = _
                        tiko_CompletionProcedureKind(lineText)

                    Dim As Integer candidateArityMatches = 0
                    If candidateProcedureKind = "FUNCTION" OrElse _
                       candidateProcedureKind = "PROPERTY" Then
                        candidateArityMatches = -1
                    End If

                    If candidateArityMatches <> 0 Then
                        If callArityKnown = 0 Then
                            candidateArityMatches = 0
                        Else
                            Dim As Integer minimumArgumentCount
                            Dim As Integer maximumArgumentCount
                            If tiko_CompletionProcedureArity( _
                                lineText, minimumArgumentCount, _
                                maximumArgumentCount _
                            ) = 0 Then
                                unresolvedArity = -1
                                candidateArityMatches = 0
                            Elseif argumentCount < minimumArgumentCount OrElse _
                                   argumentCount > maximumArgumentCount Then
                                candidateArityMatches = 0
                            End If
                        End If
                    End If

                    If candidateArityMatches <> 0 Then
                        candidateType = tiko_CompletionHeaderReturnType(lineText)

                        If argumentTypesKnown <> 0 Then
                            candidateMatchScore = _
                                tiko_CompletionProcedureMatchScore( _
                                    argumentTypes(), argumentCount, _
                                    callExpression, lineText _
                                )
                            If candidateMatchScore > 0 Then
                                If candidateMatchScore > bestCandidateScore Then
                                    bestCandidateScore = candidateMatchScore
                                    bestCandidateCount = 1
                                    bestReturnType = candidateType
                                    bestReturnTypeAmbiguous = IIf( _
                                        candidateType = "", -1, 0 _
                                    )
                                Elseif candidateMatchScore = bestCandidateScore Then
                                    bestCandidateCount += 1
                                    If candidateType = "" OrElse _
                                       bestReturnType = "" OrElse _
                                       LCase(bestReturnType) <> _
                                           LCase(candidateType) Then
                                        bestReturnTypeAmbiguous = -1
                                    End If
                                End If
                            Elseif candidateMatchScore < 0 Then
                                unknownCandidateTypes = -1
                            End If
                        End If

                        /'
                            An arity-compatible overload without AS may use a
                            suffix or default type. Keep its type unresolved
                            instead of borrowing another overload's TYPE.
                        '/
                        If candidateProcedureKind = "FUNCTION" AndAlso _
                           candidateType = "" Then
                            ambiguousReturnType = -1
                        End If

                        If candidateType <> "" Then
                            If foundReturnType = 0 Then
                                returnType = candidateType
                                foundReturnType = -1
                            Elseif LCase(candidateType) <> LCase(returnType) Then
                                ambiguousReturnType = -1
                            End If
                        End If
                    End If
                End If
            End If

            If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES OrElse _
               lineAfter <= lineStart Then Exit While
            lineStart = lineAfter
        Wend
        If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then Exit For
    Next fileIndex

    If argumentTypesKnown <> 0 Then
        If bestCandidateScore <= 0 OrElse bestCandidateCount = 0 OrElse _
           (unknownCandidateTypes <> 0 AndAlso _
            bestCandidateScore <> _
                CLngInt(argumentCount) * _
                    TIKO_COMPLETION_FB_FULL_MATCH_SCORE) OrElse _
           unresolvedArity <> 0 OrElse _
           bestReturnTypeAmbiguous <> 0 OrElse bestReturnType = "" Then
            returnType = ""
        Else
            returnType = bestReturnType
        End If
    Elseif ambiguousReturnType <> 0 OrElse unresolvedArity <> 0 Then
        returnType = ""
    End If
    tiko_CompletionReturnCacheName = cacheKey
    tiko_CompletionReturnCacheType = returnType
    tiko_CompletionReturnCacheValid = -1
    Return returnType

End Function


Private Function tiko_CompletionMethodReturnType( _
    ByRef receiverType As Const String, _
    ByRef methodName As Const String, _
    ByVal inheritanceDepth As Integer, _
    ByRef callExpression As Const String, _
    ByRef contextSource As Const String, _
    ByVal cursorPosition As Integer _
) As String

    Dim As Integer ambiguousReturnType
    Dim As Integer argumentCount
    Dim As Integer callArityKnown
    Dim As Integer argumentTypesKnown = -1
    Dim As Integer foundMethod
    Dim As Integer foundMethodDeclaration
    Dim As Integer bestCandidateCount
    Dim As Integer bestReturnTypeAmbiguous
    Dim As Integer scannedBytes
    Dim As Integer unknownCandidateTypes
    Dim As Integer unresolvedArity
    Dim As LongInt candidateMatchScore
    Dim As LongInt bestCandidateScore
    Dim As String argumentText
    Dim As String argumentTypes( _
        0 To TIKO_COMPLETION_MAX_CALL_NESTING - 1 _
    )
    Dim As String baseType
    Dim As String cacheKey
    Dim As String canonicalReceiverType
    Dim As String candidateType
    Dim As String bestReturnType
    Dim As String returnType
    Dim As String sourceText

    If receiverType = "" OrElse methodName = "" OrElse _
       inheritanceDepth >= TIKO_COMPLETION_MAX_INHERITANCE Then Return ""

    canonicalReceiverType = tiko_CompletionResolveTypeAlias( _
        receiverType, 0, -1 _
    )
    If canonicalReceiverType = "" Then Return ""

    callArityKnown = tiko_CompletionCallArgumentCount( _
        callExpression, argumentCount _
    )
    If callArityKnown = 0 Then
        If callExpression <> "" AndAlso _
           tiko_CompletionReadIdentifier(callExpression, 1) = callExpression Then
            callArityKnown = -1
            argumentCount = 0
        Else
            unresolvedArity = -1
        End If
    End If

    If callArityKnown <> 0 Then
        For argumentIndex As Integer = 0 To argumentCount - 1
            If tiko_CompletionCallArgumentAt( _
                callExpression, argumentIndex, argumentText _
            ) = 0 Then
                argumentTypesKnown = 0
                Exit For
            End If
            argumentTypes(argumentIndex) = tiko_CompletionArgumentType( _
                contextSource, argumentText, cursorPosition _
            )
            If argumentTypes(argumentIndex) = "" Then _
                argumentTypesKnown = 0
        Next argumentIndex
    End If

    cacheKey = LCase(canonicalReceiverType) & "." & LCase(methodName) & _
        "|" & LCase(Trim(callExpression)) & "|" & _
        LTrim(Str(tiko_ActiveDocument)) & ":" & LTrim(Str(cursorPosition))
    If Len(cacheKey) > TIKO_COMPLETION_MAX_EXPRESSION_BYTES + _
       (TIKO_COMPLETION_MAX_NAME_BYTES * 2) + 16 Then _
        Return ""
    If tiko_CompletionMethodReturnCacheValid <> 0 AndAlso _
       tiko_CompletionMethodReturnCacheKey = cacheKey Then _
        Return tiko_CompletionMethodReturnCacheType

    tiko_DefinitionGraphEnsure
    For fileIndex As Integer = 0 To tiko_DefinitionGraphCount() - 1
        If tiko_DefinitionGraphReadSource(fileIndex, sourceText) = 0 Then _
            Continue For
        If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then Exit For

        Dim As Integer availableBytes = _
            TIKO_COMPLETION_MAX_SCAN_BYTES - scannedBytes
        If Len(sourceText) > availableBytes Then
            sourceText = Left(sourceText, availableBytes)
            While Len(sourceText) > 0
                If sourceText[Len(sourceText) - 1] = 10 Then Exit While
                sourceText = Left(sourceText, Len(sourceText) - 1)
            Wend
        End If

        Dim As Integer inBlockComment
        Dim As Integer inTargetType
        Dim As Integer lineStart
        While lineStart <= Len(sourceText)
            Dim As Integer lineEnd, lineAfter
            tiko_GetLineRange(sourceText, lineStart, lineEnd, lineAfter)
            Dim As String lineText = Mid( _
                sourceText, lineStart + 1, lineEnd - lineStart _
            )
            lineText = tiko_AutoCompleteVisibleLine( _
                lineText, inBlockComment _
            )
            scannedBytes += lineAfter - lineStart

            If Left(UCase(LTrim(lineText)), 8) = "END TYPE" AndAlso _
               (Len(LTrim(lineText)) = 8 OrElse _
                Asc(Mid(LTrim(lineText), 9, 1)) = 32) Then
                inTargetType = 0
            Elseif tiko_CompletionTypeName(lineText) <> "" Then
                If tiko_CompletionTypeAliasTarget(lineText) <> "" Then
                    inTargetType = 0
                Else
                    inTargetType = IIf( _
                        LCase(tiko_CompletionTypeName(lineText)) = _
                            LCase(canonicalReceiverType), _
                        -1, 0 _
                    )
                    If inTargetType <> 0 Then _
                        baseType = tiko_CompletionExtendsName(lineText)
                End If
            Elseif inTargetType <> 0 Then
                If LCase(tiko_GetFunctionName(lineText)) = _
                   LCase(methodName) Then
                    Dim As String procedureKind = _
                        tiko_CompletionProcedureKind(lineText)
                    Dim As Integer candidateArityMatches = 0

                    If procedureKind = "SUB" OrElse _
                       procedureKind = "FUNCTION" OrElse _
                       procedureKind = "PROPERTY" Then
                        candidateArityMatches = -1
                    End If

                    If candidateArityMatches <> 0 Then
                        If callArityKnown = 0 Then
                            unresolvedArity = -1
                            candidateArityMatches = 0
                        Else
                            Dim As Integer minimumArgumentCount
                            Dim As Integer maximumArgumentCount
                            If tiko_CompletionProcedureArity( _
                                lineText, minimumArgumentCount, _
                                maximumArgumentCount _
                            ) = 0 Then
                                unresolvedArity = -1
                                candidateArityMatches = 0
                            Elseif argumentCount < minimumArgumentCount OrElse _
                                   argumentCount > maximumArgumentCount Then
                                candidateArityMatches = 0
                            End If
                        End If
                    End If

                    If candidateArityMatches <> 0 Then
                        foundMethodDeclaration = -1
                        candidateType = ""
                        If procedureKind <> "SUB" Then _
                            candidateType = _
                                tiko_CompletionHeaderReturnType(lineText)

                        If argumentTypesKnown <> 0 Then
                            candidateMatchScore = _
                                tiko_CompletionProcedureMatchScore( _
                                    argumentTypes(), argumentCount, _
                                    callExpression, lineText _
                                )
                            If candidateMatchScore > 0 Then
                                If candidateMatchScore > bestCandidateScore Then
                                    bestCandidateScore = candidateMatchScore
                                    bestCandidateCount = 1
                                    bestReturnType = candidateType
                                    bestReturnTypeAmbiguous = IIf( _
                                        candidateType = "", -1, 0 _
                                    )
                                Elseif candidateMatchScore = bestCandidateScore Then
                                    bestCandidateCount += 1
                                    If candidateType = "" OrElse _
                                       bestReturnType = "" OrElse _
                                       LCase(bestReturnType) <> _
                                           LCase(candidateType) Then
                                        bestReturnTypeAmbiguous = -1
                                    End If
                                End If
                            Elseif candidateMatchScore < 0 Then
                                unknownCandidateTypes = -1
                            End If
                        End If

                        If procedureKind <> "SUB" Then
                            If candidateType = "" Then
                                ambiguousReturnType = -1
                            Elseif foundMethod = 0 Then
                                returnType = candidateType
                                foundMethod = -1
                            Elseif LCase(candidateType) <> LCase(returnType) Then
                                ambiguousReturnType = -1
                            End If
                        End If
                    End If
                End If
            End If

            If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES OrElse _
               lineAfter <= lineStart Then Exit While
            lineStart = lineAfter
        Wend

        If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then Exit For
    Next fileIndex

    If argumentTypesKnown <> 0 Then
        If bestCandidateScore > 0 Then
            If bestCandidateCount = 0 OrElse _
               (unknownCandidateTypes <> 0 AndAlso _
                bestCandidateScore <> _
                    CLngInt(argumentCount) * _
                        TIKO_COMPLETION_FB_FULL_MATCH_SCORE) OrElse _
               unresolvedArity <> 0 OrElse _
               bestReturnTypeAmbiguous <> 0 OrElse bestReturnType = "" Then
                returnType = ""
            Else
                returnType = bestReturnType
            End If
        Elseif unknownCandidateTypes <> 0 OrElse unresolvedArity <> 0 Then
            returnType = ""
        Elseif foundMethodDeclaration = 0 AndAlso baseType <> "" Then
            returnType = tiko_CompletionMethodReturnType( _
                baseType, methodName, inheritanceDepth + 1, callExpression, _
                contextSource, cursorPosition _
            )
        Else
            returnType = ""
        End If
    Elseif ambiguousReturnType <> 0 OrElse unresolvedArity <> 0 Then
        returnType = ""
    Elseif foundMethod = 0 AndAlso foundMethodDeclaration = 0 AndAlso _
           baseType <> "" Then
        returnType = tiko_CompletionMethodReturnType( _
            baseType, methodName, inheritanceDepth + 1, callExpression, _
            contextSource, cursorPosition _
        )
    End If

    tiko_CompletionMethodReturnCacheKey = cacheKey
    tiko_CompletionMethodReturnCacheType = returnType
    tiko_CompletionMethodReturnCacheValid = -1
    Return returnType

End Function


Private Function tiko_CompletionFieldTypeFromLine( _
    ByRef fieldLine As Const String, _
    ByRef fieldName As Const String, _
    ByRef fieldFound As Integer _
) As String

    Dim As Integer declarationIsShared
    Dim As Integer tokenPosition
    Dim As String declarationText = Trim(fieldLine)
    Dim As String firstToken

    fieldFound = 0
    If declarationText = "" OrElse _
       tiko_GetFunctionName(declarationText) <> "" Then Return ""

    /'
        TYPE members use the same AS and comma declaration forms as DIM
        statements, but FreeBASIC omits DIM inside the TYPE block. Strip only
        access modifiers, then reuse the local declaration parser so arrays,
        grouped names, and AS-before-name declarations follow one rule.
    '/
    While declarationText <> ""
        tokenPosition = 1
        firstToken = UCase(tiko_CompletionReadIdentifier( _
            declarationText, tokenPosition _
        ))
        If firstToken <> "PRIVATE" AndAlso firstToken <> "PUBLIC" Then _
            Exit While
        declarationText = LTrim(Mid(declarationText, Len(firstToken) + 1))
    Wend
    If declarationText = "" Then Return ""

    Return tiko_CompletionDeclaredVariableType( _
        "DIM " & declarationText, fieldName, fieldFound, _
        declarationIsShared _
    )

End Function


Private Function tiko_CompletionFieldReturnType( _
    ByRef receiverType As Const String, _
    ByRef fieldName As Const String, _
    ByVal inheritanceDepth As Integer, _
    ByRef fieldFound As Integer _
) As String

    Dim As Integer ambiguousFieldType
    Dim As Integer fieldDefinitionCount
    Dim As Integer incompleteScan
    Dim As Integer scannedBytes
    Dim As Integer targetTypeCount
    Dim As String baseType
    Dim As String cacheKey
    Dim As String candidateBaseType
    Dim As String candidateType
    Dim As String canonicalReceiverType
    Dim As String fieldType
    Dim As String sourceText

    fieldFound = 0
    If receiverType = "" OrElse fieldName = "" Then Return ""
    If inheritanceDepth >= TIKO_COMPLETION_MAX_INHERITANCE Then Return ""

    canonicalReceiverType = tiko_CompletionResolveTypeAlias( _
        receiverType, 0, -1 _
    )
    If canonicalReceiverType = "" Then Return ""

    cacheKey = LCase(canonicalReceiverType) & "." & LCase(fieldName)
    If Len(cacheKey) > (TIKO_COMPLETION_MAX_NAME_BYTES * 2) + 1 Then _
        Return ""
    If tiko_CompletionFieldReturnCacheValid <> 0 AndAlso _
       tiko_CompletionFieldReturnCacheKey = cacheKey Then
        fieldFound = tiko_CompletionFieldReturnCacheFound
        Return tiko_CompletionFieldReturnCacheType
    End If

    tiko_DefinitionGraphEnsure
    For fileIndex As Integer = 0 To tiko_DefinitionGraphCount() - 1
        If tiko_DefinitionGraphReadSource(fileIndex, sourceText) = 0 Then _
            Continue For
        If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then
            incompleteScan = -1
            Exit For
        End If

        Dim As Integer availableBytes = _
            TIKO_COMPLETION_MAX_SCAN_BYTES - scannedBytes
        If Len(sourceText) > availableBytes Then
            sourceText = Left(sourceText, availableBytes)
            While Len(sourceText) > 0
                If sourceText[Len(sourceText) - 1] = 10 Then Exit While
                sourceText = Left(sourceText, Len(sourceText) - 1)
            Wend
            incompleteScan = -1
        End If

        Dim As Integer inBlockComment
        Dim As Integer inTargetType
        Dim As Integer lineStart
        While lineStart <= Len(sourceText)
            Dim As Integer lineEnd, lineAfter
            tiko_GetLineRange(sourceText, lineStart, lineEnd, lineAfter)
            Dim As String lineText = Mid( _
                sourceText, lineStart + 1, lineEnd - lineStart _
            )
            lineText = tiko_AutoCompleteVisibleLine( _
                lineText, inBlockComment _
            )
            scannedBytes += lineAfter - lineStart

            If Left(UCase(LTrim(lineText)), 8) = "END TYPE" AndAlso _
               (Len(LTrim(lineText)) = 8 OrElse _
                Asc(Mid(LTrim(lineText), 9, 1)) = 32) Then
                inTargetType = 0
            Elseif tiko_CompletionTypeName(lineText) <> "" Then
                If tiko_CompletionTypeAliasTarget(lineText) <> "" Then
                    inTargetType = 0
                Else
                    inTargetType = IIf( _
                        LCase(tiko_CompletionTypeName(lineText)) = _
                            LCase(canonicalReceiverType), _
                        -1, 0 _
                    )
                    If inTargetType <> 0 Then
                        targetTypeCount += 1
                        candidateBaseType = _
                            tiko_CompletionExtendsName(lineText)
                        If targetTypeCount = 1 Then
                            baseType = candidateBaseType
                        Elseif LCase(baseType) <> _
                               LCase(candidateBaseType) Then
                            ambiguousFieldType = -1
                        End If
                    End If
                End If
            Elseif inTargetType <> 0 Then
                Dim As Integer candidateFieldFound
                candidateType = tiko_CompletionFieldTypeFromLine( _
                    lineText, fieldName, candidateFieldFound _
                )
                If candidateFieldFound <> 0 Then
                    fieldDefinitionCount += 1
                    fieldFound = -1
                    If candidateType = "" Then
                        ambiguousFieldType = -1
                    Elseif fieldType = "" Then
                        fieldType = candidateType
                    Elseif LCase(candidateType) <> LCase(fieldType) Then
                        ambiguousFieldType = -1
                    End If
                End If
            End If

            If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then
                incompleteScan = -1
                Exit While
            End If
            If lineAfter <= lineStart Then Exit While
            lineStart = lineAfter
        Wend
        If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then Exit For
    Next fileIndex

    If targetTypeCount > 1 AndAlso _
       fieldDefinitionCount <> targetTypeCount Then _
        ambiguousFieldType = -1
    If ambiguousFieldType <> 0 OrElse _
       (incompleteScan <> 0 AndAlso targetTypeCount > 0) Then
        fieldFound = -1
        fieldType = ""
    Elseif fieldDefinitionCount = 0 AndAlso baseType <> "" Then
        fieldType = tiko_CompletionFieldReturnType( _
            baseType, fieldName, inheritanceDepth + 1, fieldFound _
        )
    End If

    tiko_CompletionFieldReturnCacheKey = cacheKey
    tiko_CompletionFieldReturnCacheType = fieldType
    tiko_CompletionFieldReturnCacheFound = fieldFound
    tiko_CompletionFieldReturnCacheValid = -1
    Return fieldType

End Function


Function tiko_CompletionReceiverType( _
    ByRef sourceText As Const String, _
    ByRef receiver As Const String, _
    ByVal cursorPosition As Integer _
) As String

    Dim As Integer inBlockComment
    Dim As Integer declarationFound
    Dim As Integer procedureHeader
    Dim As Integer procedureEnd
    Dim As Integer bodyStart
    Dim As Integer scannedBytes
    Dim As String procedureKind
    Dim As String receiverType
    Dim As String receiverName = receiver
    Dim As String functionCallName = tiko_CompletionCallName(receiver)

    If receiver = "" Then Return ""
    If functionCallName <> "" Then receiverName = functionCallName
    If cursorPosition < 0 Then cursorPosition = Len(sourceText)
    If cursorPosition > Len(sourceText) Then cursorPosition = Len(sourceText)

    ' A local shadows a parameter or global with the same name. Only local
    ' declarations before the caret participate in this source-text lookup.
    tiko_FindFoldAtPosition( _
        sourceText, cursorPosition, procedureHeader, procedureEnd, procedureKind _
    )
    If procedureHeader >= 0 AndAlso procedureEnd > procedureHeader Then
        Dim As Integer headerEnd, headerAfter
        tiko_GetLineRange( _
            sourceText, procedureHeader, headerEnd, headerAfter _
        )
        bodyStart = headerAfter
        Dim As Integer scanPosition
        While scanPosition <= Len(sourceText) AndAlso scanPosition < cursorPosition
            Dim As Integer lineEnd, lineAfter
            tiko_GetLineRange(sourceText, scanPosition, lineEnd, lineAfter)
            Dim As String lineText = Mid( _
                sourceText, scanPosition + 1, lineEnd - scanPosition _
            )
            Dim As String visibleLine = tiko_AutoCompleteVisibleLine( _
                lineText, inBlockComment _
            )

            If scanPosition >= bodyStart AndAlso _
               scanPosition < procedureEnd Then
                If cursorPosition < lineEnd Then
                    visibleLine = Left(visibleLine, cursorPosition - scanPosition)
                End If
                Dim As Integer declarationPresent
                Dim As Integer declarationIsShared
                Dim As String declaredType = _
                    tiko_CompletionDeclaredVariableType( _
                        visibleLine, receiverName, declarationPresent, _
                        declarationIsShared _
                    )
                If declarationPresent <> 0 AndAlso declarationIsShared = 0 Then
                    declarationFound = -1
                    receiverType = declaredType
                End If
            End If

            If lineAfter <= scanPosition Then Exit While
            scanPosition = lineAfter
        Wend
        If declarationFound <> 0 Then Return receiverType

        Dim As String headerLine = Mid( _
            sourceText, procedureHeader + 1, headerEnd - procedureHeader _
        )
        receiverType = tiko_CompletionParameterType( _
            headerLine, receiverName, declarationFound _
        )
        If declarationFound <> 0 Then Return receiverType
    End If

    receiverType = tiko_CompletionGlobalReceiverType( _
        sourceText, receiverName, declarationFound, scannedBytes _
    )
    If declarationFound <> 0 Then Return receiverType

    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If documentIndex = tiko_ActiveDocument Then Continue For
        receiverType = tiko_CompletionGlobalReceiverType( _
            tiko_Documents(documentIndex).text, receiverName, _
            declarationFound, scannedBytes _
        )
        If declarationFound <> 0 Then Return receiverType
        If scannedBytes >= TIKO_COMPLETION_MAX_SCAN_BYTES Then Exit For
    Next documentIndex

    If functionCallName <> "" Then _
        Return tiko_CompletionFunctionReturnType( _
            receiver, sourceText, cursorPosition _
        )

    Return ""

End Function


Function tiko_CompletionExpressionStart( _
    ByRef expressionText As Const String _
) As Integer

    Dim As Integer expressionStart = 1
    Dim As Integer inBlockComment
    Dim As Integer inString
    Dim As Integer nestingDepth

    For scanPosition As Integer = 1 To Len(expressionText)
        Dim As Integer characterCode = Asc(Mid( _
            expressionText, scanPosition, 1 _
        ))
        Dim As Integer nextCode
        If scanPosition < Len(expressionText) Then _
            nextCode = Asc(Mid(expressionText, scanPosition + 1, 1))

        If inBlockComment <> 0 Then
            If characterCode = 39 AndAlso nextCode = 47 Then
                inBlockComment = 0
                scanPosition += 1
            End If
            Continue For
        End If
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

        If characterCode = 47 AndAlso nextCode = 39 Then
            inBlockComment = -1
            scanPosition += 1
            Continue For
        End If
        If characterCode = 39 Then Return Len(expressionText) + 1
        If characterCode = 34 Then
            inString = -1
        Elseif characterCode = 40 Then
            If nestingDepth >= TIKO_COMPLETION_MAX_CALL_NESTING Then _
                Return Len(expressionText) + 1
            nestingDepth += 1
        Elseif characterCode = 41 AndAlso nestingDepth > 0 Then
            nestingDepth -= 1
        Elseif nestingDepth = 0 Then
            If characterCode = 32 OrElse characterCode = 9 Then
                Dim As Integer previousPosition = scanPosition - 1
                Dim As Integer nextPosition = scanPosition + 1
                While previousPosition > 0 AndAlso _
                      (Asc(Mid(expressionText, previousPosition, 1)) = 32 OrElse _
                       Asc(Mid(expressionText, previousPosition, 1)) = 9)
                    previousPosition -= 1
                Wend
                While nextPosition <= Len(expressionText) AndAlso _
                      (Asc(Mid(expressionText, nextPosition, 1)) = 32 OrElse _
                       Asc(Mid(expressionText, nextPosition, 1)) = 9)
                    nextPosition += 1
                Wend

                If previousPosition > 0 AndAlso _
                   nextPosition <= Len(expressionText) Then
                    Dim As Integer previousCode = Asc(Mid( _
                        expressionText, previousPosition, 1 _
                    ))
                    Dim As Integer nextCharacterCode = Asc(Mid( _
                        expressionText, nextPosition, 1 _
                    ))
                    Dim As Integer previousWordStart = previousPosition
                    Dim As String previousWord
                    Dim As Integer whitespaceStartsExpression = -1

                    While previousWordStart > 0
                        If tiko_CompletionIsIdentifierCharacter( _
                            Asc(Mid(expressionText, previousWordStart, 1)) _
                        ) = 0 Then Exit While
                        previousWordStart -= 1
                    Wend
                    previousWord = UCase(Mid( _
                        expressionText, previousWordStart + 1, _
                        previousPosition - previousWordStart _
                    ))
                    If nextCharacterCode = 40 Then
                        Select Case previousWord
                        Case "IF", "THEN", "ELSE", "RETURN", "PRINT", _
                             "WITH", "WHILE", "UNTIL", "SELECT", "CASE", _
                             "FOR", "DO", "LOOP", "CALL"
                        Case Else
                            whitespaceStartsExpression = 0
                        End Select
                    End If

                    If previousCode <> 46 AndAlso previousCode <> 62 AndAlso _
                       nextCharacterCode <> 46 AndAlso _
                       nextCharacterCode <> 45 AndAlso _
                       (nextCharacterCode <> 40 OrElse _
                        whitespaceStartsExpression <> 0) Then
                        expressionStart = nextPosition
                    End If
                Elseif previousPosition = 0 AndAlso _
                       nextPosition <= Len(expressionText) Then
                    expressionStart = nextPosition
                Elseif nextPosition > Len(expressionText) Then
                    expressionStart = nextPosition
                End If
            Elseif characterCode = 45 AndAlso nextCode = 62 Then
                scanPosition += 1
            Elseif characterCode = 61 OrElse characterCode = 43 OrElse _
                   characterCode = 42 OrElse characterCode = 47 OrElse _
                   characterCode = 92 OrElse characterCode = 94 OrElse _
                   characterCode = 38 OrElse characterCode = 44 OrElse _
                   characterCode = 59 OrElse characterCode = 58 OrElse _
                   characterCode = 60 OrElse characterCode = 63 Then
                expressionStart = scanPosition + 1
            Elseif characterCode = 45 Then
                expressionStart = scanPosition + 1
            End If
        End If
    Next scanPosition

    Return expressionStart

End Function


Function tiko_CompletionUnwrapParentheses( _
    ByVal expressionText As String _
) As String

    While Len(expressionText) >= 2 AndAlso _
          Left(expressionText, 1) = "(" AndAlso _
          Right(expressionText, 1) = ")"
        Dim As Integer inString
        Dim As Integer nestingDepth
        Dim As Integer outerPair = -1

        For scanPosition As Integer = 1 To Len(expressionText)
            Dim As String characterText = Mid( _
                expressionText, scanPosition, 1 _
            )
            If characterText = Chr(34) Then
                If inString <> 0 AndAlso _
                   scanPosition < Len(expressionText) AndAlso _
                   Mid(expressionText, scanPosition + 1, 1) = Chr(34) Then
                    scanPosition += 1
                Else
                    inString = IIf(inString <> 0, 0, -1)
                End If
            Elseif inString = 0 Then
                If characterText = "(" Then
                    If nestingDepth >= TIKO_COMPLETION_MAX_CALL_NESTING Then
                        outerPair = 0
                        Exit For
                    End If
                    nestingDepth += 1
                Elseif characterText = ")" Then
                    nestingDepth -= 1
                    If nestingDepth = 0 Then
                        outerPair = IIf( _
                            scanPosition = Len(expressionText), -1, 0 _
                        )
                        Exit For
                    End If
                End If
            End If
        Next scanPosition

        If outerPair = 0 Then Exit While
        expressionText = Trim(Mid(expressionText, 2, Len(expressionText) - 2))
    Wend

    Return expressionText

End Function


Function tiko_CompletionExpressionType( _
    ByRef sourceText As Const String, _
    ByVal expressionText As String, _
    ByVal cursorPosition As Integer, _
    ByVal allowIndirectAliases As Integer _
) As String

    Dim As Integer componentStart = 1
    Dim As Integer componentCount
    Dim As Integer inString
    Dim As Integer nestingDepth
    Dim As String receiverType
    Dim As String componentName
    Dim As String callName
    Dim As String fieldType
    Dim As String components(0 To TIKO_COMPLETION_MAX_MEMBER_CHAIN - 1)

    If Len(expressionText) = 0 OrElse _
       Len(expressionText) > TIKO_COMPLETION_MAX_EXPRESSION_BYTES Then _
        Return ""
    expressionText = tiko_CompletionUnwrapParentheses(Trim(expressionText))
    componentStart = tiko_CompletionExpressionStart(expressionText)
    If componentStart > Len(expressionText) Then Return ""
    expressionText = Trim(Mid(expressionText, componentStart))
    If expressionText = "" Then Return ""

    /'
        Split only at member operators outside calls and strings. This keeps
        arguments such as Make("a.b").Child() intact while following the same
        dot and pointer chain that the legacy TYPE resolver walks.
    '/
    componentStart = 1
    For scanPosition As Integer = 1 To Len(expressionText)
        Dim As Integer characterCode = Asc(Mid( _
            expressionText, scanPosition, 1 _
        ))
        Dim As Integer nextCode
        If scanPosition < Len(expressionText) Then _
            nextCode = Asc(Mid(expressionText, scanPosition + 1, 1))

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
        If characterCode = 34 Then
            inString = -1
        Elseif characterCode = 40 Then
            If nestingDepth >= TIKO_COMPLETION_MAX_CALL_NESTING Then _
                Return ""
            nestingDepth += 1
        Elseif characterCode = 41 Then
            If nestingDepth <= 0 Then Return ""
            nestingDepth -= 1
        Elseif nestingDepth = 0 AndAlso _
               (characterCode = 46 OrElse _
                (characterCode = 45 AndAlso nextCode = 62)) Then
            If componentCount >= UBound(components) Then Return ""
            components(componentCount) = Trim(Mid( _
                expressionText, componentStart, scanPosition - componentStart _
            ))
            componentCount += 1
            If characterCode = 45 Then scanPosition += 1
            componentStart = scanPosition + 1
        End If
    Next scanPosition

    If inString <> 0 OrElse nestingDepth <> 0 OrElse _
       componentCount > UBound(components) Then Return ""
    components(componentCount) = Trim(Mid(expressionText, componentStart))
    componentCount += 1
    If components(0) = "" Then Return ""

    receiverType = tiko_CompletionReceiverType( _
        sourceText, components(0), cursorPosition _
    )
    receiverType = tiko_CompletionResolveTypeAlias( _
        receiverType, 0, allowIndirectAliases _
    )
    If componentCount = 1 Then Return receiverType
    If receiverType = "" Then Return ""

    For componentIndex As Integer = 1 To componentCount - 1
        Dim As String componentExpression = components(componentIndex)
        componentName = componentExpression
        callName = tiko_CompletionCallName(componentName)
        If callName <> "" Then
            componentName = callName
        Elseif tiko_CompletionReadIdentifier(componentName, 1) <> _
               componentName Then
            Return ""
        End If

        Dim As Integer fieldFound
        fieldType = tiko_CompletionFieldReturnType( _
            receiverType, componentName, 0, fieldFound _
        )
        If fieldFound <> 0 Then
            If fieldType = "" Then Return ""
            receiverType = fieldType
        Else
            receiverType = tiko_CompletionMethodReturnType( _
                receiverType, componentName, 0, componentExpression, _
                sourceText, cursorPosition _
            )
        End If
        receiverType = tiko_CompletionResolveTypeAlias( _
            receiverType, 0, allowIndirectAliases _
        )
        If receiverType = "" Then Return ""
    Next componentIndex

    Return receiverType

End Function


Private Function tiko_CompletionMemberExpressionType( _
    ByRef sourceText As Const String, _
    ByVal lineStart As Integer, _
    ByVal expressionEnd As Integer, _
    ByVal cursorPosition As Integer _
) As String

    If lineStart < 0 OrElse expressionEnd <= lineStart OrElse _
       expressionEnd > Len(sourceText) Then Return ""

    Return tiko_CompletionExpressionType( _
        sourceText, Mid(sourceText, lineStart + 1, expressionEnd - lineStart), _
        cursorPosition, -1 _
    )

End Function


Private Function tiko_CompletionWithReceiver( _
    ByRef sourceText As Const String, ByVal position As Integer _
) As String

    Dim As String withNames(0 To TIKO_COMPLETION_MAX_WITH_DEPTH - 1)
    Dim As Integer withDepth = -1
    Dim As Integer inBlockComment
    Dim As Integer lineStart

    If position < 0 Then Return ""
    If position > Len(sourceText) Then position = Len(sourceText)

    While lineStart <= position
        Dim As Integer lineEnd, lineAfter
        tiko_GetLineRange(sourceText, lineStart, lineEnd, lineAfter)
        If lineEnd > position Then lineEnd = position
        Dim As String lineText = Mid( _
            sourceText, lineStart + 1, lineEnd - lineStart _
        )
        lineText = tiko_AutoCompleteVisibleLine(lineText, inBlockComment)
        Dim As String normalizedLine = tiko_NormalizeAutoCompleteLine(lineText)

        If Left(normalizedLine, 8) = "END WITH" Then
            If withDepth >= 0 Then withDepth -= 1
        Elseif Left(normalizedLine, 5) = "WITH " Then
            If withDepth < UBound(withNames) Then
                Dim As Integer receiverPosition = 1
                tiko_CompletionSkipWhitespace(lineText, receiverPosition)
                receiverPosition += Len("WITH")
                tiko_CompletionSkipWhitespace(lineText, receiverPosition)
                withDepth += 1
                withNames(withDepth) = Trim(Mid(lineText, receiverPosition))
            End If
        End If

        If lineAfter <= lineStart OrElse lineEnd >= position Then Exit While
        lineStart = lineAfter
    Wend

    If withDepth >= 0 Then Return withNames(withDepth)
    Return ""

End Function


' -------------------------------------------------------------------------
' Completion popup geometry and selection
' -------------------------------------------------------------------------

Private Sub tiko_CompletionSetPopupPosition( _
    ByRef textData As TextBoxData, _
    ByRef candidates As TikoCompletionList _
)

    If tiko_Editor = 0 OrElse tiko_CompletionPopup = 0 Then Exit Sub

    Dim As Integer screenHeight, screenWidth
    Dim As Integer cursorLine = tiko_LineNumberAt( _
        textData.text, textData.cursor_pos _
    ) - 1
    Dim As Integer rowCount = candidates.count
    Dim As Integer popupWidth = TIKO_COMPLETION_MIN_POPUP_WIDTH
    Dim As Integer popupHeight
    Dim As Integer lineStart = tiko_LineStartAt( _
        textData.text, textData.cursor_pos _
    )
    Dim As String linePrefix = Mid( _
        textData.text, lineStart + 1, textData.cursor_pos - lineStart _
    )
    Dim As Integer popupX = tiko_Editor->ax + _
        TIKO_COMPLETION_TEXT_PADDING_X + _
        textData.line_number_gutter_width + backend_GetTextWidth(linePrefix) - _
        textData.scroll_offset
    Dim As Integer cursorY = tiko_Editor->ay + _
        TIKO_COMPLETION_TEXT_PADDING_Y + _
        (cursorLine - textData.v_scroll) * _
            TIKO_COMPLETION_EDITOR_LINE_HEIGHT
    Dim As Integer popupY = cursorY + _
        TIKO_COMPLETION_EDITOR_LINE_HEIGHT + TIKO_COMPLETION_POPUP_CARET_GAP

    If rowCount > TIKO_COMPLETION_VISIBLE_ROWS Then _
        rowCount = TIKO_COMPLETION_VISIBLE_ROWS
    If rowCount < 1 Then Return
    popupHeight = rowCount * TIKO_COMPLETION_ROW_HEIGHT

    For itemIndex As Integer = 0 To candidates.count - 1
        Dim As Integer measuredWidth = _
            backend_GetTextWidth(candidates.items(itemIndex)) + _
            TIKO_COMPLETION_POPUP_WIDTH_PADDING
        If measuredWidth > popupWidth Then popupWidth = measuredWidth
    Next itemIndex
    If popupWidth > TIKO_COMPLETION_MAX_POPUP_WIDTH Then _
        popupWidth = TIKO_COMPLETION_MAX_POPUP_WIDTH

    backend_GetSize screenWidth, screenHeight
    If popupWidth > screenWidth Then popupWidth = screenWidth
    If popupX + popupWidth > screenWidth Then popupX = screenWidth - popupWidth
    If popupX < 0 Then popupX = 0
    If popupY + popupHeight > screenHeight Then _
        popupY = cursorY - popupHeight - TIKO_COMPLETION_POPUP_CARET_GAP
    If popupY < 0 Then popupY = 0

    tiko_CompletionPopup->x = popupX
    tiko_CompletionPopup->y = popupY
    tiko_CompletionPopup->w = popupWidth
    tiko_CompletionPopup->h = popupHeight

End Sub


Sub tiko_CompletionClose()

    If tiko_CompletionPopup <> 0 Then tiko_CompletionPopup->visible = 0
    tiko_CompletionMode = 0
    tiko_CompletionPointerDown = 0
    tiko_CompletionPointerIndex = -1

End Sub


Private Function tiko_CompletionAccept() As Integer

    Dim As TextBoxData Ptr textData
    Dim As ListBoxData Ptr listData
    Dim As String candidateName
    Dim As String replacementText
    Dim As Integer selectedIndex
    Dim As Integer newCursor

    If tiko_CompletionPopup = 0 OrElse _
       tiko_CompletionPopup->visible = 0 OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return 0

    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    listData = Cast(ListBoxData Ptr, tiko_CompletionPopup->data)
    If textData = 0 OrElse listData = 0 OrElse listData->item_count = 0 Then _
        Return 0

    selectedIndex = listData->selected_index
    If selectedIndex < 0 OrElse selectedIndex >= listData->item_count Then _
        selectedIndex = 0
    candidateName = listData->items(selectedIndex)
    replacementText = Left(textData->text, tiko_CompletionPrefixStart) & _
        candidateName & Mid(textData->text, tiko_CompletionPrefixEnd + 1)
    newCursor = tiko_CompletionPrefixStart + Len(candidateName)
    tiko_CompletionClose

    If replacementText = textData->text Then
        tiko_CompletionDocument = tiko_ActiveDocument
        tiko_CompletionLastChange = textData->change_serial
        tiko_CompletionLastCursor = textData->cursor_pos
        Return -1
    End If

    If tiko_ApplyEditorText( _
        replacementText, newCursor, newCursor, newCursor _
    ) = 0 Then Return 0

    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    tiko_CompletionDocument = tiko_ActiveDocument
    tiko_CompletionLastChange = textData->change_serial
    tiko_CompletionLastCursor = textData->cursor_pos
    Return -1

End Function


' -------------------------------------------------------------------------
' Keyboard and pointer routing
' -------------------------------------------------------------------------

Function tiko_CompletionNavigationHandler( _
    ByVal w As Widget Ptr, ByVal keyCode As Integer _
) As Integer

    Dim As ListBoxData Ptr listData
    Dim As Integer selectedIndex
    Dim As Integer visibleCount

    tiko_CompletionNavigationHandler = 0
    If tiko_HandleEditorNavigationShortcut(w, keyCode) <> 0 Then _
        Return -1
    If tiko_IsEditorWidget(w) = 0 OrElse tiko_CompletionPopup = 0 OrElse _
       tiko_CompletionPopup->visible = 0 OrElse _
       tiko_CompletionPopup->data = 0 Then Return 0
    If input_KeyPressed(FB.SC_CONTROL) <> 0 OrElse _
       input_KeyPressed(FB.SC_ALT) <> 0 Then Return 0

    tiko_Editor = w
    tiko_LastEditorFocus = w

    listData = Cast(ListBoxData Ptr, tiko_CompletionPopup->data)
    If listData->item_count <= 0 Then Return 0

    Select Case keyCode
    Case KEY_UP, KEY_DOWN
        selectedIndex = listData->selected_index
        If selectedIndex < 0 Then selectedIndex = 0
        If keyCode = KEY_UP AndAlso selectedIndex > 0 Then _
            selectedIndex -= 1
        If keyCode = KEY_DOWN AndAlso _
           selectedIndex < listData->item_count - 1 Then _
            selectedIndex += 1
        listData->selected_index = selectedIndex
        visibleCount = tiko_CompletionPopup->h \ TIKO_COMPLETION_ROW_HEIGHT
        If visibleCount < 1 Then visibleCount = 1
        If selectedIndex < listData->scroll_top Then
            listData->scroll_top = selectedIndex
        Elseif selectedIndex >= listData->scroll_top + visibleCount Then
            listData->scroll_top = selectedIndex - visibleCount + 1
        End If
        Return -1
    Case KEY_RETURN
        If tiko_CompletionAccept() <> 0 Then
            tiko_CompletionEnterAccepted = -1
            Return -1
        End If
    Case FB.SC_TAB
        If tiko_CompletionAccept() <> 0 Then Return -1
    End Select

    Return 0

End Function


Sub tiko_ProcessCompletionPointer()

    Dim As Integer mouseX = input_MouseX()
    Dim As Integer mouseY = input_MouseY()
    Dim As Integer mouseButtons = input_MouseButtons()
    Dim As Integer insidePopup
    Dim As Integer insideRows
    Dim As ListBoxData Ptr listData

    If tiko_CompletionPopup = 0 OrElse _
       tiko_CompletionPopup->visible = 0 OrElse _
       tiko_CompletionPopup->data = 0 Then
        tiko_CompletionPointerDown = 0
        Return
    End If

    listData = Cast(ListBoxData Ptr, tiko_CompletionPopup->data)
    insidePopup = IIf( _
        mouseX >= tiko_CompletionPopup->ax AndAlso _
        mouseX < tiko_CompletionPopup->ax + tiko_CompletionPopup->w AndAlso _
        mouseY >= tiko_CompletionPopup->ay AndAlso _
        mouseY < tiko_CompletionPopup->ay + tiko_CompletionPopup->h, _
        -1, 0 _
    )
    insideRows = IIf( _
        mouseX >= tiko_CompletionPopup->ax AndAlso _
        mouseX < tiko_CompletionPopup->ax + tiko_CompletionPopup->w - _
            TIKO_COMPLETION_SCROLLBAR_WIDTH AndAlso _
        mouseY >= tiko_CompletionPopup->ay AndAlso _
        mouseY < tiko_CompletionPopup->ay + tiko_CompletionPopup->h, _
        -1, 0 _
    )

    If (mouseButtons And 1) <> 0 Then
        If tiko_CompletionPointerDown = 0 AndAlso insideRows <> 0 Then
            tiko_CompletionPointerDown = -1
            tiko_CompletionPointerIndex = listData->selected_index
        Elseif tiko_CompletionPointerDown <> 0 AndAlso insideRows <> 0 Then
            tiko_CompletionPointerIndex = listData->selected_index
        End If
        If insidePopup <> 0 AndAlso tiko_Editor <> 0 AndAlso _
           tiko_Editor->data <> 0 Then
            Cast(TextBoxData Ptr, tiko_Editor->data)->active = -1
            gui_SetFocus(tiko_Editor)
        End If
        Return
    End If

    If tiko_CompletionPointerDown = 0 Then Return
    tiko_CompletionPointerDown = 0
    If insideRows <> 0 AndAlso _
       listData->selected_index = tiko_CompletionPointerIndex Then
        tiko_CompletionAccept
    End If
    If tiko_Editor <> 0 Then gui_SetFocus(tiko_Editor)

End Sub


' -------------------------------------------------------------------------
' Trigger detection and popup refresh
' -------------------------------------------------------------------------

Sub tiko_UpdateAutocomplete()

    If tiko_CompletionPopup = 0 OrElse _
       tiko_CompletionPopup->data = 0 Then Exit Sub

    Dim As TextBoxData Ptr textData
    Dim As String sourceText
    Dim As String receiver
    Dim As String receiverType
    Dim As String prefix
    Dim As String lineText
    Dim As String visibleLine
    Dim As String beforePrefix
    Dim As String visitedTypes
    Dim As TikoCompletionList candidates
    Dim As Integer prefixStart
    Dim As Integer cursorPosition
    Dim As Integer lineStart
    Dim As Integer mode
    Dim As Integer includeBuiltins
    Dim As Integer operatorStart = -1
    Dim As Integer popupWasActive

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 OrElse _
       tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then
        tiko_CompletionClose
        Return
    End If

    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    If tiko_CompletionDocument <> tiko_ActiveDocument Then
        tiko_CompletionClose
        tiko_CompletionInvalidateCaches
        tiko_CompletionCacheDocumentCount = tiko_DocumentCount
        tiko_CompletionCacheActiveDocument = tiko_ActiveDocument
        tiko_CompletionDocument = tiko_ActiveDocument
        tiko_CompletionLastChange = textData->change_serial
        tiko_CompletionLastCursor = textData->cursor_pos
        Return
    End If

    If tiko_CompletionCacheDocumentCount <> tiko_DocumentCount OrElse _
       tiko_CompletionCacheActiveDocument <> tiko_ActiveDocument Then
        tiko_CompletionInvalidateCaches
        tiko_CompletionCacheDocumentCount = tiko_DocumentCount
        tiko_CompletionCacheActiveDocument = tiko_ActiveDocument
    End If

    If gui_IsModalOpen() <> 0 OrElse tiko_ActiveDialog <> 0 OrElse _
       textData->active = 0 OrElse gui_GetFocus() <> tiko_Editor Then
        tiko_CompletionClose
        tiko_CompletionLastChange = textData->change_serial
        tiko_CompletionLastCursor = textData->cursor_pos
        Return
    End If

    If textData->sel_start <> textData->sel_end Then
        tiko_CompletionClose
        tiko_CompletionLastChange = textData->change_serial
        tiko_CompletionLastCursor = textData->cursor_pos
        Return
    End If

    If textData->change_serial = tiko_CompletionLastChange Then
        If textData->cursor_pos <> tiko_CompletionLastCursor Then _
            tiko_CompletionClose
        tiko_CompletionLastCursor = textData->cursor_pos
        Return
    End If

    popupWasActive = IIf( _
        tiko_CompletionPopup <> 0 AndAlso _
        tiko_CompletionPopup->visible <> 0 AndAlso _
        tiko_CompletionMode <> 0, -1, 0 _
    )
    If popupWasActive = 0 Then tiko_CompletionInvalidateCaches
    tiko_CompletionLastChange = textData->change_serial
    tiko_CompletionLastCursor = textData->cursor_pos

    If tiko_AutoCompleteEnabled = 0 Then
        tiko_CompletionClose
        Return
    End If

    sourceText = textData->text
    cursorPosition = textData->cursor_pos
    If cursorPosition < 0 Then cursorPosition = 0
    If cursorPosition > Len(sourceText) Then cursorPosition = Len(sourceText)
    If tiko_CursorIsInComment(sourceText, cursorPosition) <> 0 OrElse _
       tiko_CompletionCursorIsInString(sourceText, cursorPosition) <> 0 Then
        tiko_CompletionClose
        Return
    End If

    prefixStart = cursorPosition
    While prefixStart > 0
        If tiko_CompletionIsIdentifierCharacter( _
            sourceText[prefixStart - 1] _
        ) = 0 Then Exit While
        prefixStart -= 1
    Wend
    prefix = Mid(sourceText, prefixStart + 1, cursorPosition - prefixStart)
    lineStart = tiko_LineStartAt(sourceText, cursorPosition)
    lineText = Mid(sourceText, lineStart + 1, cursorPosition - lineStart)
    beforePrefix = Left(lineText, prefixStart - lineStart)
    Dim As Integer inBlockComment
    visibleLine = tiko_AutoCompleteVisibleLine(lineText, inBlockComment)

    If prefixStart > lineStart AndAlso _
       sourceText[prefixStart - 1] = Asc(".") Then
        operatorStart = prefixStart - 1
        mode = TIKO_COMPLETION_MEMBER
    Elseif prefixStart >= lineStart + 2 AndAlso _
           sourceText[prefixStart - 1] = Asc(">") AndAlso _
           sourceText[prefixStart - 2] = Asc("-") Then
        operatorStart = prefixStart - 2
        mode = TIKO_COMPLETION_MEMBER
    Else
        Select Case tiko_CompletionLastWord(beforePrefix)
        Case "AS", "NEW"
            mode = TIKO_COMPLETION_TYPE
            includeBuiltins = -1
        Case "CONSTRUCTOR", "DESTRUCTOR", "EXTENDS"
            mode = TIKO_COMPLETION_TYPE
        End Select
    End If

    If mode <> 0 AndAlso _
       InStr(UCase(visibleLine), "FOR ") > 0 Then mode = 0

    If mode = TIKO_COMPLETION_TYPE Then
        tiko_CompletionCollectTypes( _
            candidates, prefix, includeBuiltins _
        )
    Elseif mode = TIKO_COMPLETION_MEMBER Then
        Dim As Integer receiverEnd = operatorStart
        While receiverEnd > lineStart
            If sourceText[receiverEnd - 1] <> 32 AndAlso _
               sourceText[receiverEnd - 1] <> 9 Then Exit While
            receiverEnd -= 1
        Wend
        If receiverEnd > lineStart Then
            receiverType = tiko_CompletionMemberExpressionType( _
                sourceText, lineStart, receiverEnd, cursorPosition _
            )
        Else
            receiver = tiko_CompletionWithReceiver(sourceText, lineStart)
            receiverType = tiko_CompletionExpressionType( _
                sourceText, receiver, cursorPosition, -1 _
            )
        End If

        If tiko_CompletionMemberCacheValid = 0 OrElse _
           tiko_CompletionMemberCacheType <> LCase(receiverType) Then
            tiko_CompletionBuildMemberCache(receiverType)
        End If
        For itemIndex As Integer = 0 To tiko_CompletionMemberCache.count - 1
            tiko_CompletionAddCandidate( _
                candidates, tiko_CompletionMemberCache.items(itemIndex), prefix _
            )
        Next itemIndex
    End If

    tiko_CompletionClose
    If candidates.count = 0 Then Return

    listbox_Clear(tiko_CompletionPopup)
    For itemIndex As Integer = 0 To candidates.count - 1
        listbox_AddItem(tiko_CompletionPopup, candidates.items(itemIndex))
    Next itemIndex
    Cast(ListBoxData Ptr, tiko_CompletionPopup->data)->selected_index = 0
    tiko_CompletionPrefixStart = prefixStart
    tiko_CompletionPrefixEnd = cursorPosition
    tiko_CompletionSetPopupPosition( _
        *textData, candidates _
    )
    tiko_CompletionPopup->visible = -1
    tiko_CompletionMode = mode
    gui_BringToFront(tiko_CompletionPopup)

End Sub

/' end of tiko_native_completion.bi '/
