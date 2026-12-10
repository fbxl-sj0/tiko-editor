/'
    Project: Tiko Editor Native Project Support
    -------------------------------------------

    File: tiko_native_project.bi

    Purpose:

        Load and save Tiko project files without the Windows-only config
        stream classes used by the original application.

    Responsibilities:

        - read and write the UTF-16 project format used by Tiko
        - resolve project-relative source paths on the current platform
        - restore project file types, open tabs, split view positions, and
          bookmarks
        - keep project membership separate from which source tabs are visible

    This file intentionally does NOT contain:

        - generic file dialogs or widget behavior
        - compiler invocation or debugger support
        - Windows API, Afx, Scintilla, or COM dependencies
'/ 

#pragma once

Type TikoProjectEntry
    As String filename
    As String file_type
    As String build_profile_id
    As String bookmarks
    As String breakpoints
    As String foldpoints
    As Integer tab_visible
    As Integer first_line
    As Integer position
    As Integer cursor_virtual_space
    As Integer first_line1
    As Integer position1
    As Integer cursor_virtual_space1
    As Integer split_mode
    As Integer split_position_x
    As Integer split_position_y
    As Integer focus_edit
End Type


Private Function tiko_ProjectByteAt( _
    ByRef byteText As Const String, ByVal byteIndex As Integer _
) As Integer

    If byteIndex < 0 OrElse byteIndex >= Len(byteText) Then Return 0
    Return Asc(Mid(byteText, byteIndex + 1, 1))

End Function


Private Sub tiko_AppendUtf8(ByRef targetText As String, ByVal codePoint As ULong)

    If codePoint <= &H7F Then
        targetText &= Chr(codePoint)
    Elseif codePoint <= &H7FF Then
        targetText &= Chr(&HC0 Or (codePoint Shr 6))
        targetText &= Chr(&H80 Or (codePoint And &H3F))
    Elseif codePoint <= &HFFFF Then
        If codePoint >= &HD800 AndAlso codePoint <= &HDFFF Then _
            codePoint = &HFFFD
        targetText &= Chr(&HE0 Or (codePoint Shr 12))
        targetText &= Chr(&H80 Or ((codePoint Shr 6) And &H3F))
        targetText &= Chr(&H80 Or (codePoint And &H3F))
    Elseif codePoint <= &H10FFFF Then
        targetText &= Chr(&HF0 Or (codePoint Shr 18))
        targetText &= Chr(&H80 Or ((codePoint Shr 12) And &H3F))
        targetText &= Chr(&H80 Or ((codePoint Shr 6) And &H3F))
        targetText &= Chr(&H80 Or (codePoint And &H3F))
    Else
        tiko_AppendUtf8(targetText, &HFFFD)
    End If

End Sub


Private Function tiko_DecodeUtf8At( _
    ByRef sourceText As Const String, ByRef bytePosition As Integer _
) As ULong

    Dim As Integer byteCount
    Dim As ULong firstByte
    Dim As ULong codePoint
    Dim As ULong nextByte

    If bytePosition < 0 OrElse bytePosition >= Len(sourceText) Then Return 0
    firstByte = tiko_ProjectByteAt(sourceText, bytePosition)

    If firstByte < &H80 Then
        bytePosition += 1
        Return firstByte
    Elseif (firstByte And &HE0) = &HC0 Then
        byteCount = 2
        codePoint = firstByte And &H1F
    Elseif (firstByte And &HF0) = &HE0 Then
        byteCount = 3
        codePoint = firstByte And &HF

    Elseif (firstByte And &HF8) = &HF0 Then
        byteCount = 4
        codePoint = firstByte And &H7
    Else
        bytePosition += 1
        Return &HFFFD
    End If

    If bytePosition + byteCount > Len(sourceText) Then
        bytePosition += 1
        Return &HFFFD
    End If

    For continuationIndex As Integer = 1 To byteCount - 1
        nextByte = tiko_ProjectByteAt(sourceText, bytePosition + continuationIndex)
        If (nextByte And &HC0) <> &H80 Then
            bytePosition += 1
            Return &HFFFD
        End If
        codePoint = (codePoint Shl 6) Or (nextByte And &H3F)
    Next continuationIndex

    Select Case byteCount
    Case 2
        If codePoint < &H80 Then codePoint = &HFFFD
    Case 3
        If codePoint < &H800 Then codePoint = &HFFFD
    Case 4
        If codePoint < &H10000 Then codePoint = &HFFFD
    End Select

    If codePoint > &H10FFFF OrElse _
       (codePoint >= &HD800 AndAlso codePoint <= &HDFFF) Then _
        codePoint = &HFFFD

    bytePosition += byteCount
    Return codePoint

End Function


Private Function tiko_DecodeProjectBytes( _
    ByRef rawText As Const String, ByRef projectText As String _
) As Integer

    Dim As Integer bigEndian
    Dim As Integer bytePosition
    Dim As Integer firstCodeUnit
    Dim As Integer secondCodeUnit
    Dim As Integer codeUnit
    Dim As ULong codePoint

    projectText = ""
    If Len(rawText) < 2 Then Return 0

    If tiko_ProjectByteAt(rawText, 0) = &HFF AndAlso _
       tiko_ProjectByteAt(rawText, 1) = &HFE Then
        bigEndian = 0
        bytePosition = 2
    Elseif tiko_ProjectByteAt(rawText, 0) = &HFE AndAlso _
           tiko_ProjectByteAt(rawText, 1) = &HFF Then
        bigEndian = -1
        bytePosition = 2
    Else
        If Len(rawText) >= 3 AndAlso _
           tiko_ProjectByteAt(rawText, 0) = &HEF AndAlso _
           tiko_ProjectByteAt(rawText, 1) = &HBB AndAlso _
           tiko_ProjectByteAt(rawText, 2) = &HBF Then
            projectText = Mid(rawText, 4)
        Else
            projectText = rawText
        End If
        projectText = tiko_NormalizeLineEndings(projectText, bigEndian)
        Return -1
    End If

    If (Len(rawText) - bytePosition) Mod 2 <> 0 Then Return 0

    While bytePosition < Len(rawText)
        firstCodeUnit = tiko_ProjectByteAt(rawText, bytePosition)
        secondCodeUnit = tiko_ProjectByteAt(rawText, bytePosition + 1)
        If bigEndian <> 0 Then
            codeUnit = firstCodeUnit * 256 + secondCodeUnit
        Else
            codeUnit = secondCodeUnit * 256 + firstCodeUnit
        End If
        bytePosition += 2

        If codeUnit >= &HD800 AndAlso codeUnit <= &HDBFF Then
            If bytePosition >= Len(rawText) Then Return 0
            firstCodeUnit = tiko_ProjectByteAt(rawText, bytePosition)
            secondCodeUnit = tiko_ProjectByteAt(rawText, bytePosition + 1)
            If bigEndian <> 0 Then
                secondCodeUnit = firstCodeUnit * 256 + secondCodeUnit
            Else
                secondCodeUnit = secondCodeUnit * 256 + firstCodeUnit
            End If
            If secondCodeUnit < &HDC00 OrElse secondCodeUnit > &HDFFF Then _
                Return 0
            bytePosition += 2
            codePoint = &H10000 + _
                ((codeUnit - &HD800) * &H400) + (secondCodeUnit - &HDC00)
        Elseif codeUnit >= &HDC00 AndAlso codeUnit <= &HDFFF Then
            Return 0
        Else
            codePoint = codeUnit
        End If

        tiko_AppendUtf8(projectText, codePoint)
    Wend

    projectText = tiko_NormalizeLineEndings(projectText, bigEndian)
    If Len(projectText) > TIKO_MAX_PROJECT_BYTES Then Return 0
    Return -1

End Function


Private Function tiko_EncodeProjectBytes(ByRef projectText As Const String) As String

    Dim As Integer bytePosition
    Dim As ULong codePoint
    Dim As ULong highSurrogate
    Dim As ULong lowSurrogate
    Dim As String rawText = Chr(&HFF) & Chr(&HFE)

    bytePosition = 0
    While bytePosition < Len(projectText)
        codePoint = tiko_DecodeUtf8At(projectText, bytePosition)
        If codePoint <= &HFFFF Then
            rawText &= Chr(codePoint And &HFF)
            rawText &= Chr((codePoint Shr 8) And &HFF)
        Else
            codePoint -= &H10000
            highSurrogate = &HD800 Or (codePoint Shr 10)
            lowSurrogate = &HDC00 Or (codePoint And &H3FF)
            rawText &= Chr(highSurrogate And &HFF)
            rawText &= Chr((highSurrogate Shr 8) And &HFF)
            rawText &= Chr(lowSurrogate And &HFF)
            rawText &= Chr((lowSurrogate Shr 8) And &HFF)
        End If
    Wend

    Return rawText

End Function


Private Function tiko_ProjectDirectory(ByVal filename As String) As String

    Dim As Integer lastSeparator

    For charPosition As Integer = 1 To Len(filename)
        If Mid(filename, charPosition, 1) = "/" OrElse _
           Mid(filename, charPosition, 1) = Chr(92) Then _
            lastSeparator = charPosition
    Next charPosition

    If lastSeparator = 0 Then Return "."
    If lastSeparator = 1 Then Return Left(filename, 1)
    Return Left(filename, lastSeparator - 1)

End Function


Private Function tiko_NormalizeProjectPath(ByVal filename As String) As String

    Dim As String normalizedPath

    For charPosition As Integer = 1 To Len(filename)
        If Mid(filename, charPosition, 1) = Chr(92) Then
            normalizedPath &= "/"
        Else
            normalizedPath &= Mid(filename, charPosition, 1)
        End If
    Next charPosition

    Return normalizedPath

End Function


Private Function tiko_ResolveProjectPath( _
    ByVal projectFilename As String, ByVal sourceFilename As String _
) As String

    Dim As Integer volumeSeparatorPosition
    Dim As Integer pathSeparatorPosition
    Dim As String normalizedSource = tiko_NormalizeProjectPath(sourceFilename)
    Dim As String projectDirectory = tiko_NormalizeProjectPath( _
        tiko_ProjectDirectory(projectFilename) _
    )

    If normalizedSource = "" Then Return ""
    If Left(normalizedSource, 1) = "/" Then Return normalizedSource
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__) Or Defined(__FB_RISCOS__)
    ' A native volume prefix makes this path absolute before the first slash.
    volumeSeparatorPosition = InStr(normalizedSource, ":")
    pathSeparatorPosition = InStr(normalizedSource, "/")
    If volumeSeparatorPosition > 1 AndAlso _
       (pathSeparatorPosition = 0 OrElse _
        volumeSeparatorPosition < pathSeparatorPosition) Then _
        Return normalizedSource
#EndIf
    If Len(normalizedSource) >= 2 AndAlso _
       Mid(normalizedSource, 2, 1) = ":" Then
#If Defined(__FB_WIN32__)
        Return normalizedSource
#Else
        Return ""
#EndIf
    End If

    While Left(normalizedSource, 2) = "./"
        normalizedSource = Mid(normalizedSource, 3)
    Wend
    If projectDirectory = "." Then Return "./" & normalizedSource
    If Right(projectDirectory, 1) = "/" Then _
        Return projectDirectory & normalizedSource
    Return projectDirectory & "/" & normalizedSource

End Function


Function tiko_InferFileType(ByVal filename As String) As Integer

    Dim As String extension = LCase(Right(filename, Len(filename) - _
        InStrRev(filename, ".") + 1))

    Select Case extension
    Case "bas", "inc": Return 3
    Case "rc": Return 4
    Case "bi": Return 5
    Case Else: Return 3
    End Select

End Function


Private Function tiko_ProjectFileStem(ByVal filename As String) As String

    Dim As Integer lastSeparator
    Dim As Integer lastDot

    For charPosition As Integer = 1 To Len(filename)
        Select Case Mid(filename, charPosition, 1)
        Case "/", Chr(92)
            lastSeparator = charPosition
        Case "."
            lastDot = charPosition
        End Select
    Next charPosition

    If lastDot <= lastSeparator Then Return filename
    Return Left(filename, lastDot - 1)

End Function


Private Function tiko_FindRelatedDocument( _
    ByVal sourceDocument As Integer, ByVal relatedKind As Integer _
) As Integer

    Dim As Integer targetDocument = -1
    Dim As String candidatePath

    If sourceDocument < 0 OrElse sourceDocument >= tiko_DocumentCount OrElse _
       tiko_Documents(sourceDocument).is_missing <> 0 Then Return -1
    If relatedKind < 0 OrElse relatedKind > 3 Then Return -1

    Select Case relatedKind
    Case 0
        If tiko_Documents(sourceDocument).path = "" Then Return -1
        candidatePath = tiko_ProjectFileStem( _
            tiko_Documents(sourceDocument).path _
        ) & ".bi"
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).is_missing <> 0 Then Continue For
            If tiko_ProjectActive <> 0 AndAlso _
               tiko_Documents(documentIndex).file_type <> 5 Then Continue For
            If tiko_PathsEqual( _
                tiko_Documents(documentIndex).path, candidatePath _
            ) <> 0 Then
                targetDocument = documentIndex
                Exit For
            End If
        Next documentIndex
    Case 1
        If tiko_Documents(sourceDocument).path = "" Then Return -1
        candidatePath = tiko_ProjectFileStem( _
            tiko_Documents(sourceDocument).path _
        ) & ".bas"
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).is_missing <> 0 Then Continue For
            If tiko_ProjectActive <> 0 AndAlso _
               (tiko_Documents(documentIndex).file_type < 1 OrElse _
                tiko_Documents(documentIndex).file_type > 3) Then Continue For
            If tiko_PathsEqual( _
                tiko_Documents(documentIndex).path, candidatePath _
            ) <> 0 Then
                targetDocument = documentIndex
                Exit For
            End If
        Next documentIndex
        If targetDocument < 0 Then
            candidatePath = tiko_ProjectFileStem( _
                tiko_Documents(sourceDocument).path _
            ) & ".inc"
            For documentIndex As Integer = 0 To tiko_DocumentCount - 1
                If tiko_Documents(documentIndex).is_missing <> 0 Then _
                    Continue For
                If tiko_ProjectActive <> 0 AndAlso _
                   (tiko_Documents(documentIndex).file_type < 1 OrElse _
                    tiko_Documents(documentIndex).file_type > 3) Then _
                    Continue For
                If tiko_PathsEqual( _
                    tiko_Documents(documentIndex).path, candidatePath _
                ) <> 0 Then
                    targetDocument = documentIndex
                    Exit For
                End If
            Next documentIndex
        End If
    Case 2
        If tiko_ProjectActive = 0 Then Return -1
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).file_type = 1 AndAlso _
               tiko_Documents(documentIndex).is_missing = 0 Then
                targetDocument = documentIndex
                Exit For
            End If
        Next documentIndex
    Case 3
        If tiko_ProjectActive = 0 Then Return -1
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).file_type = 4 AndAlso _
               tiko_Documents(documentIndex).is_missing = 0 Then
                targetDocument = documentIndex
                Exit For
            End If
        Next documentIndex
    End Select

    Return targetDocument

End Function


Sub tiko_GotoRelatedFile(ByVal relatedKind As Integer)

    Dim As Integer targetDocument
    Dim As Integer originalDocument
    Dim As String errorLabel
    Dim As TextBoxData Ptr textData

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return
    If relatedKind < 0 OrElse relatedKind > 3 Then Return
    If (relatedKind = 2 OrElse relatedKind = 3) AndAlso _
       tiko_ProjectActive = 0 Then
        tiko_SetStatus("Open a project to locate its main or resource file")
        Return
    End If
    If relatedKind < 2 AndAlso _
       tiko_Documents(tiko_ActiveDocument).path = "" Then
        tiko_SetStatus("Save the current file before locating its related file")
        Return
    End If

    originalDocument = tiko_ActiveDocument
    targetDocument = tiko_FindRelatedDocument(originalDocument, relatedKind)
    Select Case relatedKind
    Case 0: errorLabel = "header"
    Case 1: errorLabel = "source"
    Case 2: errorLabel = "main"
    Case 3: errorLabel = "resource"
    End Select

    If targetDocument < 0 Then
        tiko_SetStatus("Could not find the related " & errorLabel & " file")
        Return
    End If
    If targetDocument = originalDocument Then Return

    tiko_CaptureActiveDocument
    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    tiko_LastPositionDocument = originalDocument
    tiko_LastPositionCursor = textData->cursor_pos
    tiko_ActivateDocument(targetDocument)
    tiko_SetStatus("Opened " & errorLabel & " file " & _
        tiko_Documents(targetDocument).path)

End Sub


Private Function tiko_LineOffsetForIndex( _
    ByRef sourceText As Const String, ByVal lineIndex As Integer _
) As Integer

    Dim As Integer currentLine

    If lineIndex <= 0 Then Return 0
    For charPosition As Integer = 0 To Len(sourceText) - 1
        If sourceText[charPosition] = 10 Then
            currentLine += 1
            If currentLine >= lineIndex Then Return charPosition + 1
        End If
    Next charPosition

    Return Len(sourceText)

End Function


Private Sub tiko_LoadProjectBookmarks( _
    ByVal documentIndex As Integer, ByVal bookmarkText As String _
)

    Dim As Integer tokenStart = 1

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then Exit Sub
    tiko_Documents(documentIndex).bookmark_count = 0

    While tokenStart <= Len(bookmarkText) AndAlso _
          tiko_Documents(documentIndex).bookmark_count < TIKO_MAX_BOOKMARKS
        Dim As Integer separatorPosition = InStr(tokenStart, bookmarkText, ",")
        Dim As String tokenText
        If separatorPosition = 0 Then
            tokenText = Mid(bookmarkText, tokenStart)
            tokenStart = Len(bookmarkText) + 1
        Else
            tokenText = Mid(bookmarkText, tokenStart, separatorPosition - tokenStart)
            tokenStart = separatorPosition + 1
        End If

        If Trim(tokenText) <> "" Then
            Dim As Integer lineNumber = Val(Trim(tokenText))
            If lineNumber >= 0 Then
                Dim As Integer bookmarkIndex = _
                    tiko_Documents(documentIndex).bookmark_count
                tiko_Documents(documentIndex).bookmark_offsets(bookmarkIndex) = _
                    tiko_LineOffsetForIndex( _
                        tiko_Documents(documentIndex).text, lineNumber _
                    )
                tiko_Documents(documentIndex).bookmark_count += 1
            End If
        End If
    Wend

End Sub


Private Sub tiko_LoadProjectBreakpoints( _
    ByVal documentIndex As Integer, ByVal breakpointText As String _
)

    Dim As Integer tokenStart = 1

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then Exit Sub
    tiko_Documents(documentIndex).breakpoint_count = 0

    While tokenStart <= Len(breakpointText) AndAlso _
          tiko_Documents(documentIndex).breakpoint_count < _
              TIKO_MAX_BREAKPOINTS
        Dim As Integer separatorPosition = InStr(tokenStart, breakpointText, ",")
        Dim As String tokenText
        If separatorPosition = 0 Then
            tokenText = Mid(breakpointText, tokenStart)
            tokenStart = Len(breakpointText) + 1
        Else
            tokenText = Mid( _
                breakpointText, tokenStart, separatorPosition - tokenStart _
            )
            tokenStart = separatorPosition + 1
        End If

        If Trim(tokenText) <> "" Then
            Dim As Double parsedLine = Val(Trim(tokenText))
            Dim As Integer lineCount = tiko_LineNumberAt( _
                tiko_Documents(documentIndex).text, _
                Len(tiko_Documents(documentIndex).text) _
            )
            If parsedLine >= 0 AndAlso parsedLine < lineCount Then
                Dim As Integer lineOffset = tiko_LineOffsetForIndex( _
                    tiko_Documents(documentIndex).text, CInt(parsedLine) _
                )
                Dim As Integer duplicateFound
                For breakpointIndex As Integer = 0 To _
                    tiko_Documents(documentIndex).breakpoint_count - 1
                    If tiko_Documents(documentIndex).breakpoint_offsets( _
                        breakpointIndex _
                    ) = lineOffset Then
                        duplicateFound = -1
                        Exit For
                    End If
                Next breakpointIndex
                If duplicateFound = 0 Then
                    Dim As Integer storedIndex = _
                        tiko_Documents(documentIndex).breakpoint_count
                    tiko_Documents(documentIndex).breakpoint_offsets( _
                        storedIndex _
                    ) = lineOffset
                    tiko_Documents(documentIndex).breakpoint_count += 1
                End If
            End If
        End If
    Wend

    For firstIndex As Integer = 0 To _
        tiko_Documents(documentIndex).breakpoint_count - 1
        For secondIndex As Integer = firstIndex + 1 To _
            tiko_Documents(documentIndex).breakpoint_count - 1
            If tiko_Documents(documentIndex).breakpoint_offsets(secondIndex) < _
               tiko_Documents(documentIndex).breakpoint_offsets(firstIndex) Then
                Swap tiko_Documents(documentIndex).breakpoint_offsets(firstIndex), _
                    tiko_Documents(documentIndex).breakpoint_offsets(secondIndex)
            End If
        Next secondIndex
    Next firstIndex

End Sub


Private Sub tiko_LoadProjectFoldpoints( _
    ByVal documentIndex As Integer, ByVal foldText As String _
)

    Dim As Integer tokenStart = 1
    Dim As Integer headerOffset
    Dim As Integer endOffset
    Dim As String procedureKind

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then Exit Sub
    tiko_Documents(documentIndex).fold_count = 0

    While tokenStart <= Len(foldText) AndAlso _
          tiko_Documents(documentIndex).fold_count < TIKO_MAX_FOLD_POINTS
        Dim As Integer separatorPosition = InStr(tokenStart, foldText, ",")
        Dim As String tokenText
        If separatorPosition = 0 Then
            tokenText = Mid(foldText, tokenStart)
            tokenStart = Len(foldText) + 1
        Else
            tokenText = Mid( _
                foldText, tokenStart, separatorPosition - tokenStart _
            )
            tokenStart = separatorPosition + 1
        End If

        If Trim(tokenText) <> "" Then
            Dim As Double parsedLine = Val(Trim(tokenText))
            Dim As Integer lineCount = tiko_LineNumberAt( _
                tiko_Documents(documentIndex).text, _
                Len(tiko_Documents(documentIndex).text) _
            )
            If parsedLine >= 0 AndAlso parsedLine < lineCount Then
                Dim As Integer lineOffset = tiko_LineOffsetForIndex( _
                    tiko_Documents(documentIndex).text, CInt(parsedLine) _
                )
                tiko_FindFoldAtPosition( _
                    tiko_Documents(documentIndex).text, lineOffset, _
                    headerOffset, endOffset, procedureKind _
                )
                If headerOffset = lineOffset AndAlso endOffset > lineOffset Then
                    Dim As Integer duplicateFound
                    For foldIndex As Integer = 0 To _
                        tiko_Documents(documentIndex).fold_count - 1
                        If tiko_Documents(documentIndex).fold_offsets( _
                            foldIndex _
                        ) = headerOffset Then
                            duplicateFound = -1
                            Exit For
                        End If
                    Next foldIndex
                    If duplicateFound = 0 Then
                        Dim As Integer foldIndex = _
                            tiko_Documents(documentIndex).fold_count
                        tiko_Documents(documentIndex).fold_offsets(foldIndex) = _
                            headerOffset
                        tiko_Documents(documentIndex).fold_end_offsets( _
                            foldIndex _
                        ) = endOffset
                        tiko_Documents(documentIndex).fold_count += 1
                    End If
                End If
            End If
        End If
    Wend

    tiko_RebuildFoldPoints( _
        tiko_Documents(documentIndex), tiko_Documents(documentIndex).text _
    )

End Sub


Private Function tiko_ProjectRelativePath( _
    ByVal projectFilename As String, ByVal sourceFilename As String _
) As String

    Dim As String projectDirectory = tiko_NormalizeProjectPath( _
        tiko_ProjectDirectory(projectFilename) _
    )
    Dim As String normalizedSource = tiko_NormalizeProjectPath(sourceFilename)
    Dim As String prefix

    If projectDirectory = "." Then
        prefix = "./"
    Elseif Right(projectDirectory, 1) = "/" Then
        prefix = projectDirectory
    Else
        prefix = projectDirectory & "/"
    End If

    If LCase(Left(normalizedSource, Len(prefix))) = LCase(prefix) Then
        normalizedSource = Mid(normalizedSource, Len(prefix) + 1)
    End If

    If Left(normalizedSource, 1) <> "/" AndAlso _
       (Len(normalizedSource) < 2 OrElse Mid(normalizedSource, 2, 1) <> ":") Then
        Dim As String projectPath
        For charPosition As Integer = 1 To Len(normalizedSource)
            If Mid(normalizedSource, charPosition, 1) = "/" Then
                projectPath &= Chr(92)
            Else
                projectPath &= Mid(normalizedSource, charPosition, 1)
            End If
        Next charPosition
        Return ".\" & projectPath
    End If

    Return normalizedSource

End Function


Private Sub tiko_ClearProjectEntry(ByRef entry As TikoProjectEntry)

    entry.filename = ""
    entry.file_type = ""
    entry.build_profile_id = ""
    entry.bookmarks = ""
    entry.breakpoints = ""
    entry.foldpoints = ""
    entry.tab_visible = 0
    entry.first_line = 0
    entry.position = 0
    entry.cursor_virtual_space = 0
    entry.first_line1 = 0
    entry.position1 = 0
    entry.cursor_virtual_space1 = 0
    entry.split_mode = TIKO_SPLIT_NONE
    entry.split_position_x = 0
    entry.split_position_y = 0
    entry.focus_edit = 0

End Sub


Private Function tiko_ProjectBoundedNumber( _
    ByVal valueText As String, ByVal maximumValue As Integer _
) As Integer

    Dim As Integer digitValue
    Dim As Integer parsedValue

    valueText = Trim(valueText)
    If valueText = "" OrElse maximumValue < 0 OrElse _
       Len(valueText) > 10 Then Return 0

    For characterIndex As Integer = 1 To Len(valueText)
        digitValue = Asc(Mid(valueText, characterIndex, 1)) - Asc("0")
        If digitValue < 0 OrElse digitValue > 9 Then Return 0
        If digitValue > maximumValue OrElse _
           parsedValue > (maximumValue - digitValue) \ 10 Then Return 0
        parsedValue = parsedValue * 10 + digitValue
    Next characterIndex

    Return parsedValue

End Function


Private Function tiko_ProjectVirtualSpaceNumber( _
    ByVal valueText As String _
) As Integer

    Dim As Integer digitValue
    Dim As Integer parsedValue

    valueText = Trim(valueText)
    If valueText = "" Then Return 0

    For characterIndex As Integer = 1 To Len(valueText)
        digitValue = Asc(Mid(valueText, characterIndex, 1)) - Asc("0")
        If digitValue < 0 OrElse digitValue > 9 Then Return 0

        If parsedValue > _
           (TEXTBOX_MAX_VIRTUAL_SPACE - digitValue) \ 10 Then _
            Return TEXTBOX_MAX_VIRTUAL_SPACE
        parsedValue = parsedValue * 10 + digitValue
    Next characterIndex

    Return parsedValue

End Function


Private Sub tiko_AddProjectDocument( _
    ByRef entry As TikoProjectEntry, ByVal projectFilename As String _
)

    Dim As Integer fileLineEnding
    Dim As Integer fileEncoding
    Dim As Integer entryFileType = _
        tiko_ProjectFileTypeRole(Trim(entry.file_type))
    Dim As String errorText
    Dim As String fileText
    Dim As String entryFileTypeId = Trim(entry.file_type)
    Dim As String sourcePath = tiko_ResolveProjectPath( _
        projectFilename, entry.filename _
    )
    Dim As Integer documentIndex = tiko_DocumentCount

    If documentIndex >= TIKO_MAX_DOCUMENTS Then Exit Sub
    If entry.filename = "" Then Exit Sub
    tiko_ResetDocumentSplitState(documentIndex)
    With tiko_Documents(documentIndex)
        .split_mode = entry.split_mode
        If .split_mode <> TIKO_SPLIT_LEFT_RIGHT AndAlso _
           .split_mode <> TIKO_SPLIT_TOP_BOTTOM Then _
            .split_mode = TIKO_SPLIT_NONE
        .split_focus = IIf( _
            .split_mode <> TIKO_SPLIT_NONE AndAlso entry.focus_edit <> 0, _
            1, 0 _
        )
        .split_position_x = entry.split_position_x
        .split_position_y = entry.split_position_y
        .primary_cursor_pos = entry.position
        .primary_cursor_virtual_space = entry.cursor_virtual_space
        .primary_vertical_scroll = entry.first_line
        .secondary_cursor_pos = entry.position1
        .secondary_cursor_virtual_space = entry.cursor_virtual_space1
        .secondary_vertical_scroll = entry.first_line1
        .cursor_pos = .primary_cursor_pos
        .cursor_virtual_space = .primary_cursor_virtual_space
        .vertical_scroll = .primary_vertical_scroll
    End With
    With tiko_Documents(documentIndex)
        .path = sourcePath
        .title = tiko_GetBaseName(entry.filename)
        .build_profile_id = ""
        If tiko_ProjectActive = 0 Then
            If tiko_FindBuildProfile(entry.build_profile_id) >= 0 Then
                .build_profile_id = entry.build_profile_id
            Else
                .build_profile_id = tiko_DefaultDocumentBuildProfileId()
            End If
        End If
        .text = ""
        .saved_text = ""
        .cursor_pos = 0
        .cursor_virtual_space = 0
        .vertical_scroll = 0
        .dirty = 0
        .file_encoding = TIKO_FILE_ENCODING_UTF8
        .saved_file_encoding = TIKO_FILE_ENCODING_UTF8
        .line_ending = 0
        .saved_line_ending = 0
        .file_type = entryFileType
        .file_type_id = IIf( _
            entryFileTypeId <> "" AndAlso entryFileTypeId <> "0", _
            entryFileTypeId, "" _
        )
        .tab_visible = entry.tab_visible
        .functions_collapsed = 0
        .bookmarks_collapsed = 0
        .bookmark_count = 0
        .breakpoint_count = 0
        .fold_count = 0
        .fold_header_cache_valid = 0
        .fold_header_count = 0
        .breakpoints = entry.breakpoints
        .foldpoints = entry.foldpoints
        .is_missing = 0
    End With
    tiko_DocumentCount += 1

    If sourcePath = "" OrElse tiko_ReadFile( _
        sourcePath, fileText, errorText, fileEncoding, fileLineEnding _
    ) = 0 Then
        tiko_Documents(documentIndex).is_missing = -1
        tiko_Documents(documentIndex).tab_visible = 0
        tiko_ProjectMissingCount += 1
    Else
        tiko_Documents(documentIndex).text = fileText
        tiko_Documents(documentIndex).saved_text = fileText
        tiko_Documents(documentIndex).file_encoding = fileEncoding
        tiko_Documents(documentIndex).saved_file_encoding = fileEncoding
        tiko_Documents(documentIndex).line_ending = fileLineEnding
        tiko_Documents(documentIndex).saved_line_ending = fileLineEnding
        Dim As Integer lineCount
        For charPosition As Integer = 0 To Len(fileText) - 1
            If fileText[charPosition] = 10 Then lineCount += 1
        Next charPosition
        With tiko_Documents(documentIndex)
            If .primary_cursor_pos < 0 Then .primary_cursor_pos = 0
            If .primary_cursor_pos > Len(fileText) Then _
                .primary_cursor_pos = Len(fileText)
            If .secondary_cursor_pos < 0 Then .secondary_cursor_pos = 0
            If .secondary_cursor_pos > Len(fileText) Then _
                .secondary_cursor_pos = Len(fileText)
            If .primary_cursor_virtual_space < 0 Then _
                .primary_cursor_virtual_space = 0
            If .primary_cursor_virtual_space > _
               TEXTBOX_MAX_VIRTUAL_SPACE Then _
                .primary_cursor_virtual_space = TEXTBOX_MAX_VIRTUAL_SPACE
            If .secondary_cursor_virtual_space < 0 Then _
                .secondary_cursor_virtual_space = 0
            If .secondary_cursor_virtual_space > _
               TEXTBOX_MAX_VIRTUAL_SPACE Then _
                .secondary_cursor_virtual_space = TEXTBOX_MAX_VIRTUAL_SPACE
            If tiko_ConfineCaretEnabled <> 0 Then
                .primary_cursor_virtual_space = 0
                .secondary_cursor_virtual_space = 0
            End If
            If .primary_vertical_scroll < 0 Then .primary_vertical_scroll = 0
            If .primary_vertical_scroll > lineCount Then _
                .primary_vertical_scroll = lineCount
            If .secondary_vertical_scroll < 0 Then _
                .secondary_vertical_scroll = 0
            If .secondary_vertical_scroll > lineCount Then _
                .secondary_vertical_scroll = lineCount
            If .split_focus <> 0 Then
                .cursor_pos = .secondary_cursor_pos
                .cursor_virtual_space = .secondary_cursor_virtual_space
                .vertical_scroll = .secondary_vertical_scroll
            Else
                .cursor_pos = .primary_cursor_pos
                .cursor_virtual_space = .primary_cursor_virtual_space
                .vertical_scroll = .primary_vertical_scroll
            End If
        End With
        If tiko_Documents(documentIndex).file_type <= 0 AndAlso _
           tiko_Documents(documentIndex).file_type_id = "" Then _
            tiko_Documents(documentIndex).file_type = _
                tiko_InferFileType(sourcePath)
        tiko_LoadProjectBookmarks(documentIndex, entry.bookmarks)
        tiko_LoadProjectBreakpoints(documentIndex, entry.breakpoints)
        tiko_LoadProjectFoldpoints(documentIndex, entry.foldpoints)
    End If

End Sub


Function tiko_LoadProjectFile(ByVal filename As String) As Integer

    Dim As Integer fileNumber
    Dim As Integer lineStart
    Dim As Integer lineEnd
    Dim As Integer activeTab = 0
    Dim As Integer currentTab
    Dim As Integer entryCount
    Dim As Integer projectMissingCount
    Dim As Integer projectLength
    Dim As Integer rawLength
    Dim As LongInt fileLength
    Dim As String rawText
    Dim As String projectText
    Dim As String projectBuild
    Dim As String projectOther32
    Dim As String projectOther64
    Dim As Integer projectManifest
    Dim As String projectCommandLine
    Dim As String projectNotes
    Dim As String keyText
    Dim As String valueText
    Dim As String lineText
    Dim As TikoProjectEntry entries(0 To TIKO_MAX_DOCUMENTS - 1)
    Dim As TikoProjectEntry currentEntry
    Dim As Integer hasCurrentFile
    Dim As Integer readingNotes
    Dim As Integer haveNoteLine

    If filename = "" Then Return 0
    fileNumber = FreeFile
    If Open(filename For Binary Access Read As #fileNumber) <> 0 Then
        tiko_SetStatus("Could not open project " & filename)
        Return 0
    End If

    fileLength = LOF(fileNumber)
    If fileLength < 2 OrElse fileLength > TIKO_MAX_PROJECT_BYTES Then
        Close #fileNumber
        tiko_SetStatus("Project file is empty or exceeds the 4 MiB limit")
        Return 0
    End If

    rawText = String(CInt(fileLength), Chr(0))
    If Get(fileNumber, , rawText) <> 0 Then
        Close #fileNumber
        tiko_SetStatus("Could not read project " & filename)
        Return 0
    End If
    Close #fileNumber

    If tiko_DecodeProjectBytes(rawText, projectText) = 0 Then
        tiko_SetStatus("Project file has an invalid text encoding")
        Return 0
    End If

    projectLength = Len(projectText)
    lineStart = 1
    While lineStart <= projectLength + 1
        lineEnd = InStr(lineStart, projectText, Chr(10))
        If lineEnd = 0 Then
            lineText = Mid(projectText, lineStart)
            lineStart = projectLength + 2
        Else
            lineText = Mid(projectText, lineStart, lineEnd - lineStart)
            lineStart = lineEnd + 1
        End If

        If lineText = "NOTES-START" Then
            readingNotes = -1
            haveNoteLine = 0
            Continue While
        Elseif lineText = "NOTES-END" Then
            readingNotes = 0
            Continue While
        End If
        If readingNotes <> 0 Then
            If haveNoteLine <> 0 Then projectNotes &= Chr(10)
            projectNotes &= lineText
            haveNoteLine = -1
            Continue While
        End If
        If lineText = "" OrElse Left(lineText, 1) = "'" OrElse _
           Left(lineText, 1) = "[" Then Continue While

        Dim As Integer equalsPosition = InStr(lineText, "=")
        If equalsPosition <= 1 Then Continue While
        keyText = Left(lineText, equalsPosition - 1)
        valueText = Mid(lineText, equalsPosition + 1)

        Select Case keyText
        Case "ProjectBuild": projectBuild = valueText
        Case "ProjectOther32": projectOther32 = valueText
        Case "ProjectOther64": projectOther64 = valueText
        Case "ProjectManifest": projectManifest = IIf(valueText = "1", -1, 0)
        Case "ProjectCommandLine": projectCommandLine = valueText
        Case "ActiveTab": activeTab = Val(valueText)
        Case "File"
            tiko_ClearProjectEntry(currentEntry)
            currentEntry.filename = valueText
            hasCurrentFile = -1
        Case "FileType": currentEntry.file_type = valueText
        Case "TabIndex": currentEntry.tab_visible = IIf(Val(valueText) <> 0, -1, 0)
        Case "FirstLine"
            currentEntry.first_line = _
                tiko_ProjectBoundedNumber(valueText, TIKO_MAX_SOURCE_BYTES)
        Case "Position"
            currentEntry.position = _
                tiko_ProjectBoundedNumber(valueText, TIKO_MAX_SOURCE_BYTES)
        Case "FirstLine1"
            currentEntry.first_line1 = _
                tiko_ProjectBoundedNumber(valueText, TIKO_MAX_SOURCE_BYTES)
        Case "Position1"
            currentEntry.position1 = _
                tiko_ProjectBoundedNumber(valueText, TIKO_MAX_SOURCE_BYTES)
        Case "VirtualSpace"
            currentEntry.cursor_virtual_space = _
                tiko_ProjectVirtualSpaceNumber(valueText)
        Case "VirtualSpace1"
            currentEntry.cursor_virtual_space1 = _
                tiko_ProjectVirtualSpaceNumber(valueText)
        Case "SplitMode"
            currentEntry.split_mode = tiko_ProjectBoundedNumber( _
                valueText, TIKO_SPLIT_TOP_BOTTOM _
            )
        Case "SplitPositionX"
            currentEntry.split_position_x = _
                tiko_ProjectBoundedNumber( _
                    valueText, TIKO_MAX_WINDOW_COORDINATE _
                )
        Case "SplitPositionY"
            currentEntry.split_position_y = _
                tiko_ProjectBoundedNumber( _
                    valueText, TIKO_MAX_WINDOW_COORDINATE _
                )
        Case "FocusEdit"
            currentEntry.focus_edit = tiko_ProjectBoundedNumber(valueText, 1)
        Case "Bookmarks": currentEntry.bookmarks = valueText
        Case "BreakPoints": currentEntry.breakpoints = valueText
        Case "FoldPoints": currentEntry.foldpoints = valueText
        Case "FileEnd"
            If hasCurrentFile <> 0 Then
                If entryCount >= TIKO_MAX_DOCUMENTS Then
                    tiko_SetStatus("Project contains more than 256 source files")
                    Return 0
                End If
                entries(entryCount) = currentEntry
                entryCount += 1
                tiko_ClearProjectEntry(currentEntry)
                hasCurrentFile = 0
            End If
        End Select
    Wend

    If hasCurrentFile <> 0 Then
        tiko_SetStatus("Project file ended inside a source file entry")
        Return 0
    End If

    tiko_ClearDocumentRecords
    tiko_ProjectPath = filename
    tiko_ProjectName = tiko_GetBaseName(filename)
    tiko_SessionActive = 0
    tiko_SessionPath = ""
    tiko_SessionName = ""
    tiko_SessionBuildConfig = ""
    tiko_SessionCommandLine = ""
    tiko_ProjectBuildId = projectBuild
    tiko_ProjectOther32 = projectOther32
    tiko_ProjectOther64 = projectOther64
    tiko_ProjectManifestEnabled = projectManifest
    tiko_ProjectCommandLine = projectCommandLine
    tiko_ProjectNotes = projectNotes
    tiko_ProjectMissingCount = 0
    tiko_ProjectActive = -1
    tiko_ExplorerScroll = 0

    For entryIndex As Integer = 0 To entryCount - 1
        tiko_AddProjectDocument(entries(entryIndex), filename)
    Next entryIndex
    projectMissingCount = tiko_ProjectMissingCount

    tiko_ResetExplorerCategoryExpansion(-1)

    currentTab = 0
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).is_missing <> 0 OrElse _
           tiko_Documents(documentIndex).tab_visible = 0 Then Continue For
        If currentTab = activeTab Then
            tiko_ActiveDocument = documentIndex
            Exit For
        End If
        currentTab += 1
    Next documentIndex

    If tiko_ActiveDocument < 0 Then
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).is_missing <> 0 OrElse _
               tiko_Documents(documentIndex).tab_visible = 0 Then Continue For
            tiko_ActiveDocument = documentIndex
            Exit For
        Next documentIndex
    End If

    If tiko_ActiveDocument >= 0 Then
        tiko_DisplayDocument(tiko_ActiveDocument)
    Else
        tiko_ClearDocumentView
    End If

    tiko_RefreshDocumentList
    tiko_UpdateWindowTitle
    If tiko_OutputPage = 4 Then tiko_ShowOutputPage(4)
    tiko_ResizeWidgets
    If projectMissingCount > 0 Then
        tiko_SetStatus("Project opened with " & _
            LTrim(Str(projectMissingCount)) & " missing or unreadable file(s)")
    Else
        tiko_SetStatus("Opened project " & tiko_ProjectName)
    End If

    tiko_RecordWorkspace(filename, -1)
    Return -1

End Function


Private Function tiko_ProjectBookmarksText( _
    ByVal documentIndex As Integer _
) As String

    Dim As Integer lineNumber
    Dim As Integer lineStart
    Dim As String bookmarkText
    Dim As String sourceText = tiko_Documents(documentIndex).text

    For bookmarkIndex As Integer = 0 To _
        tiko_Documents(documentIndex).bookmark_count - 1
        If bookmarkIndex > 0 Then bookmarkText &= ","
        lineStart = tiko_Documents(documentIndex).bookmark_offsets(bookmarkIndex)
        lineNumber = tiko_LineNumberAt(sourceText, lineStart) - 1
        If lineNumber < 0 Then lineNumber = 0
        bookmarkText &= LTrim(Str(lineNumber))
    Next bookmarkIndex

    Return bookmarkText

End Function


Private Function tiko_ProjectBreakpointsText( _
    ByVal documentIndex As Integer _
) As String

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then _
        Return ""
    If tiko_Documents(documentIndex).is_missing <> 0 Then _
        Return tiko_Documents(documentIndex).breakpoints
    Return tiko_BreakpointListText(tiko_Documents(documentIndex))

End Function


Private Function tiko_ProjectFoldpointsText( _
    ByVal documentIndex As Integer _
) As String

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then _
        Return ""
    If tiko_Documents(documentIndex).is_missing <> 0 Then _
        Return tiko_Documents(documentIndex).foldpoints
    Return tiko_FoldListText( _
        tiko_Documents(documentIndex), tiko_Documents(documentIndex).text _
    )

End Function


Function tiko_SaveProjectFile(ByVal filename As String) As Integer

    Dim As Integer activeTab = 0
    Dim As Integer fileType
    Dim As String errorText
    Dim As String fileTypeId
    Dim As String projectText
    Dim As String relativePath
    Dim As String sourceLineEnding = Chr(13) & Chr(10)

    If filename = "" Then Return 0
    tiko_CaptureActiveDocument
    tiko_CaptureOutputNotes

    If tiko_ActiveDocument >= 0 AndAlso _
       tiko_ActiveDocument < tiko_DocumentCount AndAlso _
       tiko_Documents(tiko_ActiveDocument).tab_visible <> 0 Then
        For documentIndex As Integer = 0 To tiko_ActiveDocument - 1
            If tiko_Documents(documentIndex).tab_visible <> 0 Then activeTab += 1
        Next documentIndex
    End If

    projectText = "' PROJECT FILE" & sourceLineEnding
    projectText &= "ProjectBuild=" & tiko_ProjectBuildId & sourceLineEnding
    projectText &= "ProjectOther32=" & tiko_ProjectOther32 & sourceLineEnding
    projectText &= "ProjectOther64=" & tiko_ProjectOther64 & sourceLineEnding
    ' Older Tiko readers ignore this optional native project preference.
    projectText &= "ProjectManifest=" & IIf(tiko_ProjectManifestEnabled <> 0, "1", "0") & sourceLineEnding
    projectText &= "ProjectCommandLine=" & tiko_ProjectCommandLine & sourceLineEnding
    projectText &= "ActiveTab=" & LTrim(Str(activeTab)) & sourceLineEnding

    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).path = "" Then Continue For
        relativePath = tiko_ProjectRelativePath( _
            filename, tiko_Documents(documentIndex).path _
        )
        fileTypeId = tiko_DocumentFileTypeId(documentIndex)
        If fileTypeId = "" OrElse fileTypeId = "0" Then
            fileType = tiko_Documents(documentIndex).file_type
            If fileType < 1 OrElse fileType > 5 Then _
                fileType = tiko_InferFileType( _
                    tiko_Documents(documentIndex).path _
                )
            fileTypeId = LTrim(Str(fileType))
        End If
        projectText &= "File=" & relativePath & sourceLineEnding
        projectText &= "FileType=" & fileTypeId & sourceLineEnding
        projectText &= "TabIndex=" & _
            IIf(tiko_Documents(documentIndex).tab_visible <> 0, "-1", "0") & _
            sourceLineEnding
        projectText &= "Bookmarks=" & _
            tiko_ProjectBookmarksText(documentIndex) & sourceLineEnding
        projectText &= "BreakPoints=" & _
            tiko_ProjectBreakpointsText(documentIndex) & sourceLineEnding
        projectText &= "FoldPoints=" & _
            tiko_ProjectFoldpointsText(documentIndex) & sourceLineEnding
        projectText &= "FirstLine=" & _
            LTrim(Str(tiko_Documents(documentIndex).primary_vertical_scroll)) & _
            sourceLineEnding
        projectText &= "Position=" & _
            LTrim(Str(tiko_Documents(documentIndex).primary_cursor_pos)) & _
            sourceLineEnding
        projectText &= "VirtualSpace=" & _
            LTrim(Str(tiko_Documents(documentIndex).primary_cursor_virtual_space)) & _
            sourceLineEnding
        projectText &= "FirstLine1=" & _
            LTrim(Str(tiko_Documents(documentIndex).secondary_vertical_scroll)) & _
            sourceLineEnding
        projectText &= "Position1=" & _
            LTrim(Str(tiko_Documents(documentIndex).secondary_cursor_pos)) & _
            sourceLineEnding
        projectText &= "VirtualSpace1=" & _
            LTrim(Str(tiko_Documents(documentIndex).secondary_cursor_virtual_space)) & _
            sourceLineEnding
        projectText &= "SplitMode=" & _
            LTrim(Str(tiko_Documents(documentIndex).split_mode)) & _
            sourceLineEnding
        projectText &= "SplitPositionX=" & _
            LTrim(Str(tiko_Documents(documentIndex).split_position_x)) & _
            sourceLineEnding
        projectText &= "SplitPositionY=" & _
            LTrim(Str(tiko_Documents(documentIndex).split_position_y)) & _
            sourceLineEnding
        projectText &= "FocusEdit=" & _
            LTrim(Str(tiko_Documents(documentIndex).split_focus)) & _
            sourceLineEnding
        projectText &= "FileEnd=[-]" & sourceLineEnding
        If Len(projectText) > TIKO_MAX_PROJECT_BYTES Then
            tiko_SetStatus("Project is larger than the 4 MiB project limit")
            Return 0
        End If
    Next documentIndex

    projectText &= sourceLineEnding & "[Notes]" & sourceLineEnding
    projectText &= "NOTES-START" & sourceLineEnding
    projectText &= tiko_ProjectNotes & sourceLineEnding
    projectText &= "NOTES-END" & sourceLineEnding
    If Len(projectText) > TIKO_MAX_PROJECT_BYTES Then
        tiko_SetStatus("Project is larger than the 4 MiB project limit")
        Return 0
    End If
    If tiko_SaveFile(filename, tiko_EncodeProjectBytes(projectText), errorText) = 0 Then
        tiko_SetStatus(errorText)
        Return 0
    End If

    tiko_ProjectPath = filename
    tiko_ProjectName = tiko_GetBaseName(filename)
    tiko_ProjectActive = -1
    tiko_ProjectMissingCount = 0
    tiko_RecordWorkspace(filename, -1)
    tiko_UpdateWindowTitle
    tiko_SetStatus("Saved project " & tiko_ProjectName)
    Return -1

End Function


Private Sub tiko_OpenProjectSaveDialog()

    Dim As Integer dialogHeight = 340
    Dim As Integer dialogWidth = 400
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As String suggestedName = "untitled.tiko"

    If tiko_ProjectPath <> "" Then _
        suggestedName = tiko_GetBaseName(tiko_ProjectPath)
    backend_GetSize screenWidth, screenHeight
    tiko_ActiveDialog = filedialog_CreateSaveAtPath( _
        "tiko_project_save_dialog", _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, CurDir, suggestedName _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_PROJECT_SAVE
        gui_AddWidget(tiko_ActiveDialog)
    End If

End Sub


Sub tiko_OpenProjectDialog()

    Dim As Integer dialogHeight = 340
    Dim As Integer dialogWidth = 400
    Dim As Integer screenHeight
    Dim As Integer screenWidth

    If tiko_ActiveDialog <> 0 Then Exit Sub
    backend_GetSize screenWidth, screenHeight
    tiko_ActiveDialog = filedialog_CreateAtPath( _
        "tiko_project_open_dialog", _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, CurDir _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_PROJECT_OPEN
        gui_AddWidget(tiko_ActiveDialog)
    End If

End Sub


Sub tiko_OpenProjectAddFilesDialog()

    Dim As Integer dialogHeight = 340
    Dim As Integer dialogWidth = 400
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As String initialPath

    If tiko_ProjectActive = 0 Then
        tiko_SetStatus("There is no active project")
        Return
    End If
    If tiko_ProjectPath = "" Then
        tiko_SetStatus("Save the project before adding files")
        Return
    End If
    If tiko_ActiveDialog <> 0 Then Return

    initialPath = tiko_ProjectDirectory(tiko_ProjectPath)
    If initialPath = "" Then initialPath = CurDir
    backend_GetSize screenWidth, screenHeight
    tiko_ActiveDialog = filedialog_CreateAtPath( _
        "tiko_project_add_file_dialog", _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, initialPath _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_PROJECT_ADD_FILE
        gui_AddWidget(tiko_ActiveDialog)
    End If

End Sub


Sub tiko_AddProjectFile(ByVal filename As String)

    Dim As Integer categoryIndex
    Dim As Integer documentIndex
    Dim As TikoProjectEntry entry

    If tiko_ProjectActive = 0 OrElse tiko_ProjectPath = "" Then Return
    If filename = "" Then Return
    If InStr(filename, Chr(10)) <> 0 OrElse _
       InStr(filename, Chr(13)) <> 0 Then
        tiko_SetStatus("A project source path contains a line break")
        Return
    End If
    If tiko_IsPathOpen(filename, -1) <> 0 Then
        tiko_SetStatus("That file is already in the project")
        Return
    End If
    If tiko_DocumentCount >= TIKO_MAX_DOCUMENTS Then
        tiko_SetStatus("The project file limit is 256")
        Return
    End If

    tiko_ClearProjectEntry(entry)
    entry.filename = filename
    entry.file_type = LTrim(Str(tiko_InferFileType(filename)))
    entry.tab_visible = 0
    documentIndex = tiko_DocumentCount
    tiko_AddProjectDocument(entry, tiko_ProjectPath)

    categoryIndex = tiko_ExplorerCategoryFind( _
        tiko_DocumentFileTypeId(documentIndex) _
    )
    If categoryIndex >= 1 AndAlso _
       categoryIndex < tiko_ExplorerCategoryCount Then
        tiko_CategoryExpanded(categoryIndex) = -1
    End If
    tiko_RefreshDocumentList
    tiko_ResizeWidgets

    If tiko_SaveProjectFile(tiko_ProjectPath) <> 0 Then _
        tiko_SetStatus("Added " & tiko_Documents(documentIndex).title & _
            " to project " & tiko_ProjectName)

End Sub


Sub tiko_SaveProject()

    If tiko_ProjectActive = 0 Then
        tiko_SetStatus("There is no active project")
        Return
    End If
    If tiko_ProjectPath = "" Then
        tiko_SaveProjectAs
        Return
    End If
    tiko_SaveProjectFile(tiko_ProjectPath)

End Sub


Function tiko_ProjectFileTypeName(ByVal fileType As Integer) As String

    Select Case fileType
    Case 1: Return "Main"
    Case 2: Return "Module"
    Case 3: Return "Normal"
    Case 4: Return "Resource"
    Case 5: Return "Header"
    End Select

    Return "Normal"

End Function


Function tiko_ProjectFileTypeRole( _
    ByRef fileTypeId As Const String _
) As Integer

    Select Case fileTypeId
    Case "1": Return 1
    Case "2": Return 2
    Case "3": Return 3
    Case "4": Return 4
    Case "5": Return 5
    End Select

    Return 0

End Function


Function tiko_ProjectFileTypeNameById( _
    ByRef fileTypeId As Const String _
) As String

    Dim As Integer categoryIndex = tiko_ExplorerCategoryFind(fileTypeId)
    If categoryIndex >= 0 Then _
        Return tiko_ExplorerCategories(categoryIndex).description
    Dim As Integer fileType = tiko_ProjectFileTypeRole(fileTypeId)
    If fileType > 0 Then Return tiko_ProjectFileTypeName(fileType)
    If fileTypeId <> "" Then Return fileTypeId
    Return tiko_ProjectFileTypeName(3)

End Function


Private Function tiko_NormalProjectFileTypeId( _
    ByRef excludedId As Const String _
) As String

    Dim As Integer categoryIndex = tiko_ExplorerCategoryFind("3")
    If categoryIndex > 0 AndAlso _
       tiko_ExplorerCategories(categoryIndex).fileTypeId <> excludedId Then _
        Return tiko_ExplorerCategories(categoryIndex).fileTypeId
    Return "3"

End Function


Sub tiko_SetProjectFileTypeCategory(ByVal categoryIndex As Integer)

    Dim As Integer originalTypes(0 To TIKO_MAX_DOCUMENTS - 1)
    Dim As String originalTypeIds(0 To TIKO_MAX_DOCUMENTS - 1)
    Dim As Integer targetRole
    Dim As String targetId
    Dim As String normalId

    If tiko_ProjectActive = 0 Then Return
    If categoryIndex < 1 OrElse _
       categoryIndex >= tiko_ExplorerCategoryCount Then Return
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return
    targetId = tiko_ExplorerCategories(categoryIndex).fileTypeId
    targetRole = tiko_ProjectFileTypeRole(targetId)
    If tiko_DocumentFileTypeId(tiko_ActiveDocument) = targetId AndAlso _
       (targetRole = 0 OrElse _
        tiko_Documents(tiko_ActiveDocument).file_type = targetRole) Then Return

    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        originalTypes(documentIndex) = tiko_Documents(documentIndex).file_type
        originalTypeIds(documentIndex) = _
            tiko_Documents(documentIndex).file_type_id
    Next documentIndex

    ' A project has one Main file and one Resource file. Moving either role
    ' keeps the previous document in the project as a Normal file.
    If targetRole = 1 OrElse targetRole = 4 Then
        normalId = tiko_NormalProjectFileTypeId(targetId)
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If documentIndex = tiko_ActiveDocument Then Continue For
            If tiko_Documents(documentIndex).file_type = targetRole Then
                tiko_Documents(documentIndex).file_type = 3
                tiko_Documents(documentIndex).file_type_id = normalId
            End If
        Next documentIndex
    End If

    tiko_Documents(tiko_ActiveDocument).file_type = targetRole
    tiko_Documents(tiko_ActiveDocument).file_type_id = targetId
    tiko_RefreshDocumentList

    If tiko_ProjectPath <> "" Then
        If tiko_SaveProjectFile(tiko_ProjectPath) = 0 Then
            For documentIndex As Integer = 0 To tiko_DocumentCount - 1
                tiko_Documents(documentIndex).file_type = _
                    originalTypes(documentIndex)
                tiko_Documents(documentIndex).file_type_id = _
                    originalTypeIds(documentIndex)
            Next documentIndex
            tiko_RefreshDocumentList
            Return
        End If
    End If

    tiko_SetStatus( _
        "Set project file type to " & _
            tiko_ProjectFileTypeNameById(targetId) _
    )

End Sub


Sub tiko_SetProjectFileType(ByVal fileType As Integer)

    Dim As Integer categoryIndex

    If fileType < 1 OrElse fileType > 5 Then Return
    categoryIndex = tiko_ExplorerCategoryFind(LTrim(Str(fileType)))
    If categoryIndex >= 1 Then _
        tiko_SetProjectFileTypeCategory(categoryIndex)

End Sub


Sub tiko_SaveProjectAs()

    If tiko_ActiveDialog <> 0 Then Return
    tiko_OpenProjectSaveDialog

End Sub


Sub tiko_LoadProject(ByVal filename As String)

    tiko_CaptureActiveDocument
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).dirty <> 0 Then
            tiko_SetStatus("Save or close modified files before opening a project")
            Return
        End If
    Next documentIndex

    tiko_LoadProjectFile(filename)

End Sub


Sub tiko_NewProject()

    tiko_CaptureOutputNotes
    tiko_CaptureActiveDocument
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).dirty <> 0 Then
            tiko_SetStatus("Save or close modified files before creating a project")
            Return
        End If
    Next documentIndex

    If tiko_ActiveDialog <> 0 Then Return
    tiko_OpenNewProjectOptions

End Sub

Sub tiko_CloseProject()

    tiko_CaptureOutputNotes
    tiko_CaptureActiveDocument
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).dirty <> 0 Then
            tiko_SetStatus("Save or close modified files before closing a project")
            Return
        End If
    Next documentIndex

    tiko_ClearDocumentRecords
    tiko_ProjectActive = 0
    tiko_ResetExplorerCategoryExpansion(0)
    tiko_ProjectPath = ""
    tiko_ProjectName = ""
    tiko_ProjectBuildId = ""
    tiko_ProjectOther32 = ""
    tiko_ProjectOther64 = ""
    tiko_ProjectManifestEnabled = 0
    tiko_ProjectCommandLine = ""
    tiko_ProjectNotes = ""
    tiko_ProjectMissingCount = 0
    tiko_SessionActive = 0
    tiko_SessionPath = ""
    tiko_SessionName = ""
    tiko_SessionBuildConfig = ""
    tiko_SessionCommandLine = ""
    tiko_ClearLastWorkspace
    tiko_ClearDocumentView
    If tiko_OutputPage = 4 Then tiko_ShowOutputPage(4)
    tiko_SetStatus("Project closed")

End Sub

' end of tiko_native_project.bi
