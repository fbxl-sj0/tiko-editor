/'
    Project: Tiko Editor Native Themes
    -----------------------------------

    File: tiko_native_themes.bi

    Purpose:

        Load Tiko color themes through the FreeBASIC runtime and apply them to
        the native application and omaGUI's shared widget theme.

    Responsibilities:

        - discover bounded theme catalogs from settings/themes
        - parse RGB values and theme macros from Tiko .theme files
        - persist the selected theme through native editor settings

    This file intentionally does NOT contain:

        - Windows theme APIs or system font enumeration
        - editor option-page layout
        - syntax parsing or widget rendering
'/ 

#pragma once

Const TIKO_MAX_THEME_FILES As Integer = 64
Const TIKO_MAX_THEME_FILE_BYTES As Integer = 262144
Const TIKO_MAX_THEME_MACROS As Integer = 64
Const TIKO_THEME_STYLE_COUNT As Integer = 9
Const TIKO_THEME_STYLE_TEXT As Integer = 0
Const TIKO_THEME_STYLE_NUMBERS As Integer = 1
Const TIKO_THEME_STYLE_COMMENTS As Integer = 2
Const TIKO_THEME_STYLE_KEYWORD As Integer = 3
Const TIKO_THEME_STYLE_KEYWORD2 As Integer = 4
Const TIKO_THEME_STYLE_KEYWORD3 As Integer = 5
Const TIKO_THEME_STYLE_OPERATORS As Integer = 6
Const TIKO_THEME_STYLE_PREPROCESSOR As Integer = 7
Const TIKO_THEME_STYLE_STRINGS As Integer = 8
' Keep dark-theme highlights modest and shadows at 70% of the button face.
Const TIKO_THEME_BEVEL_LIGHTEN_PERCENT As Integer = 25
Const TIKO_THEME_BEVEL_DARKEN_PERCENT As Integer = 70

Type TikoThemeTextStyle
    As ULong foreground
    As ULong background
    As Integer bold
    As Integer italic
    As Integer underline
End Type

Type TikoThemePalette
    As ULong windowColor
    As ULong menuColor
    As ULong panelColor
    As ULong toolbarColor
    As ULong editorColor
    As ULong tabColor
    As ULong statusBarColor
    As ULong statusTextColor
    As ULong compileIconSuccessColor
    As ULong compileIconFailColor
    As ULong outputColor
    As ULong popupColor
    As ULong menuTextColor
    As ULong menuHotTextColor
    As ULong menuHotBackgroundColor
    As ULong panelTextColor
    As ULong panelTextBackgroundColor
    As ULong panelHotTextColor
    As ULong panelHotBackgroundColor
    As ULong panelButtonTextColor
    As ULong panelButtonHotTextColor
    As ULong panelButtonHotBackgroundColor
    As ULong findPanelBackgroundColor
    As ULong findTextForegroundColor
    As ULong findLeftEdgeColor
    As ULong findNotFoundColor
    As ULong findTextboxForegroundColor
    As ULong findTextboxBackgroundColor
    As ULong findCueBannerForegroundColor
    As ULong findHotTextForegroundColor
    As ULong findIconHotBackgroundColor
    As ULong findIconSelectedBackgroundColor
    As ULong tabTextColor
    As ULong tabTextBackgroundColor
    As ULong tabHotTextColor
    As ULong tabHotBackgroundColor
    As ULong tabCloseHotBackgroundColor
    As ULong popupTextColor
    As ULong popupHotTextColor
    As ULong popupHotBackgroundColor
    As ULong popupDisabledTextColor
    As ULong outputTextForegroundColor
    As ULong outputTextBackgroundColor
    As ULong outputHotTextColor
    As ULong outputHotBackgroundColor
    As ULong outputDividerColor
    As ULong outputCloseHotBackgroundColor
    As ULong lineColor
    As ULong caretColor
    As ULong hoverColor
    As ULong activeColor
    As ULong textColor
    As ULong mutedColor
    As ULong accentColor
    As ULong selectionTextColor
    As ULong selectionColor
    As ULong syntaxCommentColor
    As ULong syntaxKeywordColor
    As ULong syntaxKeyword2Color
    As ULong syntaxKeyword3Color
    As ULong syntaxOperatorColor
    As ULong syntaxStringColor
    As ULong syntaxNumberColor
    As ULong syntaxPreprocessorColor
    As ULong braceGoodColor
    As ULong braceBadColor
    As ULong occurrenceColor
    As ULong bookmarkColor
    As ULong bookmarkBackgroundColor
    As ULong breakpointColor
    As ULong breakpointBackgroundColor
    As ULong debugLineColor
    As ULong debugLineBackgroundColor
    As ULong lineNumberColor
    As ULong lineNumberBackgroundColor
    As Integer lineNumberBold
    As Integer lineNumberItalic
    As Integer lineNumberUnderline
    As ULong currentLineBackgroundColor
    As ULong indentGuideColor
    As ULong foldMarginBackgroundColor
    As ULong foldSymbolForegroundColor, foldSymbolBackgroundColor
    As ULong editorScrollbarForegroundColor, editorScrollbarBackgroundColor
    As ULong panelScrollbarForegroundColor, panelScrollbarBackgroundColor
    As ULong outputScrollbarForegroundColor, outputScrollbarBackgroundColor
    As ULong outputScrollbarDividerColor
    As TikoThemeTextStyle textStyles(0 To TIKO_THEME_STYLE_COUNT - 1)
End Type

Type TikoThemeMacro
    As String name
    As String value
End Type

Dim Shared As String tiko_ThemeCatalogFiles(0 To TIKO_MAX_THEME_FILES - 1)
Dim Shared As String tiko_ThemeCatalogNames(0 To TIKO_MAX_THEME_FILES - 1)
Dim Shared As Integer tiko_ThemeCatalogCount
Dim Shared As TikoThemeTextStyle tiko_ThemeTextStyles( _
    0 To TIKO_THEME_STYLE_COUNT - 1 _
)

Private Function tiko_ThemeDirectoryExists( _
    ByRef directoryPath As Const String _
) As Integer

    Dim As Integer attributes
    Dim As String foundPath

    If directoryPath = "" Then Return 0
    foundPath = Dir(directoryPath, fbDirectory, attributes)
    If foundPath = "" OrElse (attributes And fbDirectory) = 0 Then Return 0
    Return -1

End Function


Private Function tiko_ThemeDirectory() As String

    Static As String cachedDirectory
    Dim As String pathSeparator
    Dim As String candidatePath
    Dim As String executablePath
    Dim As String executableDirectory
    Dim As Integer finalSeparator
    Dim As Integer directorySeparator

    If cachedDirectory <> "" Then Return cachedDirectory

#If Defined(__FB_WIN32__)
    pathSeparator = Chr(92)
#Else
    pathSeparator = "/"
#EndIf

    candidatePath = CurDir & pathSeparator & "settings" & _
        pathSeparator & "themes"
    If tiko_ThemeDirectoryExists(candidatePath) <> 0 Then
        cachedDirectory = candidatePath & pathSeparator
        Return cachedDirectory
    End If

    executablePath = Command(0)
    finalSeparator = InStrRev(executablePath, pathSeparator)
    If finalSeparator > 0 Then
        executableDirectory = Left(executablePath, finalSeparator - 1)
        candidatePath = executableDirectory & pathSeparator & "settings" & _
            pathSeparator & "themes"
        If tiko_ThemeDirectoryExists(candidatePath) <> 0 Then
            cachedDirectory = candidatePath & pathSeparator
            Return cachedDirectory
        End If

        directorySeparator = InStrRev(executableDirectory, pathSeparator)
        If LCase(Mid(executableDirectory, directorySeparator + 1)) = "bin" Then
            If directorySeparator > 0 Then
                executableDirectory = Left( _
                    executableDirectory, directorySeparator - 1 _
                )
                candidatePath = executableDirectory & pathSeparator & _
                    "settings" & pathSeparator & "themes"
                If tiko_ThemeDirectoryExists(candidatePath) <> 0 Then
                    cachedDirectory = candidatePath & pathSeparator
                    Return cachedDirectory
                End If
            End If
        End If
    End If

    Return ""

End Function


Private Function tiko_ThemeFilenameIsSafe( _
    ByRef filename As Const String _
) As Integer

    If filename = "" OrElse Len(filename) > TIKO_MAX_THEME_FILENAME Then _
        Return 0
    If InStr(filename, "/") <> 0 OrElse _
       InStr(filename, Chr(92)) <> 0 OrElse _
       InStr(filename, Chr(10)) <> 0 OrElse _
       InStr(filename, Chr(13)) <> 0 Then Return 0
    If LCase(Right(filename, 6)) <> ".theme" Then Return 0
    Return -1

End Function


Private Function tiko_ThemeFilePath( _
    ByRef filename As Const String _
) As String

    Dim As String directoryPath

    If tiko_ThemeFilenameIsSafe(filename) = 0 Then Return ""
    directoryPath = tiko_ThemeDirectory
    If directoryPath = "" Then Return ""
    Return directoryPath & filename

End Function


Function tiko_ThemeReadSource( _
    ByRef filename As Const String, ByRef sourceText As String, _
    ByRef errorText As String _
) As Integer

    Dim As Integer fileNumber
    Dim As Integer fileEncoding
    Dim As Integer lineEnding
    Dim As LongInt fileLength
    Dim As String decodedText
    Dim As String rawText
    Dim As String themePath = tiko_ThemeFilePath(filename)

    sourceText = ""
    errorText = ""
    If themePath = "" Then
        errorText = "The selected theme filename is invalid"
        Return 0
    End If

    fileNumber = FreeFile
    If Open(themePath For Binary Access Read As #fileNumber) <> 0 Then
        errorText = "Could not open " & themePath
        Return 0
    End If
    fileLength = LOF(fileNumber)
    If fileLength <= 0 OrElse _
       fileLength > TIKO_MAX_THEME_FILE_BYTES Then
        Close #fileNumber
        errorText = "Theme files must contain between 1 byte and 256 KiB"
        Return 0
    End If

    rawText = String(CInt(fileLength), Chr(0))
    If Get(fileNumber, , rawText) <> 0 Then
        Close #fileNumber
        errorText = "Could not read " & themePath
        Return 0
    End If
    Close #fileNumber

    If tiko_EncodingDecodeFileBytes( _
        rawText, decodedText, fileEncoding, errorText _
    ) = 0 Then Return 0
    sourceText = tiko_NormalizeLineEndings(decodedText, lineEnding)
    If Len(sourceText) > TIKO_MAX_THEME_FILE_BYTES Then
        sourceText = ""
        errorText = "Decoded theme text exceeds the 256 KiB limit"
        Return 0
    End If

    Return -1

End Function


Function tiko_ThemePath(ByRef filename As Const String) As String

    Return tiko_ThemeFilePath(filename)

End Function


Private Function tiko_ThemeDisplayName( _
    ByRef filename As Const String _
) As String

    Dim As Integer fileNumber
    Dim As Integer fileLength
    Dim As Integer colonPosition
    Dim As Integer commentPosition
    Dim As String lineText
    Dim As String keyText
    Dim As String valueText
    Dim As String themePath = tiko_ThemeFilePath(filename)

    If themePath = "" Then Return filename
    fileNumber = FreeFile
    If Open(themePath For Input As #fileNumber) <> 0 Then Return filename
    fileLength = LOF(fileNumber)
    If fileLength <= 0 OrElse fileLength > TIKO_MAX_THEME_FILE_BYTES Then
        Close #fileNumber
        Return filename
    End If

    While Not EOF(fileNumber)
        Line Input #fileNumber, lineText
        If Len(lineText) > 1024 Then Continue While
        commentPosition = InStr(lineText, "#")
        If commentPosition > 0 Then _
            lineText = Left(lineText, commentPosition - 1)
        colonPosition = InStr(lineText, ":")
        If colonPosition <= 1 Then Continue While
        keyText = Trim(Left(lineText, colonPosition - 1))
        If keyText <> "general.description" Then Continue While
        valueText = Trim(Mid(lineText, colonPosition + 1))
        If valueText <> "" AndAlso Len(valueText) <= 128 Then
            Close #fileNumber
            Return valueText
        End If
    Wend
    Close #fileNumber

    If LCase(Right(filename, 6)) = ".theme" Then _
        Return Left(filename, Len(filename) - 6)
    Return filename

End Function


Sub tiko_ThemeCatalogRefresh()

    Dim As String directoryPath = tiko_ThemeDirectory
    Dim As String filename

    tiko_ThemeCatalogCount = 0
    For themeIndex As Integer = 0 To TIKO_MAX_THEME_FILES - 1
        tiko_ThemeCatalogFiles(themeIndex) = ""
        tiko_ThemeCatalogNames(themeIndex) = ""
    Next themeIndex
    If directoryPath = "" Then Exit Sub

    filename = Dir(directoryPath & "*.theme")
    While filename <> "" AndAlso _
          tiko_ThemeCatalogCount < TIKO_MAX_THEME_FILES
        If tiko_ThemeFilenameIsSafe(filename) <> 0 Then
            tiko_ThemeCatalogFiles(tiko_ThemeCatalogCount) = filename
            tiko_ThemeCatalogNames(tiko_ThemeCatalogCount) = _
                tiko_ThemeDisplayName(filename)
            tiko_ThemeCatalogCount += 1
        End If
        filename = Dir()
    Wend

    For themeIndex As Integer = 1 To tiko_ThemeCatalogCount - 1
        Dim As String sortFilename = tiko_ThemeCatalogFiles(themeIndex)
        Dim As String sortName = tiko_ThemeCatalogNames(themeIndex)
        Dim As Integer insertIndex = themeIndex
        While insertIndex > 0 AndAlso _
              LCase(tiko_ThemeCatalogFiles(insertIndex - 1)) > _
              LCase(sortFilename)
            tiko_ThemeCatalogFiles(insertIndex) = _
                tiko_ThemeCatalogFiles(insertIndex - 1)
            tiko_ThemeCatalogNames(insertIndex) = _
                tiko_ThemeCatalogNames(insertIndex - 1)
            insertIndex -= 1
        Wend
        tiko_ThemeCatalogFiles(insertIndex) = sortFilename
        tiko_ThemeCatalogNames(insertIndex) = sortName
    Next themeIndex

End Sub


Function tiko_ThemeCount() As Integer

    Return tiko_ThemeCatalogCount

End Function


Function tiko_ThemeName(ByVal themeIndex As Integer) As String

    If themeIndex < 0 OrElse themeIndex >= tiko_ThemeCatalogCount Then _
        Return ""
    Return tiko_ThemeCatalogNames(themeIndex)

End Function


Function tiko_ThemeCatalogFilename(ByVal themeIndex As Integer) As String

    If themeIndex < 0 OrElse themeIndex >= tiko_ThemeCatalogCount Then _
        Return ""
    Return tiko_ThemeCatalogFiles(themeIndex)

End Function


Function tiko_ThemeSelectedIndex(ByRef filename As Const String) As Integer

    For themeIndex As Integer = 0 To tiko_ThemeCatalogCount - 1
        If LCase(tiko_ThemeCatalogFiles(themeIndex)) = LCase(filename) Then _
            Return themeIndex
    Next themeIndex
    Return -1

End Function


Private Sub tiko_ThemeSetDefaults(ByRef themeColors As TikoThemePalette)

    themeColors.windowColor = RGB(30, 34, 42)
    themeColors.menuColor = RGB(31, 35, 43)
    themeColors.panelColor = RGB(32, 36, 44)
    themeColors.toolbarColor = RGB(36, 41, 49)
    themeColors.editorColor = RGB(33, 37, 45)
    themeColors.tabColor = RGB(29, 33, 40)
    themeColors.statusBarColor = RGB(29, 33, 40)
    themeColors.statusTextColor = RGB(139, 149, 165)
    themeColors.compileIconSuccessColor = RGB(0, 128, 0)
    themeColors.compileIconFailColor = RGB(255, 0, 0)
    themeColors.outputColor = RGB(33, 37, 45)
    themeColors.popupColor = RGB(53, 59, 69)
    themeColors.menuTextColor = RGB(157, 165, 180)
    themeColors.menuHotTextColor = RGB(157, 165, 180)
    themeColors.menuHotBackgroundColor = RGB(56, 59, 65)
    themeColors.panelTextColor = RGB(215, 218, 224)
    themeColors.panelTextBackgroundColor = RGB(33, 37, 43)
    themeColors.panelHotTextColor = RGB(215, 218, 224)
    themeColors.panelHotBackgroundColor = RGB(44, 49, 58)
    themeColors.panelButtonTextColor = RGB(215, 218, 224)
    themeColors.panelButtonHotTextColor = RGB(215, 218, 224)
    themeColors.panelButtonHotBackgroundColor = RGB(53, 59, 69)
    themeColors.findPanelBackgroundColor = RGB(33, 37, 43)
    themeColors.findTextForegroundColor = RGB(215, 218, 224)
    themeColors.findLeftEdgeColor = RGB(58, 63, 75)
    themeColors.findNotFoundColor = RGB(244, 135, 113)
    themeColors.findTextboxForegroundColor = RGB(215, 218, 224)
    themeColors.findTextboxBackgroundColor = RGB(27, 29, 35)
    themeColors.findCueBannerForegroundColor = RGB(115, 116, 119)
    themeColors.findHotTextForegroundColor = RGB(215, 218, 224)
    themeColors.findIconHotBackgroundColor = RGB(56, 59, 65)
    themeColors.findIconSelectedBackgroundColor = RGB(49, 73, 123)
    themeColors.tabTextColor = RGB(124, 127, 133)
    themeColors.tabTextBackgroundColor = RGB(33, 37, 43)
    themeColors.tabHotTextColor = RGB(215, 218, 224)
    themeColors.tabHotBackgroundColor = RGB(40, 44, 52)
    themeColors.tabCloseHotBackgroundColor = RGB(56, 59, 65)
    themeColors.popupTextColor = RGB(255, 255, 255)
    themeColors.popupHotTextColor = RGB(255, 255, 255)
    themeColors.popupHotBackgroundColor = RGB(44, 49, 58)
    themeColors.popupDisabledTextColor = RGB(157, 165, 180)
    themeColors.outputTextForegroundColor = RGB(124, 127, 133)
    themeColors.outputTextBackgroundColor = RGB(40, 44, 52)
    themeColors.outputHotTextColor = RGB(215, 218, 224)
    themeColors.outputHotBackgroundColor = RGB(40, 44, 52)
    themeColors.outputDividerColor = RGB(124, 127, 133)
    themeColors.outputCloseHotBackgroundColor = RGB(56, 59, 65)
    themeColors.lineColor = RGB(54, 59, 68)
    themeColors.caretColor = RGB(204, 204, 204)
    themeColors.hoverColor = RGB(49, 56, 68)
    themeColors.activeColor = RGB(41, 47, 57)
    themeColors.textColor = RGB(197, 204, 216)
    themeColors.mutedColor = RGB(139, 149, 165)
    themeColors.accentColor = RGB(95, 173, 210)
    themeColors.selectionTextColor = RGB(255, 255, 255)
    themeColors.selectionColor = RGB(57, 95, 145)
    themeColors.syntaxCommentColor = RGB(112, 150, 118)
    themeColors.syntaxKeywordColor = RGB(125, 175, 235)
    themeColors.syntaxKeyword2Color = RGB(187, 111, 78)
    themeColors.syntaxKeyword3Color = RGB(179, 48, 142)
    themeColors.syntaxOperatorColor = RGB(204, 204, 204)
    themeColors.syntaxStringColor = RGB(215, 175, 125)
    themeColors.syntaxNumberColor = RGB(150, 190, 235)
    themeColors.syntaxPreprocessorColor = RGB(165, 134, 181)
    themeColors.braceGoodColor = RGB(255, 255, 0)
    themeColors.braceBadColor = RGB(196, 0, 0)
    themeColors.occurrenceColor = RGB(53, 70, 107)
    themeColors.bookmarkColor = RGB(255, 255, 255)
    themeColors.bookmarkBackgroundColor = RGB(255, 255, 255)
    themeColors.breakpointColor = RGB(196, 68, 80)
    themeColors.breakpointBackgroundColor = RGB(196, 68, 80)
    themeColors.debugLineColor = RGB(151, 217, 247)
    themeColors.debugLineBackgroundColor = RGB(151, 217, 247)
    themeColors.lineNumberColor = RGB(135, 148, 164)
    themeColors.lineNumberBackgroundColor = RGB(37, 42, 50)
    themeColors.lineNumberBold = 0
    themeColors.lineNumberItalic = 0
    themeColors.lineNumberUnderline = 0
    themeColors.currentLineBackgroundColor = RGB(44, 49, 60)
    themeColors.indentGuideColor = RGB(33, 37, 43)
    themeColors.foldMarginBackgroundColor = _
        themeColors.lineNumberBackgroundColor
    themeColors.foldSymbolForegroundColor = themeColors.lineNumberColor
    themeColors.foldSymbolBackgroundColor = _
        themeColors.lineNumberBackgroundColor
    themeColors.editorScrollbarForegroundColor = themeColors.lineColor
    themeColors.editorScrollbarBackgroundColor = themeColors.editorColor
    themeColors.panelScrollbarForegroundColor = themeColors.lineColor
    themeColors.panelScrollbarBackgroundColor = themeColors.panelColor
    themeColors.outputScrollbarForegroundColor = themeColors.lineColor
    themeColors.outputScrollbarBackgroundColor = themeColors.outputColor
    themeColors.outputScrollbarDividerColor = themeColors.lineColor

    For styleIndex As Integer = 0 To TIKO_THEME_STYLE_COUNT - 1
        themeColors.textStyles(styleIndex).foreground = themeColors.textColor
        themeColors.textStyles(styleIndex).background = themeColors.editorColor
        themeColors.textStyles(styleIndex).bold = 0
        themeColors.textStyles(styleIndex).italic = 0
        themeColors.textStyles(styleIndex).underline = 0
    Next styleIndex
    themeColors.textStyles(TIKO_THEME_STYLE_NUMBERS).foreground = _
        themeColors.syntaxNumberColor
    themeColors.textStyles(TIKO_THEME_STYLE_COMMENTS).foreground = _
        themeColors.syntaxCommentColor
    themeColors.textStyles(TIKO_THEME_STYLE_KEYWORD).foreground = _
        themeColors.syntaxKeywordColor
    themeColors.textStyles(TIKO_THEME_STYLE_KEYWORD2).foreground = _
        themeColors.syntaxKeyword2Color
    themeColors.textStyles(TIKO_THEME_STYLE_KEYWORD3).foreground = _
        themeColors.syntaxKeyword3Color
    themeColors.textStyles(TIKO_THEME_STYLE_OPERATORS).foreground = _
        themeColors.syntaxOperatorColor
    themeColors.textStyles(TIKO_THEME_STYLE_PREPROCESSOR).foreground = _
        themeColors.syntaxPreprocessorColor
    themeColors.textStyles(TIKO_THEME_STYLE_STRINGS).foreground = _
        themeColors.syntaxStringColor

End Sub


Private Function tiko_ThemeParseByte( _
    ByRef valueText As Const String, ByRef value As Integer _
) As Integer

    Dim As Integer characterCode

    If Len(valueText) < 1 OrElse Len(valueText) > 3 Then Return 0
    value = 0
    For characterIndex As Integer = 1 To Len(valueText)
        characterCode = Asc(Mid(valueText, characterIndex, 1))
        If characterCode < 48 OrElse characterCode > 57 Then Return 0
        value = value * 10 + characterCode - 48
    Next characterIndex
    If value > 255 Then Return 0
    Return -1

End Function


Private Function tiko_ThemeParseColor( _
    ByRef rgbText As Const String, ByRef colorValue As ULong _
) As Integer

    Dim As Integer firstComma = InStr(rgbText, ",")
    Dim As Integer secondComma
    Dim As Integer redValue
    Dim As Integer greenValue
    Dim As Integer blueValue
    Dim As String redText
    Dim As String greenText
    Dim As String blueText

    If firstComma <= 1 Then Return 0
    secondComma = InStr(firstComma + 1, rgbText, ",")
    If secondComma <= firstComma + 1 OrElse _
       InStr(secondComma + 1, rgbText, ",") <> 0 Then Return 0
    redText = Trim(Left(rgbText, firstComma - 1))
    greenText = Trim(Mid(rgbText, firstComma + 1, _
        secondComma - firstComma - 1))
    blueText = Trim(Mid(rgbText, secondComma + 1))
    If tiko_ThemeParseByte(redText, redValue) = 0 OrElse _
       tiko_ThemeParseByte(greenText, greenValue) = 0 OrElse _
       tiko_ThemeParseByte(blueText, blueValue) = 0 Then Return 0

    colorValue = RGB(redValue, greenValue, blueValue)
    Return -1

End Function


Private Function tiko_ThemeStyleIndex( _
    ByRef keyText As Const String, ByRef styleProperty As String _
) As Integer

    Dim As Integer styleSeparator
    Dim As String styleName

    styleProperty = ""
    If LCase(Left(keyText, 7)) <> "editor." Then Return -1
    styleSeparator = InStr(8, keyText, ".")
    If styleSeparator <= 8 OrElse styleSeparator >= Len(keyText) Then _
        Return -1
    styleName = LCase(Mid(keyText, 8, styleSeparator - 8))
    styleProperty = LCase(Mid(keyText, styleSeparator + 1))

    Select Case styleName
    Case "text": Return TIKO_THEME_STYLE_TEXT
    Case "numbers": Return TIKO_THEME_STYLE_NUMBERS
    Case "comments": Return TIKO_THEME_STYLE_COMMENTS
    Case "keyword": Return TIKO_THEME_STYLE_KEYWORD
    Case "keyword2": Return TIKO_THEME_STYLE_KEYWORD2
    Case "keyword3": Return TIKO_THEME_STYLE_KEYWORD3
    Case "operators": Return TIKO_THEME_STYLE_OPERATORS
    Case "preprocessor": Return TIKO_THEME_STYLE_PREPROCESSOR
    Case "strings": Return TIKO_THEME_STYLE_STRINGS
    End Select

    styleProperty = ""
    Return -1

End Function


Private Function tiko_ThemeSetStyleAttribute( _
    ByRef themeColors As TikoThemePalette, _
    ByRef keyText As Const String, _
    ByRef valueText As Const String _
) As Integer

    Dim As Integer styleIndex
    Dim As Integer styleEnabled
    Dim As String normalizedValue
    Dim As String styleProperty

    Select Case LCase(keyText)
    Case "editor.linenumbers.bold"
        styleProperty = "bold"
    Case "editor.linenumbers.italic"
        styleProperty = "italic"
    Case "editor.linenumbers.underline"
        styleProperty = "underline"
    Case Else
        styleProperty = ""
    End Select
    If styleProperty <> "" Then
        normalizedValue = LCase(Trim(valueText))
        Select Case normalizedValue
        Case "true", "1": styleEnabled = -1
        Case "false", "0": styleEnabled = 0
        Case Else: Return 0
        End Select
        Select Case styleProperty
        Case "bold": themeColors.lineNumberBold = styleEnabled
        Case "italic": themeColors.lineNumberItalic = styleEnabled
        Case "underline": themeColors.lineNumberUnderline = styleEnabled
        End Select
        Return 1
    End If

    styleIndex = tiko_ThemeStyleIndex(keyText, styleProperty)
    If styleIndex < 0 Then Return 1
    If styleProperty <> "bold" AndAlso styleProperty <> "italic" AndAlso _
       styleProperty <> "underline" Then Return 1

    normalizedValue = LCase(Trim(valueText))
    Select Case normalizedValue
    Case "true", "1": styleEnabled = -1
    Case "false", "0": styleEnabled = 0
    Case Else: Return 0
    End Select

    Select Case styleProperty
    Case "bold": themeColors.textStyles(styleIndex).bold = styleEnabled
    Case "italic": themeColors.textStyles(styleIndex).italic = styleEnabled
    Case "underline": themeColors.textStyles(styleIndex).underline = styleEnabled
    End Select
    Return -1

End Function


Private Function tiko_ThemeSetColor( _
    ByRef themeColors As TikoThemePalette, ByRef keyText As Const String, _
    ByRef valueText As Const String _
) As Integer

    Dim As ULong colorValue
    Dim As Integer knownKey = -1
    Dim As Integer styleIndex
    Dim As String styleProperty

    Select Case keyText
    Case "main.panel.background", "menubar.panel.background", _
         "panel.panel.background", "panel.button.background", _
         "editor.window.background", "toptabs.panel.background", _
         "statusbar.panel.background", "statusbar.text.foreground", _
         "compile.iconsuccess.foreground", _
         "compile.iconfail.foreground", _
         "output.panel.background", "topmenu.panel.background", _
         "findreplace.panel.background", _
         "findreplace.text.foreground", _
         "findreplace.text.background", _
         "findreplace.leftedge.foreground", _
         "findreplace.textnotfound.foreground", _
         "findreplace.textbox.foreground", _
         "findreplace.textbox.background", _
         "findreplace.cuebanner.foreground", _
         "findreplace.texthot.foreground", _
         "findreplace.iconhot.background", _
         "findreplace.iconselected.background", _
         "output.text.foreground", "output.text.background", _
         "output.texthot.foreground", "output.texthot.background", _
         "output.divider.foreground", "output.closehot.background", _
         "menubar.text.foreground", "menubar.texthot.foreground", _
         "menubar.texthot.background", _
         "panel.text.foreground", "panel.text.background", _
         "panel.texthot.foreground", "panel.texthot.background", _
         "panel.button.foreground", "panel.buttonhot.foreground", _
         "panel.buttonhot.background", _
         "toptabs.text.foreground", "toptabs.text.background", _
         "toptabs.texthot.foreground", "toptabs.texthot.background", _
         "toptabs.closehot.background", _
         "topmenu.text.foreground", "topmenu.text.background", _
         "topmenu.texthot.foreground", "topmenu.textdisabled.foreground", _
         "editor.divider.foreground", "editor.caret.foreground", _
         "editor.operators.foreground", "topmenu.texthot.background", _
         "editor.text.foreground", _
         "editor.text.background", _
         "editor.numbers.background", "editor.comments.background", _
         "editor.keyword.background", "editor.keyword2.background", _
         "editor.keyword3.background", "editor.operators.background", _
         "editor.preprocessor.background", "editor.strings.background", _
         "editor.keyword.foreground", _
         "editor.keyword2.foreground", "editor.keyword3.foreground", _
         "editor.selection.foreground", "editor.selection.background", _
         "editor.comments.foreground", "editor.strings.foreground", _
         "editor.numbers.foreground", "editor.preprocessor.foreground", _
         "editor.bracegood.foreground", "editor.bracebad.foreground", _
         "editor.occurrence.foreground", _
         "editor.bookmark.foreground", "editor.breakpoint.foreground", _
         "editor.bookmark.background", "editor.breakpoint.background", _
         "editor.debugline.foreground", "editor.debugline.background", _
         "editor.linenumbers.foreground", _
         "editor.linenumbers.background", _
         "editor.currentline.background", _
         "editor.indentguides.foreground", _
         "editor.foldmargin.foreground", _
         "editor.foldsymbol.foreground", _
         "editor.foldsymbol.background", _
         "editor.scrollbar.foreground", _
         "editor.scrollbar.background", _
         "panel.scrollbar.foreground", _
         "panel.scrollbar.background", _
         "output.scrollbar.foreground", _
         "output.scrollbar.background", _
         "output.scrollbardivider.foreground"
        If tiko_ThemeParseColor(valueText, colorValue) = 0 Then Return 0
    Case Else
        knownKey = 0
    End Select
    If knownKey = 0 Then Return -1

    Select Case keyText
    Case "main.panel.background": themeColors.windowColor = colorValue
    Case "menubar.panel.background": themeColors.menuColor = colorValue
    Case "panel.panel.background": themeColors.panelColor = colorValue
    Case "panel.button.background": themeColors.toolbarColor = colorValue
    Case "editor.window.background": themeColors.editorColor = colorValue
    Case "toptabs.panel.background": themeColors.tabColor = colorValue
    Case "statusbar.panel.background": themeColors.statusBarColor = colorValue
    Case "statusbar.text.foreground": themeColors.statusTextColor = colorValue
    Case "compile.iconsuccess.foreground": _
        themeColors.compileIconSuccessColor = colorValue
    Case "compile.iconfail.foreground": _
        themeColors.compileIconFailColor = colorValue
    Case "output.panel.background": themeColors.outputColor = colorValue
    Case "findreplace.panel.background": _
        themeColors.findPanelBackgroundColor = colorValue
    Case "findreplace.text.foreground": _
        themeColors.findTextForegroundColor = colorValue
    Case "findreplace.text.background": _
        themeColors.findPanelBackgroundColor = colorValue
    Case "findreplace.leftedge.foreground": _
        themeColors.findLeftEdgeColor = colorValue
    Case "findreplace.textnotfound.foreground": _
        themeColors.findNotFoundColor = colorValue
    Case "findreplace.textbox.foreground": _
        themeColors.findTextboxForegroundColor = colorValue
    Case "findreplace.textbox.background": _
        themeColors.findTextboxBackgroundColor = colorValue
    Case "findreplace.cuebanner.foreground": _
        themeColors.findCueBannerForegroundColor = colorValue
    Case "findreplace.texthot.foreground": _
        themeColors.findHotTextForegroundColor = colorValue
    Case "findreplace.iconhot.background": _
        themeColors.findIconHotBackgroundColor = colorValue
    Case "findreplace.iconselected.background": _
        themeColors.findIconSelectedBackgroundColor = colorValue
    Case "output.text.foreground": _
        themeColors.outputTextForegroundColor = colorValue
    Case "output.text.background": _
        themeColors.outputTextBackgroundColor = colorValue
    Case "output.texthot.foreground": _
        themeColors.outputHotTextColor = colorValue
    Case "output.texthot.background": _
        themeColors.outputHotBackgroundColor = colorValue
    Case "output.divider.foreground": _
        themeColors.outputDividerColor = colorValue
    Case "output.closehot.background": _
        themeColors.outputCloseHotBackgroundColor = colorValue
    Case "topmenu.panel.background": themeColors.popupColor = colorValue
    Case "menubar.text.foreground": themeColors.menuTextColor = colorValue
    Case "menubar.texthot.foreground": _
        themeColors.menuHotTextColor = colorValue
    Case "menubar.texthot.background": _
        themeColors.menuHotBackgroundColor = colorValue
    Case "editor.divider.foreground": themeColors.lineColor = colorValue
    Case "editor.caret.foreground": themeColors.caretColor = colorValue
    Case "topmenu.texthot.background": _
        themeColors.popupHotBackgroundColor = colorValue
    Case "panel.buttonhot.background": _
        themeColors.panelButtonHotBackgroundColor = colorValue
    Case "editor.text.foreground": themeColors.textColor = colorValue
    Case "panel.text.foreground": themeColors.panelTextColor = colorValue
    Case "panel.text.background": _
        themeColors.panelTextBackgroundColor = colorValue
    Case "panel.texthot.foreground": _
        themeColors.panelHotTextColor = colorValue
    Case "panel.texthot.background": _
        themeColors.panelHotBackgroundColor = colorValue
    Case "panel.button.foreground": _
        themeColors.panelButtonTextColor = colorValue
    Case "panel.buttonhot.foreground": _
        themeColors.panelButtonHotTextColor = colorValue
    Case "toptabs.text.foreground": themeColors.tabTextColor = colorValue
    Case "toptabs.text.background": _
        themeColors.tabTextBackgroundColor = colorValue
    Case "toptabs.texthot.foreground": _
        themeColors.tabHotTextColor = colorValue
    Case "toptabs.texthot.background": _
        themeColors.tabHotBackgroundColor = colorValue
    Case "toptabs.closehot.background": _
        themeColors.tabCloseHotBackgroundColor = colorValue
    Case "topmenu.text.foreground": themeColors.popupTextColor = colorValue
    Case "topmenu.text.background": themeColors.popupColor = colorValue
    Case "topmenu.texthot.foreground": _
        themeColors.popupHotTextColor = colorValue
    Case "topmenu.textdisabled.foreground": _
        themeColors.popupDisabledTextColor = colorValue
    Case "editor.keyword.foreground"
        themeColors.accentColor = colorValue
        themeColors.syntaxKeywordColor = colorValue
    Case "editor.keyword2.foreground": themeColors.syntaxKeyword2Color = colorValue
    Case "editor.keyword3.foreground": themeColors.syntaxKeyword3Color = colorValue
    Case "editor.operators.foreground": _
        themeColors.syntaxOperatorColor = colorValue
    Case "editor.selection.foreground"
        themeColors.selectionTextColor = colorValue
    Case "editor.selection.background": themeColors.selectionColor = colorValue
    Case "editor.comments.foreground": themeColors.syntaxCommentColor = colorValue
    Case "editor.strings.foreground": themeColors.syntaxStringColor = colorValue
    Case "editor.numbers.foreground": themeColors.syntaxNumberColor = colorValue
    Case "editor.preprocessor.foreground"
        themeColors.syntaxPreprocessorColor = colorValue
    Case "editor.bracegood.foreground": themeColors.braceGoodColor = colorValue
    Case "editor.bracebad.foreground": themeColors.braceBadColor = colorValue
    Case "editor.occurrence.foreground": themeColors.occurrenceColor = colorValue
    Case "editor.bookmark.foreground": themeColors.bookmarkColor = colorValue
    Case "editor.bookmark.background": _
        themeColors.bookmarkBackgroundColor = colorValue
    Case "editor.breakpoint.foreground": _
        themeColors.breakpointColor = colorValue
    Case "editor.breakpoint.background": _
        themeColors.breakpointBackgroundColor = colorValue
    Case "editor.debugline.foreground": themeColors.debugLineColor = colorValue
    Case "editor.debugline.background": _
        themeColors.debugLineBackgroundColor = colorValue
    Case "editor.linenumbers.foreground": themeColors.lineNumberColor = colorValue
    Case "editor.linenumbers.background"
        themeColors.lineNumberBackgroundColor = colorValue
    Case "editor.currentline.background"
        themeColors.currentLineBackgroundColor = colorValue
    Case "editor.indentguides.foreground"
        themeColors.indentGuideColor = colorValue
    Case "editor.foldmargin.foreground"
        themeColors.foldMarginBackgroundColor = colorValue
    Case "editor.foldsymbol.foreground"
        themeColors.foldSymbolForegroundColor = colorValue
    Case "editor.foldsymbol.background"
        themeColors.foldSymbolBackgroundColor = colorValue
    Case "editor.scrollbar.foreground"
        themeColors.editorScrollbarForegroundColor = colorValue
    Case "editor.scrollbar.background"
        themeColors.editorScrollbarBackgroundColor = colorValue
    Case "panel.scrollbar.foreground"
        themeColors.panelScrollbarForegroundColor = colorValue
    Case "panel.scrollbar.background"
        themeColors.panelScrollbarBackgroundColor = colorValue
    Case "output.scrollbar.foreground"
        themeColors.outputScrollbarForegroundColor = colorValue
    Case "output.scrollbar.background"
        themeColors.outputScrollbarBackgroundColor = colorValue
    Case "output.scrollbardivider.foreground"
        themeColors.outputScrollbarDividerColor = colorValue
    End Select

    styleIndex = tiko_ThemeStyleIndex(keyText, styleProperty)
    If styleIndex >= 0 Then
        Select Case styleProperty
        Case "foreground"
            themeColors.textStyles(styleIndex).foreground = colorValue
        Case "background"
            themeColors.textStyles(styleIndex).background = colorValue
        End Select
    End If
    Return -1

End Function


Private Function tiko_ThemeReliefColor( _
    ByVal sourceColor As ULong, ByVal lighten As Integer _
) As ULong

    ' omaGUI RGB packs red in bits 16-23, green in 8-15, and blue in 0-7.
    Dim As Integer redValue = (sourceColor Shr 16) And &hFF
    Dim As Integer greenValue = (sourceColor Shr 8) And &hFF
    Dim As Integer blueValue = sourceColor And &hFF

    /'
        omaGUI buttons use bg_light and bg_dark as raised-edge colors. Derive
        both from the selected face so dark palettes keep a visible highlight
        above the face and a shadow below it instead of reversing the bevel.
    '/
    If lighten <> 0 Then
        redValue += ((255 - redValue) * _
            TIKO_THEME_BEVEL_LIGHTEN_PERCENT) \ 100
        greenValue += ((255 - greenValue) * _
            TIKO_THEME_BEVEL_LIGHTEN_PERCENT) \ 100
        blueValue += ((255 - blueValue) * _
            TIKO_THEME_BEVEL_LIGHTEN_PERCENT) \ 100
    Else
        redValue = (redValue * TIKO_THEME_BEVEL_DARKEN_PERCENT) \ 100
        greenValue = (greenValue * TIKO_THEME_BEVEL_DARKEN_PERCENT) \ 100
        blueValue = (blueValue * TIKO_THEME_BEVEL_DARKEN_PERCENT) \ 100
    End If

    Return RGB(redValue, greenValue, blueValue)

End Function


Private Function tiko_ThemeParsePaletteText( _
    ByRef sourceText As Const String, ByRef themeColors As TikoThemePalette _
) As Integer

    Dim As Integer macroCount
    Dim As Integer colonPosition
    Dim As Integer commentPosition
    Dim As Integer lineEnd
    Dim As Integer lineStart = 1
    Dim As Integer styleAttributeResult
    Dim As String lineText
    Dim As String keyText
    Dim As String valueText
    Dim As String expandedValue
    Dim As TikoThemeMacro macros(0 To TIKO_MAX_THEME_MACROS - 1)

    If Len(sourceText) <= 0 OrElse _
       Len(sourceText) > TIKO_MAX_THEME_FILE_BYTES Then Return 0

    tiko_ThemeSetDefaults(themeColors)
    macroCount = 0
    While lineStart <= Len(sourceText) + 1
        lineEnd = InStr(lineStart, sourceText, Chr(10))
        If lineEnd = 0 Then
            lineText = Mid(sourceText, lineStart)
            lineStart = Len(sourceText) + 2
        Else
            lineText = Mid(sourceText, lineStart, lineEnd - lineStart)
            lineStart = lineEnd + 1
        End If
        If Right(lineText, 1) = Chr(13) Then _
            lineText = Left(lineText, Len(lineText) - 1)
        If Len(lineText) > 1024 Then Return 0
        commentPosition = InStr(lineText, "#")
        If commentPosition > 0 Then _
            lineText = Left(lineText, commentPosition - 1)
        lineText = Trim(lineText)
        If lineText = "" Then Continue While
        colonPosition = InStr(lineText, ":")
        If colonPosition <= 1 Then Continue While
        keyText = Trim(Left(lineText, colonPosition - 1))
        valueText = Trim(Mid(lineText, colonPosition + 1))
        If Len(keyText) > 128 OrElse Len(valueText) > 256 Then Return 0

        If Left(keyText, 1) = "%" Then
            If macroCount >= TIKO_MAX_THEME_MACROS OrElse _
               keyText = "%" OrElse valueText = "" Then Return 0
            Dim As Integer macroIndex = -1
            For scanIndex As Integer = 0 To macroCount - 1
                If macros(scanIndex).name = keyText Then
                    macroIndex = scanIndex
                    Exit For
                End If
            Next scanIndex
            If macroIndex < 0 Then
                macroIndex = macroCount
                macroCount += 1
            End If
            macros(macroIndex).name = keyText
            macros(macroIndex).value = valueText
            Continue While
        End If

        If Left(valueText, 1) = "%" Then
            expandedValue = ""
            For macroIndex As Integer = 0 To macroCount - 1
                If macros(macroIndex).name = valueText Then
                    expandedValue = macros(macroIndex).value
                    Exit For
                End If
            Next macroIndex
            If expandedValue = "" Then
                If Left(keyText, 7) = "general" OrElse _
                   Right(keyText, 11) = ".foreground" OrElse _
                   Right(keyText, 11) = ".background" Then Return 0
            Else
                valueText = expandedValue
            End If
        End If

        If keyText = "general.description" Then
            Continue While
        Else
            styleAttributeResult = tiko_ThemeSetStyleAttribute( _
                themeColors, keyText, valueText _
            )
            If styleAttributeResult = 0 Then Return 0
            If styleAttributeResult < 0 Then Continue While
            If tiko_ThemeSetColor(themeColors, keyText, valueText) = 0 Then _
                Return 0
        End If
    Wend

    Return -1

End Function


Private Function tiko_ThemeReadPalette( _
    ByRef filename As Const String, ByRef themeColors As TikoThemePalette _
) As Integer

    Dim As String errorText
    Dim As String sourceText

    If tiko_ThemeReadSource(filename, sourceText, errorText) = 0 Then _
        Return 0
    Return tiko_ThemeParsePaletteText(sourceText, themeColors)

End Function


Function tiko_ThemeParseSource( _
    ByRef sourceText As Const String, ByRef themeColors As TikoThemePalette _
) As Integer

    Return tiko_ThemeParsePaletteText(sourceText, themeColors)

End Function


Private Sub tiko_ThemePublishPalette(ByRef themeColors As TikoThemePalette)
    Dim As Integer lineNumberStyleFlags = 0

    tiko_ColorWindow = themeColors.windowColor
    tiko_ColorMenu = themeColors.menuColor
    tiko_ColorPanel = themeColors.panelColor
    tiko_ColorToolbar = themeColors.toolbarColor
    tiko_ColorEditor = themeColors.editorColor
    tiko_ColorTab = themeColors.tabColor
    tiko_ColorStatusBar = themeColors.statusBarColor
    tiko_ColorStatusText = themeColors.statusTextColor
    tiko_ColorCompileSuccess = themeColors.compileIconSuccessColor
    tiko_ColorCompileFailure = themeColors.compileIconFailColor
    tiko_ColorOutput = themeColors.outputColor
    tiko_ColorFindPanel = themeColors.findPanelBackgroundColor
    tiko_ColorFindText = themeColors.findTextForegroundColor
    tiko_ColorFindLeftEdge = themeColors.findLeftEdgeColor
    tiko_ColorFindNotFound = themeColors.findNotFoundColor
    tiko_ColorFindCueBanner = themeColors.findCueBannerForegroundColor
    tiko_ColorFindTextboxBackground = themeColors.findTextboxBackgroundColor
    tiko_ColorFindHotText = themeColors.findHotTextForegroundColor
    tiko_ColorFindIconHotBackground = _
        themeColors.findIconHotBackgroundColor
    tiko_ColorFindIconSelectedBackground = _
        themeColors.findIconSelectedBackgroundColor
    tiko_ColorOutputText = themeColors.outputTextForegroundColor
    tiko_ColorOutputTextBackground = themeColors.outputTextBackgroundColor
    tiko_ColorOutputHotText = themeColors.outputHotTextColor
    tiko_ColorOutputHotBackground = themeColors.outputHotBackgroundColor
    tiko_ColorOutputDivider = themeColors.outputDividerColor
    tiko_ColorOutputCloseHot = themeColors.outputCloseHotBackgroundColor
    tiko_ColorMenuText = themeColors.menuTextColor
    tiko_ColorMenuHotText = themeColors.menuHotTextColor
    tiko_ColorMenuHot = themeColors.menuHotBackgroundColor
    tiko_ColorPanelText = themeColors.panelTextColor
    tiko_ColorPanelTextBackground = themeColors.panelTextBackgroundColor
    tiko_ColorPanelHotText = themeColors.panelHotTextColor
    tiko_ColorPanelHot = themeColors.panelHotBackgroundColor
    tiko_ColorPanelButtonText = themeColors.panelButtonTextColor
    tiko_ColorPanelButtonHotText = themeColors.panelButtonHotTextColor
    tiko_ColorPanelButtonHot = themeColors.panelButtonHotBackgroundColor
    tiko_ColorTabText = themeColors.tabTextColor
    tiko_ColorTabTextBackground = themeColors.tabTextBackgroundColor
    tiko_ColorTabHotText = themeColors.tabHotTextColor
    tiko_ColorTabHot = themeColors.tabHotBackgroundColor
    tiko_ColorTabCloseHot = themeColors.tabCloseHotBackgroundColor
    tiko_ColorLine = themeColors.lineColor
    tiko_ColorCaret = themeColors.caretColor
    tiko_ColorHover = themeColors.hoverColor
    tiko_ColorActive = themeColors.activeColor
    tiko_ColorText = themeColors.textColor
    tiko_ColorMuted = themeColors.mutedColor
    tiko_ColorAccent = themeColors.accentColor
    tiko_ColorSyntaxComment = themeColors.syntaxCommentColor
    tiko_ColorSyntaxKeyword = themeColors.syntaxKeywordColor
    tiko_ColorSyntaxKeyword2 = themeColors.syntaxKeyword2Color
    tiko_ColorSyntaxKeyword3 = themeColors.syntaxKeyword3Color
    tiko_ColorSyntaxOperator = themeColors.syntaxOperatorColor
    tiko_ColorSyntaxString = themeColors.syntaxStringColor
    tiko_ColorSyntaxNumber = themeColors.syntaxNumberColor
    tiko_ColorSyntaxPreprocessor = themeColors.syntaxPreprocessorColor
    tiko_ColorBraceGood = themeColors.braceGoodColor
    tiko_ColorBraceBad = themeColors.braceBadColor
    tiko_ColorOccurrence = themeColors.occurrenceColor
    tiko_ColorBookmark = themeColors.bookmarkColor
    tiko_ColorBreakpoint = themeColors.breakpointColor
    tiko_ColorDebugLine = themeColors.debugLineColor
    tiko_ColorBookmarkBackground = themeColors.bookmarkBackgroundColor
    tiko_ColorBreakpointBackground = _
        themeColors.breakpointBackgroundColor
    tiko_ColorDebugLineBackground = themeColors.debugLineBackgroundColor
    tiko_ColorLineNumber = themeColors.lineNumberColor
    tiko_ColorLineNumberBackground = themeColors.lineNumberBackgroundColor
    tiko_ColorCurrentLine = themeColors.currentLineBackgroundColor
    tiko_ColorIndentGuide = themeColors.indentGuideColor
    For styleIndex As Integer = 0 To TIKO_THEME_STYLE_COUNT - 1
        tiko_ThemeTextStyles(styleIndex) = themeColors.textStyles(styleIndex)
    Next styleIndex

    current_theme.bg_face = themeColors.popupColor
    current_theme.bg_widget = themeColors.editorColor
    current_theme.menu_background = themeColors.popupColor
    current_theme.menu_text = themeColors.popupTextColor
    current_theme.menu_selected_background = _
        themeColors.popupHotBackgroundColor
    current_theme.menu_selected_text = themeColors.popupHotTextColor
    ' Popup dividers and disabled commands use the catalog's foreground,
    ' independently of the relief colors used to bevel other controls.
    current_theme.menu_separator = themeColors.popupDisabledTextColor
    current_theme.menu_disabled_text = themeColors.popupDisabledTextColor

    current_theme.bg_dark = tiko_ThemeReliefColor( _
        themeColors.popupColor, 0 _
    )
    current_theme.bg_light = tiko_ThemeReliefColor( _
        themeColors.popupColor, -1 _
    )

    current_theme.text_main = themeColors.textColor
    current_theme.text_select = themeColors.selectionTextColor
    current_theme.bg_select = themeColors.selectionColor
    current_theme.win_border = themeColors.lineColor

    If themeColors.lineNumberBold <> 0 Then _
        lineNumberStyleFlags = _
            lineNumberStyleFlags Or TEXTBOX_TEXT_STYLE_BOLD
    If themeColors.lineNumberItalic <> 0 Then _
        lineNumberStyleFlags = _
            lineNumberStyleFlags Or TEXTBOX_TEXT_STYLE_ITALIC
    If themeColors.lineNumberUnderline <> 0 Then _
        lineNumberStyleFlags = _
            lineNumberStyleFlags Or TEXTBOX_TEXT_STYLE_UNDERLINE

    If tiko_EditorPrimary <> 0 Then
        ' Editors own their client colours. bg_light is a button bevel shade,
        ' not the source background between syntax-coloured characters.
        textbox_SetSurfaceColors( _
            tiko_EditorPrimary, themeColors.lineColor, _
            themeColors.editorColor, themeColors.textColor _
        )
        textbox_SetCaretColor(tiko_EditorPrimary, themeColors.caretColor)
        textbox_SetFoldColors( _
            tiko_EditorPrimary, themeColors.foldMarginBackgroundColor, _
            themeColors.foldSymbolForegroundColor, _
            themeColors.foldSymbolBackgroundColor _
        )
        textbox_SetScrollbarColors( _
            tiko_EditorPrimary, themeColors.editorScrollbarBackgroundColor, _
            themeColors.editorScrollbarForegroundColor, themeColors.lineColor _
        )
        textbox_SetLineNumberTextStyle( _
            tiko_EditorPrimary, lineNumberStyleFlags _
        )
        textbox_SetLineNumberGutter( _
            tiko_EditorPrimary, _
            IIf(tiko_EditorMarginEnabled <> 0, 48, 0), _
            themeColors.lineNumberColor, _
            themeColors.lineNumberBackgroundColor _
        )
        textbox_SetCurrentLineHighlight( _
            tiko_EditorPrimary, tiko_CurrentLineHighlightEnabled, _
            themeColors.currentLineBackgroundColor _
        )
        textbox_SetIndentGuides( _
            tiko_EditorPrimary, tiko_IndentGuidesEnabled, _
            themeColors.indentGuideColor _
        )
        textbox_SetRightEdge( _
            tiko_EditorPrimary, _
            IIf(tiko_RightEdgeEnabled <> 0, tiko_RightEdgeColumn, 0), _
            themeColors.lineColor _
        )
    End If
    If tiko_EditorSecondary <> 0 Then
        textbox_SetSurfaceColors( _
            tiko_EditorSecondary, themeColors.lineColor, _
            themeColors.editorColor, themeColors.textColor _
        )
        textbox_SetCaretColor(tiko_EditorSecondary, themeColors.caretColor)
        textbox_SetFoldColors( _
            tiko_EditorSecondary, themeColors.foldMarginBackgroundColor, _
            themeColors.foldSymbolForegroundColor, _
            themeColors.foldSymbolBackgroundColor _
        )
        textbox_SetScrollbarColors( _
            tiko_EditorSecondary, themeColors.editorScrollbarBackgroundColor, _
            themeColors.editorScrollbarForegroundColor, themeColors.lineColor _
        )
        textbox_SetLineNumberTextStyle( _
            tiko_EditorSecondary, lineNumberStyleFlags _
        )
        textbox_SetLineNumberGutter( _
            tiko_EditorSecondary, _
            IIf(tiko_EditorMarginEnabled <> 0, 48, 0), _
            themeColors.lineNumberColor, _
            themeColors.lineNumberBackgroundColor _
        )
        textbox_SetCurrentLineHighlight( _
            tiko_EditorSecondary, tiko_CurrentLineHighlightEnabled, _
            themeColors.currentLineBackgroundColor _
        )
        textbox_SetIndentGuides( _
            tiko_EditorSecondary, tiko_IndentGuidesEnabled, _
            themeColors.indentGuideColor _
        )
        textbox_SetRightEdge( _
            tiko_EditorSecondary, _
            IIf(tiko_RightEdgeEnabled <> 0, tiko_RightEdgeColumn, 0), _
            themeColors.lineColor _
        )
    End If
    If tiko_FindBox <> 0 Then
        textbox_SetSurfaceColors( _
            tiko_FindBox, themeColors.findLeftEdgeColor, _
            themeColors.findTextboxBackgroundColor, _
            themeColors.findTextboxForegroundColor _
        )
        Select Case tiko_FindMode
        Case TIKO_FIND_MODE_GOTO
            textbox_SetCueBanner( _
                tiko_FindBox, tiko_TranslateUI("Line"), _
                themeColors.findCueBannerForegroundColor _
            )
        Case TIKO_FIND_MODE_FILES
            textbox_SetCueBanner( _
                tiko_FindBox, tiko_TranslateUI("Find In Files"), _
                themeColors.findCueBannerForegroundColor _
            )
        Case Else
            textbox_SetCueBanner( _
                tiko_FindBox, tiko_TranslateUI("Find"), _
                themeColors.findCueBannerForegroundColor _
            )
        End Select
    End If
    If tiko_FindMatchCaseButton <> 0 Then
        button_SetFlatStyle( _
            tiko_FindMatchCaseButton, themeColors.findTextboxBackgroundColor, _
            themeColors.findTextForegroundColor, _
            themeColors.findIconHotBackgroundColor, _
            themeColors.findHotTextForegroundColor, _
            themeColors.findIconSelectedBackgroundColor, _
            themeColors.findTextForegroundColor _
        )
    End If
    If tiko_FindWholeWordButton <> 0 Then
        button_SetFlatStyle( _
            tiko_FindWholeWordButton, themeColors.findTextboxBackgroundColor, _
            themeColors.findTextForegroundColor, _
            themeColors.findIconHotBackgroundColor, _
            themeColors.findHotTextForegroundColor, _
            themeColors.findIconSelectedBackgroundColor, _
            themeColors.findTextForegroundColor _
        )
    End If
    If tiko_FindSelectionButton <> 0 Then
        button_SetFlatStyle( _
            tiko_FindSelectionButton, themeColors.findTextboxBackgroundColor, _
            themeColors.findTextForegroundColor, _
            themeColors.findIconHotBackgroundColor, _
            themeColors.findHotTextForegroundColor, _
            themeColors.findIconSelectedBackgroundColor, _
            themeColors.findTextForegroundColor _
        )
        button_SetSelected( _
            tiko_FindSelectionButton, tiko_FindSelectionActive _
        )
    End If
    If tiko_FindPreserveCaseButton <> 0 Then
        button_SetFlatStyle( _
            tiko_FindPreserveCaseButton, _
            themeColors.findTextboxBackgroundColor, _
            themeColors.findTextForegroundColor, _
            themeColors.findIconHotBackgroundColor, _
            themeColors.findHotTextForegroundColor, _
            themeColors.findIconSelectedBackgroundColor, _
            themeColors.findTextForegroundColor _
        )
    End If
    If tiko_ReplaceBox <> 0 Then
        textbox_SetSurfaceColors( _
            tiko_ReplaceBox, themeColors.findLeftEdgeColor, _
            themeColors.findTextboxBackgroundColor, _
            themeColors.findTextboxForegroundColor _
        )
        textbox_SetCueBanner( _
            tiko_ReplaceBox, tiko_TranslateUI("Replace with"), _
            themeColors.findCueBannerForegroundColor _
        )
    End If
    If tiko_Output <> 0 Then
        textbox_SetSurfaceColors( _
            tiko_Output, themeColors.outputDividerColor, _
            themeColors.outputTextBackgroundColor, _
            themeColors.outputTextForegroundColor _
        )
        textbox_SetScrollbarColors( _
            tiko_Output, themeColors.outputScrollbarBackgroundColor, _
            themeColors.outputScrollbarForegroundColor, _
            themeColors.outputScrollbarDividerColor _
        )
    End If
    If tiko_FileList <> 0 Then _
        listbox_SetScrollbarColors( _
            tiko_FileList, themeColors.panelScrollbarBackgroundColor, _
            themeColors.panelScrollbarForegroundColor, _
            themeColors.panelScrollbarForegroundColor _
        )
    If tiko_FindLabel <> 0 AndAlso tiko_FindLabel->data <> 0 Then _
        Cast(LabelData Ptr, tiko_FindLabel->data)->clr = _
            themeColors.findTextForegroundColor

End Sub


Sub tiko_ThemePublishEditedPalette(ByRef themeColors As TikoThemePalette)

    tiko_ThemePublishPalette(themeColors)

End Sub


Function tiko_ApplyThemeFile(ByRef filename As Const String) As Integer

    Dim As TikoThemePalette themeColors

    If tiko_ThemeReadPalette(filename, themeColors) = 0 Then Return 0
    tiko_ThemePublishPalette(themeColors)
    Return -1

End Function


Sub tiko_LoadConfiguredTheme()

    Dim As TikoThemePalette themeColors

    If tiko_ApplyThemeFile(tiko_ThemeFilename) <> 0 Then Return
    tiko_ThemeFilename = "default_dark.theme"
    If tiko_ApplyThemeFile(tiko_ThemeFilename) <> 0 Then Return

    tiko_ThemeSetDefaults(themeColors)
    tiko_ThemePublishPalette(themeColors)

End Sub

' end of tiko_native_themes.bi
