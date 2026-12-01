/'
    Project: Tiko Editor Native Help
    --------------------------------

    File: tiko_native_help.bi

    Purpose:

        Display Tiko's bundled topics and the FreeBASIC manual through
        native omaGUI document viewers.

    Responsibilities:

        - load bounded topic and keyword indexes
        - show Tiko's RTF topics and FreeBASIC's on-demand CHM topics
        - route local manual links and context-sensitive help requests
        - show application information

    This file intentionally does NOT contain:

        - generic HTML or RTF parsing and document rendering
        - source-file editing or project persistence
        - platform-native help viewer controls
'/ 

#pragma once

Const TIKO_HELP_MAX_TOPICS As Integer = 4096
Const TIKO_HELP_MAX_TOC_BYTES As Integer = 1048576
Const TIKO_HELP_MAX_TOC_LINE_BYTES As Integer = 1024
Const TIKO_HELP_MAX_TITLE_BYTES As Integer = 256
Const TIKO_HELP_MAX_FILENAME_BYTES As Integer = 128
Const TIKO_HELP_MAX_KEYWORDS As Integer = 8192
Const TIKO_HELP_MAX_KEYWORD_BYTES As Integer = 524288
Const TIKO_HELP_MAX_KEYWORD_LINE_BYTES As Integer = 512
Const TIKO_HELP_TOPIC_ROW_HEIGHT As Integer = 22
' The saved help window has a wide topic column and a separate reading surface.
Const TIKO_HELP_WINDOW_WIDTH As Integer = 786
Const TIKO_HELP_WINDOW_HEIGHT As Integer = 593
Const TIKO_HELP_TOPIC_WIDTH As Integer = 260
Const TIKO_HELP_TITLE_HEIGHT As Integer = 30
Const TIKO_HELP_MAX_RTF_BYTES As Integer = RTFVIEW_MAX_INPUT_BYTES
Const TIKO_HELP_MAX_TEXT_BYTES As Integer = 65536

Type TikoHelpTopic
    As String title
    As String filename
End Type

Type TikoHelpKeyword
    As String keyword
    As Integer topic_index
End Type

Dim Shared As TikoHelpTopic tiko_HelpTopics(0 To TIKO_HELP_MAX_TOPICS - 1)
Dim Shared As TikoHelpKeyword tiko_HelpKeywords(0 To TIKO_HELP_MAX_KEYWORDS - 1)
Dim Shared As Integer tiko_HelpTopicCount
Dim Shared As Integer tiko_HelpKeywordCount
Dim Shared As Widget Ptr tiko_HelpTopicList
Dim Shared As Widget Ptr tiko_HtmlHelpText
Dim Shared As String tiko_HelpDirectory
Dim Shared As Integer tiko_HelpLoadedMode = -1
Dim Shared As Integer tiko_HelpKeywordsLoaded
Dim Shared As ChmArchive Ptr tiko_HelpArchive
Dim Shared As String tiko_HelpArchivePath
Dim Shared As Integer tiko_HelpMode = -1
Dim Shared As Integer tiko_HelpLastTopic = -1
Dim Shared As String tiko_HelpPendingAnchor
Dim Shared As Integer tiko_HelpPendingAnchorTopic = -1

Declare Sub tiko_HelpUpdate()
Declare Function tiko_HelpCandidateDirectory( _
    ByVal helpKind As Integer, ByVal candidateIndex As Integer _
) As String

' -------------------------------------------------------------------------
' Path and index handling
' -------------------------------------------------------------------------

Private Function tiko_HelpPathSeparator() As String
#If Defined(__FB_WIN32__)
    Return Chr(92)
#Else
    Return "/"
#EndIf
End Function


Private Function tiko_HelpJoinPath( _
    ByVal directoryName As String, ByVal childName As String _
) As String

    If directoryName = "" Then Return childName
    If childName = "" Then Return directoryName
    If Right(directoryName, 1) = "/" OrElse _
       Right(directoryName, 1) = Chr(92) Then _
        Return directoryName & childName

    Return directoryName & tiko_HelpPathSeparator() & childName

End Function


Private Function tiko_HelpValidFilename(ByVal filename As String) As Integer

    Dim As Integer characterCode
    Dim As String lowercaseFilename

    If filename = "" OrElse _
       Len(filename) > TIKO_HELP_MAX_FILENAME_BYTES Then Return 0
    lowercaseFilename = LCase(filename)
    If Right(lowercaseFilename, 4) <> ".rtf" AndAlso _
       Right(lowercaseFilename, 5) <> ".html" Then Return 0
    If InStr(filename, "..") <> 0 Then Return 0

    For charPosition As Integer = 1 To Len(filename)
        characterCode = Asc(Mid(filename, charPosition, 1))
        If (characterCode >= 48 AndAlso characterCode <= 57) OrElse _
           (characterCode >= 65 AndAlso characterCode <= 90) OrElse _
           (characterCode >= 97 AndAlso characterCode <= 122) OrElse _
           characterCode = 45 OrElse characterCode = 46 OrElse _
           characterCode = 95 Then
            Continue For
        End If
        Return 0
    Next charPosition

    Return -1

End Function


Private Function tiko_HelpDecodeSitemapValue( _
    ByVal sourceText As String _
) As String

    Dim As String result
    Dim As String entityName
    Dim As Integer semicolonPosition
    Dim As Integer charPosition

    charPosition = 1
    While charPosition <= Len(sourceText)
        If Mid(sourceText, charPosition, 1) <> "&" Then
            result &= Mid(sourceText, charPosition, 1)
            charPosition += 1
            Continue While
        End If
        semicolonPosition = InStr(charPosition + 1, sourceText, ";")
        If semicolonPosition = 0 OrElse _
           semicolonPosition - charPosition > 12 Then
            result &= "&"
            charPosition += 1
            Continue While
        End If
        entityName = LCase(Mid( _
            sourceText, charPosition + 1, _
            semicolonPosition - charPosition - 1 _
        ))
        Select Case entityName
        Case "amp": result &= "&"
        Case "lt": result &= "<"
        Case "gt": result &= ">"
        Case "quot": result &= Chr(34)
        Case "apos", "#39": result &= "'"
        Case "nbsp": result &= " "
        Case Else
            result &= Mid( _
                sourceText, charPosition, semicolonPosition - charPosition + 1 _
            )
        End Select
        charPosition = semicolonPosition + 1
    Wend

    Return result

End Function


Private Function tiko_HelpGetAttribute( _
    ByVal tagText As String, ByVal attributeName As String _
) As String

    Dim As Integer namePosition
    Dim As Integer valuePosition
    Dim As Integer endPosition
    Dim As Integer quoteCharacter
    Dim As String lowerTag
    Dim As String candidateName

    lowerTag = LCase(tagText)
    candidateName = LCase(attributeName)
    namePosition = 1
    While namePosition <= Len(lowerTag)
        namePosition = InStr(namePosition, lowerTag, candidateName)
        If namePosition = 0 Then Return ""
        If namePosition > 1 Then
            If Not (Mid(lowerTag, namePosition - 1, 1) = " " OrElse _
                    Mid(lowerTag, namePosition - 1, 1) = Chr(9) OrElse _
                    Mid(lowerTag, namePosition - 1, 1) = Chr(10) OrElse _
                    Mid(lowerTag, namePosition - 1, 1) = Chr(13)) Then
                namePosition += Len(candidateName)
                Continue While
            End If
        End If
        valuePosition = namePosition + Len(candidateName)
        While valuePosition <= Len(tagText) AndAlso _
              Asc(Mid(tagText, valuePosition, 1)) <= 32
            valuePosition += 1
        Wend
        If valuePosition > Len(tagText) OrElse _
           Mid(tagText, valuePosition, 1) <> "=" Then
            namePosition += Len(candidateName)
            Continue While
        End If
        valuePosition += 1
        While valuePosition <= Len(tagText) AndAlso _
              Asc(Mid(tagText, valuePosition, 1)) <= 32
            valuePosition += 1
        Wend
        If valuePosition > Len(tagText) Then Return ""
        quoteCharacter = Asc(Mid(tagText, valuePosition, 1))
        If quoteCharacter = 34 OrElse quoteCharacter = 39 Then
            valuePosition += 1
            endPosition = InStr(valuePosition, tagText, Chr(quoteCharacter))
            If endPosition = 0 Then Return ""
            Return tiko_HelpDecodeSitemapValue(Mid( _
                tagText, valuePosition, endPosition - valuePosition _
            ))
        End If
        endPosition = valuePosition
        While endPosition <= Len(tagText) AndAlso _
              Asc(Mid(tagText, endPosition, 1)) > 32 AndAlso _
              Mid(tagText, endPosition, 1) <> ">"
            endPosition += 1
        Wend
        Return tiko_HelpDecodeSitemapValue(Mid( _
            tagText, valuePosition, endPosition - valuePosition _
        ))
    Wend

    Return ""

End Function


Private Function tiko_HelpNormalizeMemberPath( _
    ByVal sourcePath As String, ByRef normalizedPath As String _
) As Integer

    Dim As String decodedPath
    Dim As String pathPart
    Dim As String pathSegment
    Dim As String safePath
    Dim As Integer queryPosition
    Dim As Integer fragmentPosition
    Dim As Integer characterCode
    Dim As Integer highDigit
    Dim As Integer lowDigit
    Dim As Integer hexCharacter
    Dim As Integer segmentStart
    Dim As Integer charPosition

    normalizedPath = ""
    sourcePath = Trim(sourcePath)
    fragmentPosition = InStr(sourcePath, "#")
    If fragmentPosition > 0 Then sourcePath = Left(sourcePath, fragmentPosition - 1)
    queryPosition = InStr(sourcePath, "?")
    If queryPosition > 0 Then sourcePath = Left(sourcePath, queryPosition - 1)
    If sourcePath = "" OrElse InStr(sourcePath, ":") > 0 Then Return 0
    If Left(sourcePath, 2) = "//" OrElse _
       Left(sourcePath, 2) = Chr(92) & Chr(92) Then Return 0

    decodedPath = ""
    charPosition = 1
    While charPosition <= Len(sourcePath)
        If Mid(sourcePath, charPosition, 1) = "%" Then
            If charPosition + 2 > Len(sourcePath) Then Return 0
            highDigit = -1
            lowDigit = -1
            For hexPosition As Integer = 1 To 2
                hexCharacter = Asc(Mid( _
                    sourcePath, charPosition + hexPosition, 1 _
                ))
                If hexCharacter >= 48 AndAlso hexCharacter <= 57 Then
                    If hexPosition = 1 Then _
                        highDigit = hexCharacter - 48 _
                    Else _
                        lowDigit = hexCharacter - 48
                Elseif hexCharacter >= 65 AndAlso hexCharacter <= 70 Then
                    If hexPosition = 1 Then _
                        highDigit = hexCharacter - 55 _
                    Else _
                        lowDigit = hexCharacter - 55
                Elseif hexCharacter >= 97 AndAlso hexCharacter <= 102 Then
                    If hexPosition = 1 Then _
                        highDigit = hexCharacter - 87 _
                    Else _
                        lowDigit = hexCharacter - 87
                End If
            Next hexPosition
            If highDigit < 0 OrElse lowDigit < 0 Then Return 0
            characterCode = highDigit * 16 + lowDigit
            If characterCode = 0 OrElse characterCode < 32 Then Return 0
            decodedPath &= Chr(characterCode)
            charPosition += 3
        Else
            decodedPath &= Mid(sourcePath, charPosition, 1)
            charPosition += 1
        End If
    Wend

    pathPart = LCase(decodedPath)
    For charPosition = 1 To Len(pathPart)
        If Mid(pathPart, charPosition, 1) = Chr(92) Then _
            Mid(pathPart, charPosition, 1) = "/"
    Next charPosition
    While Len(pathPart) > 0 AndAlso Left(pathPart, 1) = "/"
        pathPart = Mid(pathPart, 2)
    Wend
    If pathPart = "" OrElse Len(pathPart) > TIKO_HELP_MAX_FILENAME_BYTES Then _
        Return 0

    segmentStart = 1
    For charPosition = 1 To Len(pathPart) + 1
        If charPosition <= Len(pathPart) AndAlso _
           Mid(pathPart, charPosition, 1) <> "/" Then Continue For
        pathSegment = Mid(pathPart, segmentStart, charPosition - segmentStart)
        If pathSegment = ".." OrElse pathSegment = "" Then Return 0
        If pathSegment <> "." Then
            If safePath <> "" Then safePath &= "/"
            safePath &= pathSegment
        End If
        segmentStart = charPosition + 1
    Next charPosition

    If safePath = "" Then Return 0
    normalizedPath = safePath
    Return -1

End Function


Private Function tiko_HelpFindTopic( _
    ByVal filename As String _
) As Integer

    Dim As String normalizedName

    If tiko_HelpNormalizeMemberPath(filename, normalizedName) = 0 Then _
        Return -1
    For topicIndex As Integer = 0 To tiko_HelpTopicCount - 1
        If tiko_HelpTopics(topicIndex).filename = normalizedName Then _
            Return topicIndex
    Next topicIndex
    Return -1

End Function


Private Function tiko_HelpPageTitle(ByVal filename As String) As String

    Dim As Integer slashPosition
    Dim As Integer dotPosition

    slashPosition = InStrRev(filename, "/")
    If slashPosition > 0 Then filename = Mid(filename, slashPosition + 1)
    dotPosition = InStrRev(filename, ".")
    If dotPosition > 1 Then filename = Left(filename, dotPosition - 1)
    Return filename

End Function


Private Function tiko_HelpAddTopic( _
    ByVal titleText As String, ByVal filename As String _
) As Integer

    Dim As Integer topicIndex
    Dim As String normalizedName

    If tiko_HelpNormalizeMemberPath(filename, normalizedName) = 0 Then _
        Return -1
    If Right(LCase(normalizedName), 5) <> ".html" AndAlso _
       Right(LCase(normalizedName), 4) <> ".htm" Then Return -1
    topicIndex = tiko_HelpFindTopic(normalizedName)
    If topicIndex >= 0 Then Return topicIndex
    If tiko_HelpTopicCount >= TIKO_HELP_MAX_TOPICS Then Return -1

    titleText = Trim(titleText)
    If titleText = "" Then titleText = tiko_HelpPageTitle(normalizedName)
    If Len(titleText) > TIKO_HELP_MAX_TITLE_BYTES Then _
        titleText = Left(titleText, TIKO_HELP_MAX_TITLE_BYTES)
    topicIndex = tiko_HelpTopicCount
    tiko_HelpTopics(topicIndex).title = titleText
    tiko_HelpTopics(topicIndex).filename = normalizedName
    tiko_HelpTopicCount += 1
    If tiko_HelpTopicList <> 0 AndAlso _
       tiko_HelpMode = TIKO_HELP_FREEBASIC Then _
        listbox_AddItem(tiko_HelpTopicList, titleText)
    Return topicIndex

End Function


Private Function tiko_HelpParseSitemap( _
    ByRef sitemapText As Const String, ByVal keywordMode As Integer, _
    ByRef errorText As String _
) As Integer

    Dim As Integer objectPosition
    Dim As Integer openTagEnd
    Dim As Integer closeTagStart
    Dim As Integer parameterPosition
    Dim As Integer parameterEnd
    Dim As Integer topicIndex
    Dim As Integer characterCode
    Dim As String lowerMarkup
    Dim As String objectTag
    Dim As String objectBody
    Dim As String parameterTag
    Dim As String objectType
    Dim As String titleText
    Dim As String localPath

    errorText = ""
    lowerMarkup = LCase(sitemapText)
    objectPosition = 1
    While objectPosition <= Len(sitemapText)
        objectPosition = InStr(objectPosition, lowerMarkup, "<object")
        If objectPosition = 0 Then Exit While
        openTagEnd = InStr(objectPosition, lowerMarkup, ">")
        If openTagEnd = 0 Then Exit While
        closeTagStart = InStr(openTagEnd + 1, lowerMarkup, "</object")
        If closeTagStart = 0 Then Exit While
        objectTag = Mid( _
            sitemapText, objectPosition, openTagEnd - objectPosition + 1 _
        )
        objectType = LCase(tiko_HelpGetAttribute(objectTag, "type"))
        If objectType = "text/sitemap" Then
            objectBody = Mid( _
                sitemapText, openTagEnd + 1, closeTagStart - openTagEnd - 1 _
            )
            titleText = ""
            localPath = ""
            parameterPosition = 1
            While parameterPosition <= Len(objectBody)
                parameterPosition = InStr( _
                    parameterPosition, LCase(objectBody), "<param" _
                )
                If parameterPosition = 0 Then Exit While
                parameterEnd = InStr(parameterPosition, objectBody, ">")
                If parameterEnd = 0 Then Exit While
                parameterTag = Mid( _
                    objectBody, parameterPosition, _
                    parameterEnd - parameterPosition + 1 _
                )
                Select Case LCase(tiko_HelpGetAttribute(parameterTag, "name"))
                Case "name"
                    titleText = tiko_HelpGetAttribute(parameterTag, "value")
                Case "local"
                    localPath = tiko_HelpGetAttribute(parameterTag, "value")
                End Select
                parameterPosition = parameterEnd + 1
            Wend

            If titleText <> "" AndAlso localPath <> "" Then
                If keywordMode = 0 Then
                    If tiko_HelpAddTopic(titleText, localPath) < -1 Then _
                        Return 0
                Else
                    If tiko_HelpKeywordCount >= TIKO_HELP_MAX_KEYWORDS Then
                        errorText = "The CHM keyword index exceeds the 8,192 entry limit"
                        Return 0
                    End If
                    topicIndex = tiko_HelpFindTopic(localPath)
                    If topicIndex < 0 AndAlso _
                       chmarchive_Contains(tiko_HelpArchive, localPath) <> 0 Then
                        topicIndex = tiko_HelpAddTopic( _
                            tiko_HelpPageTitle(localPath), localPath _
                        )
                    End If
                    If topicIndex >= 0 AndAlso Len(titleText) <= 256 Then
                        characterCode = 0
                        For charPosition As Integer = 1 To Len(titleText)
                            If Asc(Mid(titleText, charPosition, 1)) < 32 Then _
                                characterCode = -1
                        Next charPosition
                        If characterCode = 0 Then
                            tiko_HelpKeywords(tiko_HelpKeywordCount).keyword = _
                                titleText
                            tiko_HelpKeywords(tiko_HelpKeywordCount).topic_index = _
                                topicIndex
                            tiko_HelpKeywordCount += 1
                        End If
                    End If
                End If
            End If
        End If
        objectPosition = closeTagStart + 9
    Wend

    If keywordMode = 0 AndAlso tiko_HelpTopicCount = 0 Then
        errorText = "The CHM table of contents contains no readable topics"
        Return 0
    End If
    Return -1

End Function


Private Function tiko_HelpLoadChmIndex( _
    ByRef errorText As String _
) As Integer

    Dim As ChmArchive Ptr archive
    Dim As Integer memberIndex
    Dim As Integer sectionIndex
    Dim As String candidateDirectory
    Dim As String candidatePath
    Dim As String readError
    Dim As String tocText
    Dim As String memberName
    Dim As String normalizedName

    If tiko_HelpLoadedMode = TIKO_HELP_FREEBASIC AndAlso tiko_HelpArchive <> 0 Then
        If tiko_CompilerPathSame(tiko_HelpArchivePath, tiko_HelpEffectiveChmPath()) <> 0 Then Return -1
    End If
    If tiko_HelpArchive <> 0 Then
        ' Cancel any cooperative reader before replacing its archive. Its
        ' resource callbacks must never combine topics from two manuals.
        If tiko_HtmlHelpText <> 0 Then htmlview_SetHtml(tiko_HtmlHelpText, "")
        chmarchive_Close(tiko_HelpArchive)
        tiko_HelpArchive = 0
        tiko_HelpArchivePath = ""
    End If
    tiko_HelpTopicCount = 0
    tiko_HelpKeywordCount = 0
    errorText = "Could not find the bundled FreeBASIC CHM manual"

    For candidateIndex As Integer = 0 To 2
        If tiko_ConfiguredHelpPath <> "" Then
            If candidateIndex > 0 Then Exit For
            candidatePath = tiko_CompilerAbsolutePath(tiko_ConfiguredHelpPath)
        Else
            candidateDirectory = tiko_HelpCandidateDirectory(TIKO_HELP_FREEBASIC, candidateIndex)
            candidatePath = tiko_HelpJoinPath(candidateDirectory, "freebasic_manual.chm")
        End If
        archive = chmarchive_Open(candidatePath, readError)
        If archive = 0 Then
            errorText = readError
            Continue For
        End If
        If chmarchive_ReadFile( _
            archive, "fbdoc.hhc", tocText, readError, _
            TIKO_HELP_MAX_TOC_BYTES _
        ) = 0 Then
            errorText = readError
            chmarchive_Close(archive)
            Continue For
        End If
        If Len(tocText) > TIKO_HELP_MAX_TOC_BYTES Then
            errorText = "The CHM table of contents exceeds the 1 MiB limit"
            chmarchive_Close(archive)
            Continue For
        End If

        tiko_HelpArchive = archive
        tiko_HelpArchivePath = candidatePath
        If tiko_HelpParseSitemap(tocText, 0, readError) = 0 Then
            errorText = readError
            tiko_HelpArchive = 0
            chmarchive_Close(archive)
            Continue For
        End If
        tocText = ""

        For memberIndex = 0 To chmarchive_MemberCount(archive) - 1
            If chmarchive_GetMemberInfo( _
                archive, memberIndex, memberName, sectionIndex _
            ) = 0 Then Continue For
            If sectionIndex <> 1 OrElse _
               (Right(LCase(memberName), 5) <> ".html" AndAlso _
                Right(LCase(memberName), 4) <> ".htm") Then Continue For
            tiko_HelpAddTopic( _
                tiko_HelpPageTitle(memberName), memberName _
            )
        Next memberIndex

        If tiko_HelpTopicCount = 0 Then
            errorText = "The CHM archive contains no HTML topics"
            tiko_HelpArchive = 0
            chmarchive_Close(archive)
            Continue For
        End If
        tiko_HelpDirectory = candidateDirectory
        tiko_HelpLoadedMode = TIKO_HELP_FREEBASIC
        tiko_HelpKeywordsLoaded = 0
        errorText = ""
        Return -1
    Next candidateIndex

    tiko_HelpTopicCount = 0
    tiko_HelpLoadedMode = -1
    Return 0

End Function


Private Sub tiko_HelpAcceptTocLine( _
    ByVal lineText As String, ByRef pendingTitle As String, _
    ByRef errorText As String _
)

    Dim As String filename

    lineText = Trim(lineText)
    If lineText = "" Then Exit Sub

    If Left(lineText, 7) = "TOPIC: " Then
        pendingTitle = Trim(Mid(lineText, 8))
        If Len(pendingTitle) > TIKO_HELP_MAX_TITLE_BYTES Then _
            pendingTitle = ""
        Exit Sub
    End If

    If Left(lineText, 10) <> "FILENAME: " Then Exit Sub
    filename = Trim(Mid(lineText, 11))
    If pendingTitle = "" Then Exit Sub
    If tiko_HelpValidFilename(filename) = 0 Then
        pendingTitle = ""
        Exit Sub
    End If

    If tiko_HelpTopicCount >= TIKO_HELP_MAX_TOPICS Then
        errorText = "The help table exceeds the 4,096 topic limit"
        pendingTitle = ""
        Exit Sub
    End If

    tiko_HelpTopics(tiko_HelpTopicCount).title = pendingTitle
    tiko_HelpTopics(tiko_HelpTopicCount).filename = filename
    tiko_HelpTopicCount += 1
    pendingTitle = ""

End Sub


Private Function tiko_HelpParseToc( _
    ByRef tocText As Const String, ByRef errorText As String _
) As Integer

    Dim As Integer characterCode
    Dim As String currentLine
    Dim As String pendingTitle

    tiko_HelpTopicCount = 0
    currentLine = ""
    pendingTitle = ""
    errorText = ""

    For charPosition As Integer = 1 To Len(tocText)
        characterCode = Asc(Mid(tocText, charPosition, 1))
        If characterCode = 0 Then Exit For

        If characterCode = 10 OrElse characterCode = 13 Then
            tiko_HelpAcceptTocLine(currentLine, pendingTitle, errorText)
            If errorText <> "" Then Return 0
            currentLine = ""
        Else
            If Len(currentLine) >= TIKO_HELP_MAX_TOC_LINE_BYTES Then
                errorText = "A help table line exceeds the 1 KiB byte limit"
                Return 0
            End If
            currentLine &= Chr(characterCode)
        End If
    Next charPosition

    tiko_HelpAcceptTocLine(currentLine, pendingTitle, errorText)
    If errorText <> "" Then Return 0
    If tiko_HelpTopicCount = 0 Then
        errorText = "The help table contains no readable topics"
        Return 0
    End If

    Return -1

End Function


Private Function tiko_HelpCandidateDirectory( _
    ByVal helpKind As Integer, ByVal candidateIndex As Integer _
) As String

    Dim As String baseDirectory

    Select Case candidateIndex
    Case 0
        baseDirectory = tiko_HelpJoinPath(ExePath(), "settings")
    Case 1
        baseDirectory = tiko_HelpJoinPath(ExePath(), "..")
        baseDirectory = tiko_HelpJoinPath(baseDirectory, "settings")
    Case Else
        baseDirectory = tiko_HelpJoinPath(CurDir, "settings")
    End Select

    baseDirectory = tiko_HelpJoinPath(baseDirectory, "help")
    Return baseDirectory

End Function

Function tiko_HelpEffectiveChmPath() As String
    If tiko_ConfiguredHelpPath <> "" Then Return tiko_CompilerAbsolutePath(tiko_ConfiguredHelpPath)
    For candidateIndex As Integer = 0 To 2
        Dim As String candidatePath = tiko_HelpJoinPath( _
            tiko_HelpCandidateDirectory(TIKO_HELP_FREEBASIC, candidateIndex), "freebasic_manual.chm")
        If tiko_NativeFileExists(candidatePath) <> 0 Then Return tiko_CompilerAbsolutePath(candidatePath)
    Next candidateIndex
    Return ""
End Function


Private Function tiko_HelpLoadToc( _
    ByVal helpKind As Integer, ByRef errorText As String _
) As Integer

    Dim As Integer fileEncoding
    Dim As Integer fileLineEnding
    Dim As String candidateDirectory
    Dim As String candidateToc
    Dim As String tocText
    Dim As String readError

    If helpKind = TIKO_HELP_FREEBASIC Then _
        Return tiko_HelpLoadChmIndex(errorText)
    If tiko_HelpLoadedMode = helpKind Then Return -1
    tiko_HelpTopicCount = 0
    tiko_HelpDirectory = ""
    errorText = "Could not find the help table of contents"

    For candidateIndex As Integer = 0 To 2
        candidateDirectory = tiko_HelpCandidateDirectory( _
            helpKind, candidateIndex _
        )
        candidateToc = tiko_HelpJoinPath(candidateDirectory, "_toc.txt")
        If tiko_ReadFile( _
            candidateToc, tocText, readError, _
            fileEncoding, fileLineEnding _
        ) = 0 Then
            errorText = readError
            Continue For
        End If

        If Len(tocText) > TIKO_HELP_MAX_TOC_BYTES Then
            errorText = "The help table exceeds the 1 MiB input limit"
            Continue For
        End If

        If tiko_HelpParseToc(tocText, readError) = 0 Then
            errorText = readError
            Continue For
        End If

        tiko_HelpDirectory = candidateDirectory
        tiko_HelpLoadedMode = helpKind
        errorText = ""
        Return -1
    Next candidateIndex

    tiko_HelpTopicCount = 0
    tiko_HelpLoadedMode = -1
    Return 0

End Function


Private Sub tiko_HelpAcceptKeywordLine( _
    ByVal lineText As String, ByRef errorText As String _
)

    Dim As Integer topicIndex
    Dim As Integer characterCode
    Dim As Integer separatorPosition
    Dim As String keywordText
    Dim As String topicText

    lineText = Trim(lineText)
    If lineText = "" Then Exit Sub
    separatorPosition = InStr(lineText, Chr(9))
    If separatorPosition <= 1 Then Exit Sub

    keywordText = Trim(Left(lineText, separatorPosition - 1))
    topicText = Trim(Mid(lineText, separatorPosition + 1))
    If keywordText = "" OrElse Len(keywordText) > 256 Then Exit Sub
    If topicText = "" OrElse Len(topicText) > 8 Then Exit Sub
    For charPosition As Integer = 1 To Len(topicText)
        characterCode = Asc(Mid(topicText, charPosition, 1))
        If characterCode < 48 OrElse characterCode > 57 Then Exit Sub
    Next charPosition

    topicIndex = Val(topicText)
    If topicIndex < 0 OrElse topicIndex >= tiko_HelpTopicCount Then Exit Sub
    If tiko_HelpKeywordCount >= TIKO_HELP_MAX_KEYWORDS Then
        errorText = "The FreeBASIC keyword index exceeds the 8,192 entry limit"
        Exit Sub
    End If

    tiko_HelpKeywords(tiko_HelpKeywordCount).keyword = keywordText
    tiko_HelpKeywords(tiko_HelpKeywordCount).topic_index = topicIndex
    tiko_HelpKeywordCount += 1

End Sub


Private Function tiko_HelpParseKeywords( _
    ByRef keywordText As Const String, ByRef errorText As String _
) As Integer

    Dim As Integer characterCode
    Dim As String currentLine

    tiko_HelpKeywordCount = 0
    currentLine = ""
    errorText = ""

    For charPosition As Integer = 1 To Len(keywordText)
        characterCode = Asc(Mid(keywordText, charPosition, 1))
        If characterCode = 0 Then Exit For

        If characterCode = 10 OrElse characterCode = 13 Then
            tiko_HelpAcceptKeywordLine(currentLine, errorText)
            If errorText <> "" Then Return 0
            currentLine = ""
        Else
            If Len(currentLine) >= TIKO_HELP_MAX_KEYWORD_LINE_BYTES Then
                errorText = "A FreeBASIC keyword index line exceeds 512 bytes"
                Return 0
            End If
            currentLine &= Chr(characterCode)
        End If
    Next charPosition

    tiko_HelpAcceptKeywordLine(currentLine, errorText)
    If errorText <> "" Then Return 0
    Return -1

End Function


Private Function tiko_HelpLoadKeywords( _
    ByRef errorText As String _
) As Integer

    Dim As String keywordText

    If tiko_HelpKeywordsLoaded <> 0 Then Return -1
    tiko_HelpKeywordCount = 0
    If tiko_HelpLoadedMode <> TIKO_HELP_FREEBASIC OrElse _
       tiko_HelpArchive = 0 Then
        errorText = "The FreeBASIC CHM manual is not loaded"
        Return 0
    End If

    If chmarchive_ReadFile( _
        tiko_HelpArchive, "fbdoc.hhk", keywordText, errorText, _
        TIKO_HELP_MAX_KEYWORD_BYTES _
    ) = 0 Then Return 0
    If Len(keywordText) > TIKO_HELP_MAX_KEYWORD_BYTES Then
        errorText = "The CHM keyword index exceeds the 512 KiB input limit"
        Return 0
    End If

    If tiko_HelpParseSitemap(keywordText, -1, errorText) = 0 Then
        tiko_HelpKeywordCount = 0
        Return 0
    End If
    tiko_HelpKeywordsLoaded = -1
    errorText = ""
    Return -1

End Function


Private Function tiko_HelpFindKeyword(ByVal keywordText As String) As Integer

    If keywordText = "" Then Return -1
    For keywordIndex As Integer = 0 To tiko_HelpKeywordCount - 1
        If LCase(tiko_HelpKeywords(keywordIndex).keyword) = _
           LCase(Trim(keywordText)) Then _
            Return tiko_HelpKeywords(keywordIndex).topic_index
    Next keywordIndex
    Return -1

End Function


Private Function tiko_HelpIndexByFilename( _
    ByVal filename As String _
) As Integer

    Return tiko_HelpFindTopic(filename)

End Function


' -------------------------------------------------------------------------
' Help window and topic navigation
' -------------------------------------------------------------------------

Private Sub tiko_HelpDestroyUnregisteredWidget(ByRef w As Widget Ptr)

    If w = 0 Then Exit Sub
    If w->destroy <> 0 Then w->destroy(w)
    Delete w
    w = 0

End Sub


Private Function tiko_HelpEscapeHtml(ByVal sourceText As String) As String

    Dim As String result

    For charPosition As Integer = 1 To Len(sourceText)
        Select Case Mid(sourceText, charPosition, 1)
        Case "&": result &= "&amp;"
        Case "<": result &= "&lt;"
        Case ">": result &= "&gt;"
        Case Chr(34): result &= "&quot;"
        Case Else: result &= Mid(sourceText, charPosition, 1)
        End Select
    Next charPosition
    Return result

End Function


Private Sub tiko_HelpSetPlainContents(ByRef helpContents As Const String)

    If tiko_HelpText = 0 OrElse tiko_HelpText->data = 0 Then Exit Sub
    rtfview_SetPlainText(tiko_HelpText, helpContents)

End Sub


Private Sub tiko_HelpSetHtmlMessage(ByRef helpContents As Const String)

    Dim As String escapedContents

    If tiko_HtmlHelpText = 0 Then Exit Sub
    escapedContents = tiko_HelpEscapeHtml(helpContents)
    htmlview_SetHtml( _
        tiko_HtmlHelpText, "<html><body><pre>" & escapedContents & _
        "</pre></body></html>" _
    )

End Sub


Private Sub tiko_HelpSetTopic(ByVal topicIndex As Integer)

    Dim As Integer fileEncoding
    Dim As Integer fileLineEnding
    Dim As String errorText
    Dim As String helpPath
    Dim As String htmlText
    Dim As String rtfText

    If topicIndex < 0 OrElse topicIndex >= tiko_HelpTopicCount Then Exit Sub

    If tiko_HelpMode = TIKO_HELP_FREEBASIC Then
        If tiko_HelpArchive <> 0 AndAlso chmarchive_ReadFile( _
            tiko_HelpArchive, tiko_HelpTopics(topicIndex).filename, _
            htmlText, errorText, HTMLVIEW_MAX_DOCUMENT_BYTES _
        ) <> 0 AndAlso Len(htmlText) <= HTMLVIEW_MAX_DOCUMENT_BYTES AndAlso _
           htmlview_BeginSetHtmlAtPath( _
               tiko_HtmlHelpText, htmlText, "chm://" _
           ) <> 0 Then
            tiko_HelpLastTopic = topicIndex
            Return
        End If

        If Len(htmlText) > HTMLVIEW_MAX_DOCUMENT_BYTES Then
            errorText = "HTML topic exceeds the 2 MiB viewer limit"
        Elseif errorText = "" Then
            errorText = htmlview_GetLoadError(tiko_HtmlHelpText)
        End If
        tiko_HelpSetHtmlMessage( _
            tiko_HelpTopics(topicIndex).title & Chr(10) & Chr(10) & _
            "Could not display this help topic." & Chr(10) & errorText _
        )
        tiko_HelpLastTopic = topicIndex
        Return
    End If

    helpPath = tiko_HelpJoinPath( _
        tiko_HelpDirectory, tiko_HelpTopics(topicIndex).filename _
    )
    If tiko_ReadFile( _
        helpPath, rtfText, errorText, fileEncoding, fileLineEnding _
    ) = 0 Then
        tiko_HelpSetPlainContents( _
            tiko_HelpTopics(topicIndex).title & Chr(10) & Chr(10) & _
            "Could not read this help topic." & Chr(10) & errorText _
        )
        tiko_HelpLastTopic = topicIndex
        Return
    End If

    If Len(rtfText) > TIKO_HELP_MAX_RTF_BYTES Then
        errorText = "The RTF help topic exceeds the 1 MiB input limit"
    Elseif rtfview_SetRtf(tiko_HelpText, rtfText) <> 0 Then
        tiko_HelpLastTopic = topicIndex
        Return
    Else
        errorText = rtfview_GetError(tiko_HelpText)
    End If

    tiko_HelpSetPlainContents( _
        tiko_HelpTopics(topicIndex).title & Chr(10) & Chr(10) & _
        "Could not display this help topic." & Chr(10) & errorText _
    )
    tiko_HelpLastTopic = topicIndex

End Sub


Private Function tiko_HelpReadChmText( _
    ByVal resourcePath As String, ByVal context As Any Ptr, _
    ByRef resourceText As String, ByRef errorText As String _
) As Integer

    Dim As String memberName
    Dim As String normalizedName

    resourceText = ""
    errorText = ""
    If tiko_HelpArchive = 0 OrElse Left(LCase(resourcePath), 6) <> _
       "chm://" Then Return 0
    memberName = Mid(resourcePath, 7)
    If tiko_HelpNormalizeMemberPath(memberName, normalizedName) = 0 Then
        errorText = "CHM resource path is invalid"
        Return 0
    End If
    If chmarchive_ReadFile( _
        tiko_HelpArchive, normalizedName, resourceText, errorText, _
        HTMLVIEW_MAX_STYLESHEET_BYTES _
    ) = 0 Then Return 0
    Return -1

End Function


Private Function tiko_HelpLoadChmImage( _
    ByVal sourcePath As String, ByVal context As Any Ptr, _
    ByRef loadedImage As RasterImage Ptr, ByRef errorText As String _
) As Integer

    Dim As LongInt byteCount
    Dim As String memberName
    Dim As String normalizedName
    Dim As String imageText
    Dim As UByte imageBytes()

    loadedImage = 0
    errorText = ""
    If tiko_HelpArchive = 0 Then Return 0
    If Left(LCase(sourcePath), 6) = "chm://" Then
        memberName = Mid(sourcePath, 7)
    Else
        memberName = sourcePath
    End If
    If tiko_HelpNormalizeMemberPath(memberName, normalizedName) = 0 Then
        errorText = "CHM image path is invalid"
        Return -1
    End If
    If chmarchive_ReadFile( _
        tiko_HelpArchive, normalizedName, imageText, errorText, _
        RASTERIMAGE_MAX_FILE_BYTES _
    ) = 0 Then Return -1
    byteCount = Len(imageText)
    If byteCount < 1 OrElse byteCount > RASTERIMAGE_MAX_FILE_BYTES Then
        errorText = "CHM image exceeds the 32 MiB image limit"
        Return -1
    End If

    ReDim imageBytes(0 To CInt(byteCount) - 1)
    For byteIndex As Integer = 0 To CInt(byteCount) - 1
        imageBytes(byteIndex) = imageText[byteIndex]
    Next byteIndex
    If rasterimage_LoadMemory( _
        imageBytes(), byteCount, loadedImage, errorText _
    ) = 0 Then
        Erase imageBytes
        Return -1
    End If
    Erase imageBytes
    Return -1

End Function


Private Sub tiko_HelpSelectTopic(ByVal topicIndex As Integer)

    Dim As ListBoxData Ptr listData

    If tiko_HelpTopicList = 0 OrElse tiko_HelpTopicList->data = 0 Then Exit Sub
    If topicIndex < 0 OrElse topicIndex >= tiko_HelpTopicCount Then Exit Sub
    listData = Cast(ListBoxData Ptr, tiko_HelpTopicList->data)
    listData->selected_index = topicIndex
    If topicIndex < listData->scroll_top Then _
        listData->scroll_top = topicIndex
    If topicIndex >= listData->scroll_top + _
       (tiko_HelpTopicList->h \ TIKO_HELP_TOPIC_ROW_HEIGHT) Then _
        listData->scroll_top = topicIndex - _
            (tiko_HelpTopicList->h \ TIKO_HELP_TOPIC_ROW_HEIGHT) + 1

End Sub


Private Sub tiko_HelpLinkClicked( _
    ByVal htmlWidget As Widget Ptr, ByVal href As String, _
    ByVal context As Any Ptr _
)

    Dim As Integer fragmentPosition
    Dim As Integer queryPosition
    Dim As Integer targetIndex
    Dim As String anchorName
    Dim As String localPath
    Dim As String normalizedPath

    If tiko_HelpMode <> TIKO_HELP_FREEBASIC OrElse _
       htmlWidget = 0 OrElse htmlview_IsLoading(htmlWidget) <> 0 Then Exit Sub

    href = Trim(href)
    If href = "" Then Exit Sub
    If InStr(href, ":") <> 0 Then Exit Sub

    fragmentPosition = InStr(href, "#")
    If fragmentPosition > 0 Then
        anchorName = Mid(href, fragmentPosition + 1)
        href = Left(href, fragmentPosition - 1)
    Else
        anchorName = ""
    End If

    queryPosition = InStr(href, "?")
    If queryPosition > 0 Then href = Left(href, queryPosition - 1)
    localPath = Trim(href)

    If localPath = "" Then
        targetIndex = tiko_HelpLastTopic
    Else
        targetIndex = tiko_HelpIndexByFilename(localPath)
        If targetIndex < 0 AndAlso _
           tiko_HelpNormalizeMemberPath(localPath, normalizedPath) <> 0 AndAlso _
           chmarchive_Contains(tiko_HelpArchive, normalizedPath) <> 0 Then
            targetIndex = tiko_HelpAddTopic( _
                tiko_HelpPageTitle(normalizedPath), normalizedPath _
            )
        End If
    End If
    If targetIndex < 0 Then Exit Sub

    If targetIndex = tiko_HelpLastTopic Then
        If anchorName <> "" Then _
            htmlview_GotoAnchor(htmlWidget, anchorName)
        Return
    End If

    tiko_HelpPendingAnchor = anchorName
    tiko_HelpPendingAnchorTopic = IIf(anchorName <> "", targetIndex, -1)
    tiko_HelpSelectTopic(targetIndex)
    tiko_HelpSetTopic(targetIndex)

End Sub


Private Function tiko_HelpCreateWindow( _
    ByVal helpWidth As Integer, ByVal helpHeight As Integer, _
    ByVal screenWidth As Integer, ByVal screenHeight As Integer _
) As Integer

    If tiko_HelpWindow <> 0 Then Return -1

    tiko_HelpWindow = subwindow_Create( _
        "tiko_help_window", tiko_TranslateUI("Tiko Editor Help"), _
        (screenWidth - helpWidth) \ 2, (screenHeight - helpHeight) \ 2, _
        helpWidth, helpHeight _
    )
    If tiko_HelpWindow = 0 Then Return 0
    ' The help frame follows the editor's palette; document viewers own their
    ' white reading surfaces independently of the window and topic list.
    Dim As GUI_Theme helpAppearance = current_theme
    helpAppearance.control_style = GUI_CONTROL_STYLE_FLAT
    helpAppearance.title_background = tiko_ColorToolbar
    helpAppearance.title_text = tiko_ColorText
    helpAppearance.bg_face = tiko_ColorPanel
    helpAppearance.bg_widget = tiko_ColorPanel
    helpAppearance.bg_select = tiko_ColorActive
    helpAppearance.text_select = tiko_ColorText
    subwindow_SetTheme(tiko_HelpWindow, helpAppearance)
    subwindow_SetTitleBar(tiko_HelpWindow, TIKO_HELP_TITLE_HEIGHT, 32)

    tiko_HelpTopicList = listbox_Create( _
        "tiko_help_topics", 1, TIKO_HELP_TITLE_HEIGHT, TIKO_HELP_TOPIC_WIDTH, helpHeight - TIKO_HELP_TITLE_HEIGHT - 1 _
    )
    If tiko_HelpTopicList = 0 Then
        tiko_HelpDestroyUnregisteredWidget(tiko_HelpWindow)
        Return 0
    End If
    listbox_SetRowHeight(tiko_HelpTopicList, TIKO_HELP_TOPIC_ROW_HEIGHT)
    listbox_SetTextInset(tiko_HelpTopicList, 18)

    tiko_HelpText = rtfview_Create( _
        "tiko_help_rtf_text", TIKO_HELP_TOPIC_WIDTH + 2, TIKO_HELP_TITLE_HEIGHT, _
        helpWidth - TIKO_HELP_TOPIC_WIDTH - 3, helpHeight - TIKO_HELP_TITLE_HEIGHT - 1 _
    )
    If tiko_HelpText = 0 Then
        tiko_HelpDestroyUnregisteredWidget(tiko_HelpTopicList)
        tiko_HelpDestroyUnregisteredWidget(tiko_HelpWindow)
        Return 0
    End If
    rtfview_SetColors(tiko_HelpText, RGB(255, 255, 255), RGB(0, 0, 0))
    rtfview_SetMargins(tiko_HelpText, 40, 0, 8, 0)

    tiko_HtmlHelpText = htmlview_Create( _
        "tiko_help_html_text", TIKO_HELP_TOPIC_WIDTH + 2, TIKO_HELP_TITLE_HEIGHT, _
        helpWidth - TIKO_HELP_TOPIC_WIDTH - 3, helpHeight - TIKO_HELP_TITLE_HEIGHT - 1 _
    )
    If tiko_HtmlHelpText = 0 Then
        tiko_HelpDestroyUnregisteredWidget(tiko_HelpText)
        tiko_HelpDestroyUnregisteredWidget(tiko_HelpTopicList)
        tiko_HelpDestroyUnregisteredWidget(tiko_HelpWindow)
        Return 0
    End If
    htmlview_SetColors(tiko_HtmlHelpText, RGB(255, 255, 255), RGB(0, 0, 0), RGB(0, 0, 255))
    htmlview_SetLinkHandler( _
        tiko_HtmlHelpText, @tiko_HelpLinkClicked, 0 _
    )
    htmlview_SetImageHandler( _
        tiko_HtmlHelpText, @tiko_HelpLoadChmImage, 0 _
    )
    htmlview_SetResourceHandler( _
        tiko_HtmlHelpText, @tiko_HelpReadChmText, 0 _
    )
    tiko_HtmlHelpText->visible = 0

    gui_AddWidget(tiko_HelpWindow)
    gui_AddWidget(tiko_HelpTopicList)
    gui_SetParent(tiko_HelpTopicList, tiko_HelpWindow)
    gui_AddWidget(tiko_HelpText)
    gui_SetParent(tiko_HelpText, tiko_HelpWindow)
    gui_AddWidget(tiko_HtmlHelpText)
    gui_SetParent(tiko_HtmlHelpText, tiko_HelpWindow)
    Dim As Widget Ptr titleLogo = tiko_CreateLogoWidget("tiko_help_logo", 8, 7, 16)
    If titleLogo <> 0 Then
        ' Title ornaments belong to the window but sit above its client clip.
        titleLogo->escape_parent_clip = -1
        gui_AddGeneratedWidget(titleLogo)
        gui_SetParent(titleLogo, tiko_HelpWindow)
    End If

    Return -1

End Function


Sub tiko_ShowHelp(ByVal helpKind As Integer)

    Dim As Integer helpHeight
    Dim As Integer helpWidth
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer helpLoaded
    Dim As Integer topicIndex
    Dim As Integer topicPaneWidth
    Dim As String errorText
    Dim As String helpContents
    Dim As String helpTitle

    Select Case helpKind
    Case TIKO_HELP_EDITOR
        helpTitle = tiko_TranslateUI("Tiko Editor Help")
        helpLoaded = tiko_HelpLoadToc(helpKind, errorText)
        If helpLoaded = 0 Then
            helpContents = _
                tiko_TranslateUI("Tiko Editor Help") & Chr(10) & Chr(10) & _
                "The bundled help table could not be loaded." & _
                Chr(10) & errorText
        End If

    Case TIKO_HELP_FREEBASIC
        helpTitle = "FreeBASIC Help"
        helpLoaded = tiko_HelpLoadToc(helpKind, errorText)
        If helpLoaded <> 0 Then
            tiko_HelpLoadKeywords(errorText)
        Else
            helpContents = _
                "FreeBASIC Help" & Chr(10) & Chr(10) & _
                "The bundled FreeBASIC manual could not be loaded." & _
                Chr(10) & errorText
        End If

    Case TIKO_HELP_ABOUT
        tiko_ShowAbout
        Return

    Case Else
        Return
    End Select

    backend_GetSize screenWidth, screenHeight
    helpWidth = screenWidth - 48
    If helpWidth > TIKO_HELP_WINDOW_WIDTH Then helpWidth = TIKO_HELP_WINDOW_WIDTH
    If helpWidth < 420 Then helpWidth = 420
    helpHeight = screenHeight - 48
    If helpHeight > TIKO_HELP_WINDOW_HEIGHT Then helpHeight = TIKO_HELP_WINDOW_HEIGHT
    If helpHeight < 320 Then helpHeight = 320

    If tiko_HelpCreateWindow( _
        helpWidth, helpHeight, screenWidth, screenHeight _
    ) = 0 Then
        tiko_SetStatus("Could not open Help")
        Return
    End If

    tiko_HelpMode = helpKind
    Cast(SubWindowData Ptr, tiko_HelpWindow->data)->title = helpTitle
    tiko_HelpWindow->x = (screenWidth - helpWidth) \ 2
    tiko_HelpWindow->y = (screenHeight - helpHeight) \ 2
    tiko_HelpWindow->w = helpWidth
    tiko_HelpWindow->h = helpHeight

    If helpKind = TIKO_HELP_EDITOR OrElse _
       helpKind = TIKO_HELP_FREEBASIC Then
        topicPaneWidth = TIKO_HELP_TOPIC_WIDTH
        tiko_HelpTopicList->visible = -1
        tiko_HelpTopicList->enabled = -1
        tiko_HelpTopicList->x = 1
        tiko_HelpTopicList->y = TIKO_HELP_TITLE_HEIGHT
        tiko_HelpTopicList->w = topicPaneWidth
        tiko_HelpTopicList->h = helpHeight - TIKO_HELP_TITLE_HEIGHT - 1

        tiko_HelpText->x = topicPaneWidth + 2
        tiko_HelpText->y = TIKO_HELP_TITLE_HEIGHT
        tiko_HelpText->w = helpWidth - topicPaneWidth - 3
        tiko_HelpText->h = helpHeight - TIKO_HELP_TITLE_HEIGHT - 1
        tiko_HtmlHelpText->x = topicPaneWidth + 2
        tiko_HtmlHelpText->y = TIKO_HELP_TITLE_HEIGHT
        tiko_HtmlHelpText->w = helpWidth - topicPaneWidth - 3
        tiko_HtmlHelpText->h = helpHeight - TIKO_HELP_TITLE_HEIGHT - 1

        If helpKind = TIKO_HELP_FREEBASIC Then
            tiko_HelpText->visible = 0
            tiko_HtmlHelpText->visible = -1
        Else
            tiko_HelpText->visible = -1
            tiko_HtmlHelpText->visible = 0
        End If

        If helpLoaded <> 0 Then
            listbox_Clear(tiko_HelpTopicList)
            For topicIndex = 0 To tiko_HelpTopicCount - 1
                listbox_AddItem( _
                    tiko_HelpTopicList, tiko_HelpTopics(topicIndex).title _
                )
            Next topicIndex

            topicIndex = 0
            If helpKind = TIKO_HELP_FREEBASIC Then
                topicIndex = tiko_HelpFindKeyword(tiko_CurrentWord())
                If topicIndex < 0 Then topicIndex = 0
            End If
            tiko_HelpSelectTopic(topicIndex)
            tiko_HelpLastTopic = -1
            tiko_HelpPendingAnchor = ""
            tiko_HelpPendingAnchorTopic = -1
            tiko_HelpSetTopic(topicIndex)
        Else
            listbox_Clear(tiko_HelpTopicList)
            tiko_HelpTopicList->visible = 0
            tiko_HelpTopicList->enabled = 0
            tiko_HelpText->visible = -1
            tiko_HtmlHelpText->visible = 0
            tiko_HelpLastTopic = -1
            tiko_HelpSetPlainContents(helpContents)
        End If
    Else
        tiko_HelpTopicList->visible = 0
        tiko_HelpTopicList->enabled = 0
        tiko_HelpText->visible = -1
        tiko_HtmlHelpText->visible = 0
        tiko_HelpText->x = 8
        tiko_HelpText->y = 24
        tiko_HelpText->w = helpWidth - 16
        tiko_HelpText->h = helpHeight - 34
        If Len(helpContents) > TIKO_HELP_MAX_TEXT_BYTES Then _
            helpContents = Left(helpContents, TIKO_HELP_MAX_TEXT_BYTES) & _
                Chr(10) & "... help text truncated ..."
        tiko_HelpSetPlainContents(helpContents)
    End If

    If tiko_HelpWindow->visible = 0 Then
        subwindow_Reopen(tiko_HelpWindow)
    Else
        gui_BringToFront(tiko_HelpWindow)
    End If
    tiko_SetStatus(helpTitle)

End Sub


Sub tiko_HelpUpdate()

    Dim As Integer selectedTopic
    Dim As Integer loadState

    If (tiko_HelpMode <> TIKO_HELP_EDITOR AndAlso _
        tiko_HelpMode <> TIKO_HELP_FREEBASIC) OrElse _
       tiko_HelpWindow = 0 OrElse tiko_HelpWindow->visible = 0 OrElse _
       tiko_HelpTopicList = 0 Then Return

    selectedTopic = listbox_GetSelectedIndex(tiko_HelpTopicList)
    If selectedTopic >= 0 AndAlso selectedTopic < tiko_HelpTopicCount AndAlso _
       selectedTopic <> tiko_HelpLastTopic Then
        If tiko_HelpPendingAnchorTopic <> selectedTopic Then
            tiko_HelpPendingAnchor = ""
            tiko_HelpPendingAnchorTopic = -1
        End If
        tiko_HelpSetTopic(selectedTopic)
    End If

    If tiko_HelpMode <> TIKO_HELP_FREEBASIC OrElse _
       tiko_HtmlHelpText = 0 OrElse tiko_HelpLastTopic < 0 OrElse _
       tiko_HelpLastTopic >= tiko_HelpTopicCount Then Return

    loadState = htmlview_GetLoadState(tiko_HtmlHelpText)
    If loadState = HTMLVIEW_LOAD_FAILED Then
        tiko_HelpSetHtmlMessage( _
            tiko_HelpTopics(tiko_HelpLastTopic).title & Chr(10) & Chr(10) & _
            "Could not display this help topic." & Chr(10) & _
            htmlview_GetLoadError(tiko_HtmlHelpText) _
        )
        tiko_HelpPendingAnchor = ""
        tiko_HelpPendingAnchorTopic = -1
    Elseif loadState = HTMLVIEW_LOAD_COMPLETE AndAlso _
           tiko_HelpPendingAnchor <> "" AndAlso _
           tiko_HelpPendingAnchorTopic = tiko_HelpLastTopic Then
        htmlview_GotoAnchor(tiko_HtmlHelpText, tiko_HelpPendingAnchor)
        tiko_HelpPendingAnchor = ""
        tiko_HelpPendingAnchorTopic = -1
    End If

End Sub


Sub tiko_CloseHelpWindow()

    If tiko_HelpWindow = 0 OrElse tiko_HelpWindow->visible = 0 Then Return

    tiko_HelpWindow->visible = 0
    tiko_HelpWindow->enabled = 0
    If tiko_Editor <> 0 Then gui_SetFocus(tiko_Editor)

End Sub

/' end of tiko_native_help.bi '/
