/'
    Project: Tiko Editor Native Symbols
    ------------------------------------

    File: tiko_native_symbols.bi

    Purpose:

        Search bounded FreeBASIC include graphs for source declarations.

    Responsibilities:

        - parse literal #include and #include once directives
        - resolve included files beside their parent and through configured
          compiler include directories
        - cache source files reachable from open documents
        - search bounded source files and open the matching definition

    This file intentionally does NOT contain:

        - compiler semantic analysis or overload resolution
        - parsing declarations or resolving compiler overloads
        - generic project parsing or document loading
'/ 

#pragma once

Const TIKO_DEFINITION_SEARCH_MAX_FILES As Integer = 256
Const TIKO_DEFINITION_SEARCH_MAX_DEPTH As Integer = 32
Const TIKO_DEFINITION_SEARCH_MAX_BYTES As Integer = 16777216
Const TIKO_DEFINITION_PATH_MAX_BYTES As Integer = 4096
Const TIKO_DEFINITION_PATH_PART_MAX As Integer = 256

Type TikoDefinitionSearchFile
    As String path
    As String sourceText
    As Integer depth
    As Integer loaded
End Type

Dim Shared As TikoDefinitionSearchFile tiko_DefinitionGraphFiles( _
    0 To TIKO_DEFINITION_SEARCH_MAX_FILES - 1 _
)
Dim Shared As Integer tiko_DefinitionGraphFileCountValue
Dim Shared As Integer tiko_DefinitionGraphValid



Private Function tiko_DefinitionNormalizePath( _
    ByRef pathText As Const String _
) As String

    Dim As Integer absolutePath
    Dim As Integer driveRelative
    Dim As Integer pathPosition = 1
    Dim As Integer separatorPosition
    Dim As Integer partCount
    Dim As String normalizedInput
    Dim As String pathPrefix
    Dim As String pathPart
    Dim As String normalizedPath
    Dim As String pathParts( _
        0 To TIKO_DEFINITION_PATH_PART_MAX - 1 _
    )

    If pathText = "" OrElse _
       Len(pathText) > TIKO_DEFINITION_PATH_MAX_BYTES Then Return ""

    For characterPosition As Integer = 1 To Len(pathText)
        Select Case Mid(pathText, characterPosition, 1)
        Case "/", Chr(92)
            normalizedInput &= "/"
        Case Else
            normalizedInput &= Mid(pathText, characterPosition, 1)
        End Select
    Next characterPosition

#If Defined(__FB_WIN32__)
    If Left(normalizedInput, 2) = "//" Then
        pathPrefix = "//"
        absolutePath = -1
        pathPosition = 3
    Elseif Len(normalizedInput) >= 2 AndAlso _
           Mid(normalizedInput, 2, 1) = ":" Then
        pathPrefix = Left(normalizedInput, 2)
        pathPosition = 3
        If Mid(normalizedInput, pathPosition, 1) = "/" Then
            pathPrefix &= "/"
            absolutePath = -1
            pathPosition += 1
        Else
            driveRelative = -1
        End If
    Elseif Left(normalizedInput, 1) = "/" Then
        pathPrefix = "/"
        absolutePath = -1
        pathPosition = 2
    End If
#Else
    If Left(normalizedInput, 1) = "/" Then
        pathPrefix = "/"
        absolutePath = -1
        pathPosition = 2
    End If
#EndIf

    While pathPosition <= Len(normalizedInput) + 1
        separatorPosition = InStr(pathPosition, normalizedInput, "/")
        If separatorPosition = 0 Then _
            separatorPosition = Len(normalizedInput) + 1

        pathPart = Mid( _
            normalizedInput, pathPosition, separatorPosition - pathPosition _
        )
        If pathPart <> "" AndAlso pathPart <> "." Then
            If pathPart = ".." Then
                If partCount > 0 AndAlso _
                   pathParts(partCount - 1) <> ".." Then
                    partCount -= 1
                Elseif absolutePath = 0 Then
                    If partCount >= TIKO_DEFINITION_PATH_PART_MAX Then _
                        Return ""
                    pathParts(partCount) = pathPart
                    partCount += 1
                End If
            Else
                If partCount >= TIKO_DEFINITION_PATH_PART_MAX Then Return ""
                pathParts(partCount) = pathPart
                partCount += 1
            End If
        End If

        pathPosition = separatorPosition + 1
    Wend

    normalizedPath = pathPrefix
    For partIndex As Integer = 0 To partCount - 1
        If normalizedPath <> "" AndAlso _
           Right(normalizedPath, 1) <> "/" AndAlso _
           Not (driveRelative <> 0 AndAlso normalizedPath = pathPrefix) Then
            normalizedPath &= "/"
        End If
        normalizedPath &= pathParts(partIndex)
    Next partIndex

    If normalizedPath = "" Then Return "."
    If Len(normalizedPath) > TIKO_DEFINITION_PATH_MAX_BYTES Then Return ""
    Return normalizedPath

End Function


Private Function tiko_DefinitionIsAbsolutePath( _
    ByRef pathText As Const String _
) As Integer

#If Defined(__FB_WIN32__)
    If Left(pathText, 1) = "/" OrElse _
       (Len(pathText) >= 2 AndAlso Mid(pathText, 2, 1) = ":") Then _
        Return -1
#Else
    If Left(pathText, 1) = "/" Then Return -1
#EndIf

    Return 0

End Function


Private Function tiko_DefinitionJoinPath( _
    ByRef directoryPath As Const String, _
    ByRef childPath As Const String _
) As String

    Dim As String normalizedDirectory
    Dim As String normalizedChild

    normalizedChild = tiko_DefinitionNormalizePath(childPath)
    If normalizedChild = "" Then Return ""
    If tiko_DefinitionIsAbsolutePath(normalizedChild) <> 0 Then _
        Return normalizedChild

    normalizedDirectory = tiko_DefinitionNormalizePath(directoryPath)
    If normalizedDirectory = "" OrElse normalizedDirectory = "." Then _
        Return normalizedChild

    If Right(normalizedDirectory, 1) = "/" Then
        Return tiko_DefinitionNormalizePath( _
            normalizedDirectory & normalizedChild _
        )
    End If
    Return tiko_DefinitionNormalizePath( _
        normalizedDirectory & "/" & normalizedChild _
    )

End Function


Private Function tiko_DefinitionFileExists( _
    ByRef filename As Const String _
) As Integer

    If filename = "" Then Return 0
    If Dir(filename) <> "" Then Return -1
    Return 0

End Function


Private Function tiko_DefinitionParseInclude( _
    ByRef lineText As Const String _
) As String

    Dim As Integer pathStart
    Dim As Integer pathEnd
    Dim As Integer quoteCharacter
    Dim As Integer characterCode
    Dim As String upperLine = UCase(lineText)
    Dim As String includePath

    pathStart = 1
    While pathStart <= Len(lineText)
        characterCode = Asc(Mid(lineText, pathStart, 1))
        If characterCode <> 32 AndAlso characterCode <> 9 Then Exit While
        pathStart += 1
    Wend

    If Mid(upperLine, pathStart, 8) <> "#INCLUDE" Then Return ""
    If pathStart + 8 > Len(lineText) Then Return ""
    characterCode = Asc(Mid(lineText, pathStart + 8, 1))
    If characterCode <> 32 AndAlso characterCode <> 9 Then Return ""
    pathStart += 8

    While pathStart <= Len(lineText)
        characterCode = Asc(Mid(lineText, pathStart, 1))
        If characterCode <> 32 AndAlso characterCode <> 9 Then Exit While
        pathStart += 1
    Wend

    If Mid(upperLine, pathStart, 4) = "ONCE" Then
        If pathStart + 4 > Len(lineText) Then Return ""
        characterCode = Asc(Mid(lineText, pathStart + 4, 1))
        If characterCode <> 32 AndAlso characterCode <> 9 Then Return ""
        pathStart += 4
        While pathStart <= Len(lineText)
            characterCode = Asc(Mid(lineText, pathStart, 1))
            If characterCode <> 32 AndAlso characterCode <> 9 Then Exit While
            pathStart += 1
        Wend
    End If

    If pathStart > Len(lineText) Then Return ""
    quoteCharacter = Asc(Mid(lineText, pathStart, 1))
    If quoteCharacter = 34 Then
        quoteCharacter = 34
    Elseif quoteCharacter = 60 Then
        quoteCharacter = 62
    Else
        Return ""
    End If

    pathStart += 1
    pathEnd = InStr(pathStart, lineText, Chr(quoteCharacter))
    If pathEnd <= pathStart OrElse _
       pathEnd - pathStart > TIKO_DEFINITION_PATH_MAX_BYTES Then Return ""
    includePath = Mid(lineText, pathStart, pathEnd - pathStart)

    For characterPosition As Integer = 1 To Len(includePath)
        characterCode = Asc(Mid(includePath, characterPosition, 1))
        If characterCode < 32 OrElse characterCode = 127 OrElse _
           characterCode = 42 OrElse characterCode = 63 Then Return ""
    Next characterPosition

    Return includePath

End Function


Private Function tiko_DefinitionResolveInclude( _
    ByRef includePath As Const String, _
    ByRef includingFile As Const String _
) As String

    Dim As Integer separatorPosition
    Dim As Integer pathStart = 1
    Dim As String candidatePath
    Dim As String includeDirectory
    Dim As String normalizedInclude

    normalizedInclude = tiko_DefinitionNormalizePath(includePath)
    If normalizedInclude = "" Then Return ""
    If tiko_DefinitionIsAbsolutePath(normalizedInclude) <> 0 Then
        If tiko_DefinitionFileExists(normalizedInclude) <> 0 Then _
            Return normalizedInclude
        Return ""
    End If

    includeDirectory = tiko_ProjectDirectory(includingFile)
    candidatePath = tiko_DefinitionJoinPath( _
        includeDirectory, normalizedInclude _
    )
    If tiko_DefinitionFileExists(candidatePath) <> 0 Then Return candidatePath

    If tiko_ProjectActive <> 0 AndAlso tiko_ProjectPath <> "" Then
        includeDirectory = tiko_ProjectDirectory(tiko_ProjectPath)
        candidatePath = tiko_DefinitionJoinPath( _
            includeDirectory, normalizedInclude _
        )
        If tiko_DefinitionFileExists(candidatePath) <> 0 Then _
            Return candidatePath
    End If

    candidatePath = tiko_DefinitionJoinPath(".", normalizedInclude)
    If tiko_DefinitionFileExists(candidatePath) <> 0 Then Return candidatePath

    While pathStart <= Len(tiko_GlobalCompilerIncludePaths)
        separatorPosition = InStr( _
            pathStart, tiko_GlobalCompilerIncludePaths, ";" _
        )
        If separatorPosition = 0 Then _
            separatorPosition = Len(tiko_GlobalCompilerIncludePaths) + 1
        includeDirectory = Trim(Mid( _
            tiko_GlobalCompilerIncludePaths, pathStart, _
            separatorPosition - pathStart _
        ))
        If includeDirectory <> "" Then
            candidatePath = tiko_DefinitionJoinPath( _
                includeDirectory, normalizedInclude _
            )
            If tiko_DefinitionFileExists(candidatePath) <> 0 Then _
                Return candidatePath
        End If
        pathStart = separatorPosition + 1
    Wend

    Return ""

End Function


Private Function tiko_DefinitionOpenDocumentIndex( _
    ByRef filename As Const String _
) As Integer

    Dim As String normalizedFilename = _
        tiko_DefinitionNormalizePath(filename)

    If normalizedFilename = "" Then Return -1
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).is_missing <> 0 OrElse _
           tiko_Documents(documentIndex).path = "" Then Continue For
        If tiko_PathsEqual( _
            tiko_DefinitionNormalizePath( _
                tiko_Documents(documentIndex).path _
            ), normalizedFilename _
        ) <> 0 Then Return documentIndex
    Next documentIndex

    Return -1

End Function


Private Function tiko_DefinitionReadSource( _
    ByRef filename As Const String, ByRef sourceText As String _
) As Integer

    Dim As Integer ignoredEncoding
    Dim As Integer ignoredLineEnding
    Dim As String errorText
    Dim As String normalizedFilename = _
        tiko_DefinitionNormalizePath(filename)

    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).is_missing <> 0 OrElse _
           tiko_Documents(documentIndex).path = "" Then Continue For
        If tiko_PathsEqual( _
            tiko_DefinitionNormalizePath( _
                tiko_Documents(documentIndex).path _
            ), normalizedFilename _
        ) <> 0 Then
            sourceText = tiko_Documents(documentIndex).text
            Return -1
        End If
    Next documentIndex

    Return tiko_ReadFile( _
        normalizedFilename, sourceText, errorText, _
        ignoredEncoding, ignoredLineEnding _
    )

End Function


' -------------------------------------------------------------------------
' Cached source include graph
' -------------------------------------------------------------------------

Private Sub tiko_DefinitionGraphClear()

    For fileIndex As Integer = 0 To TIKO_DEFINITION_SEARCH_MAX_FILES - 1
        tiko_DefinitionGraphFiles(fileIndex).path = ""
        tiko_DefinitionGraphFiles(fileIndex).sourceText = ""
        tiko_DefinitionGraphFiles(fileIndex).depth = 0
        tiko_DefinitionGraphFiles(fileIndex).loaded = 0
    Next fileIndex

    tiko_DefinitionGraphFileCountValue = 0
    tiko_DefinitionGraphValid = 0

End Sub


Sub tiko_DefinitionGraphInvalidate()

    tiko_DefinitionGraphClear

End Sub


Private Function tiko_DefinitionGraphFindPath( _
    ByRef filename As Const String _
) As Integer

    For fileIndex As Integer = 0 To tiko_DefinitionGraphFileCountValue - 1
        If tiko_PathsEqual( _
            tiko_DefinitionGraphFiles(fileIndex).path, filename _
        ) <> 0 Then Return fileIndex
    Next fileIndex

    Return -1

End Function


Private Sub tiko_DefinitionGraphAddPath( _
    ByRef filename As Const String, ByVal depth As Integer _
)

    Dim As String normalizedPath = tiko_DefinitionNormalizePath(filename)

    If normalizedPath = "" Then Exit Sub
    If tiko_DefinitionGraphFindPath(normalizedPath) >= 0 Then Exit Sub
    If tiko_DefinitionGraphFileCountValue >= _
       TIKO_DEFINITION_SEARCH_MAX_FILES Then
        Exit Sub
    End If

    With tiko_DefinitionGraphFiles(tiko_DefinitionGraphFileCountValue)
        .path = normalizedPath
        .depth = depth
        .loaded = 0
    End With
    tiko_DefinitionGraphFileCountValue += 1

End Sub


Sub tiko_DefinitionGraphEnsure()

    Dim As Integer rootDocument
    Dim As Integer fileIndex
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer lineStart
    Dim As Integer blockStateBefore
    Dim As Integer inBlockComment
    Dim As Integer totalSourceBytes
    Dim As String currentPath
    Dim As String includeName
    Dim As String includePath
    Dim As String lineText
    Dim As String sourceText
    Dim As String ignoredFunctionName

    If tiko_DefinitionGraphValid <> 0 Then Exit Sub

    tiko_DefinitionGraphClear

    /'
        Seed every open document before following includes. This preserves
        completion's existing cross-document scope and gives active files
        their earlier scanning order.
    '/
    For rootPass As Integer = 0 To tiko_DocumentCount - 1
        If rootPass = 0 Then
            rootDocument = tiko_ActiveDocument
        Else
            rootDocument = rootPass - 1
            If rootDocument >= tiko_ActiveDocument Then rootDocument += 1
        End If
        If rootDocument < 0 OrElse rootDocument >= tiko_DocumentCount Then _
            Continue For
        If tiko_Documents(rootDocument).is_missing <> 0 OrElse _
           tiko_Documents(rootDocument).path = "" Then Continue For
        tiko_DefinitionGraphAddPath( _
            tiko_Documents(rootDocument).path, 0 _
        )
    Next rootPass

    fileIndex = 0
    While fileIndex < tiko_DefinitionGraphFileCountValue
        currentPath = tiko_DefinitionGraphFiles(fileIndex).path
        sourceText = ""
        If tiko_DefinitionReadSource(currentPath, sourceText) = 0 Then
            fileIndex += 1
            Continue While
        End If

        If Len(sourceText) > _
           TIKO_DEFINITION_SEARCH_MAX_BYTES - totalSourceBytes Then
            Exit While
        End If
        totalSourceBytes += Len(sourceText)
        tiko_DefinitionGraphFiles(fileIndex).sourceText = sourceText
        tiko_DefinitionGraphFiles(fileIndex).loaded = -1

        lineStart = 0
        inBlockComment = 0
        While lineStart <= Len(sourceText)
            tiko_GetLineRange( _
                sourceText, lineStart, lineEnd, lineAfter _
            )
            lineText = Mid(sourceText, lineStart + 1, lineEnd - lineStart)
            blockStateBefore = inBlockComment
            ignoredFunctionName = tiko_GetFunctionNameWithState( _
                lineText, inBlockComment _
            )

            If blockStateBefore = 0 Then
                includeName = tiko_DefinitionParseInclude(lineText)
                If includeName <> "" Then
                    includePath = tiko_DefinitionResolveInclude( _
                        includeName, currentPath _
                    )
                    If includePath <> "" AndAlso _
                       tiko_DefinitionGraphFindPath(includePath) < 0 Then
                        If tiko_DefinitionGraphFiles(fileIndex).depth < _
                           TIKO_DEFINITION_SEARCH_MAX_DEPTH AndAlso _
                           tiko_DefinitionGraphFileCountValue < _
                           TIKO_DEFINITION_SEARCH_MAX_FILES Then
                            tiko_DefinitionGraphAddPath( _
                                includePath, _
                                tiko_DefinitionGraphFiles(fileIndex).depth + 1 _
                            )
                        End If
                    End If
                End If
            End If

            If lineAfter <= lineStart Then Exit While
            lineStart = lineAfter
        Wend

        fileIndex += 1
    Wend

    tiko_DefinitionGraphValid = -1

End Sub


Function tiko_DefinitionGraphCount() As Integer

    tiko_DefinitionGraphEnsure
    Return tiko_DefinitionGraphFileCountValue

End Function


Function tiko_DefinitionGraphReadSource( _
    ByVal fileIndex As Integer, ByRef sourceText As String _
) As Integer

    tiko_DefinitionGraphEnsure
    sourceText = ""
    If fileIndex < 0 OrElse _
       fileIndex >= tiko_DefinitionGraphFileCountValue Then Return 0
    If tiko_DefinitionGraphFiles(fileIndex).loaded = 0 Then Return 0
    sourceText = tiko_DefinitionGraphFiles(fileIndex).sourceText
    Return -1

End Function


Private Sub tiko_DefinitionOpenTarget( _
    ByRef filename As Const String, ByRef searchName As Const String, _
    ByVal foundPosition As Integer, ByVal foundLine As Integer, _
    ByVal originalDocument As Integer, ByVal originalPosition As Integer _
)

    Dim As Integer targetDocument = _
        tiko_DefinitionOpenDocumentIndex(filename)
    Dim As TextBoxData Ptr textData

    If targetDocument < 0 Then
        If tiko_DocumentCount >= TIKO_MAX_DOCUMENTS Then
            tiko_SetStatus("Close a document before opening the include definition")
            Return
        End If
        tiko_LastPositionDocument = originalDocument
        tiko_LastPositionCursor = originalPosition
        tiko_OpenDocument(filename)
        targetDocument = tiko_DefinitionOpenDocumentIndex(filename)
        If targetDocument < 0 Then Return
    Else
        tiko_LastPositionDocument = originalDocument
        tiko_LastPositionCursor = originalPosition
        tiko_ActivateDocument(targetDocument)
    End If

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    textbox_ClearVirtualSpace(tiko_Editor)
    textData->cursor_pos = tiko_ClampEditPosition( _
        textData->text, foundPosition _
    )
    textData->sel_start = textData->cursor_pos
    textData->sel_end = textData->cursor_pos
    textData->selection_anchor = textData->cursor_pos
    textData->v_scroll = tiko_LineNumberAt(textData->text, foundPosition) - 1
    textData->viewport_dirty = -1
    textData->active = -1
    tiko_CaptureActiveDocument
    gui_SetFocus(tiko_Editor)
    tiko_SetStatus( _
        "Definition: " & searchName & " at line " & _
        LTrim(Str(foundLine)) & " in " & tiko_Documents(targetDocument).title _
    )

End Sub


Sub tiko_GotoDefinitionInIncludes( _
    ByVal searchName As String, ByVal originalDocument As Integer, _
    ByVal originalPosition As Integer _
)

    Dim As Integer fileIndex
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer lineStart
    Dim As Integer lineNumber
    Dim As Integer blockStateBefore
    Dim As Integer inBlockComment
    Dim As Integer procedureCommentState
    Dim As Integer includeAlreadyQueued
    Dim As Integer queuedCount = 1
    Dim As Integer skippedFiles
    Dim As Integer searchLimited
    Dim As Integer totalSourceBytes
    Dim As String includeName
    Dim As String candidateName
    Dim As String codeText
    Dim As String currentPath
    Dim As String includePath
    Dim As String lineText
    Dim As String sourceText
    Dim As TikoDefinitionSearchFile pendingFiles( _
        0 To TIKO_DEFINITION_SEARCH_MAX_FILES - 1 _
    )

    If originalDocument < 0 OrElse _
       originalDocument >= tiko_DocumentCount Then
        tiko_SetStatus("Sub/Function definition not found: " & searchName)
        Return
    End If
    If tiko_Documents(originalDocument).path = "" Then
        tiko_SetStatus("Sub/Function definition not found: " & searchName)
        Return
    End If

    pendingFiles(0).path = tiko_DefinitionNormalizePath( _
        tiko_Documents(originalDocument).path _
    )
    pendingFiles(0).depth = 0
    If pendingFiles(0).path = "" Then
        tiko_SetStatus("The active source path is too long to search includes")
        Return
    End If

    fileIndex = 0
    While fileIndex < queuedCount
        currentPath = pendingFiles(fileIndex).path
        sourceText = ""
        If tiko_DefinitionReadSource(currentPath, sourceText) = 0 Then
            skippedFiles += 1
            fileIndex += 1
            Continue While
        End If
        If Len(sourceText) > _
           TIKO_DEFINITION_SEARCH_MAX_BYTES - totalSourceBytes Then
            searchLimited = -1
            Exit While
        End If
        totalSourceBytes += Len(sourceText)

        lineStart = 0
        lineNumber = 1
        inBlockComment = 0
        While lineStart <= Len(sourceText)
            tiko_GetLineRange( _
                sourceText, lineStart, lineEnd, lineAfter _
            )
            lineText = Mid(sourceText, lineStart + 1, lineEnd - lineStart)
            blockStateBefore = inBlockComment
            candidateName = tiko_GetFunctionNameWithState( _
                lineText, inBlockComment _
            )
            If UCase(candidateName) = UCase(searchName) Then
                procedureCommentState = blockStateBefore
                codeText = tiko_ProcedureCodeLine( _
                    lineText, procedureCommentState _
                )
                If tiko_ProcedureKindFromCode(codeText) <> "" Then
                    tiko_DefinitionOpenTarget( _
                        currentPath, searchName, lineStart, lineNumber, _
                        originalDocument, originalPosition _
                    )
                    Return
                End If
            End If

            If blockStateBefore = 0 Then
                includeName = tiko_DefinitionParseInclude(lineText)
                If includeName <> "" Then
                    includePath = tiko_DefinitionResolveInclude( _
                        includeName, currentPath _
                    )
                    includeAlreadyQueued = 0
                    If includePath <> "" Then
                        For queueIndex As Integer = 0 To queuedCount - 1
                            If tiko_PathsEqual( _
                                pendingFiles(queueIndex).path, includePath _
                            ) <> 0 Then
                                includeAlreadyQueued = -1
                                Exit For
                            End If
                        Next queueIndex
                    End If
                    If includePath <> "" AndAlso _
                       includeAlreadyQueued = 0 Then
                        If pendingFiles(fileIndex).depth >= _
                           TIKO_DEFINITION_SEARCH_MAX_DEPTH OrElse _
                           queuedCount >= TIKO_DEFINITION_SEARCH_MAX_FILES Then
                            searchLimited = -1
                        Else
                            pendingFiles(queuedCount).path = includePath
                            pendingFiles(queuedCount).depth = _
                                pendingFiles(fileIndex).depth + 1
                            queuedCount += 1
                        End If
                    End If
                End If
            End If

            If lineAfter <= lineStart Then Exit While
            lineStart = lineAfter
            lineNumber += 1
        Wend
        fileIndex += 1
    Wend

    If searchLimited <> 0 Then
        tiko_SetStatus( _
            "Definition search reached the include graph limit: " & searchName _
        )
    Elseif skippedFiles <> 0 Then
        tiko_SetStatus( _
            "Definition not found, some included files could not be read: " & _
            searchName _
        )
    Else
        tiko_SetStatus("Sub/Function definition not found: " & searchName)
    End If

End Sub

/' end of tiko_native_symbols.bi '/
