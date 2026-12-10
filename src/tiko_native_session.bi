/'
    Project: Tiko Editor Native Session Support
    -------------------------------------------

    File: tiko_native_session.bi

    Purpose:

        Save and restore editor sessions using the UTF-16 text format written
        by the Windows version of Tiko.

    Responsibilities:

        - preserve open file order, active tab, both split-view positions,
          bookmarks, breakpoints, folds, and session metadata
        - route session files through the native FreeBASIC file dialog
        - keep session lifecycle separate from project file membership

    This file intentionally does NOT contain:

        - the project file parser or source document reader
        - native widget rendering or platform file dialog implementation
        - a live GDB process or its transient stack and local-variable state
'/ 

#pragma once

Private Function tiko_SessionWithExtension(ByVal filename As String) As String

    Dim As Integer lastDot = InStrRev(filename, ".")
    Dim As Integer lastSlash = InStrRev(filename, "/")
    Dim As Integer lastBackslash = InStrRev(filename, Chr(92))
    If lastBackslash > lastSlash Then lastSlash = lastBackslash

    If filename = "" Then Return ""
    If lastDot <= lastSlash Then Return filename & ".session"
    If lastDot = Len(filename) Then Return filename & "session"
    Return filename

End Function


Private Function tiko_SessionBoundedNumber( _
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


Private Function tiko_SettingsParseNumber( _
    ByRef valueText As Const String, ByVal minimumValue As Integer, _
    ByVal maximumValue As Integer, ByRef columnNumber As Integer _
) As Integer

    Dim As Integer characterCode

    If Len(valueText) < 1 OrElse Len(valueText) > 3 Then Return 0
    columnNumber = 0
    For characterIndex As Integer = 1 To Len(valueText)
        characterCode = Asc(Mid(valueText, characterIndex, 1))
        If characterCode < 48 OrElse characterCode > 57 Then Return 0
        columnNumber = columnNumber * 10 + characterCode - 48
    Next characterIndex
    If columnNumber < minimumValue OrElse columnNumber > maximumValue Then Return 0
    Return -1

End Function


Private Function tiko_SettingsParseRightEdgeColumn( _
    ByRef valueText As Const String, ByRef columnNumber As Integer _
) As Integer
    Return tiko_SettingsParseNumber(valueText, 1, 512, columnNumber)
End Function

Private Function tiko_EnsureSettingsDirectory(ByVal directoryPath As String) As Integer

    Dim As Integer attributes

    If directoryPath = "" Then Return 0
    If Dir(directoryPath, fbDirectory, attributes) <> "" AndAlso _
       (attributes And fbDirectory) <> 0 Then Return -1
    If MkDir(directoryPath) = 0 Then Return -1

    attributes = 0
    If Dir(directoryPath, fbDirectory, attributes) <> "" AndAlso _
       (attributes And fbDirectory) <> 0 Then Return -1
    Return 0

End Function


Private Function tiko_SettingsDirectory() As String

    Static As String cachedDirectory
    Dim As String baseDirectory
    Dim As String homeDirectory
    Dim As String pathSeparator

    If cachedDirectory <> "" Then Return cachedDirectory

#If Defined(TIKO_TEST_SETTINGS)
    ' Native dialog tests provide a private settings directory explicitly.
    pathSeparator = "/"
    baseDirectory = Environ("TIKO_TEST_CONFIG")
#ElseIf Defined(__FB_WIN32__)
    pathSeparator = Chr(92)
    baseDirectory = Environ("APPDATA")
    If baseDirectory = "" Then
        homeDirectory = Environ("USERPROFILE")
        If homeDirectory <> "" Then
            baseDirectory = homeDirectory & pathSeparator & "AppData"
            tiko_EnsureSettingsDirectory(baseDirectory)
            baseDirectory &= pathSeparator & "Roaming"
            tiko_EnsureSettingsDirectory(baseDirectory)
        End If
    End If
#Else
    pathSeparator = "/"
    baseDirectory = Environ("XDG_CONFIG_HOME")
    If baseDirectory = "" Then
        homeDirectory = Environ("HOME")
        If homeDirectory <> "" Then
#If Defined(__FB_DARWIN__)
            baseDirectory = homeDirectory & "/Library/Application Support"
#Else
            baseDirectory = homeDirectory & pathSeparator & ".config"
#EndIf
            tiko_EnsureSettingsDirectory(baseDirectory)
        End If
    End If
#EndIf

    If baseDirectory = "" Then baseDirectory = CurDir
    If Right(baseDirectory, 1) = pathSeparator Then _
        baseDirectory = Left(baseDirectory, Len(baseDirectory) - 1)
    cachedDirectory = baseDirectory & pathSeparator & "tiko-editor"
    If tiko_EnsureSettingsDirectory(cachedDirectory) = 0 Then _
        cachedDirectory = CurDir

    Return cachedDirectory

End Function


Private Function tiko_NativeSettingsFilename() As String

    Dim As String pathSeparator

#If Defined(__FB_WIN32__)
    pathSeparator = Chr(92)
#Else
    pathSeparator = "/"
#EndIf

    Return tiko_SettingsDirectory() & pathSeparator & "tiko_native.ini"

End Function


Private Function tiko_NativeFileExists(ByVal filename As String) As Integer

    Dim As Integer fileNumber

    If filename = "" Then Return 0
    fileNumber = FreeFile
    If Open(filename For Binary Access Read As #fileNumber) <> 0 Then Return 0
    Close #fileNumber
    Return -1

End Function


Private Function tiko_DefaultSessionFilename() As String

    Dim As String pathSeparator

#If Defined(__FB_WIN32__)
    pathSeparator = Chr(92)
#Else
    pathSeparator = "/"
#EndIf

    Return tiko_SettingsDirectory() & pathSeparator & "default.session"

End Function


Private Sub tiko_SaveNativeSettings()

    Dim As String errorText
    Dim As String keywordText
    Dim As String keywordSettings(0 To TIKO_KEYWORD_LIST_COUNT - 1)
    Dim As String settingsText = "' Tiko native settings" & Chr(10)
    Dim As String settingsPath = tiko_NativeSettingsFilename()

    If InStr(tiko_LastWorkspacePath, Chr(10)) <> 0 OrElse _
       InStr(tiko_LastWorkspacePath, Chr(13)) <> 0 Then Exit Sub

    settingsText &= "RestoreSession=" & _
        IIf(tiko_RestoreWorkspaceEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "AskExit=" & _
        IIf(tiko_AskBeforeExitEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "MultipleInstances=" & _
        IIf(tiko_MultipleInstancesEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "CompactMenus=" & _
        IIf(tiko_CompactMenusEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "CheckUpdates=" & _
        IIf(tiko_CheckUpdatesEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "DisableCompileBeep=" & _
        IIf(tiko_DisableCompileBeep <> 0, "1", "0") & Chr(10)
    settingsText &= "RunViaTerminal=" & _
        IIf(tiko_RunViaTerminalEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "CompileAutoSave=" & _
        IIf(tiko_CompileAutoSaveEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "AutoIndentation=" & _
        IIf(tiko_AutoIndentEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "ConfineCaret=" & _
        IIf(tiko_ConfineCaretEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "ForNextVariable=" & _
        IIf(tiko_ForNextVariableEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "CharacterAutoComplete=" & _
        IIf(tiko_CharacterAutoCompleteEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "AutoComplete=" & _
        IIf(tiko_AutoCompleteEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "CodeTips=" & _
        IIf(tiko_CodeTipsEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "SyntaxHighlighting=" & _
        IIf(tiko_SyntaxHighlightingEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "LineNumbering=" & _
        IIf(tiko_LineNumberingEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "HighlightCurrentLine=" & _
        IIf(tiko_CurrentLineHighlightEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "BraceHighlight=" & _
        IIf(tiko_BraceHighlightEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "OccurrenceHighlight=" & _
        IIf(tiko_OccurrenceHighlightEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "ShowEditorMargin=" & _
        IIf(tiko_EditorMarginEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "FoldMargin=" & _
        IIf(tiko_FoldMarginEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "IndentGuides=" & _
        IIf(tiko_IndentGuidesEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "RightEdge=" & _
        IIf(tiko_RightEdgeEnabled <> 0, "1", "0") & Chr(10)
    settingsText &= "RightEdgePosition=" & _
        LTrim(Str(tiko_RightEdgeColumn)) & Chr(10)
    If tiko_CompilerIncludePathsValid( _
        tiko_GlobalCompilerIncludePaths _
    ) = 0 Then Exit Sub
    settingsText &= "CompilerIncludePaths=" & _
        tiko_GlobalCompilerIncludePaths & Chr(10)
    If tiko_CompilerSwitchesValid(tiko_GlobalCompilerOptions) = 0 OrElse _
       tiko_CompilerHelpPathValid(tiko_ConfiguredHelpPath) = 0 Then Exit Sub
    settingsText &= "CompilerSwitches=" & tiko_GlobalCompilerOptions & Chr(10)
    settingsText &= "CompilerHelpFile=" & tiko_ConfiguredHelpPath & Chr(10)
    If tiko_AppendNativeCompilerSetting(settingsText) = 0 Then Exit Sub
    If tiko_AppendNativeExplorerCategorySettings(settingsText) = 0 Then _
        Exit Sub
    settingsText &= "PositionMiddle=" & _
        IIf(tiko_PositionMiddle <> 0, "1", "0") & Chr(10)
    settingsText &= "ClickToggleBreakpoint=" & _
        IIf(tiko_ClickToggleBreakpoint <> 0, "1", "0") & Chr(10)
    settingsText &= "KeywordCase=" & _
        LTrim(Str(tiko_KeywordCase)) & Chr(10)
    ' Keep the settings format independent of omaGUI's runtime font slots.
    ' Existing catalogs use 0=default, 1=Arial, 4=Cascadia and 6=Terminal.
    Dim As Integer storedFontId = 0
    Select Case tiko_EditorFontId
    Case BACKEND_FONT_ARIAL_10_REGULAR: storedFontId = 1
    Case BACKEND_FONT_CASCADIA_MONO: storedFontId = 4
    Case BACKEND_FONT_TERMINAL: storedFontId = 6
    End Select
    settingsText &= "EditorFontId=" & LTrim(Str(storedFontId)) & Chr(10)
    settingsText &= "EditorFontSize=" & LTrim(Str(tiko_EditorFontSize)) & Chr(10)
    settingsText &= "EditorLineSpacing=" & LTrim(Str(tiko_EditorLineSpacing)) & Chr(10)
    If tiko_LanguageFilenameIsValid(tiko_LanguageFile) <> 0 Then _
        settingsText &= "LanguageFile=" & tiko_LanguageFile & Chr(10)
    If Len(tiko_ThemeFilename) <= TIKO_MAX_THEME_FILENAME AndAlso _
       LCase(Right(tiko_ThemeFilename, 6)) = ".theme" AndAlso _
       InStr(tiko_ThemeFilename, "/") = 0 AndAlso _
       InStr(tiko_ThemeFilename, Chr(92)) = 0 AndAlso _
       InStr(tiko_ThemeFilename, Chr(10)) = 0 AndAlso _
       InStr(tiko_ThemeFilename, Chr(13)) = 0 Then
        settingsText &= "Theme=" & tiko_ThemeFilename & Chr(10)
    End If
    settingsText &= "IndentWidth=" & _
        LTrim(Str(tiko_IndentWidth)) & Chr(10)
    settingsText &= "TabIndentSpaces=" & _
        IIf(tiko_TabIndentSpacesEnabled <> 0, "1", "0") & Chr(10)
    For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
        keywordText = tiko_NormalizeKeywordList(tiko_KeywordLists(listIndex))
        If tiko_KeywordListIsValid(keywordText) = 0 Then Exit Sub
        keywordSettings(listIndex) = keywordText
    Next listIndex
    settingsText &= "FreeBASICKeywords=" & keywordSettings(0) & Chr(10)
    settingsText &= "WindowsAPIKeywords=" & keywordSettings(1) & Chr(10)
    settingsText &= "ExtraKeywords=" & keywordSettings(2) & Chr(10)
    settingsText &= "LastWorkspace=" & tiko_LastWorkspacePath & Chr(10)
    If tiko_AppendNativeBuildProfileSettings(settingsText) = 0 Then Exit Sub
    For sessionIndex As Integer = 0 To TIKO_RECENT_SESSION_COUNT - 1
        If InStr(tiko_RecentSessions(sessionIndex), Chr(10)) <> 0 OrElse _
           InStr(tiko_RecentSessions(sessionIndex), Chr(13)) <> 0 Then Exit Sub
        settingsText &= "RecentSession" & _
            Right("0" & LTrim(Str(sessionIndex)), 2) & "=" & _
            tiko_RecentSessions(sessionIndex) & Chr(10)
    Next sessionIndex
    For pathIndex As Integer = 0 To TIKO_RECENT_PATH_COUNT - 1
        If InStr(tiko_RecentFiles(pathIndex), Chr(10)) <> 0 OrElse _
           InStr(tiko_RecentFiles(pathIndex), Chr(13)) <> 0 OrElse _
           InStr(tiko_RecentProjects(pathIndex), Chr(10)) <> 0 OrElse _
           InStr(tiko_RecentProjects(pathIndex), Chr(13)) <> 0 Then Exit Sub
        settingsText &= "RecentFile" & _
            Right("0" & LTrim(Str(pathIndex)), 2) & "=" & _
            tiko_RecentFiles(pathIndex) & Chr(10)
        settingsText &= "RecentProject" & _
            Right("0" & LTrim(Str(pathIndex)), 2) & "=" & _
            tiko_RecentProjects(pathIndex) & Chr(10)
    Next pathIndex

    If tiko_AppendNativeUserToolSettings(settingsText) = 0 Then Exit Sub
    If tiko_AppendNativeShortcutSettings(settingsText) = 0 Then Exit Sub
    If Len(settingsText) > TIKO_MAX_NATIVE_SETTINGS_BYTES Then Exit Sub
    tiko_SaveFile(settingsPath, settingsText, errorText)

End Sub


Sub tiko_LoadNativeSettings()

    Dim As Integer fileNumber
    Dim As Integer lineStart
    Dim As Integer lineEnd
    Dim As Integer parsedColumn
    Dim As Integer settingsLength
    Dim As Integer buildProfilesMigrated
    Dim As LongInt fileLength
    Dim As String rawText
    Dim As String lineText
    Dim As String keyText
    Dim As String normalizedKeywordText
    Dim As String valueText
    Dim As String settingsPath = tiko_NativeSettingsFilename()

    tiko_RestoreWorkspaceEnabled = -1
    tiko_AskBeforeExitEnabled = 0
    tiko_MultipleInstancesEnabled = -1
    tiko_CompactMenusEnabled = 0
    tiko_CheckUpdatesEnabled = -1
    tiko_DisableCompileBeep = 0
#If Defined(__FB_DARWIN__) And Not Defined(__FB_IOS__)
    tiko_RunViaTerminalEnabled = -1
#Else
    tiko_RunViaTerminalEnabled = 0
#EndIf
    tiko_CompileAutoSaveEnabled = -1
    tiko_AutoIndentEnabled = -1
    tiko_ConfineCaretEnabled = -1
    tiko_ForNextVariableEnabled = 0
    tiko_TabIndentSpacesEnabled = -1
    tiko_CharacterAutoCompleteEnabled = 0
    tiko_AutoCompleteEnabled = -1
    tiko_CodeTipsEnabled = -1
    tiko_SyntaxHighlightingEnabled = -1
    tiko_LineNumberingEnabled = -1
    tiko_CurrentLineHighlightEnabled = -1
    tiko_BraceHighlightEnabled = 0
    tiko_OccurrenceHighlightEnabled = 0
    tiko_EditorMarginEnabled = -1
    tiko_FoldMarginEnabled = 0
    tiko_IndentGuidesEnabled = 0
    tiko_RightEdgeEnabled = 0
    tiko_RightEdgeColumn = 80
    tiko_GlobalCompilerIncludePaths = ""
    tiko_GlobalCompilerOptions = ""
    tiko_ConfiguredHelpPath = ""
    tiko_ConfiguredCompilerPath = ""
    tiko_PositionMiddle = 0
    tiko_ClickToggleBreakpoint = 0
    tiko_IndentWidth = 4
    tiko_KeywordCase = TIKO_KEYWORD_CASE_ORIGINAL
    tiko_EditorFontId = BACKEND_FONT_CASCADIA_MONO
    tiko_EditorFontSize = 11
    tiko_EditorLineSpacing = 2
    tiko_LanguageFile = "english.lang"
    tiko_ThemeFilename = "default_dark.theme"
    tiko_KeywordLoadDefaults
    tiko_RebuildKeywordLookup
    tiko_ResetBuildProfiles
    tiko_ResetNativeUserTools
    tiko_ResetNativeShortcuts
    tiko_ResetExplorerCategories
    tiko_ExplorerCategoriesBeginLoad
    tiko_ResetExplorerCategoryExpansion(tiko_ProjectActive)
    For sessionIndex As Integer = 0 To TIKO_RECENT_SESSION_COUNT - 1
        tiko_RecentSessions(sessionIndex) = ""
    Next sessionIndex
    For pathIndex As Integer = 0 To TIKO_RECENT_PATH_COUNT - 1
        tiko_RecentFiles(pathIndex) = ""
        tiko_RecentProjects(pathIndex) = ""
    Next pathIndex

    fileNumber = FreeFile
    If Open(settingsPath For Binary Access Read As #fileNumber) <> 0 Then Exit Sub

    fileLength = LOF(fileNumber)
    If fileLength <= 0 OrElse fileLength > TIKO_MAX_NATIVE_SETTINGS_BYTES Then
        Close #fileNumber
        Exit Sub
    End If
    rawText = String(CInt(fileLength), Chr(0))
    If Get(fileNumber, , rawText) <> 0 Then
        Close #fileNumber
        Exit Sub
    End If
    Close #fileNumber

    settingsLength = Len(rawText)
    lineStart = 1
    While lineStart <= settingsLength + 1
        lineEnd = InStr(lineStart, rawText, Chr(10))
        If lineEnd = 0 Then
            lineText = Mid(rawText, lineStart)
            lineStart = settingsLength + 2
        Else
            lineText = Mid(rawText, lineStart, lineEnd - lineStart)
            lineStart = lineEnd + 1
        End If
        If Right(lineText, 1) = Chr(13) Then _
            lineText = Left(lineText, Len(lineText) - 1)
        If lineText = "" OrElse Left(lineText, 1) = "'" Then Continue While

        Dim As Integer equalsPosition = InStr(lineText, "=")
        If equalsPosition <= 1 Then Continue While
        keyText = Left(lineText, equalsPosition - 1)
        valueText = Mid(lineText, equalsPosition + 1)

        Select Case keyText
        Case "RestoreSession"
            tiko_RestoreWorkspaceEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "AskExit"
            tiko_AskBeforeExitEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "MultipleInstances"
            tiko_MultipleInstancesEnabled = _
                IIf(Val(valueText) <> 0, -1, 0)
        Case "CompactMenus"
            tiko_CompactMenusEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "CheckUpdates"
            tiko_CheckUpdatesEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "DisableCompileBeep"
            tiko_DisableCompileBeep = IIf(Val(valueText) <> 0, -1, 0)
        Case "RunViaTerminal"
            tiko_RunViaTerminalEnabled = _
                IIf(Val(valueText) <> 0, -1, 0)
        Case "CompileAutoSave"
            tiko_CompileAutoSaveEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "AutoIndentation"
            tiko_AutoIndentEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "ConfineCaret"
            tiko_ConfineCaretEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "ForNextVariable"
            tiko_ForNextVariableEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "CharacterAutoComplete"
            tiko_CharacterAutoCompleteEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "AutoComplete"
            tiko_AutoCompleteEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "CodeTips"
            tiko_CodeTipsEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "SyntaxHighlighting"
            tiko_SyntaxHighlightingEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "LineNumbering"
            tiko_LineNumberingEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "HighlightCurrentLine"
            tiko_CurrentLineHighlightEnabled = _
                IIf(Val(valueText) <> 0, -1, 0)
        Case "BraceHighlight"
            tiko_BraceHighlightEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "OccurrenceHighlight"
            tiko_OccurrenceHighlightEnabled = _
                IIf(Val(valueText) <> 0, -1, 0)
        Case "ShowEditorMargin"
            tiko_EditorMarginEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "FoldMargin"
            tiko_FoldMarginEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "IndentGuides"
            tiko_IndentGuidesEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "RightEdge"
            tiko_RightEdgeEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "RightEdgePosition"
            If tiko_SettingsParseRightEdgeColumn( _
                valueText, parsedColumn _
            ) <> 0 Then tiko_RightEdgeColumn = parsedColumn
        Case "CompilerIncludePaths"
            If tiko_CompilerIncludePathsValid(valueText) <> 0 Then _
                tiko_GlobalCompilerIncludePaths = valueText
        Case "CompilerSwitches"
            If tiko_CompilerSwitchesValid(valueText) <> 0 Then tiko_GlobalCompilerOptions = valueText
        Case "CompilerHelpFile"
            If tiko_CompilerHelpPathValid(valueText) <> 0 Then tiko_ConfiguredHelpPath = valueText
        Case "PositionMiddle"
            tiko_PositionMiddle = IIf(Val(valueText) <> 0, -1, 0)
        Case "ClickToggleBreakpoint"
            tiko_ClickToggleBreakpoint = IIf(Val(valueText) <> 0, -1, 0)
        Case "KeywordCase"
            If Len(valueText) = 1 AndAlso _
               Asc(valueText) >= 48 + TIKO_KEYWORD_CASE_LOWER AndAlso _
               Asc(valueText) <= 48 + TIKO_KEYWORD_CASE_ORIGINAL Then _
                tiko_KeywordCase = Val(valueText)
        Case "EditorFontId"
            Select Case valueText
            Case "0": tiko_EditorFontId = BACKEND_FONT_DEFAULT
            Case "1": tiko_EditorFontId = BACKEND_FONT_ARIAL_10_REGULAR
            Case "4": tiko_EditorFontId = BACKEND_FONT_CASCADIA_MONO
            Case "6": tiko_EditorFontId = BACKEND_FONT_TERMINAL
            End Select
        Case "LanguageFile"
            If tiko_LanguageFilenameIsValid(valueText) <> 0 Then _
                tiko_LanguageFile = valueText
        Case "Theme"
            If Len(valueText) > 0 AndAlso _
               Len(valueText) <= TIKO_MAX_THEME_FILENAME AndAlso _
               LCase(Right(valueText, 6)) = ".theme" AndAlso _
               InStr(valueText, "/") = 0 AndAlso _
               InStr(valueText, Chr(92)) = 0 Then _
                tiko_ThemeFilename = valueText
        Case "EditorFontSize"
            If tiko_SettingsParseNumber(valueText, 8, 32, parsedColumn) <> 0 Then _
                tiko_EditorFontSize = parsedColumn
        Case "EditorLineSpacing"
            If tiko_SettingsParseNumber(valueText, 0, 16, parsedColumn) <> 0 Then _
                tiko_EditorLineSpacing = parsedColumn
        Case "IndentWidth"
            If tiko_SettingsParseNumber(valueText, 0, 16, parsedColumn) <> 0 Then _
                tiko_IndentWidth = parsedColumn
        Case "TabIndentSpaces"
            tiko_TabIndentSpacesEnabled = IIf(Val(valueText) <> 0, -1, 0)
        Case "FreeBASICKeywords"
            If Len(valueText) <= TIKO_KEYWORD_LIST_MAX_BYTES Then
                normalizedKeywordText = tiko_NormalizeKeywordList(valueText)
                If tiko_KeywordListIsValid(normalizedKeywordText) <> 0 Then _
                    tiko_KeywordLists(0) = normalizedKeywordText
            End If
        Case "WindowsAPIKeywords"
            If Len(valueText) <= TIKO_KEYWORD_LIST_MAX_BYTES Then
                normalizedKeywordText = tiko_NormalizeKeywordList(valueText)
                If tiko_KeywordListIsValid(normalizedKeywordText) <> 0 Then _
                    tiko_KeywordLists(1) = normalizedKeywordText
            End If
        Case "ExtraKeywords"
            If Len(valueText) <= TIKO_KEYWORD_LIST_MAX_BYTES Then
                normalizedKeywordText = tiko_NormalizeKeywordList(valueText)
                If tiko_KeywordListIsValid(normalizedKeywordText) <> 0 Then _
                    tiko_KeywordLists(2) = normalizedKeywordText
            End If
        Case "LastWorkspace"
            tiko_LastWorkspacePath = valueText
        Case Else
            If tiko_ParseNativeExplorerCategorySetting( _
                keyText, valueText _
            ) <> 0 Then Continue While
            If tiko_ParseNativeCompilerSetting(keyText, valueText) <> 0 Then _
                Continue While
            If tiko_ParseNativeShortcutSetting(keyText, valueText) <> 0 Then _
                Continue While
            If tiko_ParseNativeBuildProfileSetting(keyText, valueText) <> 0 Then _
                Continue While
            If tiko_ParseNativeUserToolSetting(keyText, valueText) <> 0 Then _
                Continue While
            If Left(keyText, 13) = "RecentSession" Then
                Dim As Integer sessionIndex = Val(Mid(keyText, 14))
                If sessionIndex >= 0 AndAlso _
                   sessionIndex < TIKO_RECENT_SESSION_COUNT Then _
                    tiko_RecentSessions(sessionIndex) = valueText
            Elseif Left(keyText, 10) = "RecentFile" Then
                Dim As Integer pathIndex = Val(Mid(keyText, 11))
                If pathIndex >= 0 AndAlso _
                   pathIndex < TIKO_RECENT_PATH_COUNT Then _
                    tiko_RecentFiles(pathIndex) = valueText
            Elseif Left(keyText, 13) = "RecentProject" Then
                Dim As Integer pathIndex = Val(Mid(keyText, 14))
                If pathIndex >= 0 AndAlso _
                   pathIndex < TIKO_RECENT_PATH_COUNT Then _
                    tiko_RecentProjects(pathIndex) = valueText
            End If
        End Select
    Wend

    tiko_ExplorerCategoriesFinishLoad
    tiko_ResetExplorerCategoryExpansion(tiko_ProjectActive)

    If tiko_BuildProfileCount = 0 OrElse _
       (tiko_BuildProfilesExpectedCount > 0 AndAlso _
        tiko_BuildProfileCount <> tiko_BuildProfilesExpectedCount) Then
        tiko_ResetBuildProfiles
    Else
        buildProfilesMigrated = tiko_MigrateLegacyBuildProfiles()
        If tiko_FindBuildProfile(tiko_ActiveBuildProfileId) < 0 Then _
            tiko_ActiveBuildProfileId = tiko_BuildProfiles(0).id
    End If
    tiko_ApplyIndentWidth
    tiko_RebuildKeywordLookup
    If buildProfilesMigrated <> 0 Then tiko_SaveNativeSettings

End Sub


Private Function tiko_RecentPathAt( _
    ByVal listKind As Integer, ByVal pathIndex As Integer _
) As String

    If pathIndex < 0 OrElse pathIndex >= TIKO_RECENT_PATH_COUNT Then Return ""
    Select Case listKind
    Case 0: Return tiko_RecentFiles(pathIndex)
    Case 1: Return tiko_RecentProjects(pathIndex)
    End Select
    Return ""

End Function


Private Sub tiko_SetRecentPathAt( _
    ByVal listKind As Integer, ByVal pathIndex As Integer, _
    ByVal filename As String _
)

    If pathIndex < 0 OrElse pathIndex >= TIKO_RECENT_PATH_COUNT Then Exit Sub
    Select Case listKind
    Case 0: tiko_RecentFiles(pathIndex) = filename
    Case 1: tiko_RecentProjects(pathIndex) = filename
    End Select

End Sub


Private Sub tiko_RecordRecentPath( _
    ByVal filename As String, ByVal listKind As Integer _
)

    Dim As Integer matchingIndex = -1

    If filename = "" OrElse InStr(filename, Chr(10)) <> 0 OrElse _
       InStr(filename, Chr(13)) <> 0 Then Exit Sub
    If listKind < 0 OrElse listKind > 1 Then Exit Sub

    For pathIndex As Integer = 0 To TIKO_RECENT_PATH_COUNT - 1
        If tiko_PathsEqual( _
            tiko_RecentPathAt(listKind, pathIndex), filename _
        ) <> 0 Then
            matchingIndex = pathIndex
            Exit For
        End If
    Next pathIndex

    If matchingIndex < 0 Then matchingIndex = TIKO_RECENT_PATH_COUNT - 1
    For moveIndex As Integer = matchingIndex To 1 Step -1
        tiko_SetRecentPathAt( _
            listKind, moveIndex, tiko_RecentPathAt(listKind, moveIndex - 1) _
        )
    Next moveIndex
    tiko_SetRecentPathAt(listKind, 0, filename)
    tiko_SaveNativeSettings

End Sub


Sub tiko_RecordRecentFile(ByVal filename As String)

    If tiko_ProjectActive <> 0 Then Exit Sub
    tiko_RecordRecentPath(filename, 0)

End Sub


Private Sub tiko_RecordRecentProject(ByVal filename As String)

    tiko_RecordRecentPath(filename, 1)

End Sub


Sub tiko_ClearRecentPaths(ByVal listKind As Integer)

    If listKind < 0 OrElse listKind > 1 Then Exit Sub
    For pathIndex As Integer = 0 To TIKO_RECENT_PATH_COUNT - 1
        tiko_SetRecentPathAt(listKind, pathIndex, "")
    Next pathIndex
    tiko_SaveNativeSettings

End Sub


Sub tiko_ClearRecentSessions()

    For sessionIndex As Integer = 0 To TIKO_RECENT_SESSION_COUNT - 1
        tiko_RecentSessions(sessionIndex) = ""
    Next sessionIndex
    tiko_SaveNativeSettings

End Sub


Private Sub tiko_RecordRecentSession(ByVal filename As String)

    If filename = "" OrElse _
       tiko_PathsEqual(filename, tiko_DefaultSessionFilename()) <> 0 Then Exit Sub

    For sessionIndex As Integer = 0 To TIKO_RECENT_SESSION_COUNT - 1
        If tiko_PathsEqual(tiko_RecentSessions(sessionIndex), filename) <> 0 Then
            For moveIndex As Integer = sessionIndex To 1 Step -1
                tiko_RecentSessions(moveIndex) = tiko_RecentSessions(moveIndex - 1)
            Next moveIndex
            tiko_RecentSessions(0) = filename
            Exit Sub
        End If
    Next sessionIndex

    For moveIndex As Integer = TIKO_RECENT_SESSION_COUNT - 1 To 1 Step -1
        tiko_RecentSessions(moveIndex) = tiko_RecentSessions(moveIndex - 1)
    Next moveIndex
    tiko_RecentSessions(0) = filename

End Sub


Sub tiko_RecordWorkspace(ByVal filename As String, ByVal isProject As Integer)

    If filename = "" OrElse InStr(filename, Chr(10)) <> 0 OrElse _
       InStr(filename, Chr(13)) <> 0 Then Exit Sub

    tiko_LastWorkspacePath = filename
    If isProject <> 0 Then
        tiko_RecordRecentProject(filename)
    Else
        tiko_RecordRecentSession(filename)
    End If
    tiko_SaveNativeSettings

End Sub


Sub tiko_ClearLastWorkspace()

    tiko_LastWorkspacePath = ""
    tiko_SaveNativeSettings

End Sub


Sub tiko_RestoreWorkspace()

    Dim As String filename

    If tiko_RestoreWorkspaceEnabled = 0 Then Exit Sub
    filename = tiko_LastWorkspacePath
    If tiko_NativeFileExists(filename) <> 0 Then
        If LCase(Right(filename, 5)) = ".tiko" Then
            tiko_LoadProject(filename)
        Elseif LCase(Right(filename, 8)) = ".session" Then
            tiko_LoadSession(filename)
        Else
            tiko_OpenDocument(filename)
        End If
        Exit Sub
    End If

    filename = tiko_DefaultSessionFilename()
    If tiko_NativeFileExists(filename) <> 0 Then tiko_LoadSession(filename)

End Sub


Private Sub tiko_ClearSessionDocuments()

    tiko_ClearDocumentRecords

End Sub


' -------------------------------------------------------------------------
' Session file dialogs
' -------------------------------------------------------------------------

Sub tiko_OpenSessionDialog()

    Dim As Integer dialogHeight = 340
    Dim As Integer dialogWidth = 400
    Dim As Integer screenHeight
    Dim As Integer screenWidth

    If tiko_ActiveDialog <> 0 Then Exit Sub
    backend_GetSize screenWidth, screenHeight
    tiko_ActiveDialog = filedialog_CreateAtPath( _
        "tiko_session_open_dialog", _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, CurDir _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_SESSION_OPEN
        gui_AddWidget(tiko_ActiveDialog)
    End If

End Sub


Sub tiko_OpenSessionSaveDialog()

    Dim As Integer dialogHeight = 340
    Dim As Integer dialogWidth = 400
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As String suggestedName = "untitled.session"

    If tiko_ActiveDialog <> 0 Then Exit Sub
    If tiko_SessionPath <> "" Then _
        suggestedName = tiko_GetBaseName(tiko_SessionPath)

    backend_GetSize screenWidth, screenHeight
    tiko_ActiveDialog = filedialog_CreateSaveAtPath( _
        "tiko_session_save_dialog", _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, CurDir, suggestedName _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_SESSION_SAVE
        gui_AddWidget(tiko_ActiveDialog)
    End If

End Sub


Sub tiko_SaveSession()

    If tiko_ProjectActive <> 0 Then
        tiko_SaveProject
        Return
    End If
    If tiko_ActiveDialog <> 0 Then Return
    tiko_OpenSessionSaveDialog

End Sub


' -------------------------------------------------------------------------
' Session persistence
' -------------------------------------------------------------------------

Function tiko_SaveSessionFile(ByVal requestedFilename As String) As Integer

    Dim As Integer activeTab
    Dim As Integer savedTabCount
    Dim As Integer documentIndex
    Dim As String errorText
    Dim As String filename = tiko_SessionWithExtension(requestedFilename)
    Dim As String lineEnding = Chr(13) & Chr(10)
    Dim As String sessionText
    Dim As String rawText

    If tiko_ProjectActive <> 0 Then
        If tiko_ProjectPath = "" Then
            tiko_SetStatus("Save the project before saving its session")
            Return 0
        End If
        Return tiko_SaveProjectFile(tiko_ProjectPath)
    End If
    If filename = "" Then Return 0

    tiko_CaptureActiveDocument
    tiko_SessionCommandLine = tiko_CommandLine
    For documentIndex = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).path = "" OrElse _
           tiko_Documents(documentIndex).is_missing <> 0 OrElse _
           tiko_Documents(documentIndex).tab_visible = 0 Then Continue For
        If documentIndex = tiko_ActiveDocument Then activeTab = savedTabCount
        savedTabCount += 1
    Next documentIndex
    If savedTabCount > 0 AndAlso activeTab >= savedTabCount Then _
        activeTab = savedTabCount - 1

    If InStr(tiko_SessionBuildConfig, Chr(10)) <> 0 OrElse _
       InStr(tiko_SessionBuildConfig, Chr(13)) <> 0 OrElse _
       InStr(tiko_SessionCommandLine, Chr(10)) <> 0 OrElse _
       InStr(tiko_SessionCommandLine, Chr(13)) <> 0 Then
        tiko_SetStatus("Session metadata contains a line break")
        Return 0
    End If

    sessionText = "' SESSION FILE" & lineEnding
    sessionText &= "BuildConfig=" & tiko_SessionBuildConfig & lineEnding
    sessionText &= "ActiveTab=" & LTrim(Str(activeTab)) & lineEnding
    sessionText &= "CommandLine=" & tiko_SessionCommandLine & lineEnding

    For documentIndex = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).path = "" OrElse _
           tiko_Documents(documentIndex).is_missing <> 0 Then Continue For

        If InStr(tiko_Documents(documentIndex).path, Chr(10)) <> 0 OrElse _
           InStr(tiko_Documents(documentIndex).path, Chr(13)) <> 0 Then
            tiko_SetStatus("A source path contains a line break and cannot be saved in a session")
            Return 0
        End If
        If InStr( _
            tiko_Documents(documentIndex).build_profile_id, Chr(10) _
        ) <> 0 OrElse InStr( _
            tiko_Documents(documentIndex).build_profile_id, Chr(13) _
        ) <> 0 OrElse ( _
            tiko_Documents(documentIndex).build_profile_id <> "" AndAlso _
            tiko_FindBuildProfile( _
                tiko_Documents(documentIndex).build_profile_id _
            ) < 0 _
        ) Then
            tiko_SetStatus("A document has an invalid build profile")
            Return 0
        End If
        If InStr(tiko_Documents(documentIndex).breakpoints, Chr(10)) <> 0 OrElse _
           InStr(tiko_Documents(documentIndex).breakpoints, Chr(13)) <> 0 OrElse _
           InStr(tiko_Documents(documentIndex).foldpoints, Chr(10)) <> 0 OrElse _
           InStr(tiko_Documents(documentIndex).foldpoints, Chr(13)) <> 0 Then
            tiko_SetStatus("Session editor metadata contains a line break")
            Return 0
        End If
        If tiko_Documents(documentIndex).split_mode < TIKO_SPLIT_NONE OrElse _
           tiko_Documents(documentIndex).split_mode > _
                TIKO_SPLIT_TOP_BOTTOM OrElse _
           tiko_Documents(documentIndex).split_focus < 0 OrElse _
           tiko_Documents(documentIndex).split_focus > 1 OrElse _
           tiko_Documents(documentIndex).split_position_x < 0 OrElse _
           tiko_Documents(documentIndex).split_position_x > _
                TIKO_MAX_WINDOW_COORDINATE OrElse _
           tiko_Documents(documentIndex).split_position_y < 0 OrElse _
           tiko_Documents(documentIndex).split_position_y > _
                TIKO_MAX_WINDOW_COORDINATE Then
            tiko_SetStatus("Session contains invalid split-view coordinates")
            Return 0
        End If

        sessionText &= "File=" & tiko_Documents(documentIndex).path & lineEnding
        sessionText &= "FileType=" & _
            LTrim(Str(tiko_Documents(documentIndex).file_type)) & lineEnding
        sessionText &= "DocumentBuild=" & _
            tiko_Documents(documentIndex).build_profile_id & lineEnding
        sessionText &= "TabIndex=" & _
            IIf(tiko_Documents(documentIndex).tab_visible <> 0, "-1", "0") & _
            lineEnding
        sessionText &= "Bookmarks=" & _
            tiko_ProjectBookmarksText(documentIndex) & lineEnding
        sessionText &= "BreakPoints=" & _
            tiko_ProjectBreakpointsText(documentIndex) & lineEnding
        sessionText &= "FoldPoints=" & _
            tiko_ProjectFoldpointsText(documentIndex) & lineEnding
        sessionText &= "FirstLine=" & _
            LTrim(Str(tiko_Documents(documentIndex).primary_vertical_scroll)) & lineEnding
        sessionText &= "Position=" & _
            LTrim(Str(tiko_Documents(documentIndex).primary_cursor_pos)) & lineEnding
        sessionText &= "VirtualSpace=" & _
            LTrim(Str(tiko_Documents(documentIndex).primary_cursor_virtual_space)) & _
            lineEnding
        sessionText &= "FirstLine1=" & _
            LTrim(Str(tiko_Documents(documentIndex).secondary_vertical_scroll)) & _
            lineEnding
        sessionText &= "Position1=" & _
            LTrim(Str(tiko_Documents(documentIndex).secondary_cursor_pos)) & _
            lineEnding
        sessionText &= "VirtualSpace1=" & _
            LTrim(Str(tiko_Documents(documentIndex).secondary_cursor_virtual_space)) & _
            lineEnding
        sessionText &= "SplitMode=" & _
            LTrim(Str(tiko_Documents(documentIndex).split_mode)) & lineEnding
        sessionText &= "SplitPositionX=" & _
            LTrim(Str(tiko_Documents(documentIndex).split_position_x)) & _
            lineEnding
        sessionText &= "SplitPositionY=" & _
            LTrim(Str(tiko_Documents(documentIndex).split_position_y)) & _
            lineEnding
        sessionText &= "FocusEdit=" & _
            LTrim(Str(tiko_Documents(documentIndex).split_focus)) & lineEnding
        sessionText &= "FileEnd=[-]" & lineEnding

        If Len(sessionText) > TIKO_MAX_SESSION_BYTES \ 2 Then
            tiko_SetStatus("Session exceeds the 4 MiB session file limit")
            Return 0
        End If
    Next documentIndex

    rawText = tiko_EncodeProjectBytes(sessionText)
    If Len(rawText) > TIKO_MAX_SESSION_BYTES Then
        tiko_SetStatus("Session exceeds the 4 MiB session file limit")
        Return 0
    End If
    If tiko_SaveFile(filename, rawText, errorText) = 0 Then
        tiko_SetStatus(errorText)
        Return 0
    End If

    tiko_SessionPath = filename
    tiko_SessionName = tiko_GetBaseName(filename)
    tiko_SessionActive = -1
    tiko_RecordWorkspace(filename, 0)
    tiko_UpdateWindowTitle
    tiko_SetStatus("Saved session " & tiko_SessionName)
    Return -1

End Function


Function tiko_LoadSessionFile(ByVal filename As String) As Integer

    Dim As Integer fileNumber
    Dim As Integer lineStart
    Dim As Integer lineEnd
    Dim As Integer activeTab
    Dim As Integer currentTab
    Dim As Integer entryCount
    Dim As Integer hasCurrentFile
    Dim As Integer sawSessionHeader
    Dim As Integer projectLength
    Dim As Integer projectMissingCount
    Dim As LongInt fileLength
    Dim As String rawText
    Dim As String sessionText
    Dim As String keyText
    Dim As String valueText
    Dim As String lineText
    Dim As String buildConfig
    Dim As String commandLine
    Dim As TikoProjectEntry entries(0 To TIKO_MAX_DOCUMENTS - 1)
    Dim As TikoProjectEntry currentEntry

    If filename = "" Then Return 0
    fileNumber = FreeFile
    If Open(filename For Binary Access Read As #fileNumber) <> 0 Then
        tiko_SetStatus("Could not open session " & filename)
        Return 0
    End If

    fileLength = LOF(fileNumber)
    If fileLength < 2 OrElse fileLength > TIKO_MAX_SESSION_BYTES Then
        Close #fileNumber
        tiko_SetStatus("Session file is empty or exceeds the 4 MiB limit")
        Return 0
    End If

    rawText = String(CInt(fileLength), Chr(0))
    If Get(fileNumber, , rawText) <> 0 Then
        Close #fileNumber
        tiko_SetStatus("Could not read session " & filename)
        Return 0
    End If
    Close #fileNumber

    If tiko_DecodeProjectBytes(rawText, sessionText) = 0 Then
        tiko_SetStatus("Session file has an invalid text encoding")
        Return 0
    End If

    projectLength = Len(sessionText)
    lineStart = 1
    While lineStart <= projectLength + 1
        lineEnd = InStr(lineStart, sessionText, Chr(10))
        If lineEnd = 0 Then
            lineText = Mid(sessionText, lineStart)
            lineStart = projectLength + 2
        Else
            lineText = Mid(sessionText, lineStart, lineEnd - lineStart)
            lineStart = lineEnd + 1
        End If
        If Right(lineText, 1) = Chr(13) Then _
            lineText = Left(lineText, Len(lineText) - 1)
        If UCase(Trim(lineText)) = "' SESSION FILE" Then _
            sawSessionHeader = -1

        If lineText = "" OrElse Left(lineText, 1) = "'" OrElse _
           Left(lineText, 1) = "[" Then Continue While
        Dim As Integer equalsPosition = InStr(lineText, "=")
        If equalsPosition <= 1 Then Continue While
        keyText = Left(lineText, equalsPosition - 1)
        valueText = Mid(lineText, equalsPosition + 1)

        Select Case keyText
        Case "BuildConfig": buildConfig = valueText
        Case "CommandLine": commandLine = valueText
        Case "ActiveTab"
            activeTab = tiko_SessionBoundedNumber( _
                valueText, TIKO_MAX_DOCUMENTS _
            )
        Case "File"
            tiko_ClearProjectEntry(currentEntry)
            currentEntry.filename = valueText
            hasCurrentFile = -1
        Case "FileType": currentEntry.file_type = valueText
        Case "DocumentBuild": currentEntry.build_profile_id = valueText
        Case "TabIndex": currentEntry.tab_visible = IIf(Val(valueText) <> 0, -1, 0)
        Case "Bookmarks": currentEntry.bookmarks = valueText
        Case "BreakPoints": currentEntry.breakpoints = valueText
        Case "FoldPoints": currentEntry.foldpoints = valueText
        Case "FirstLine"
            currentEntry.first_line = tiko_SessionBoundedNumber( _
                valueText, TIKO_MAX_SOURCE_BYTES _
            )
        Case "Position"
            currentEntry.position = tiko_SessionBoundedNumber( _
                valueText, TIKO_MAX_SOURCE_BYTES _
            )
        Case "VirtualSpace"
            currentEntry.cursor_virtual_space = _
                tiko_SessionBoundedNumber( _
                    valueText, TEXTBOX_MAX_VIRTUAL_SPACE _
                )
        Case "FirstLine1"
            currentEntry.first_line1 = tiko_SessionBoundedNumber( _
                valueText, TIKO_MAX_SOURCE_BYTES _
            )
        Case "Position1"
            currentEntry.position1 = tiko_SessionBoundedNumber( _
                valueText, TIKO_MAX_SOURCE_BYTES _
            )
        Case "VirtualSpace1"
            currentEntry.cursor_virtual_space1 = _
                tiko_SessionBoundedNumber( _
                    valueText, TEXTBOX_MAX_VIRTUAL_SPACE _
                )
        Case "SplitMode"
            currentEntry.split_mode = tiko_SessionBoundedNumber( _
                valueText, TIKO_SPLIT_TOP_BOTTOM _
            )
        Case "SplitPositionX"
            currentEntry.split_position_x = tiko_SessionBoundedNumber( _
                valueText, TIKO_MAX_WINDOW_COORDINATE _
            )
        Case "SplitPositionY"
            currentEntry.split_position_y = tiko_SessionBoundedNumber( _
                valueText, TIKO_MAX_WINDOW_COORDINATE _
            )
        Case "FocusEdit"
            currentEntry.focus_edit = tiko_SessionBoundedNumber(valueText, 1)
        Case "FileEnd"
            If hasCurrentFile <> 0 Then
                If entryCount >= TIKO_MAX_DOCUMENTS Then
                    tiko_SetStatus("Session contains more than 256 source files")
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
        tiko_SetStatus("Session file ended inside a source file entry")
        Return 0
    End If
    If sawSessionHeader = 0 Then
        tiko_SetStatus("File does not contain a Tiko session header")
        Return 0
    End If

    tiko_CaptureOutputNotes
    If tiko_ProjectActive <> 0 Then tiko_CloseProject
    tiko_ClearSessionDocuments
    tiko_ProjectActive = 0
    tiko_ProjectPath = ""
    tiko_ProjectName = ""
    tiko_ProjectBuildId = ""
    tiko_ProjectOther32 = ""
    tiko_ProjectOther64 = ""
    tiko_ProjectCommandLine = ""
    tiko_ProjectNotes = ""
    tiko_ProjectMissingCount = 0
    tiko_SessionPath = filename
    tiko_SessionName = tiko_GetBaseName(filename)
    tiko_SessionBuildConfig = buildConfig
    tiko_SessionCommandLine = commandLine
    tiko_CommandLine = commandLine
    tiko_SessionActive = -1

    For entryIndex As Integer = 0 To entryCount - 1
        tiko_AddProjectDocument(entries(entryIndex), filename)
    Next entryIndex
    projectMissingCount = tiko_ProjectMissingCount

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

    tiko_ResizeWidgets
    If projectMissingCount > 0 Then
        tiko_SetStatus("Session opened with " & _
            LTrim(Str(projectMissingCount)) & " missing or unreadable file(s)")
    Else
        tiko_SetStatus("Opened session " & tiko_SessionName)
    End If
    tiko_RecordWorkspace(filename, 0)
    Return -1

End Function


Sub tiko_LoadSession(ByVal filename As String)

    If filename = "" Then Exit Sub
    If LCase(Right(filename, 5)) = ".tiko" Then
        tiko_LoadProject(filename)
        Return
    End If

    tiko_CaptureActiveDocument
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).dirty <> 0 Then
            tiko_SetStatus("Save or close modified files before opening a session")
            Return
        End If
    Next documentIndex

    tiko_LoadSessionFile(filename)

End Sub


Sub tiko_CloseSession()

    Dim As Integer dialogHeight = 150
    Dim As Integer dialogWidth = 420
    Dim As Integer screenHeight
    Dim As Integer screenWidth

    If tiko_ProjectActive <> 0 Then
        tiko_SetStatus("Close the project before closing a session")
        Return
    End If
    If tiko_SessionActive = 0 OrElse tiko_SessionPath = "" Then
        tiko_SetStatus("There is no active session")
        Return
    End If
    If tiko_ActiveDialog <> 0 Then Return
    If tiko_SaveSessionFile(tiko_SessionPath) = 0 Then Return

    tiko_CaptureActiveDocument
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).dirty = 0 Then Continue For
        backend_GetSize screenWidth, screenHeight
        tiko_ConfirmAction = TIKO_CONFIRM_CLOSE_SESSION
        tiko_ActiveDialog = confirmdialog_Create( _
            "tiko_close_session_confirm", _
            tiko_TranslateUI("Unsaved source"), _
            tiko_TranslateUI( _
                "Discard all unsaved document changes and close the session?" _
            ), _
            (screenWidth - dialogWidth) \ 2, _
            (screenHeight - dialogHeight) \ 2, _
            tiko_TranslateUI("Discard All") _
        )
        If tiko_ActiveDialog <> 0 Then
            tiko_ActiveDialogKind = TIKO_DIALOG_CONFIRM
            gui_AddWidget(tiko_ActiveDialog)
        End If
        Return
    Next documentIndex

    tiko_CompleteCloseSession

End Sub


Sub tiko_CompleteCloseSession()

    If tiko_SessionActive = 0 Then Exit Sub
    tiko_SessionActive = 0
    tiko_SessionPath = ""
    tiko_SessionName = ""
    tiko_SessionBuildConfig = ""
    tiko_SessionCommandLine = ""
    tiko_CloseAllTabs
    tiko_ClearLastWorkspace
    tiko_UpdateWindowTitle
    tiko_SetStatus("Session closed")

End Sub


Function tiko_SaveWorkspaceBeforeExit() As Integer

    If tiko_ProjectActive <> 0 Then
        If tiko_ProjectPath = "" Then Return -1
        Return tiko_SaveProjectFile(tiko_ProjectPath)
    End If
    If tiko_SessionActive <> 0 Then
        If tiko_SessionPath = "" Then
            tiko_SetStatus("The active session has no save path")
            Return 0
        End If
        Return tiko_SaveSessionFile(tiko_SessionPath)
    End If
    Return tiko_SaveSessionFile(tiko_DefaultSessionFilename())

End Function

' end of tiko_native_session.bi
