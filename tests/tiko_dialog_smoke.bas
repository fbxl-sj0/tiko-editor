/'
    Project: Tiko Editor Native UI Tests
    ------------------------------------

    File: tiko_dialog_smoke.bas

    Purpose:
        Verify screenshot-driven dialogs through the real application modules.

    Responsibilities:
        - inspect the native menus and modal option pages
        - verify cancellation, bounded edits, and persisted preferences
        - save native screenshots when an output directory is supplied
        - keep test settings separate from the user's editor configuration

    This file intentionally does NOT contain:
        - replacement widget or application implementations
        - native operating-system UI automation
'/

#lang "fb"
#define TIKO_NO_MAIN
#define TIKO_TEST_SETTINGS
#include once "../src/tiko.bas"
#include once "../src/omaGUI-main/tests/test_harness.bi"

Dim Shared As String dialogSmoke_OutputDirectory

Private Sub dialogSmoke_Frame()
    gui_UpdateAll
    tiko_ProcessDialog
    tiko_HelpUpdate
    tiko_ResizeWidgets
End Sub

Private Sub dialogSmoke_Capture(ByVal imageName As String)
    dialogSmoke_Frame
    backend_Clear(tiko_ColorWindow)
    gui_RenderDesktop
    gui_RenderWindows
    If dialogSmoke_OutputDirectory <> "" Then
        backend_SaveSnapshot(dialogSmoke_OutputDirectory & "/" & imageName & ".bmp")
        ' Record the actual widget bounds, so comparison crops do not depend
        ' on guessed coordinates or a particular desktop window frame.
        Dim As Widget Ptr capturedWidget = tiko_ActiveDialog
        If capturedWidget = 0 AndAlso tiko_AboutRoot <> 0 AndAlso tiko_AboutRoot->visible <> 0 Then capturedWidget = tiko_AboutRoot
        If capturedWidget = 0 AndAlso tiko_HelpWindow <> 0 AndAlso tiko_HelpWindow->visible <> 0 Then capturedWidget = tiko_HelpWindow
        If capturedWidget = 0 AndAlso tiko_PopupMenu->visible <> 0 Then capturedWidget = tiko_PopupMenu
        Dim As Integer cropX, cropY, cropWidth, cropHeight
        backend_GetSize cropWidth, cropHeight
        If capturedWidget <> 0 Then
            cropX = capturedWidget->ax : cropY = capturedWidget->ay
            cropWidth = capturedWidget->w : cropHeight = capturedWidget->h
        End If
        Dim As Integer captureFile = FreeFile
        If Open(dialogSmoke_OutputDirectory & "/" & imageName & ".rect" For Output As #captureFile) = 0 Then
            Print #captureFile, LTrim(Str(cropX)) & "," & LTrim(Str(cropY)) & "," & _
                LTrim(Str(cropWidth)) & "," & LTrim(Str(cropHeight))
            Close #captureFile
        End If
    End If
End Sub

Private Sub dialogSmoke_Key(ByVal scanCode As Integer)
    input_MockKeyPress(scanCode)
    dialogSmoke_Frame
End Sub

Private Sub dialogSmoke_Click(ByVal w As Widget Ptr)
    AssertTrue(w <> 0, "the interaction control exists")
    If w = 0 Then Exit Sub
    input_MockMouse(w->ax + w->w \ 2, w->ay + w->h \ 2, 1)
    dialogSmoke_Frame
    input_MockMouse(w->ax + w->w \ 2, w->ay + w->h \ 2, 0)
    dialogSmoke_Frame
    input_MockMouse(-10, -10, 0)
    ' Creation callbacks register controls during UpdateAll. Let the following
    ' frame resolve their absolute positions before another scripted click.
    dialogSmoke_Frame
End Sub

Private Sub dialogSmoke_Cancel()
    dialogSmoke_Key(KEY_ESCAPE)
    AssertTrue(tiko_ActiveDialog = 0 AndAlso gui_IsModalOpen() = 0, "Escape cancels the active dialog")
    If tiko_ActiveDialog <> 0 Then
        ' A failed lifecycle precondition must stop later tests before they
        ' reinterpret the still-open dialog as a different application type.
        backend_Exit
        Screen 0
        test_Summary
        End 1
    End If
End Sub

If Environ("TIKO_TEST_CONFIG") = "" Then
    Print "Set TIKO_TEST_CONFIG to an existing temporary directory before running this test."
    End 2
End If
dialogSmoke_OutputDirectory = Command(1)
backend_Init TIKO_INITIAL_WIDTH, TIKO_INITIAL_HEIGHT, -1
tiko_InitIconGlyphs
backend_SetCustomFont(@tiko_IconGlyphs(32))
tiko_LoadNativeSettings
tiko_EditorFontSize = 11
tiko_EditorFontId = BACKEND_FONT_CASCADIA_MONO
tiko_EditorLineSpacing = 2
tiko_IndentWidth = 4
tiko_LocalizationInit
AssertTrue(backend_LoadFontPack(BACKEND_FONT_DEFAULT, _
    CurDir & "/src/omaGUI-main/assets/fonts/noto_sans_ui.ogf") <> 0, "load the bundled UI font")
AssertTrue(backend_LoadFontPack(BACKEND_FONT_ARIAL_12_BOLD, _
    CurDir & "/src/omaGUI-main/assets/fonts/noto_sans_ui_bold.ogf") <> 0, "load the bundled UI heading font")
AssertTrue(backend_LoadFontPack(BACKEND_FONT_CASCADIA_MONO, _
    CurDir & "/src/omaGUI-main/assets/fonts/cascadia_mono.ogf") <> 0, "load the bundled editor font")
AssertTrue(backend_LoadFontPack(BACKEND_FONT_UNICODE_FALLBACK, _
    CurDir & "/src/omaGUI-main/assets/fonts/noto_sans_cjk_sc.ogf") <> 0, "load the bundled Unicode font")
gui_SetTextTransformHandler(@tiko_TranslateUI)
AssertTrue(Right(tiko_TranslateUI("Open File..."), 3) = "...", "translated dialog commands keep their ellipsis")
AssertTrue(Right(tiko_TranslateUI(tiko_TranslateUI("Open File...")), 6) <> "......", "repeated caption translation does not duplicate ellipses")
tiko_InitInterface
tiko_LoadConfiguredTheme
tiko_ApplyEditorPreferences
AssertTrue(system_IsDirectory(CurDir & "/") <> 0, "directory discovery accepts a trailing separator")
#If Not Defined(__FB_WIN32__)
AssertTrue(system_IsDirectory("/") <> 0, "directory discovery recognizes the filesystem root")
#EndIf
textbox_SetFontScalePercent(tiko_EditorPrimary, 291)
textbox_SetZoomPercent(tiko_EditorPrimary, 300)
AssertTrue(textbox_FontPercent(Cast(TextBoxData Ptr, tiko_EditorPrimary->data)) = 873, "font size composes with temporary zoom")
textbox_SetZoomPercent(tiko_EditorPrimary, 100)
tiko_ApplyEditorPreferences
input_ResetForTest
input_MockMouse(-10, -10, 0)
tiko_OpenDocument("src/tiko_native_dialogs.bi")
dialogSmoke_Capture("main-dark")

test_Section("menus and owned submenus")
For menuIndex As Integer = 0 To TIKO_MENU_COUNT - 1
    tiko_ShowMenu(menuIndex, tiko_MenuLeft(menuIndex))
    dialogSmoke_Capture("menu-" & LTrim(Str(menuIndex)))
    Dim As MenuData Ptr menuData = tiko_PopupMenu->data
    AssertTrue(menuData->count > 0 AndAlso tiko_PopupMenu->h <= TIKO_INITIAL_HEIGHT, "menu fits the editor viewport")
Next menuIndex
tiko_ShowMenu(0, tiko_MenuLeft(0))
Dim As MenuData Ptr fileMenuData = tiko_PopupMenu->data
For itemIndex As Integer = 0 To fileMenuData->count - 1
    If tiko_CurrentMenuActions(itemIndex) = TIKO_ACTION_PREFERENCES_MENU Then
        AssertTrue(fileMenuData->submenus(itemIndex) <> 0, "Preferences uses an omaGUI submenu")
        menu_OpenSubmenu(tiko_PopupMenu, itemIndex, -1)
        dialogSmoke_Capture("menu-preferences")
    End If
Next itemIndex
tiko_CloseMenu

test_Section("environment options")
tiko_OpenEnvironmentOptions
AssertTrue(tiko_ActiveDialog <> 0, "create Environment Options")
Dim As TikoEnvironmentOptionsData Ptr optionsData = tiko_ActiveDialog->data
dialogSmoke_Frame
Dim As Integer originalDialogX = tiko_ActiveDialog->x
Dim As Integer originalDialogY = tiko_ActiveDialog->y
input_MockMouse(optionsData->windowWidget->ax + 60, optionsData->windowWidget->ay + 8, 1)
dialogSmoke_Frame
input_MockMouse(originalDialogX + 100, originalDialogY + 38, 1)
dialogSmoke_Frame
input_MockMouse(originalDialogX + 100, originalDialogY + 38, 0)
dialogSmoke_Frame
AssertTrue(tiko_ActiveDialog->x = originalDialogX + 40 AndAlso tiko_ActiveDialog->y = originalDialogY + 30, "dragging moves the dialog ownership container")
AssertTrue(optionsData->categoryList->ax = tiko_ActiveDialog->x + optionsData->categoryList->x, "dragged controls retain their parent-relative coordinates")
tiko_ActiveDialog->x = originalDialogX
tiko_ActiveDialog->y = originalDialogY
input_MockMouse(-10, -10, 0)
Dim As Integer originalIndent = tiko_IndentWidth
Dim As Integer originalFontSize = tiko_EditorFontSize
Dim As Integer originalSpacing = tiko_EditorLineSpacing
Dim As String originalCompilerSwitches = tiko_GlobalCompilerOptions
Dim As String originalHelpPath = tiko_ConfiguredHelpPath
Dim As String originalKeywords(0 To TIKO_KEYWORD_LIST_COUNT - 1)
For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
    originalKeywords(listIndex) = tiko_KeywordLists(listIndex)
Next listIndex
For pageIndex As Integer = 0 To UBound(optionsData->optionPages)
    Cast(ListBoxData Ptr, optionsData->categoryList->data)->selected_index = pageIndex
    dialogSmoke_Capture("options-" & LTrim(Str(pageIndex)))
    AssertTrue(optionsData->optionPages(pageIndex)->visible <> 0, "selected option page is visible")
Next pageIndex
AssertTrue(Cast(ListBoxData Ptr, optionsData->editorFontList->data)->dropdown_style <> 0, "font selection uses a dropdown")
AssertTrue(Cast(ListBoxData Ptr, optionsData->keywordCaseList->data)->dropdown_style <> 0, "keyword case uses a dropdown")
AssertTrue(Cast(TextBoxData Ptr, optionsData->keywordEditors(1)->data)->cursor_pos = 0, "keyword pages start at the beginning")
AssertTrue(tiko_CompilerCandidateCount > 0, "discover a compiler in the toolchain folders or PATH")
AssertTrue(optionsData->helpPathBox->y + optionsData->helpPathBox->h <= optionsData->optionPages(TIKO_ENVIRONMENT_PAGE_COMPILER)->h, "the CHM choice fits above the dialog footer")
textbox_SetText(optionsData->compilerSwitchesText, "-i " & Chr(34) & "unclosed folder", -1)
AssertTrue(tiko_EnvironmentOptionsCommit(tiko_ActiveDialog) = 0 AndAlso tiko_GlobalCompilerOptions = originalCompilerSwitches, "reject invalid global switch quoting without changing preferences")
textbox_SetText(optionsData->compilerSwitchesText, originalCompilerSwitches, -1)
Dim As String invalidHelpPath = Environ("TIKO_TEST_CONFIG") & "/invalid_manual.chm"
Dim As Integer invalidHelpFile = FreeFile
If Open(invalidHelpPath For Output As #invalidHelpFile) = 0 Then
    Print #invalidHelpFile, "ordinary text"
    Close #invalidHelpFile
End If
textbox_SetText(optionsData->helpPathBox, invalidHelpPath, -1)
AssertTrue(tiko_EnvironmentOptionsCommit(tiko_ActiveDialog) = 0 AndAlso tiko_ConfiguredHelpPath = originalHelpPath, "reject a file with a CHM extension but no archive header")
textbox_SetText(optionsData->helpPathBox, optionsData->initialHelpPath, -1)
textbox_SetText(optionsData->indentWidthText, "0", -1)
AssertTrue(tiko_EnvironmentOptionsCommit(tiko_ActiveDialog) = 0, "reject a zero tab width")
AssertTrue(tiko_IndentWidth = originalIndent, "invalid settings leave live preferences unchanged")
textbox_SetText(optionsData->indentWidthText, "3", -1)
textbox_SetText(optionsData->fontSizeText, "12", -1)
textbox_SetText(optionsData->lineSpacingText, "3", -1)
textbox_SetText(optionsData->keywordEditors(0), "cancelled_keyword", -1)
textbox_SetText(optionsData->compilerSwitchesText, "-d CANCELLED_SWITCH=1", -1)
dialogSmoke_Cancel
AssertTrue(tiko_IndentWidth = originalIndent AndAlso tiko_EditorFontSize = originalFontSize AndAlso _
    tiko_EditorLineSpacing = originalSpacing, "Cancel preserves font and indentation preferences")
AssertTrue(tiko_KeywordLists(0) = originalKeywords(0), "Cancel preserves the keyword lookup")
AssertTrue(tiko_GlobalCompilerOptions = originalCompilerSwitches AndAlso tiko_ConfiguredHelpPath = originalHelpPath, "Cancel preserves compiler switches and manual selection")
tiko_OpenEnvironmentOptions
optionsData = tiko_ActiveDialog->data
textbox_SetText(optionsData->indentWidthText, "3", -1)
textbox_SetText(optionsData->fontSizeText, "12", -1)
textbox_SetText(optionsData->lineSpacingText, "3", -1)
Dim As String selectedHelpPath = Environ("TIKO_TEST_CONFIG") & "/selected_manual.chm"
AssertTrue(FileCopy(CurDir & "/settings/help/freebasic_manual.chm", selectedHelpPath) = 0, "prepare a separate manual selection")
textbox_SetText(optionsData->compilerSwitchesText, "-d TIKO_DIALOG_SWITCH=1", -1)
textbox_SetText(optionsData->helpPathBox, selectedHelpPath, -1)
AssertTrue(tiko_EnvironmentOptionsCommit(tiko_ActiveDialog) <> 0, "accept valid font, spacing, and tab settings")
AssertTrue(tiko_IndentWidth = 3 AndAlso tiko_EditorFontSize = 12 AndAlso tiko_EditorLineSpacing = 3, "apply the edited preferences")
optionsData->result = -1
dialogSmoke_Frame
tiko_LoadNativeSettings
AssertTrue(tiko_IndentWidth = 3 AndAlso tiko_EditorFontSize = 12 AndAlso tiko_EditorLineSpacing = 3, "new preferences survive settings reload")
AssertTrue(tiko_GlobalCompilerOptions = "-d TIKO_DIALOG_SWITCH=1" AndAlso _
    tiko_ConfiguredHelpPath = tiko_CompilerAbsolutePath(selectedHelpPath), "compiler switches and manual selection survive settings reload")
tiko_IndentWidth = originalIndent
tiko_EditorFontSize = originalFontSize
tiko_EditorLineSpacing = originalSpacing
tiko_ApplyEditorPreferences

test_Section("global compiler switches")
#If Not Defined(__FB_WIN32__)
Dim As String unixSwitches, windowsSwitches
Dim As String portableSwitches = "-s gui -i " & Chr(34) & "folder -s console" & Chr(34) & " -s console -g"
AssertTrue(tiko_AppendCompilerSwitches(unixSwitches, portableSwitches, 0) <> 0 AndAlso _
    InStr(unixSwitches, "'gui'") = 0 AndAlso InStr(unixSwitches, "'console'") = 0 AndAlso _
    InStr(unixSwitches, "folder -s console") > 0, "Unix subsystem adaptation preserves quoted include arguments")
AssertTrue(tiko_AppendCompilerSwitches(windowsSwitches, portableSwitches, -1) <> 0 AndAlso _
    InStr(windowsSwitches, "'gui'") > 0, "explicit Windows targets retain subsystem options")
#EndIf
Dim As String switchTestSource = Environ("TIKO_TEST_CONFIG") & "/compiler_switch_test.bas"
Dim As Integer switchTestFile = FreeFile
If Open(switchTestSource For Output As #switchTestFile) = 0 Then
    Print #switchTestFile, "#ifndef TIKO_DIALOG_SWITCH"
    Print #switchTestFile, "#error Global compiler switch was not applied"
    Print #switchTestFile, "#endif"
    Print #switchTestFile, "Print " & Chr(34) & "configured switch" & Chr(34)
    Close #switchTestFile
End If
tiko_OpenDocument(switchTestSource)
Dim As Integer savedBeepSetting = tiko_DisableCompileBeep
tiko_DisableCompileBeep = -1
tiko_BuildCurrentDocument(0, 0, "", -1)
For buildWait As Integer = 0 To 800
    tiko_ProcessCommandCompletion
    If tiko_ActiveCommandTask = 0 Then Exit For
    Sleep 5, 1
Next buildWait
AssertTrue(tiko_ActiveCommandTask = 0 AndAlso tiko_BuildResultState = TIKO_BUILD_RESULT_SUCCESS, _
    "a real build receives the global compiler definition: " & tiko_StatusText & " " & tiko_CompilerLogOutput)
If tiko_ActiveCommandTask <> 0 Then tiko_ShutdownCommandWorker
tiko_DisableCompileBeep = savedBeepSetting
tiko_RequestCloseDocument
tiko_OpenDocument("src/tiko_native_dialogs.bi")

test_Section("build configurations")
tiko_OpenBuildProfilesDialog
AssertTrue(tiko_ActiveDialog <> 0, "create Build Configurations")
Dim As TikoBuildProfilesDialogData Ptr buildData = tiko_ActiveDialog->data
dialogSmoke_Capture("build-configurations")
Dim As Integer initialOptionHeight = buildData->optionsList->h
Dim As Integer initialOptionTop = buildData->optionsList->y
dialogSmoke_Click(buildData->compilerToggleButton)
AssertTrue(buildData->compilerPathBox->evis <> 0 AndAlso buildData->optionsList->h < initialOptionHeight, "show the optional compiler override without covering the checklist")
dialogSmoke_Capture("build-configurations-compiler")
dialogSmoke_Click(buildData->compilerToggleButton)
AssertTrue(buildData->compilerPathBox->evis = 0 AndAlso buildData->optionsList->h = initialOptionHeight AndAlso _
    buildData->optionsList->y = initialOptionTop, "collapsing compiler controls restores the checklist")
Dim As Integer movedProfileIndex = buildData->loadedIndex
Dim As String movedProfileId = tiko_BuildProfiles(movedProfileIndex).id
Dim As String originalProfileOrder = tiko_BuildProfiles(0).id
dialogSmoke_Click(gui_FindWidget("tiko_build_profiles_down"))
AssertTrue(buildData->loadedIndex = movedProfileIndex + 1 AndAlso _
    tiko_BuildProfiles(buildData->loadedIndex).id = movedProfileId, "reorder a build without changing its stable ID")
AssertTrue(tiko_BuildProfiles(tiko_ActiveBuildProfileIndex()).id = movedProfileId, "the default build remains selected after reordering")
textbox_SetText(buildData->optionsBox, "-i " & Chr(34) & "folder with spaces" & Chr(34) & " -s console", -1)
tiko_ProcessBuildProfilesDialog(tiko_ActiveDialog)
listbox_SetChecked(buildData->optionsList, 1, -1)
tiko_ProcessBuildProfilesDialog(tiko_ActiveDialog)
Dim As String editedOptions = Cast(TextBoxData Ptr, buildData->optionsBox->data)->text
AssertTrue(InStr(editedOptions, "-s gui") > 0 AndAlso InStr(editedOptions, "-s console") = 0, "subsystem choices replace their previous value")
AssertTrue(InStr(editedOptions, Chr(34) & "folder with spaces" & Chr(34)) > 0, "editing known flags preserves quoted include paths")
dialogSmoke_Cancel
AssertTrue(tiko_BuildProfiles(0).id = originalProfileOrder AndAlso tiko_BuildProfiles(movedProfileIndex).id = movedProfileId, "Cancel restores build order and selections")

test_Section("keyboard shortcuts and user tools")
tiko_OpenKeyboardShortcuts
AssertTrue(tiko_ActiveDialog <> 0, "create Keyboard Shortcuts")
Dim As TikoKeyboardShortcutsDialogData Ptr shortcutsData = tiko_ActiveDialog->data
AssertTrue(Cast(ListBoxData Ptr, shortcutsData->listWidget->data)->column_count = 4, "shortcuts show category, description, defaults, and overrides separately")
dialogSmoke_Capture("keyboard-shortcuts")
dialogSmoke_Cancel
tiko_UserToolCount = 2
tiko_ClearUserTool(tiko_UserTools(0))
tiko_ClearUserTool(tiko_UserTools(1))
tiko_UserTools(0).description = "ASCII Chart"
tiko_UserTools(0).command = "asciichart"
tiko_UserTools(0).key = "1"
tiko_UserTools(0).key_control = -1
tiko_UserTools(0).wait_finish = 0
tiko_UserTools(1).description = "GUI Generator"
tiko_UserTools(1).command = "guigenerator"
tiko_OpenUserToolsDialog
AssertTrue(tiko_ActiveDialog <> 0, "create User Tools")
Dim As TikoUserToolsDialogData Ptr toolsData = tiko_ActiveDialog->data
AssertTrue(Cast(ListBoxData Ptr, toolsData->actionButton->data)->dropdown_style <> 0, "User Tool action is an explicit dropdown choice")
dialogSmoke_Capture("user-tools")
dialogSmoke_Click(gui_FindWidget("tiko_user_tools_folder_browse"))
AssertTrue(toolsData->folderBrowseDialog <> 0, "browse a User Tool working folder")
If toolsData->folderBrowseDialog <> 0 Then
    Dim As FileDialogData Ptr folderData = toolsData->folderBrowseDialog->data
    AssertTrue(folderData->win->ax = (TIKO_INITIAL_WIDTH - folderData->win->w) \ 2 AndAlso _
        folderData->win->ay = (TIKO_INITIAL_HEIGHT - folderData->win->h) \ 2, "nested browse is centered in the viewport")
    Dim As ListBoxData Ptr folderListData = folderData->lst->data
    folderListData->selected_index = -1
    dialogSmoke_Click(folderData->btn_ok)
    AssertTrue(toolsData->folderBrowseDialog = 0 AndAlso _
        Cast(TextBoxData Ptr, toolsData->workingFolderBox->data)->text = CurDir, "folder acceptance edits only the User Tool working directory")
    AssertTrue(gui_IsModalOpen() <> 0 AndAlso tiko_ActiveDialog->visible <> 0, "nested acceptance returns to its modal owner")
End If
dialogSmoke_Click(gui_FindWidget("tiko_user_tools_command_browse"))
If toolsData->commandBrowseDialog <> 0 Then
    Dim As FileDialogData Ptr browseData = toolsData->commandBrowseDialog->data
    dialogSmoke_Click(browseData->btn_cancel)
    AssertTrue(toolsData->commandBrowseDialog = 0 AndAlso _
        Cast(TextBoxData Ptr, toolsData->commandBox->data)->text = "asciichart", "cancelled nested browse preserves the command")
End If
dialogSmoke_Cancel

test_Section("project options and About")
Dim As Integer previousDocumentCount = tiko_DocumentCount
Dim As String previousSourcePath = tiko_Documents(tiko_ActiveDocument).path
tiko_NewProject
AssertTrue(tiko_ActiveDialog <> 0 AndAlso tiko_ProjectActive = 0, "New Project opens a dialog before switching workspaces")
Dim As TikoProjectOptionsData Ptr newProjectData = tiko_ActiveDialog->data
textbox_SetText(newProjectData->projectPathBox, "project_test", -1)
Cast(CheckBoxData Ptr, newProjectData->createResourceCheck->data)->checked = -1
dialogSmoke_Capture("new-project")
dialogSmoke_Cancel
AssertTrue(tiko_DocumentCount = previousDocumentCount AndAlso tiko_Documents(tiko_ActiveDocument).path = previousSourcePath, "Cancel preserves the previous workspace")
tiko_ProjectActive = -1
tiko_ProjectName = "New Project"
tiko_ProjectPath = Environ("TIKO_TEST_CONFIG") & "/preview.tiko"
tiko_OpenProjectOptions
AssertTrue(tiko_ActiveDialog <> 0, "create Project Options")
dialogSmoke_Capture("project-options")
dialogSmoke_Cancel
tiko_ProjectActive = 0
tiko_ProjectPath = ""
tiko_ProjectName = ""
tiko_NewProject
newProjectData = tiko_ActiveDialog->data
Dim As String newFolder = Environ("TIKO_TEST_CONFIG") & "/wizard_" & LTrim(Str(Int(Timer * 1000)))
textbox_SetText(newProjectData->projectPathBox, newFolder, -1)
Cast(CheckBoxData Ptr, newProjectData->createResourceCheck->data)->checked = -1
AssertTrue(tiko_ProjectOptionsCommit(tiko_ActiveDialog) <> 0, "create a new project with resource templates")
AssertTrue(tiko_NativeFileExists(newFolder & "/resource.rc") <> 0 AndAlso _
    tiko_NativeFileExists(newFolder & "/manifest.xml") <> 0, "copy both project templates")
Dim As String createdProjectFilename = tiko_ProjectPath
AssertTrue(tiko_ProjectActive <> 0 AndAlso tiko_ProjectManifestEnabled <> 0, "load the created project and its resource preference")
AssertTrue(tiko_CreateNewProjectFiles(newFolder, "", "", 0) = 0 AndAlso _
    tiko_ProjectPath = createdProjectFilename, "existing projects cannot be overwritten by the wizard")
Dim As String resourceBefore, resourceAfter, resourceError
Dim As Integer resourceEncoding, resourceLineEnding
AssertTrue(tiko_ReadFile(newFolder & "/resource.rc", resourceBefore, resourceError, resourceEncoding, resourceLineEnding) <> 0, "read generated resources")
AssertTrue(tiko_EnsureProjectResources(createdProjectFilename) <> 0, "existing resource templates can be reused")
AssertTrue(tiko_ReadFile(newFolder & "/resource.rc", resourceAfter, resourceError, resourceEncoding, resourceLineEnding) <> 0 AndAlso _
    resourceBefore = resourceAfter, "resource creation preserves existing file contents")
newProjectData->result = -1
dialogSmoke_Frame
tiko_CloseProject
tiko_OpenDocument("src/tiko_native_dialogs.bi")
tiko_ShowHelp(TIKO_HELP_ABOUT)
AssertTrue(tiko_AboutRoot <> 0 AndAlso gui_IsModalOpen() <> 0, "About uses its own compact dialog")
dialogSmoke_Capture("about")
AssertTrue(gui_FindWidget("tiko_about_logo") <> 0, "About loads the original Tiko logo")
Dim As Widget Ptr aboutLogo = gui_FindWidget("tiko_about_logo")
If aboutLogo <> 0 Then _
    AssertTrue(Cast(RasterImage Ptr, aboutLogo->data)->width = 96, "About scales the logo to the reference size")
dialogSmoke_Key(KEY_ESCAPE)
AssertTrue(tiko_AboutRoot->visible = 0 AndAlso gui_IsModalOpen() = 0, "Escape closes About and releases modal input")
tiko_ShowHelp(TIKO_HELP_EDITOR)
dialogSmoke_Capture("editor-help")
AssertTrue(tiko_HelpText->appearance <> 0 AndAlso tiko_HelpText->appearance->bg_widget = RGB(255, 255, 255), "help retains a white reading surface in the dark theme")
Dim As RtfViewData Ptr helpRtfData = tiko_HelpText->data
AssertTrue(tiko_HelpWindow->w = TIKO_HELP_WINDOW_WIDTH AndAlso tiko_HelpTopicList->w = TIKO_HELP_TOPIC_WIDTH, "help uses the reference window and topic-column dimensions")
AssertTrue(helpRtfData->runs(0).font_id = BACKEND_FONT_CASCADIA_MONO AndAlso helpRtfData->runs(0).font_percent = 100, "the actual help topic retains its declared monospace type size")
AssertTrue(helpRtfData->runs(0).bold <> 0 AndAlso helpRtfData->runs(1).bold = 0, "the actual help topic separates its heading from regular body text")
For helpTopicIndex As Integer = 0 To tiko_HelpTopicCount - 1
    tiko_HelpSetTopic(helpTopicIndex)
    dialogSmoke_Frame
    AssertTrue(rtfview_GetError(tiko_HelpText) = "", "parse and lay out bundled help topic " & tiko_HelpTopics(helpTopicIndex).title)
Next helpTopicIndex
tiko_HelpSelectTopic(0)
tiko_HelpSetTopic(0)
tiko_CloseHelpWindow
Dim As String selectedManualError
tiko_HelpLoadChmIndex(selectedManualError)
tiko_ShowHelp(TIKO_HELP_FREEBASIC)
AssertTrue(tiko_HelpArchive <> 0 AndAlso tiko_CompilerPathSame(tiko_HelpArchivePath, selectedHelpPath) <> 0, _
    "FreeBASIC Help opens the selected CHM archive: " & tiko_ConfiguredHelpPath & " " & tiko_HelpArchivePath & " " & selectedManualError)
If tiko_HelpArchive <> 0 Then
    Dim As Integer verifiedLogicalOffset
    Dim As String lateTopic, lateTopicError
    For archiveIndex As Integer = 0 To tiko_HelpArchive->entryCount - 1
        Dim As ChmArchiveEntry Ptr archiveEntry = @tiko_HelpArchive->entries(archiveIndex)
        If archiveEntry->sectionIndex = 1 AndAlso archiveEntry->offset > tiko_HelpArchive->fileLength AndAlso _
           Right(archiveEntry->nameText, 5) = ".html" Then
            verifiedLogicalOffset = chmarchive_ReadFile(tiko_HelpArchive, archiveEntry->nameText, lateTopic, lateTopicError)
            Exit For
        End If
    Next archiveIndex
    AssertTrue(verifiedLogicalOffset <> 0 AndAlso lateTopic <> "", "read a compressed topic whose logical offset exceeds the physical archive length: " & lateTopicError)
End If
tiko_CloseHelpWindow
If tiko_HtmlHelpText <> 0 Then htmlview_SetHtml(tiko_HtmlHelpText, "")
If tiko_HelpArchive <> 0 Then chmarchive_Close(tiko_HelpArchive)
tiko_HelpArchive = 0
tiko_HelpArchivePath = ""
tiko_HelpLoadedMode = -1
tiko_GlobalCompilerOptions = originalCompilerSwitches
tiko_ConfiguredHelpPath = originalHelpPath

Dim As String savedThemeFilename = tiko_ThemeFilename
For themeIndex As Integer = 0 To tiko_ThemeCount() - 1
    If InStr(LCase(tiko_ThemeName(themeIndex)), "light") > 0 Then
        tiko_ThemeFilename = tiko_ThemeCatalogFilename(themeIndex)
        tiko_LoadConfiguredTheme
        dialogSmoke_Capture("main-light")
        Exit For
    End If
Next themeIndex
tiko_ThemeFilename = savedThemeFilename
If tiko_HelpArchive <> 0 Then chmarchive_Close(tiko_HelpArchive)
tiko_HelpArchive = 0
gui_ResetForTest
backend_Exit
Screen 0
test_Summary

' end of tiko_dialog_smoke.bas
