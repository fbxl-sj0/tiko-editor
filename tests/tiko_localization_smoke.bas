/'
    Project: Tiko Native Localization Tests
    -----------------------------------------

    File: tiko_localization_smoke.bas

    Purpose:
        Exercise the native language page and user catalog lifecycle.

    Responsibilities:
        - protect English and reject unsafe catalog names
        - create, edit, reload, and delete only private test catalogs
        - verify nested modal ownership and cancellation
        - preserve UTF-16 file compatibility and Unicode phrases

    This file intentionally does NOT contain:
        - changes to shipped language files
        - substitute UI or file implementations
        - operating-system UI automation
'/

#lang "fb"
#define TIKO_NO_MAIN
#define TIKO_TEST_SETTINGS
#include once "../src/tiko.bas"
#include once "../src/omaGUI-main/tests/test_harness.bi"

Private Sub localeSmoke_Frame()
    gui_UpdateAll
    tiko_ProcessDialog
    tiko_ResizeWidgets
End Sub

Private Sub localeSmoke_Click(ByVal w As Widget Ptr)
    AssertTrue(w <> 0, "the language control exists")
    If w = 0 Then Exit Sub
    input_MockMouse(w->ax + w->w \ 2, w->ay + w->h \ 2, 1)
    localeSmoke_Frame
    input_MockMouse(w->ax + w->w \ 2, w->ay + w->h \ 2, 0)
    localeSmoke_Frame
    input_MockMouse(-10, -10, 0)
    localeSmoke_Frame
End Sub

Private Sub localeSmoke_Cancel()
    input_MockKeyPress(KEY_ESCAPE)
    localeSmoke_Frame
    AssertTrue(tiko_ActiveDialog = 0 AndAlso gui_IsModalOpen() = 0, "cancel releases the language page owner")
End Sub

Private Sub localeSmoke_NewCatalog(ByVal d As TikoLocalePageData Ptr, ByVal filename As String)
    localeSmoke_Click(d->newButton)
    AssertTrue(d->nameDialog <> 0, "create the nested language filename dialog")
    If d->nameDialog = 0 Then Exit Sub
    Dim As TikoLocaleNameDialogData Ptr nameData = d->nameDialog->data
    textbox_SetText(nameData->filenameText, filename, -1)
    localeSmoke_Click(gui_FindWidget("tiko_locale_new_create"))
    AssertTrue(d->nameDialog = 0 AndAlso d->editing <> 0, "accepted filename opens the phrase editor")
End Sub

If Environ("TIKO_TEST_CONFIG") = "" Then
    Print "Set TIKO_TEST_CONFIG to an existing temporary directory."
    End 2
End If
backend_Init TIKO_INITIAL_WIDTH, TIKO_INITIAL_HEIGHT, -1
tiko_InitIconGlyphs
backend_SetCustomFont(@tiko_IconGlyphs(32))
tiko_LoadNativeSettings
tiko_LanguageFile = "english.lang"
tiko_LocalizationInit
backend_LoadFontPack(BACKEND_FONT_DEFAULT, CurDir & "/src/omaGUI-main/assets/fonts/noto_sans_ui.ogf")
backend_LoadFontPack(BACKEND_FONT_ARIAL_12_BOLD, CurDir & "/src/omaGUI-main/assets/fonts/noto_sans_ui_bold.ogf")
gui_SetTextTransformHandler(@tiko_TranslateUI)
tiko_InitInterface
tiko_LoadConfiguredTheme
input_ResetForTest
input_MockMouse(-10, -10, 0)

test_Section("catalog names and English protection")
AssertTrue(tiko_LanguageFilenameIsValid("../other.lang") = 0 AndAlso _
    tiko_LanguageFilenameIsValid("C:\other.lang") = 0 AndAlso _
    tiko_LanguageFilenameIsValid(".hidden.lang") = 0, "catalog names cannot escape their settings directory")
AssertTrue(tiko_LanguageFilenameIsValid("custom_language.lang") <> 0, "custom language names are supported")
Dim As String phrases(0 To TIKO_LOCALE_ENTRY_COUNT - 1), errorText
AssertTrue(tiko_LocaleSaveCatalog("ENGLISH.LANG", phrases(), -1, errorText) = 0, "English cannot be replaced through the catalog writer")
tiko_OpenEnvironmentOptionsPage(TIKO_ENVIRONMENT_PAGE_LOCALIZATION)
localeSmoke_Frame
Dim As TikoEnvironmentOptionsData Ptr optionsData = tiko_ActiveDialog->data
Dim As TikoLocalePageData Ptr d = optionsData->localizationPage->data
AssertTrue(d->editButton->enabled = 0 AndAlso d->deleteButton->enabled = 0 AndAlso d->selectButton->enabled <> 0, "English exposes Select and New while protecting Edit and Delete")

test_Section("cancelled creation")
Dim As String uniqueSuffix = LTrim(Str(Int(Timer * 1000)))
Dim As String cancelledName = "qa_cancel_" & uniqueSuffix & ".lang"
localeSmoke_NewCatalog(d, cancelledName)
textbox_SetText(d->translatedText, "unsaved phrase", -1)
localeSmoke_Frame
localeSmoke_Cancel
AssertTrue(tiko_NativeFileExists(tiko_LocaleUserPath(cancelledName)) = 0 AndAlso tiko_LanguageFile = "english.lang", "Cancel leaves a new catalog and active preference untouched")

test_Section("catalog save and reload")
tiko_OpenEnvironmentOptionsPage(TIKO_ENVIRONMENT_PAGE_LOCALIZATION)
localeSmoke_Frame
optionsData = tiko_ActiveDialog->data : d = optionsData->localizationPage->data
Dim As String savedName = "qa_saved_" & uniqueSuffix & ".lang"
localeSmoke_NewCatalog(d, savedName)
Dim As String translatedPhrase = "Test " & Chr(&HC3, &H89) & " " & Chr(&HE4, &HB8, &HAD)
textbox_SetText(d->translatedText, translatedPhrase, -1)
localeSmoke_Frame
localeSmoke_Click(d->editButton)
AssertTrue(d->editing = 0 AndAlso d->dirty = 0 AndAlso tiko_NativeFileExists(tiko_LocaleUserPath(savedName)) <> 0, "Save writes a user catalog and closes the editing buffer")
AssertTrue(tiko_LocaleReadCatalog(tiko_LocaleUserPath(savedName), phrases()) <> 0 AndAlso phrases(0) = translatedPhrase, "the UTF-16 catalog reloads Unicode phrase values")
AssertTrue(tiko_LanguageIndex(savedName) >= TIKO_LOCALE_COUNT, "new catalogs appear in the language registry")
Dim As Integer catalogFile = FreeFile
Dim As String bom = Space(2)
If Open(tiko_LocaleUserPath(savedName) For Binary Access Read As #catalogFile) = 0 Then
    Get #catalogFile, , bom
    Close #catalogFile
End If
AssertTrue(bom = Chr(&HFF, &HFE), "catalog output retains the legacy UTF-16 LE BOM")
localeSmoke_Click(gui_FindWidget("tiko_environment_options_save"))
tiko_LoadNativeSettings
AssertTrue(tiko_LanguageFile = savedName, "the selected custom language survives preference reload")
tiko_LocalizationInit
AssertTrue(tiko_TranslateUI("OK") = translatedPhrase, "the translation layer reads the user catalog")

test_Section("editing cancellation and deletion")
tiko_OpenEnvironmentOptionsPage(TIKO_ENVIRONMENT_PAGE_LOCALIZATION)
localeSmoke_Frame
optionsData = tiko_ActiveDialog->data : d = optionsData->localizationPage->data
localeSmoke_Click(d->editButton)
textbox_SetText(d->translatedText, "discarded edit", -1)
localeSmoke_Frame
localeSmoke_Cancel
AssertTrue(tiko_LocaleReadCatalog(tiko_LocaleUserPath(savedName), phrases()) <> 0 AndAlso phrases(0) = translatedPhrase, "Cancel preserves a previously saved catalog")
tiko_OpenEnvironmentOptionsPage(TIKO_ENVIRONMENT_PAGE_LOCALIZATION)
localeSmoke_Frame
optionsData = tiko_ActiveDialog->data : d = optionsData->localizationPage->data
localeSmoke_Click(d->deleteButton)
AssertTrue(d->deleteDialog <> 0, "deleting a saved catalog requires its nested confirmation")
If d->deleteDialog <> 0 Then
    ' The two-choice factory exposes confirmation first and cancellation second.
    localeSmoke_Click(confirmdialog_GetActionButton(d->deleteDialog, 1))
End If
AssertTrue(d->deleteDialog = 0 AndAlso tiko_NativeFileExists(tiko_LocaleUserPath(savedName)) <> 0, "cancelled confirmation returns to its owner without deleting")
localeSmoke_Click(d->deleteButton)
If d->deleteDialog <> 0 Then
    localeSmoke_Click(confirmdialog_GetActionButton(d->deleteDialog, 0))
End If
AssertTrue(d->deleteDialog = 0 AndAlso d->filename = "english.lang" AndAlso _
    tiko_NativeFileExists(tiko_LocaleUserPath(savedName)) = 0, "confirmed deletion removes only the user catalog and selects English")
localeSmoke_Cancel

gui_ResetForTest
backend_Exit
Screen 0
test_Summary

' end of tiko_localization_smoke.bas
