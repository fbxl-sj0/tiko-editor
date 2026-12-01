/'
    Project: Tiko Editor Main-Screen Visual Checks
    ------------------------------------------------

    File: tiko_main_visual.bas

    Purpose:
        Capture the real editor shell with a reference-like project and tabs.

    Responsibilities:
        - load a supplied private project fixture
        - capture its dark and light appearance at the same dimensions
        - keep user settings and source files separate from visual checks

    This file intentionally does NOT contain:
        - replacement widget rendering
        - operating-system UI automation
        - creation or mutation of the original project
'/

#lang "fb"
#define TIKO_NO_MAIN
#define TIKO_TEST_SETTINGS
#include once "../src/tiko.bas"
#include once "../src/omaGUI-main/tests/test_harness.bi"

Private Sub mainVisual_Frame()
    gui_UpdateAll
    tiko_ResizeWidgets
    backend_Clear(tiko_ColorWindow)
    tiko_RenderFrame
End Sub

If Environ("TIKO_TEST_CONFIG") = "" OrElse Command(1) = "" OrElse Command(2) = "" Then
    Print "Supply TIKO_TEST_CONFIG, a private project fixture, and an output directory."
    End 2
End If
backend_Init 1280, 850, -1
tiko_InitIconGlyphs
backend_SetCustomFont(@tiko_IconGlyphs(32))
tiko_LoadNativeSettings
tiko_LanguageFile = "english.lang"
tiko_LocalizationInit
backend_LoadFontPack(BACKEND_FONT_DEFAULT, CurDir & "/src/omaGUI-main/assets/fonts/noto_sans_ui.ogf")
backend_LoadFontPack(BACKEND_FONT_ARIAL_12_BOLD, CurDir & "/src/omaGUI-main/assets/fonts/noto_sans_ui_bold.ogf")
backend_LoadFontPack(BACKEND_FONT_CASCADIA_MONO, CurDir & "/src/omaGUI-main/assets/fonts/cascadia_mono.ogf")
gui_SetTextTransformHandler(@tiko_TranslateUI)
tiko_InitInterface
tiko_ThemeFilename = "default_dark.theme"
tiko_LoadConfiguredTheme
tiko_EditorFontId = BACKEND_FONT_CASCADIA_MONO
tiko_EditorFontSize = 11 : tiko_EditorLineSpacing = 2
tiko_CurrentLineHighlightEnabled = 0
tiko_ApplyEditorPreferences
input_ResetForTest
input_MockMouse(-10, -10, 0)
tiko_LoadProject(Command(1))
AssertTrue(tiko_ProjectActive <> 0, "load the visual project fixture")
AssertTrue(tiko_DocumentCount > 25, "the explorer contains the reference file groups")
tiko_CategoryExpanded(tiko_ExplorerCategoryFind("5")) = -1
tiko_ShowOutput = 0
tiko_ShowSidePanel = -1
tiko_SidePanelPage = 0
mainVisual_Frame
mainVisual_Frame
Dim As Integer activeRow = tiko_ExplorerDocumentAt(88 + tiko_ExplorerRowHeight() + 1)
AssertTrue(activeRow = tiko_ActiveDocument, "the selected Main file has a visible explorer row")
backend_SaveSnapshot(Command(2) & "/main-project-dark.bmp")
tiko_ThemeFilename = "default_light.theme"
tiko_LoadConfiguredTheme
mainVisual_Frame
mainVisual_Frame
AssertTrue(Point(5, tiko_MenuBarHeight() + 88 + tiko_ExplorerRowHeight() + 3) = tiko_ColorPanelHot, "light-theme source selection uses the panel palette")
backend_SaveSnapshot(Command(2) & "/main-project-light.bmp")
gui_ResetForTest
backend_Exit
Screen 0
test_Summary

' end of tiko_main_visual.bas
