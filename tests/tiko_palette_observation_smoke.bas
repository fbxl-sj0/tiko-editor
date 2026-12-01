/'
    Project: Tiko tests. File: tiko_palette_observation_smoke.bas.
    Purpose: Compare application palette/layout observations to legacy bytes.
    Responsibilities: Check all values, signed flags and malformed keys.
    This file does not paint, dispatch input or write user settings/documents.
'/
#lang "fb"
#define TIKO_NO_MAIN
#define TIKO_TEST_SETTINGS
#include once "../src/tiko.bas"

Private Function referencePalette() As String
    Dim As String result
    result &= MKLongInt(tiko_ColorWindow)
    result &= MKLongInt(tiko_ColorMenu)
    result &= MKLongInt(tiko_ColorPanel)
    result &= MKLongInt(tiko_ColorToolbar)
    result &= MKLongInt(tiko_ColorEditor)
    result &= MKLongInt(tiko_ColorTab)
    result &= MKLongInt(tiko_ColorLine)
    result &= MKLongInt(tiko_ColorHover)
    result &= MKLongInt(tiko_ColorActive)
    result &= MKLongInt(tiko_ColorText)
    result &= MKLongInt(tiko_ColorMuted)
    result &= MKLongInt(tiko_ColorAccent)
    result &= MKLongInt(tiko_ColorStatusBar)
    result &= MKLongInt(tiko_ColorStatusText)
    result &= MKLongInt(tiko_ColorCompileSuccess)
    result &= MKLongInt(tiko_ColorCompileFailure)
    result &= MKLongInt(tiko_ColorOutput)
    result &= MKLongInt(tiko_ColorFindPanel)
    result &= MKLongInt(tiko_ColorFindText)
    result &= MKLongInt(tiko_ColorFindLeftEdge)
    result &= MKLongInt(tiko_ColorFindNotFound)
    result &= MKLongInt(tiko_ColorFindCueBanner)
    result &= MKLongInt(tiko_ColorFindTextboxBackground)
    result &= MKLongInt(tiko_ColorFindHotText)
    result &= MKLongInt(tiko_ColorFindIconHotBackground)
    result &= MKLongInt(tiko_ColorFindIconSelectedBackground)
    result &= MKLongInt(tiko_ColorOutputText)
    result &= MKLongInt(tiko_ColorOutputTextBackground)
    result &= MKLongInt(tiko_ColorOutputHotText)
    result &= MKLongInt(tiko_ColorOutputHotBackground)
    result &= MKLongInt(tiko_ColorOutputDivider)
    result &= MKLongInt(tiko_ColorOutputCloseHot)
    result &= MKLongInt(tiko_ColorMenuText)
    result &= MKLongInt(tiko_ColorMenuHotText)
    result &= MKLongInt(tiko_ColorMenuHot)
    result &= MKLongInt(tiko_ColorPanelText)
    result &= MKLongInt(tiko_ColorPanelTextBackground)
    result &= MKLongInt(tiko_ColorPanelHotText)
    result &= MKLongInt(tiko_ColorPanelHot)
    result &= MKLongInt(tiko_ColorPanelButtonText)
    result &= MKLongInt(tiko_ColorPanelButtonHotText)
    result &= MKLongInt(tiko_ColorPanelButtonHot)
    result &= MKLongInt(tiko_ColorTabText)
    result &= MKLongInt(tiko_ColorTabTextBackground)
    result &= MKLongInt(tiko_ColorTabHotText)
    result &= MKLongInt(tiko_ColorTabHot)
    result &= MKLongInt(tiko_ColorTabCloseHot)
    result &= MKLongInt(tiko_ColorCaret)
    result &= MKLongInt(tiko_ColorSyntaxComment)
    result &= MKLongInt(tiko_ColorSyntaxKeyword)
    result &= MKLongInt(tiko_ColorSyntaxKeyword2)
    result &= MKLongInt(tiko_ColorSyntaxKeyword3)
    result &= MKLongInt(tiko_ColorSyntaxOperator)
    result &= MKLongInt(tiko_ColorSyntaxString)
    result &= MKLongInt(tiko_ColorSyntaxNumber)
    result &= MKLongInt(tiko_ColorSyntaxPreprocessor)
    result &= MKLongInt(tiko_ColorBraceGood)
    result &= MKLongInt(tiko_ColorBraceBad)
    result &= MKLongInt(tiko_ColorOccurrence)
    result &= MKLongInt(tiko_ColorBookmark)
    result &= MKLongInt(tiko_ColorBreakpoint)
    result &= MKLongInt(tiko_ColorDebugLine)
    result &= MKLongInt(tiko_ColorBookmarkBackground)
    result &= MKLongInt(tiko_ColorBreakpointBackground)
    result &= MKLongInt(tiko_ColorDebugLineBackground)
    result &= MKLongInt(tiko_ColorLineNumber)
    result &= MKLongInt(tiko_ColorLineNumberBackground)
    result &= MKLongInt(tiko_ColorCurrentLine)
    result &= MKLongInt(tiko_ColorIndentGuide)
    For styleIndex As Integer = 0 To TIKO_THEME_STYLE_COUNT - 1
        With tiko_ThemeTextStyles(styleIndex)
            result &= MKLongInt(.foreground) & MKLongInt(.background) & _
                MKLongInt(.bold) & MKLongInt(.italic) & MKLongInt(.underline)
        End With
    Next styleIndex
    Return result
End Function

Private Dim Shared As Integer checks
Private Sub require(ByVal condition As Integer, ByVal lineValue As Integer)
    checks += 1
    If condition = 0 Then
        Print "APP_PALETTE_FAIL "; lineValue
        End 1
    End If
End Sub
' -------------------------------------------------------------------------
' Exact observation checks
' -------------------------------------------------------------------------
Private Function referenceLayout() As String
    Return MKLongInt(tiko_EditorSplitMode) & MKLongInt(tiko_SplitDividerX) & MKLongInt(tiko_SplitDividerY)
End Function
Private Sub checkPalette()
    Dim As String expected = referencePalette()
    require tiko_RenderPaletteObservation() = expected, __LINE__
    require tiko_RenderPaletteMatches(expected), __LINE__
End Sub
Private Sub checkLayout()
    Dim As String expected = referenceLayout()
    require tiko_RenderLayoutObservation() = expected, __LINE__
    require tiko_RenderLayoutMatches(expected), __LINE__
End Sub
checkPalette
checkLayout
Dim As String previousKey
Dim As LongInt savedValue
previousKey = referencePalette()
savedValue = tiko_ColorWindow
tiko_ColorWindow Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorWindow = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorMenu
tiko_ColorMenu Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorMenu = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorPanel
tiko_ColorPanel Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorPanel = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorToolbar
tiko_ColorToolbar Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorToolbar = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorEditor
tiko_ColorEditor Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorEditor = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorTab
tiko_ColorTab Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorTab = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorLine
tiko_ColorLine Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorLine = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorHover
tiko_ColorHover Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorHover = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorActive
tiko_ColorActive Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorActive = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorText
tiko_ColorText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorMuted
tiko_ColorMuted Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorMuted = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorAccent
tiko_ColorAccent Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorAccent = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorStatusBar
tiko_ColorStatusBar Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorStatusBar = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorStatusText
tiko_ColorStatusText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorStatusText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorCompileSuccess
tiko_ColorCompileSuccess Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorCompileSuccess = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorCompileFailure
tiko_ColorCompileFailure Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorCompileFailure = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorOutput
tiko_ColorOutput Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorOutput = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorFindPanel
tiko_ColorFindPanel Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorFindPanel = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorFindText
tiko_ColorFindText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorFindText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorFindLeftEdge
tiko_ColorFindLeftEdge Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorFindLeftEdge = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorFindNotFound
tiko_ColorFindNotFound Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorFindNotFound = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorFindCueBanner
tiko_ColorFindCueBanner Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorFindCueBanner = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorFindTextboxBackground
tiko_ColorFindTextboxBackground Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorFindTextboxBackground = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorFindHotText
tiko_ColorFindHotText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorFindHotText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorFindIconHotBackground
tiko_ColorFindIconHotBackground Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorFindIconHotBackground = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorFindIconSelectedBackground
tiko_ColorFindIconSelectedBackground Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorFindIconSelectedBackground = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorOutputText
tiko_ColorOutputText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorOutputText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorOutputTextBackground
tiko_ColorOutputTextBackground Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorOutputTextBackground = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorOutputHotText
tiko_ColorOutputHotText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorOutputHotText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorOutputHotBackground
tiko_ColorOutputHotBackground Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorOutputHotBackground = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorOutputDivider
tiko_ColorOutputDivider Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorOutputDivider = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorOutputCloseHot
tiko_ColorOutputCloseHot Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorOutputCloseHot = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorMenuText
tiko_ColorMenuText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorMenuText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorMenuHotText
tiko_ColorMenuHotText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorMenuHotText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorMenuHot
tiko_ColorMenuHot Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorMenuHot = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorPanelText
tiko_ColorPanelText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorPanelText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorPanelTextBackground
tiko_ColorPanelTextBackground Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorPanelTextBackground = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorPanelHotText
tiko_ColorPanelHotText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorPanelHotText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorPanelHot
tiko_ColorPanelHot Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorPanelHot = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorPanelButtonText
tiko_ColorPanelButtonText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorPanelButtonText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorPanelButtonHotText
tiko_ColorPanelButtonHotText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorPanelButtonHotText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorPanelButtonHot
tiko_ColorPanelButtonHot Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorPanelButtonHot = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorTabText
tiko_ColorTabText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorTabText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorTabTextBackground
tiko_ColorTabTextBackground Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorTabTextBackground = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorTabHotText
tiko_ColorTabHotText Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorTabHotText = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorTabHot
tiko_ColorTabHot Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorTabHot = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorTabCloseHot
tiko_ColorTabCloseHot Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorTabCloseHot = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorCaret
tiko_ColorCaret Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorCaret = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorSyntaxComment
tiko_ColorSyntaxComment Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorSyntaxComment = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorSyntaxKeyword
tiko_ColorSyntaxKeyword Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorSyntaxKeyword = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorSyntaxKeyword2
tiko_ColorSyntaxKeyword2 Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorSyntaxKeyword2 = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorSyntaxKeyword3
tiko_ColorSyntaxKeyword3 Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorSyntaxKeyword3 = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorSyntaxOperator
tiko_ColorSyntaxOperator Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorSyntaxOperator = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorSyntaxString
tiko_ColorSyntaxString Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorSyntaxString = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorSyntaxNumber
tiko_ColorSyntaxNumber Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorSyntaxNumber = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorSyntaxPreprocessor
tiko_ColorSyntaxPreprocessor Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorSyntaxPreprocessor = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorBraceGood
tiko_ColorBraceGood Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorBraceGood = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorBraceBad
tiko_ColorBraceBad Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorBraceBad = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorOccurrence
tiko_ColorOccurrence Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorOccurrence = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorBookmark
tiko_ColorBookmark Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorBookmark = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorBreakpoint
tiko_ColorBreakpoint Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorBreakpoint = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorDebugLine
tiko_ColorDebugLine Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorDebugLine = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorBookmarkBackground
tiko_ColorBookmarkBackground Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorBookmarkBackground = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorBreakpointBackground
tiko_ColorBreakpointBackground Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorBreakpointBackground = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorDebugLineBackground
tiko_ColorDebugLineBackground Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorDebugLineBackground = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorLineNumber
tiko_ColorLineNumber Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorLineNumber = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorLineNumberBackground
tiko_ColorLineNumberBackground Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorLineNumberBackground = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorCurrentLine
tiko_ColorCurrentLine Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorCurrentLine = savedValue
previousKey = referencePalette()
savedValue = tiko_ColorIndentGuide
tiko_ColorIndentGuide Xor= &hFFFFFFFFu
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
checkPalette
tiko_ColorIndentGuide = savedValue
For styleIndex As Integer = 0 To TIKO_THEME_STYLE_COUNT - 1
    previousKey = referencePalette()
    savedValue = tiko_ThemeTextStyles(styleIndex).foreground
    tiko_ThemeTextStyles(styleIndex).foreground = &hFFFFFFFFu
    require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
    checkPalette
    tiko_ThemeTextStyles(styleIndex).foreground = savedValue
    previousKey = referencePalette()
    savedValue = tiko_ThemeTextStyles(styleIndex).background
    tiko_ThemeTextStyles(styleIndex).background = &hFFFFFFFFu
    require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
    checkPalette
    tiko_ThemeTextStyles(styleIndex).background = savedValue
    previousKey = referencePalette()
    savedValue = tiko_ThemeTextStyles(styleIndex).bold
    tiko_ThemeTextStyles(styleIndex).bold = -2147483647
    require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
    checkPalette
    tiko_ThemeTextStyles(styleIndex).bold = savedValue
    previousKey = referencePalette()
    savedValue = tiko_ThemeTextStyles(styleIndex).italic
    tiko_ThemeTextStyles(styleIndex).italic = -2147483647
    require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
    checkPalette
    tiko_ThemeTextStyles(styleIndex).italic = savedValue
    previousKey = referencePalette()
    savedValue = tiko_ThemeTextStyles(styleIndex).underline
    tiko_ThemeTextStyles(styleIndex).underline = -2147483647
    require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
    checkPalette
    tiko_ThemeTextStyles(styleIndex).underline = savedValue
Next styleIndex
previousKey = referencePalette()
For cut As Integer = 0 To Len(previousKey) - 1
    Dim As String broken = Left(previousKey, cut)
    require tiko_RenderPaletteMatches(broken) = 0, __LINE__
Next
For index As Integer = 0 To Len(previousKey) - 1
    Dim As String broken = previousKey
    broken[index] Xor= 1
    require tiko_RenderPaletteMatches(broken) = 0, __LINE__
Next
previousKey &= "x"
require tiko_RenderPaletteMatches(previousKey) = 0, __LINE__
previousKey = referenceLayout()
savedValue = tiko_EditorSplitMode
tiko_EditorSplitMode = -2147483647
require tiko_RenderLayoutMatches(previousKey) = 0, __LINE__
checkLayout
tiko_EditorSplitMode = savedValue
previousKey = referenceLayout()
savedValue = tiko_SplitDividerX
tiko_SplitDividerX = -2147483647
require tiko_RenderLayoutMatches(previousKey) = 0, __LINE__
checkLayout
tiko_SplitDividerX = savedValue
previousKey = referenceLayout()
savedValue = tiko_SplitDividerY
tiko_SplitDividerY = -2147483647
require tiko_RenderLayoutMatches(previousKey) = 0, __LINE__
checkLayout
tiko_SplitDividerY = savedValue
previousKey = referenceLayout()
For cut As Integer = 0 To Len(previousKey) - 1
    Dim As String broken = Left(previousKey, cut)
    require tiko_RenderLayoutMatches(broken) = 0, __LINE__
Next
For index As Integer = 0 To Len(previousKey) - 1
    Dim As String broken = previousKey
    broken[index] Xor= 1
    require tiko_RenderLayoutMatches(broken) = 0, __LINE__
Next
previousKey &= "x"
require tiko_RenderLayoutMatches(previousKey) = 0, __LINE__
Print "tiko_palette_observation_smoke: PASS "; checks
End 0
' end of tiko_palette_observation_smoke.bas
