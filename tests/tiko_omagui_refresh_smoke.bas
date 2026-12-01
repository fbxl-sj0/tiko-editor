/'
    Project: Tiko Editor Native UI Tests
    File: tiko_omagui_refresh_smoke.bas
    Purpose: Verify application contracts retained across the shared GUI refresh.
    Responsibilities: Check legacy font preferences, the 9-point face and menu dismissal.
    This file does not modify user settings or implement replacement widgets.
'/

#lang "fb"
#define TIKO_NO_MAIN
#define TIKO_TEST_SETTINGS
#include once "../src/tiko.bas"
#include once "../src/omaGUI-main/tests/test_harness.bi"

If Environ("TIKO_TEST_CONFIG") = "" Then End 2
backend_Init 1280, 800, BACKEND_HEADLESS_DRAWABLE
tiko_InitIconGlyphs
backend_SetCustomFont(@tiko_IconGlyphs(32))
tiko_LoadNativeSettings
tiko_LocalizationInit
tiko_InitInterface

Dim As String settingsPath = tiko_NativeSettingsFilename()
Dim As Integer storedIds(0 To 3) = {0, 1, 4, 6}
Dim As Integer runtimeIds(0 To 3) = {BACKEND_FONT_DEFAULT, _
    BACKEND_FONT_ARIAL_10_REGULAR, BACKEND_FONT_CASCADIA_MONO, BACKEND_FONT_TERMINAL}
For fontIndex As Integer = 0 To 3
    Dim As Integer settingsFile = FreeFile
    Open settingsPath For Output As #settingsFile
    Print #settingsFile, "EditorFontId=" & LTrim(Str(storedIds(fontIndex)))
    Close #settingsFile
    tiko_LoadNativeSettings
    AssertTrue(tiko_EditorFontId = runtimeIds(fontIndex), "read a legacy font preference")
    tiko_SaveNativeSettings
    Dim As String savedSettings
    settingsFile = FreeFile
    Open settingsPath For Binary Access Read As #settingsFile
    savedSettings = Space(Lof(settingsFile))
    If Len(savedSettings) > 0 Then Get #settingsFile, , savedSettings
    Close #settingsFile
    AssertTrue(InStr(savedSettings, "EditorFontId=" & LTrim(Str(storedIds(fontIndex))) & Chr(10)) > 0, _
        "save the stable font preference ID")
Next

AssertTrue(backend_LoadFontPack(BACKEND_FONT_CASCADIA_MONO_9, _
    "src/omaGUI-main/assets/fonts/cascadia_mono_9.ogf") <> 0, "retain the 9-point font pack")
AssertTrue(backend_GetFontPointSize(BACKEND_FONT_CASCADIA_MONO_9) = 9, "retain the font's raster size")
Dim As Widget Ptr keywordEditor = textbox_Create("refresh_keywords", "Const answer = 42", 5, 5, 240, 80, 0, 0)
gui_AddWidget keywordEditor
textbox_SetFont(keywordEditor, BACKEND_FONT_CASCADIA_MONO_9)
AssertTrue(Cast(TextBoxData Ptr, keywordEditor->data)->font_id = BACKEND_FONT_CASCADIA_MONO_9, _
    "TextBox accepts the application font slot")

tiko_ShowMenu(0, tiko_MenuLeft(0))
gui_UpdateAll
input_MockKeyPress(KEY_ESCAPE)
gui_UpdateAll
AssertTrue(tiko_ActiveMenuIndex = -1 AndAlso tiko_PopupMenu->visible = 0, "Escape closes the application menu")
input_ResetForTest
Dim As Integer previousDocumentCount = tiko_DocumentCount
input_MockKeyEvent INPUT_KEY_EVENT_PRESS, FB.SC_N, 0, INPUT_MODIFIER_CONTROL
input_MockKeyEvent INPUT_KEY_EVENT_RELEASE, FB.SC_N, 0, INPUT_MODIFIER_NONE
gui_UpdateAll
tiko_ProcessShortcutInput
AssertTrue(tiko_DocumentCount = previousDocumentCount + 1, "a released Ctrl+N chord still creates its document")
gui_ResetForTest
backend_Exit
test_Summary

/' end of tiko_omagui_refresh_smoke.bas '/
