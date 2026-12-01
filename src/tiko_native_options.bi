/'
    Project: Tiko Editor Native Options
    -----------------------------------

    File: tiko_native_options.bi

    Purpose:

        Expose the native editor's editor, build, and workspace preferences.

    Responsibilities:

        - show and commit editor behavior, build, workspace, and exit settings
        - preserve the existing native options when a dialog is canceled

    This file intentionally does NOT contain:

        - Windows-only option pages or compiler toolchain discovery
        - project compiler options
        - general widget rendering or platform-specific behavior
'/ 

#pragma once

Type TikoEnvironmentOptionsData
    As Widget Ptr windowWidget
    As Widget Ptr categoryList
    As Widget Ptr optionPages(0 To 8)
    As Widget Ptr restoreWorkspaceCheck
    As Widget Ptr askBeforeExitCheck
    As Widget Ptr multipleInstancesCheck
    As Widget Ptr compactMenusCheck
    As Widget Ptr checkUpdatesCheck
    As Widget Ptr disableCompileBeepCheck
    As Widget Ptr runViaTerminalCheck
    As Widget Ptr compileAutoSaveCheck
    As Widget Ptr autoIndentCheck
    As Widget Ptr forNextVariableCheck
    As Widget Ptr tabIndentSpacesCheck
    As Widget Ptr characterAutoCompleteCheck
    As Widget Ptr autoCompleteCheck
    As Widget Ptr codeTipsCheck
    As Widget Ptr syntaxHighlightingCheck
    As Widget Ptr lineNumberingCheck
    As Widget Ptr currentLineHighlightCheck
    As Widget Ptr editorMarginCheck
    As Widget Ptr foldMarginCheck
    As Widget Ptr confineCaretCheck
    As Widget Ptr indentGuidesCheck
    As Widget Ptr rightEdgeCheck
    As Widget Ptr compilerIncludePathsText
    As Widget Ptr compilerSwitchesText, helpPathBox, helpBrowseDialog
    As String initialHelpPath
    As Widget Ptr braceHighlightCheck
    As Widget Ptr occurrenceHighlightCheck
    As Widget Ptr positionMiddleCheck
    As Widget Ptr clickToggleBreakpointCheck
    As Widget Ptr rightEdgeColumnText
    As Widget Ptr keywordCaseList
    As Widget Ptr localizationPage
    As Widget Ptr themeList
    As Widget Ptr editorFontList
    As Widget Ptr indentWidthText
    As Widget Ptr fontSizeText
    As Widget Ptr lineSpacingText
    As Widget Ptr compilerList
    As Widget Ptr compilerPathBox
    As Widget Ptr compilerBrowseDialog
    As Widget Ptr keywordEditors(0 To TIKO_KEYWORD_LIST_COUNT - 1)
    As Integer lastCompilerSelection
    As Integer selectedPage
    As Integer result
End Type

Const TIKO_ENVIRONMENT_PAGE_GENERAL As Integer = 0
Const TIKO_ENVIRONMENT_PAGE_EDITOR As Integer = 1
Const TIKO_ENVIRONMENT_PAGE_COMPLETION As Integer = 2
Const TIKO_ENVIRONMENT_PAGE_THEMES As Integer = 3
Const TIKO_ENVIRONMENT_PAGE_COMPILER As Integer = 4
Const TIKO_ENVIRONMENT_PAGE_LOCALIZATION As Integer = 5
Const TIKO_ENVIRONMENT_PAGE_FREEBASIC_KEYWORDS As Integer = 6
Const TIKO_ENVIRONMENT_PAGE_WINAPI_KEYWORDS As Integer = 7
Const TIKO_ENVIRONMENT_PAGE_EXTRA_KEYWORDS As Integer = 8

Declare Sub tiko_EnvironmentOptionsUpdate(ByVal w As Widget Ptr)

Private Function tiko_EnvironmentOptionsParseNumber( _
    ByVal textValue As String, ByVal minimumValue As Integer, _
    ByVal maximumValue As Integer, ByRef resultValue As Integer _
) As Integer

    If Len(textValue) < 1 OrElse Len(textValue) > 3 Then Return 0
    resultValue = 0
    For characterIndex As Integer = 1 To Len(textValue)
        Dim As Integer characterCode = Asc(Mid(textValue, characterIndex, 1))
        If characterCode < 48 OrElse characterCode > 57 Then Return 0
        resultValue = resultValue * 10 + characterCode - 48
    Next characterIndex
    If resultValue < minimumValue OrElse resultValue > maximumValue Then Return 0
    Return -1

End Function


Private Function tiko_EnvironmentOptionsAddLabel( _
    ByVal parentWidget As Widget Ptr, ByVal widgetName As String, _
    ByVal caption As String, ByVal x As Integer, ByVal y As Integer, _
    ByVal textColor As ULong _
) As Widget Ptr

    Dim As Widget Ptr childWidget = label_Create( _
        widgetName, tiko_TranslateUI(caption), x, y, textColor _
    )

    If childWidget = 0 Then Return 0
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, parentWidget)
    Return childWidget

End Function


Private Function tiko_EnvironmentOptionsAddCheckbox( _
    ByVal parentWidget As Widget Ptr, ByVal widgetName As String, _
    ByVal caption As String, ByVal x As Integer, ByVal y As Integer, _
    ByVal isChecked As Integer _
) As Widget Ptr

    Dim As Widget Ptr childWidget = checkbox_Create( _
        widgetName, tiko_TranslateUI(caption), x, y, isChecked _
    )

    If childWidget = 0 Then Return 0
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, parentWidget)
    Return childWidget

End Function


Private Function tiko_EditorFontOptionIndex( _
    ByVal fontId As Integer _
) As Integer

    Select Case fontId
    Case BACKEND_FONT_ARIAL_10_REGULAR
        Return 1
    Case BACKEND_FONT_CASCADIA_MONO
        If backend_IsFontAvailable(BACKEND_FONT_CASCADIA_MONO) <> 0 Then _
            Return 2
    Case BACKEND_FONT_TERMINAL
        If backend_IsFontAvailable(BACKEND_FONT_TERMINAL) <> 0 Then
            Return 2 + IIf( _
                backend_IsFontAvailable(BACKEND_FONT_CASCADIA_MONO) <> 0, _
                1, 0 _
            )
        End If
    End Select

    Return 0

End Function


Private Function tiko_EditorFontOptionId( _
    ByVal optionIndex As Integer _
) As Integer

    Dim As Integer nextOptionIndex = 2

    If optionIndex = 0 Then Return BACKEND_FONT_DEFAULT
    If optionIndex = 1 Then Return BACKEND_FONT_ARIAL_10_REGULAR

    If backend_IsFontAvailable(BACKEND_FONT_CASCADIA_MONO) <> 0 Then
        If optionIndex = nextOptionIndex Then _
            Return BACKEND_FONT_CASCADIA_MONO
        nextOptionIndex += 1
    End If

    If backend_IsFontAvailable(BACKEND_FONT_TERMINAL) <> 0 AndAlso _
       optionIndex = nextOptionIndex Then Return BACKEND_FONT_TERMINAL

    Return -1

End Function


Private Function tiko_EnvironmentOptionsRoot( _
    ByVal w As Widget Ptr _
) As Widget Ptr

    Dim As Widget Ptr current = w
    While current <> 0
        If current->parent = 0 Then Return current
        current = current->parent
    Wend
    Return 0

End Function


Private Sub tiko_EnvironmentOptionsDestroy(ByVal w As Widget Ptr)

    If w <> 0 AndAlso w->data <> 0 Then _
        Delete Cast(TikoEnvironmentOptionsData Ptr, w->data)

End Sub


Private Sub tiko_EnvironmentOptionsCancel(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_EnvironmentOptionsRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoEnvironmentOptionsData Ptr, root->data)->result = -1

End Sub


Private Sub tiko_EnvironmentOptionsAccept(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_EnvironmentOptionsRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoEnvironmentOptionsData Ptr, root->data)->result = 1

End Sub


Private Sub tiko_EnvironmentOptionsOpenKeywords(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_EnvironmentOptionsRoot(w)
    Dim As TikoEnvironmentOptionsData Ptr dialogData

    If root = 0 OrElse root->data = 0 Then Exit Sub
    dialogData = Cast(TikoEnvironmentOptionsData Ptr, root->data)
    If dialogData->selectedPage < TIKO_ENVIRONMENT_PAGE_FREEBASIC_KEYWORDS OrElse _
       dialogData->selectedPage > TIKO_ENVIRONMENT_PAGE_EXTRA_KEYWORDS Then _
        Exit Sub
    dialogData->result = 10 + dialogData->selectedPage - _
        TIKO_ENVIRONMENT_PAGE_FREEBASIC_KEYWORDS

End Sub


Private Sub tiko_EnvironmentOptionsOpenCompiler(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_EnvironmentOptionsRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoEnvironmentOptionsData Ptr, root->data)->result = 3

End Sub

Private Sub tiko_EnvironmentOptionsBrowseCompiler(ByVal w As Widget Ptr)
    Dim As Widget Ptr root = tiko_EnvironmentOptionsRoot(w)
    If root = 0 OrElse root->data = 0 Then Exit Sub
    Dim As TikoEnvironmentOptionsData Ptr dialogData = root->data
    If dialogData->compilerBrowseDialog <> 0 OrElse dialogData->helpBrowseDialog <> 0 Then Exit Sub
    dialogData->compilerBrowseDialog = tiko_DialogBrowseFile(root, CurDir)
End Sub

Private Sub tiko_EnvironmentOptionsBrowseHelp(ByVal w As Widget Ptr)
    Dim As Widget Ptr root = tiko_EnvironmentOptionsRoot(w)
    If root = 0 OrElse root->data = 0 Then Exit Sub
    Dim As TikoEnvironmentOptionsData Ptr dialogData = root->data
    If dialogData->compilerBrowseDialog <> 0 OrElse dialogData->helpBrowseDialog <> 0 Then Exit Sub
    dialogData->helpBrowseDialog = tiko_DialogBrowseFile(root, CurDir)
End Sub

Private Sub tiko_EnvironmentOptionsSelectCompilerPath(ByVal dialogData As TikoEnvironmentOptionsData Ptr)
    Dim As String compilerPath = Cast(TextBoxData Ptr, dialogData->compilerPathBox->data)->text
    Dim As ListBoxData Ptr listData = dialogData->compilerList->data
    Dim As Integer selectedIndex
    If compilerPath <> "" Then
        selectedIndex = -1
        For itemIndex As Integer = 1 To listData->item_count - 1
            If tiko_CompilerPathSame(listData->items(itemIndex), compilerPath) <> 0 Then
                selectedIndex = itemIndex
                Exit For
            End If
        Next itemIndex
        If selectedIndex < 0 AndAlso listData->item_count < LISTBOX_MAX_ITEMS Then
            selectedIndex = listData->item_count
            listbox_AddItem(dialogData->compilerList, compilerPath)
        End If
    End If
    listData->selected_index = selectedIndex
    dialogData->lastCompilerSelection = selectedIndex
End Sub


Private Sub tiko_EnvironmentOptionsEditTheme(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_EnvironmentOptionsRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoEnvironmentOptionsData Ptr, root->data)->result = 4

End Sub


Private Sub tiko_EnvironmentOptionsPageRender(ByVal w As Widget Ptr)

    backend_Rect(w->ax, w->ay, w->w, 28, RGB(255, 255, 255), 0)
    backend_Line(w->ax, w->ay, w->ax + w->w - 1, w->ay, RGB(210, 210, 210))

End Sub


Private Function tiko_EnvironmentOptionsAddText( _
    ByVal parentWidget As Widget Ptr, ByVal widgetName As String, _
    ByVal textValue As String, ByVal x As Integer, ByVal y As Integer, _
    ByVal widgetWidth As Integer, ByVal widgetHeight As Integer, _
    ByVal maximumBytes As Integer, ByVal multiline As Integer = 0, _
    ByVal wordwrap As Integer = 0 _
) As Widget Ptr

    Dim As Widget Ptr childWidget = textbox_Create( _
        widgetName, textValue, x, y, widgetWidth, widgetHeight, _
        multiline, wordwrap, IIf(multiline <> 0, TEXTBOX_SCROLLBAR_AUTO, TEXTBOX_SCROLLBAR_NONE) _
    )
    If childWidget = 0 Then Return 0
    textbox_SetMaxTextBytes(childWidget, maximumBytes)
    If multiline <> 0 Then
        Dim As TextBoxData Ptr textData = childWidget->data
        textData->cursor_pos = 0
        textData->sel_start = 0
        textData->sel_end = 0
        textData->selection_anchor = 0
    End If
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, parentWidget)
    Return childWidget

End Function


Private Function tiko_EnvironmentOptionsAddList( _
    ByVal parentWidget As Widget Ptr, ByVal widgetName As String, _
    ByVal x As Integer, ByVal y As Integer, _
    ByVal widgetWidth As Integer, ByVal widgetHeight As Integer _
) As Widget Ptr

    Dim As Widget Ptr childWidget = listbox_Create( _
        widgetName, x, y, widgetWidth, widgetHeight _
    )
    If childWidget = 0 Then Return 0
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, parentWidget)
    Return childWidget

End Function


Private Function tiko_EnvironmentOptionsCreatePage( _
    ByVal parentWidget As Widget Ptr, ByVal widgetName As String, _
    ByVal title As String, ByVal pageW As Integer, _
    ByVal pageH As Integer, ByVal isVisible As Integer _
) As Widget Ptr

    Dim As Widget Ptr pageWidget = New Widget
    If pageWidget = 0 Then Return 0

    pageWidget->name = widgetName
    pageWidget->x = 220
    pageWidget->y = 34
    pageWidget->w = pageW
    pageWidget->h = pageH
    pageWidget->visible = isVisible
    pageWidget->enabled = -1
    pageWidget->render = @tiko_EnvironmentOptionsPageRender
    pageWidget->update = 0
    pageWidget->cancel_input = 0
    pageWidget->destroy = 0
    pageWidget->data = 0
    gui_AddGeneratedWidget(pageWidget)
    gui_SetParent(pageWidget, parentWidget)

    If tiko_EnvironmentOptionsAddLabel( _
        pageWidget, widgetName & "_heading", title, 8, 7, RGB(0, 0, 128) _
    ) = 0 Then Return 0

    label_SetFont(gui_FindWidget(widgetName & "_heading"), BACKEND_FONT_ARIAL_12_BOLD)
    label_SetFontScalePercent(gui_FindWidget(widgetName & "_heading"), 100)
    Return pageWidget

End Function


Private Function tiko_EnvironmentOptionsParseColumn( _
    ByRef textValue As Const String, ByRef columnNumber As Integer _
) As Integer

    Dim As Integer characterCode

    If Len(textValue) < 1 OrElse Len(textValue) > 3 Then Return 0
    columnNumber = 0
    For characterIndex As Integer = 1 To Len(textValue)
        characterCode = Asc(Mid(textValue, characterIndex, 1))
        If characterCode < 48 OrElse characterCode > 57 Then Return 0
        columnNumber = columnNumber * 10 + characterCode - 48
    Next characterIndex
    If columnNumber < 1 OrElse columnNumber > 512 Then Return 0
    Return -1

End Function


Private Function tiko_EnvironmentOptionsCreate( _
    ByVal initialPage As Integer _
) As Widget Ptr

    Dim As Integer dialogHeight = 500
    Dim As Integer dialogWidth = 640
    Dim As Integer screenHeight, screenWidth
    Dim As Integer pageWidth, pageHeight
    Dim As Widget Ptr childWidget, pageWidget
    Dim As Widget Ptr root = New Widget
    Dim As TikoEnvironmentOptionsData Ptr dialogData = New TikoEnvironmentOptionsData
    Dim As String pageNames(0 To 8) = { _
        "general", "editor", "completion", "themes", "compiler", _
        "localization", "freebasic_keywords", "winapi_keywords", "extra_keywords" _
    }
    Dim As String pageTitles(0 To 8) = { _
        "General Options", "Code Editor", "Code Editor", "Themes and Fonts", _
        "Compiler Setup", "Localization", "FreeBASIC Keywords", _
        "Windows API Keywords", "Extra Keywords" _
    }

    If initialPage < LBound(pageTitles) OrElse _
       initialPage > UBound(pageTitles) Then _
        initialPage = TIKO_ENVIRONMENT_PAGE_GENERAL

    If root = 0 OrElse dialogData = 0 Then
        If root <> 0 Then Delete root
        If dialogData <> 0 Then Delete dialogData
        Return 0
    End If

    backend_GetSize screenWidth, screenHeight
    If dialogWidth > screenWidth - 16 Then dialogWidth = screenWidth - 16
    If dialogHeight > screenHeight - 16 Then dialogHeight = screenHeight - 16
    If dialogWidth < 560 Then dialogWidth = 560
    If dialogHeight < 440 Then dialogHeight = 440
    pageWidth = dialogWidth - 232
    pageHeight = dialogHeight - 100

    root->name = "tiko_environment_options_root"
    root->x = (screenWidth - dialogWidth) \ 2
    root->y = (screenHeight - dialogHeight) \ 2
    root->w = dialogWidth
    root->h = dialogHeight
    root->visible = -1
    root->enabled = -1
    root->data = dialogData
    root->destroy = @tiko_EnvironmentOptionsDestroy
    root->update = @tiko_EnvironmentOptionsUpdate
    dialogData->selectedPage = initialPage
    dialogData->lastCompilerSelection = -1
    gui_AddWidget(root)

    dialogData->windowWidget = tiko_CreateDialogWindow( _
        "tiko_environment_options_window", tiko_TranslateUIKey("Environment Options", 113), _
        0, 0, dialogWidth, dialogHeight _
    )
    If dialogData->windowWidget = 0 Then Goto create_failed
    subwindow_SetCloseHandler(dialogData->windowWidget, @tiko_EnvironmentOptionsCancel)
    gui_AddGeneratedWidget(dialogData->windowWidget)
    gui_SetParent(dialogData->windowWidget, root)

    dialogData->categoryList = tiko_EnvironmentOptionsAddList( _
        dialogData->windowWidget, "tiko_environment_options_categories", _
        12, 34, 202, dialogHeight - 100 _
    )
    If dialogData->categoryList = 0 Then Goto create_failed
    listbox_SetNavigationStyle(dialogData->categoryList)
    For pageIndex As Integer = 0 To UBound(dialogData->optionPages)
        listbox_AddItem(dialogData->categoryList, tiko_TranslateUI(pageTitles(pageIndex)))
        dialogData->optionPages(pageIndex) = tiko_EnvironmentOptionsCreatePage( _
            dialogData->windowWidget, "tiko_environment_options_page_" & pageNames(pageIndex), _
            pageTitles(pageIndex), pageWidth, pageHeight, _
            IIf(pageIndex = initialPage, -1, 0) _
        )
        If dialogData->optionPages(pageIndex) = 0 Then Goto create_failed
    Next pageIndex
    Cast(ListBoxData Ptr, dialogData->categoryList->data)->selected_index = _
        initialPage

    pageWidget = dialogData->optionPages(TIKO_ENVIRONMENT_PAGE_GENERAL)
    dialogData->multipleInstancesCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_multiple_instances_option", "Allow multiple instances", _
        8, 44, tiko_MultipleInstancesEnabled _
    )
    dialogData->compileAutoSaveCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_compile_autosave_option", "Autosave files before compiling", _
        8, 66, tiko_CompileAutoSaveEnabled _
    )
    dialogData->askBeforeExitCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_ask_before_exit_option", "Ask before exiting the editor", _
        8, 88, tiko_AskBeforeExitEnabled _
    )
    dialogData->restoreWorkspaceCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_restore_workspace_option", "Restore previous session/project files on startup", _
        8, 110, tiko_RestoreWorkspaceEnabled _
    )
    dialogData->compactMenusCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_compact_menus_option", "Use Compact Menu Interface", _
        8, 132, tiko_CompactMenusEnabled _
    )
    dialogData->checkUpdatesCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_check_updates_option", "Check for Updates", _
        8, 154, tiko_CheckUpdatesEnabled _
    )
    If dialogData->multipleInstancesCheck = 0 OrElse dialogData->compileAutoSaveCheck = 0 OrElse _
       dialogData->askBeforeExitCheck = 0 OrElse dialogData->restoreWorkspaceCheck = 0 OrElse _
       dialogData->compactMenusCheck = 0 OrElse _
       dialogData->checkUpdatesCheck = 0 Then Goto create_failed

    pageWidget = dialogData->optionPages(TIKO_ENVIRONMENT_PAGE_EDITOR)
    dialogData->syntaxHighlightingCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_syntax_highlighting_option", "Syntax highlighting", 8, 44, tiko_SyntaxHighlightingEnabled)
    dialogData->confineCaretCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_confine_caret_option", "Confine caret to line text", 8, 64, tiko_ConfineCaretEnabled)
    dialogData->currentLineHighlightCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_current_line_highlight_option", "Highlight current line", 8, 84, tiko_CurrentLineHighlightEnabled)
    dialogData->tabIndentSpacesCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_tab_indent_spaces_option", "Treat Tab as spaces", 8, 104, tiko_TabIndentSpacesEnabled)
    dialogData->editorMarginCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_editor_margin_option", "Show left margin", 8, 124, tiko_EditorMarginEnabled)
    dialogData->foldMarginCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_fold_margin_option", "Show fold margin", 8, 144, tiko_FoldMarginEnabled)
    dialogData->lineNumberingCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_line_numbering_option", "Show line numbers", 8, 164, tiko_LineNumberingEnabled)
    dialogData->indentGuidesCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_indent_guides_option", "Show indentation guides", 8, 184, tiko_IndentGuidesEnabled)
    dialogData->rightEdgeCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_right_edge_option", "Show edge margin", 8, 204, tiko_RightEdgeEnabled)
    If tiko_EnvironmentOptionsAddLabel(pageWidget, "tiko_right_edge_column_label", _
        "Position", 26, 230, RGB(0, 0, 0)) = 0 Then Goto create_failed
    dialogData->rightEdgeColumnText = tiko_EnvironmentOptionsAddText( _
        pageWidget, "tiko_right_edge_column_option", LTrim(Str(tiko_RightEdgeColumn)), _
        80, 224, 48, 24, 3 _
    )
    dialogData->positionMiddleCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_position_searches_middle_option", "Position searches to middle of screen", _
        8, 260, tiko_PositionMiddle)
    dialogData->clickToggleBreakpointCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_click_toggle_breakpoint_option", "Margin click toggles Breakpoint rather than Bookmark", _
        8, 280, tiko_ClickToggleBreakpoint)
    If dialogData->syntaxHighlightingCheck = 0 OrElse dialogData->confineCaretCheck = 0 OrElse _
       dialogData->currentLineHighlightCheck = 0 OrElse dialogData->tabIndentSpacesCheck = 0 OrElse _
       dialogData->editorMarginCheck = 0 OrElse dialogData->foldMarginCheck = 0 OrElse _
       dialogData->lineNumberingCheck = 0 OrElse dialogData->indentGuidesCheck = 0 OrElse _
       dialogData->rightEdgeCheck = 0 OrElse dialogData->rightEdgeColumnText = 0 OrElse _
       dialogData->positionMiddleCheck = 0 OrElse dialogData->clickToggleBreakpointCheck = 0 Then Goto create_failed
    If tiko_EnvironmentOptionsAddLabel(pageWidget, "tiko_tab_size_label", "Tab Size", _
        8, pageHeight - 44, RGB(0, 0, 0)) = 0 Then Goto create_failed
    dialogData->indentWidthText = tiko_EnvironmentOptionsAddText( _
        pageWidget, "tiko_tab_size_option", LTrim(Str(tiko_IndentWidth)), _
        8, pageHeight - 26, 46, 24, 2 _
    )
    If dialogData->indentWidthText = 0 Then Goto create_failed
    If tiko_EnvironmentOptionsAddLabel(pageWidget, "tiko_keyword_case_label", "Case", _
        pageWidth - 178, pageHeight - 44, RGB(0, 0, 0)) = 0 Then Goto create_failed
    dialogData->keywordCaseList = tiko_EnvironmentOptionsAddList( _
        pageWidget, "tiko_keyword_case_option", pageWidth - 178, pageHeight - 26, 170, 24)
    If dialogData->keywordCaseList = 0 Then Goto create_failed
    listbox_SetDropdownStyle(dialogData->keywordCaseList)
    listbox_AddItem(dialogData->keywordCaseList, tiko_TranslateUI("Lower Case"))
    listbox_AddItem(dialogData->keywordCaseList, tiko_TranslateUI("Upper Case"))
    listbox_AddItem(dialogData->keywordCaseList, tiko_TranslateUI("Mixed Case"))
    listbox_AddItem(dialogData->keywordCaseList, tiko_TranslateUI("Original Case"))
    Cast(ListBoxData Ptr, dialogData->keywordCaseList->data)->selected_index = tiko_KeywordCase

    pageWidget = dialogData->optionPages(TIKO_ENVIRONMENT_PAGE_COMPLETION)
    dialogData->codeTipsCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_codetips_option", "Enable CodeTips", 8, 44, tiko_CodeTipsEnabled)
    dialogData->autoCompleteCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_autocomplete_option", "Enable Autocomplete", 8, 66, tiko_AutoCompleteEnabled)
    dialogData->characterAutoCompleteCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_character_autocomplete_option", "Enable Character Autocompletion", 8, 88, tiko_CharacterAutoCompleteEnabled)
    dialogData->autoIndentCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_auto_indent_option", "Enable Auto Indentation", 8, 110, tiko_AutoIndentEnabled)
    dialogData->forNextVariableCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_for_next_variable_option", "Append loop variable to For/Next statement", 26, 132, tiko_ForNextVariableEnabled)
    dialogData->braceHighlightCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_brace_highlight_option", "Enable Brace Highlighting", 8, 154, tiko_BraceHighlightEnabled)
    dialogData->occurrenceHighlightCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_occurrence_highlight_option", "Enable Occurrences Highlighting", 8, 176, tiko_OccurrenceHighlightEnabled)
    If dialogData->codeTipsCheck = 0 OrElse dialogData->autoCompleteCheck = 0 OrElse _
       dialogData->characterAutoCompleteCheck = 0 OrElse dialogData->autoIndentCheck = 0 OrElse _
       dialogData->forNextVariableCheck = 0 OrElse dialogData->braceHighlightCheck = 0 OrElse _
       dialogData->occurrenceHighlightCheck = 0 Then Goto create_failed

    pageWidget = dialogData->optionPages(TIKO_ENVIRONMENT_PAGE_THEMES)
    If tiko_EnvironmentOptionsAddLabel(pageWidget, "tiko_theme_option_label", "Themes:", _
        8, 44, RGB(0, 0, 0)) = 0 Then Goto create_failed
    tiko_ThemeCatalogRefresh
    dialogData->themeList = tiko_EnvironmentOptionsAddList( _
        pageWidget, "tiko_theme_option_list", 8, 62, pageWidth - 16, pageHeight - 164)
    If dialogData->themeList = 0 Then Goto create_failed
    For themeIndex As Integer = 0 To tiko_ThemeCount() - 1
        listbox_AddItem(dialogData->themeList, tiko_ThemeName(themeIndex))
    Next themeIndex
    Cast(ListBoxData Ptr, dialogData->themeList->data)->selected_index = tiko_ThemeSelectedIndex(tiko_ThemeFilename)
    If tiko_CreateDialogGroup(pageWidget, "tiko_editor_font_group", tiko_TranslateUI("Font (applies to all styles)"), _
        8, pageHeight - 96, pageWidth - 16, 92) = 0 Then Goto create_failed
    dialogData->editorFontList = tiko_EnvironmentOptionsAddList( _
        pageWidget, "tiko_editor_font_option", 19, pageHeight - 76, pageWidth - 99, 24)
    If dialogData->editorFontList = 0 Then Goto create_failed
    listbox_SetDropdownStyle(dialogData->editorFontList)
    listbox_AddItem(dialogData->editorFontList, "omaGUI Default")
    listbox_AddItem(dialogData->editorFontList, "Arial 10 Regular")
    If backend_IsFontAvailable(BACKEND_FONT_CASCADIA_MONO) <> 0 Then _
        listbox_AddItem(dialogData->editorFontList, "Cascadia Mono")
    If backend_IsFontAvailable(BACKEND_FONT_TERMINAL) <> 0 Then _
        listbox_AddItem( _
            dialogData->editorFontList, "Terminal (Spleen 8x16)" _
        )
    Cast(ListBoxData Ptr, dialogData->editorFontList->data)->selected_index = tiko_EditorFontOptionIndex(tiko_EditorFontId)
    dialogData->fontSizeText = tiko_EnvironmentOptionsAddText( _
        pageWidget, "tiko_editor_font_size", LTrim(Str(tiko_EditorFontSize)), _
        pageWidth - 68, pageHeight - 76, 48, 24, 2)
    If dialogData->fontSizeText = 0 Then Goto create_failed
    childWidget = button_Create("tiko_theme_editor_open", tiko_TranslateUI("Edit Theme..."), _
        19, pageHeight - 38, 150, 24, @tiko_EnvironmentOptionsEditTheme)
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, pageWidget)
    If tiko_EnvironmentOptionsAddLabel(pageWidget, "tiko_editor_spacing_label", "Extra line spacing:", _
        pageWidth - 183, pageHeight - 32, RGB(0, 0, 0)) = 0 Then Goto create_failed
    dialogData->lineSpacingText = tiko_EnvironmentOptionsAddText( _
        pageWidget, "tiko_editor_line_spacing", LTrim(Str(tiko_EditorLineSpacing)), _
        pageWidth - 68, pageHeight - 38, 48, 24, 2)
    If dialogData->lineSpacingText = 0 Then Goto create_failed

    pageWidget = dialogData->optionPages(TIKO_ENVIRONMENT_PAGE_COMPILER)
    If tiko_EnvironmentOptionsAddLabel(pageWidget, "tiko_compiler_list_label", "Toolchains:", _
        8, 44, RGB(0, 0, 0)) = 0 Then Goto create_failed
    tiko_CompilerCatalogRefresh
    dialogData->compilerList = tiko_EnvironmentOptionsAddList( _
        pageWidget, "tiko_environment_compilers", 8, 62, pageWidth - 16, 124)
    If dialogData->compilerList = 0 Then Goto create_failed
    listbox_AddItem(dialogData->compilerList, tiko_TranslateUI("Automatic (PATH)"))
    For candidateIndex As Integer = 0 To tiko_CompilerCandidateCount - 1
        listbox_AddItem(dialogData->compilerList, tiko_CompilerCandidates(candidateIndex))
    Next candidateIndex
    ' The selected path is retained separately from its display row. A browse
    ' result becomes a normal list choice without adding another permanent row
    ' of controls to the original Compiler Setup layout.
    dialogData->compilerPathBox = tiko_EnvironmentOptionsAddText( _
        pageWidget, "tiko_environment_compiler_path", tiko_ConfiguredCompilerPath, _
        8, 198, pageWidth - 54, 24, TIKO_COMPILER_PATH_LIMIT)
    If dialogData->compilerPathBox = 0 Then Goto create_failed
    dialogData->compilerPathBox->visible = 0
    tiko_EnvironmentOptionsSelectCompilerPath(dialogData)
    childWidget = button_Create("tiko_environment_compiler_browse", "...", _
        pageWidth - 38, 38, 30, 24, @tiko_EnvironmentOptionsBrowseCompiler)
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, pageWidget)

    If tiko_EnvironmentOptionsAddLabel(pageWidget, "tiko_compiler_switches_label", _
        "Additional compiler option switches (optional)", 8, 194, RGB(0, 0, 0)) = 0 Then Goto create_failed
    dialogData->compilerSwitchesText = tiko_EnvironmentOptionsAddText( _
        pageWidget, "tiko_compiler_switches_option", tiko_GlobalCompilerOptions, _
        8, 212, pageWidth - 16, 24, TIKO_MAX_PROJECT_OPTION_BYTES)
    If dialogData->compilerSwitchesText = 0 Then Goto create_failed
    If tiko_EnvironmentOptionsAddLabel(pageWidget, "tiko_compiler_include_paths_label", _
        "Additional include paths (semicolon separated)", 8, 244, RGB(0, 0, 0)) = 0 Then Goto create_failed
    dialogData->compilerIncludePathsText = tiko_EnvironmentOptionsAddText( _
        pageWidget, "tiko_compiler_include_paths_option", tiko_GlobalCompilerIncludePaths, _
        8, 262, pageWidth - 16, 24, TIKO_MAX_COMPILER_INCLUDE_PATHS_BYTES)
    If dialogData->compilerIncludePathsText = 0 Then Goto create_failed
    dialogData->runViaTerminalCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_run_via_terminal_option", "Run compiled programs using command window", _
        8, 294, tiko_RunViaTerminalEnabled)
    dialogData->disableCompileBeepCheck = tiko_EnvironmentOptionsAddCheckbox( _
        pageWidget, "tiko_disable_compile_beep_option", "Disable successful compile sound", _
        8, 316, tiko_DisableCompileBeep)
    If dialogData->runViaTerminalCheck = 0 OrElse dialogData->disableCompileBeepCheck = 0 Then Goto create_failed

    If tiko_EnvironmentOptionsAddLabel(pageWidget, "tiko_compiler_help_label", _
        "FreeBASIC Help file (*.chm)", 8, 350, RGB(0, 0, 0)) = 0 Then Goto create_failed
    dialogData->initialHelpPath = tiko_HelpEffectiveChmPath()
    dialogData->helpPathBox = tiko_EnvironmentOptionsAddText( _
        pageWidget, "tiko_compiler_help_path", dialogData->initialHelpPath, _
        8, 368, pageWidth - 54, 24, TIKO_MAX_STARTUP_ARGUMENT_BYTES)
    If dialogData->helpPathBox = 0 Then Goto create_failed
    textbox_SetCueBanner(dialogData->helpPathBox, tiko_TranslateUI("Bundled FreeBASIC manual"), RGB(128, 128, 128))
    childWidget = button_Create("tiko_environment_help_browse", "...", _
        pageWidth - 38, 368, 30, 24, @tiko_EnvironmentOptionsBrowseHelp)
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, pageWidget)

    pageWidget = dialogData->optionPages(TIKO_ENVIRONMENT_PAGE_LOCALIZATION)
    dialogData->localizationPage = tiko_LocalePageCreate(pageWidget, pageWidth, pageHeight)
    If dialogData->localizationPage = 0 Then Goto create_failed

    ' Each keyword page owns a working buffer. Cancel never changes the lookup.
    For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
        pageWidget = dialogData->optionPages(TIKO_ENVIRONMENT_PAGE_FREEBASIC_KEYWORDS + listIndex)
        dialogData->keywordEditors(listIndex) = tiko_EnvironmentOptionsAddText( _
            pageWidget, "tiko_environment_keyword_editor_" & LTrim(Str(listIndex)), _
            tiko_KeywordLists(listIndex), 8, 40, pageWidth - 16, pageHeight - 42, _
            TIKO_KEYWORD_LIST_MAX_BYTES, -1, -1)
        If dialogData->keywordEditors(listIndex) = 0 Then Goto create_failed
        ' The original keyword pages use 9-point fixed-pitch text. Use a pack
        ' rasterized at that size, with a scaled text fallback if it is missing.
        If backend_IsFontAvailable(BACKEND_FONT_CASCADIA_MONO_9) <> 0 Then
            textbox_SetFont( _
                dialogData->keywordEditors(listIndex), _
                BACKEND_FONT_CASCADIA_MONO_9 _
            )
        Else
            textbox_SetFont( _
                dialogData->keywordEditors(listIndex), _
                BACKEND_FONT_CASCADIA_MONO _
            )
            textbox_SetFontScalePercent( _
                dialogData->keywordEditors(listIndex), 82 _
            )
        End If
    Next listIndex

    childWidget = button_Create("tiko_environment_options_save", tiko_TranslateUI("OK"), _
        dialogWidth - 176, dialogHeight - 42, 72, 26, @tiko_EnvironmentOptionsAccept)
    If childWidget = 0 Then Goto create_failed
    button_SetDefault(childWidget, -1)
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)
    childWidget = button_Create("tiko_environment_options_cancel", tiko_TranslateUI("Cancel"), _
        dialogWidth - 92, dialogHeight - 42, 72, 26, @tiko_EnvironmentOptionsCancel)
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)
    gui_SetFocus(dialogData->categoryList)
    gui_SetCancelAction(gui_FindWidget("tiko_environment_options_cancel"), -1)
    gui_SetModalRoot(root)
    gui_BringToFront(root)
    Return root

create_failed:
    gui_RemoveWidget(root->name)
    Return 0

End Function

Sub tiko_EnvironmentOptionsUpdate(ByVal w As Widget Ptr)

    Dim As Integer selectedPage
    Dim As TikoEnvironmentOptionsData Ptr dialogData

    If w = 0 OrElse w->data = 0 Then Exit Sub
    dialogData = Cast(TikoEnvironmentOptionsData Ptr, w->data)
    Dim As Integer compilerIndex = listbox_GetSelectedIndex(dialogData->compilerList)
    If compilerIndex <> dialogData->lastCompilerSelection Then
        dialogData->lastCompilerSelection = compilerIndex
        If compilerIndex = 0 Then
            textbox_SetText(dialogData->compilerPathBox, "", -1)
        ElseIf compilerIndex > 0 Then
            textbox_SetText(dialogData->compilerPathBox, listbox_GetSelectedItem(dialogData->compilerList), -1)
        End If
    End If
    selectedPage = listbox_GetSelectedIndex(dialogData->categoryList)
    If selectedPage < 0 OrElse _
       selectedPage > UBound(dialogData->optionPages) Then _
        selectedPage = TIKO_ENVIRONMENT_PAGE_GENERAL
    If selectedPage = dialogData->selectedPage Then Exit Sub

    For pageIndex As Integer = 0 To UBound(dialogData->optionPages)
        If dialogData->optionPages(pageIndex) <> 0 Then _
            dialogData->optionPages(pageIndex)->visible = _
                IIf(pageIndex = selectedPage, -1, 0)
    Next pageIndex
    dialogData->selectedPage = selectedPage

End Sub
Sub tiko_ApplyEditorPreferences()

    Dim As Integer gutterWidth = IIf(tiko_EditorMarginEnabled <> 0, 48, 0)
    Dim As Integer fontPointSize = IIf(tiko_EditorFontId = BACKEND_FONT_CASCADIA_MONO, 11, 10)
    Dim As Integer foldGutterWidth = _
        IIf(tiko_FoldMarginEnabled <> 0, TIKO_FOLD_GUTTER_WIDTH, 0)
    Dim As Integer fontBaseSize

    If (tiko_EditorFontId <> BACKEND_FONT_DEFAULT AndAlso _
        tiko_EditorFontId <> BACKEND_FONT_ARIAL_10_REGULAR AndAlso _
        tiko_EditorFontId <> BACKEND_FONT_CASCADIA_MONO AndAlso _
        tiko_EditorFontId <> BACKEND_FONT_TERMINAL) OrElse _
        backend_IsFontAvailable(tiko_EditorFontId) = 0 Then _
        tiko_EditorFontId = BACKEND_FONT_DEFAULT
    fontBaseSize = IIf(tiko_EditorFontId = BACKEND_FONT_TERMINAL, 12, 11)

    If tiko_ConfineCaretEnabled <> 0 Then
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            tiko_Documents(documentIndex).cursor_virtual_space = 0
        Next documentIndex
    End If

    If tiko_EditorPrimary <> 0 Then _
        textbox_SetFont(tiko_EditorPrimary, tiko_EditorFontId)
    If tiko_EditorSecondary <> 0 Then _
        textbox_SetFont(tiko_EditorSecondary, tiko_EditorFontId)
    ' Cascadia uses an 11-point grid; Spleen Terminal uses 12 points. Every
    ' editor operation uses the same scale for drawing and text geometry.
    If tiko_EditorPrimary <> 0 Then
        textbox_SetFontScalePercent( _
            tiko_EditorPrimary, _
            (tiko_EditorFontSize * 100 + (fontBaseSize \ 2)) \ fontBaseSize _
        )
        textbox_SetLineSpacing(tiko_EditorPrimary, tiko_EditorLineSpacing)
    End If
    If tiko_EditorSecondary <> 0 Then
        textbox_SetFontScalePercent( _
            tiko_EditorSecondary, _
            (tiko_EditorFontSize * 100 + (fontBaseSize \ 2)) \ fontBaseSize _
        )
        textbox_SetLineSpacing(tiko_EditorSecondary, tiko_EditorLineSpacing)
    End If
    If tiko_EditorPrimary <> 0 Then _
        textbox_SetFoldGutter( _
            tiko_EditorPrimary, foldGutterWidth, _
            @tiko_GutterFoldMarkerState, @tiko_GutterFoldClickHandler _
        )
    If tiko_EditorPrimary <> 0 Then _
        textbox_SetLineNumberGutter( _
            tiko_EditorPrimary, gutterWidth, tiko_ColorLineNumber, _
            tiko_ColorLineNumberBackground _
        )
    If tiko_EditorSecondary <> 0 Then _
        textbox_SetFoldGutter( _
            tiko_EditorSecondary, foldGutterWidth, _
            @tiko_GutterFoldMarkerState, @tiko_GutterFoldClickHandler _
        )
    If tiko_EditorSecondary <> 0 Then _
        textbox_SetLineNumberGutter( _
            tiko_EditorSecondary, gutterWidth, tiko_ColorLineNumber, _
            tiko_ColorLineNumberBackground _
        )
    If tiko_EditorPrimary <> 0 Then _
        textbox_SetLineNumberVisibility( _
            tiko_EditorPrimary, tiko_LineNumberingEnabled _
        )
    If tiko_EditorSecondary <> 0 Then _
        textbox_SetLineNumberVisibility( _
            tiko_EditorSecondary, tiko_LineNumberingEnabled _
        )
    If tiko_EditorPrimary <> 0 Then _
        textbox_SetCurrentLineHighlight( _
            tiko_EditorPrimary, tiko_CurrentLineHighlightEnabled, _
            tiko_ColorCurrentLine _
        )
    If tiko_EditorSecondary <> 0 Then _
        textbox_SetCurrentLineHighlight( _
            tiko_EditorSecondary, tiko_CurrentLineHighlightEnabled, _
            tiko_ColorCurrentLine _
        )
    If tiko_EditorPrimary <> 0 Then _
        textbox_SetIndentGuides( _
            tiko_EditorPrimary, tiko_IndentGuidesEnabled, _
            tiko_ColorIndentGuide _
        )
    If tiko_EditorSecondary <> 0 Then _
        textbox_SetIndentGuides( _
            tiko_EditorSecondary, tiko_IndentGuidesEnabled, _
            tiko_ColorIndentGuide _
        )
    If tiko_EditorPrimary <> 0 Then _
        textbox_SetRightEdge( _
            tiko_EditorPrimary, _
            IIf(tiko_RightEdgeEnabled <> 0, tiko_RightEdgeColumn, 0), _
            tiko_ColorLine _
        )
    If tiko_EditorSecondary <> 0 Then _
        textbox_SetRightEdge( _
            tiko_EditorSecondary, _
            IIf(tiko_RightEdgeEnabled <> 0, tiko_RightEdgeColumn, 0), _
            tiko_ColorLine _
        )
    If tiko_EditorPrimary <> 0 Then _
        textbox_SetIndentBehavior( _
            tiko_EditorPrimary, tiko_IndentWidth, tiko_AutoIndentEnabled, _
            IIf(tiko_TabIndentSpacesEnabled = 0, -1, 0) _
        )
    If tiko_EditorSecondary <> 0 Then _
        textbox_SetIndentBehavior( _
            tiko_EditorSecondary, tiko_IndentWidth, tiko_AutoIndentEnabled, _
            IIf(tiko_TabIndentSpacesEnabled = 0, -1, 0) _
        )
    If tiko_EditorPrimary <> 0 Then _
        textbox_SetVirtualSpace( _
            tiko_EditorPrimary, IIf(tiko_ConfineCaretEnabled <> 0, 0, -1) _
        )
    If tiko_EditorSecondary <> 0 Then _
        textbox_SetVirtualSpace( _
            tiko_EditorSecondary, IIf(tiko_ConfineCaretEnabled <> 0, 0, -1) _
        )
    If tiko_EditorSecondary <> 0 Then _
        textbox_SetIndentBehavior( _
            tiko_EditorSecondary, tiko_IndentWidth, tiko_AutoIndentEnabled, _
            IIf(tiko_TabIndentSpacesEnabled = 0, -1, 0) _
        )

End Sub


Sub tiko_OpenEnvironmentOptions()

    tiko_OpenEnvironmentOptionsPage(TIKO_ENVIRONMENT_PAGE_GENERAL)

End Sub


Sub tiko_OpenEnvironmentOptionsPage(ByVal pageIndex As Integer)

    If tiko_ActiveDialog <> 0 Then Return
    tiko_ActiveDialog = tiko_EnvironmentOptionsCreate(pageIndex)
    If tiko_ActiveDialog = 0 Then
        tiko_SetStatus("Could not open Environment Options")
        Return
    End If
    tiko_ActiveDialogKind = TIKO_DIALOG_ENVIRONMENT_OPTIONS

End Sub


Function tiko_EnvironmentOptionsGetResult( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return -1
    Dim As TikoEnvironmentOptionsData Ptr dialogData = dialogRoot->data
    If tiko_LocalePageFinishDialogs(dialogData->localizationPage) = 0 Then Return 0
    Dim As Integer hadCompilerBrowse = IIf(dialogData->compilerBrowseDialog <> 0, -1, 0)
    If tiko_DialogFinishBrowse(dialogRoot, dialogData->compilerBrowseDialog, dialogData->compilerPathBox) = 0 Then Return 0
    If hadCompilerBrowse <> 0 Then tiko_EnvironmentOptionsSelectCompilerPath(dialogData)
    If tiko_DialogFinishBrowse(dialogRoot, dialogData->helpBrowseDialog, dialogData->helpPathBox) = 0 Then Return 0
    Return dialogData->result

End Function


Function tiko_EnvironmentOptionsCommit( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    Dim As TikoEnvironmentOptionsData Ptr dialogData
    Dim As CheckBoxData Ptr checkData
    Dim As CheckBoxData Ptr askExitData
    Dim As CheckBoxData Ptr compactMenusData
    Dim As CheckBoxData Ptr disableCompileBeepData
    Dim As CheckBoxData Ptr runViaTerminalData
    Dim As CheckBoxData Ptr compileAutoSaveData
    Dim As CheckBoxData Ptr autoIndentData
    Dim As CheckBoxData Ptr forNextVariableData
    Dim As CheckBoxData Ptr tabIndentSpacesData
    Dim As CheckBoxData Ptr characterCheckData
    Dim As CheckBoxData Ptr autoCheckData
    Dim As CheckBoxData Ptr codeTipsCheckData
    Dim As CheckBoxData Ptr syntaxHighlightingData
    Dim As CheckBoxData Ptr lineNumberingData
    Dim As CheckBoxData Ptr currentLineHighlightData
    Dim As CheckBoxData Ptr editorMarginData
    Dim As CheckBoxData Ptr foldMarginData
    Dim As CheckBoxData Ptr confineCaretData
    Dim As CheckBoxData Ptr indentGuidesData
    Dim As CheckBoxData Ptr rightEdgeData
    Dim As CheckBoxData Ptr braceHighlightData
    Dim As CheckBoxData Ptr occurrenceHighlightData
    Dim As CheckBoxData Ptr positionMiddleData
    Dim As CheckBoxData Ptr clickToggleBreakpointData
    Dim As TextBoxData Ptr rightEdgeColumnData
    Dim As ListBoxData Ptr themeListData
    Dim As ListBoxData Ptr keywordCaseData
    Dim As ListBoxData Ptr editorFontData
    Dim As String selectedLanguage
    Dim As Integer languageChanged
    Dim As Integer selectedFont
    Dim As String selectedTheme
    Dim As Integer rightEdgeColumn
    Dim As Integer indentWidth, fontSize, lineSpacing
    Dim As String compilerPath
    Dim As String compilerSwitches, helpPath
    Dim As String committedKeywords(0 To TIKO_KEYWORD_LIST_COUNT - 1)

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return 0
    dialogData = Cast(TikoEnvironmentOptionsData Ptr, dialogRoot->data)
    If dialogData->indentWidthText = 0 OrElse dialogData->fontSizeText = 0 OrElse _
       dialogData->lineSpacingText = 0 OrElse dialogData->compilerPathBox = 0 OrElse _
       dialogData->compilerSwitchesText = 0 OrElse dialogData->helpPathBox = 0 Then Return 0
    If tiko_EnvironmentOptionsParseNumber(Cast(TextBoxData Ptr, dialogData->indentWidthText->data)->text, _
        1, 16, indentWidth) = 0 Then
        tiko_SetStatus("Tab Size must be from 1 through 16")
        Return 0
    End If
    If tiko_EnvironmentOptionsParseNumber(Cast(TextBoxData Ptr, dialogData->fontSizeText->data)->text, _
        8, 32, fontSize) = 0 Then
        tiko_SetStatus("Font size must be from 8 through 32 points")
        Return 0
    End If
    If tiko_EnvironmentOptionsParseNumber(Cast(TextBoxData Ptr, dialogData->lineSpacingText->data)->text, _
        0, 16, lineSpacing) = 0 Then
        tiko_SetStatus("Extra line spacing must be from 0 through 16 pixels")
        Return 0
    End If
    compilerPath = Trim(Cast(TextBoxData Ptr, dialogData->compilerPathBox->data)->text)
    If tiko_CompilerPathIsValid(compilerPath) = 0 Then
        tiko_SetStatus("Compiler path is too long or contains a line break")
        Return 0
    End If
    If InStr(compilerPath, "/") <> 0 OrElse InStr(compilerPath, Chr(92)) <> 0 Then
        compilerPath = tiko_CompilerAbsolutePath(compilerPath)
        If tiko_CompilerFileExists(compilerPath) = 0 Then
            tiko_SetStatus("The selected FreeBASIC compiler does not exist")
            Return 0
        End If
    End If
    compilerSwitches = Trim(Cast(TextBoxData Ptr, dialogData->compilerSwitchesText->data)->text)
    If tiko_CompilerSwitchesValid(compilerSwitches) = 0 Then
        tiko_SetStatus("Compiler switches contain invalid quoting or exceed 4096 bytes")
        Return 0
    End If
    helpPath = Trim(Cast(TextBoxData Ptr, dialogData->helpPathBox->data)->text)
    If tiko_CompilerHelpPathValid(helpPath) = 0 Then
        tiko_SetStatus("Select a CHM help file or leave the path empty to use the bundled manual")
        Return 0
    End If
    If helpPath <> "" Then
        helpPath = tiko_CompilerAbsolutePath(helpPath)
        Dim As Integer helpFile = FreeFile
        Dim As String helpSignature = Space(4)
        If Open(helpPath For Binary Access Read As #helpFile) <> 0 Then
            tiko_SetStatus("The selected CHM help file could not be opened")
            Return 0
        End If
        If Lof(helpFile) >= 4 Then Get #helpFile, , helpSignature
        Close #helpFile
        If helpSignature <> "ITSF" Then
            tiko_SetStatus("The selected file is not a CHM help archive")
            Return 0
        End If
        ' Keep an untouched bundled choice relative to the installation. A
        ' moved application must not retain a stale absolute default path.
        If tiko_ConfiguredHelpPath = "" AndAlso tiko_CompilerPathSame(helpPath, dialogData->initialHelpPath) <> 0 Then helpPath = ""
    End If
    For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
        If dialogData->keywordEditors(listIndex) = 0 Then Return 0
        committedKeywords(listIndex) = tiko_NormalizeKeywordList( _
            Cast(TextBoxData Ptr, dialogData->keywordEditors(listIndex)->data)->text)
        If tiko_KeywordListIsValid(committedKeywords(listIndex)) = 0 Then
            tiko_SetStatus("Keyword terms must be 256 bytes or less and each list is limited to 100 KiB")
            Return 0
        End If
    Next listIndex
    If dialogData->restoreWorkspaceCheck = 0 OrElse _
       dialogData->restoreWorkspaceCheck->data = 0 OrElse _
       dialogData->askBeforeExitCheck = 0 OrElse _
       dialogData->askBeforeExitCheck->data = 0 OrElse _
       dialogData->multipleInstancesCheck = 0 OrElse _
       dialogData->multipleInstancesCheck->data = 0 OrElse _
       dialogData->compactMenusCheck = 0 OrElse _
       dialogData->compactMenusCheck->data = 0 OrElse _
       dialogData->checkUpdatesCheck = 0 OrElse _
       dialogData->checkUpdatesCheck->data = 0 OrElse _
       dialogData->disableCompileBeepCheck = 0 OrElse _
       dialogData->disableCompileBeepCheck->data = 0 OrElse _
       dialogData->runViaTerminalCheck = 0 OrElse _
       dialogData->runViaTerminalCheck->data = 0 OrElse _
       dialogData->compileAutoSaveCheck = 0 OrElse _
       dialogData->compileAutoSaveCheck->data = 0 OrElse _
       dialogData->forNextVariableCheck = 0 OrElse _
       dialogData->forNextVariableCheck->data = 0 OrElse _
       dialogData->tabIndentSpacesCheck = 0 OrElse _
       dialogData->tabIndentSpacesCheck->data = 0 OrElse _
       dialogData->autoIndentCheck = 0 OrElse _
       dialogData->autoIndentCheck->data = 0 OrElse _
       dialogData->characterAutoCompleteCheck = 0 OrElse _
       dialogData->characterAutoCompleteCheck->data = 0 OrElse _
       dialogData->autoCompleteCheck = 0 OrElse _
       dialogData->autoCompleteCheck->data = 0 OrElse _
       dialogData->codeTipsCheck = 0 OrElse _
       dialogData->codeTipsCheck->data = 0 OrElse _
       dialogData->syntaxHighlightingCheck = 0 OrElse _
       dialogData->syntaxHighlightingCheck->data = 0 OrElse _
       dialogData->lineNumberingCheck = 0 OrElse _
       dialogData->lineNumberingCheck->data = 0 OrElse _
       dialogData->currentLineHighlightCheck = 0 OrElse _
       dialogData->currentLineHighlightCheck->data = 0 OrElse _
       dialogData->editorMarginCheck = 0 OrElse _
       dialogData->editorMarginCheck->data = 0 OrElse _
       dialogData->foldMarginCheck = 0 OrElse _
       dialogData->foldMarginCheck->data = 0 OrElse _
       dialogData->confineCaretCheck = 0 OrElse _
       dialogData->confineCaretCheck->data = 0 OrElse _
       dialogData->indentGuidesCheck = 0 OrElse _
       dialogData->indentGuidesCheck->data = 0 OrElse _
       dialogData->rightEdgeCheck = 0 OrElse _
       dialogData->rightEdgeCheck->data = 0 OrElse _
       dialogData->braceHighlightCheck = 0 OrElse _
       dialogData->braceHighlightCheck->data = 0 OrElse _
       dialogData->occurrenceHighlightCheck = 0 OrElse _
       dialogData->occurrenceHighlightCheck->data = 0 OrElse _
       dialogData->positionMiddleCheck = 0 OrElse _
       dialogData->positionMiddleCheck->data = 0 OrElse _
       dialogData->clickToggleBreakpointCheck = 0 OrElse _
       dialogData->clickToggleBreakpointCheck->data = 0 OrElse _
       dialogData->compilerIncludePathsText = 0 OrElse _
       dialogData->compilerIncludePathsText->data = 0 OrElse _
       dialogData->rightEdgeColumnText = 0 OrElse _
       dialogData->rightEdgeColumnText->data = 0 OrElse _
       dialogData->keywordCaseList = 0 OrElse _
       dialogData->keywordCaseList->data = 0 OrElse _
       dialogData->localizationPage = 0 OrElse _
       dialogData->localizationPage->data = 0 OrElse _
       dialogData->editorFontList = 0 OrElse _
       dialogData->editorFontList->data = 0 Then Return 0

    rightEdgeColumnData = Cast( _
        TextBoxData Ptr, dialogData->rightEdgeColumnText->data _
    )
    If tiko_EnvironmentOptionsParseColumn( _
        rightEdgeColumnData->text, rightEdgeColumn _
    ) = 0 Then
        tiko_SetStatus("Right edge column must be from 1 through 512")
        Return 0
    End If

    If tiko_CompilerIncludePathsValid( _
        Cast( _
            TextBoxData Ptr, dialogData->compilerIncludePathsText->data _
        )->text _
    ) = 0 Then
        tiko_SetStatus( _
            "Compiler include paths contain unsupported characters or are too long" _
        )
        Return 0
    End If

    keywordCaseData = Cast( _
        ListBoxData Ptr, dialogData->keywordCaseList->data _
    )
    selectedLanguage = Cast(TikoLocalePageData Ptr, dialogData->localizationPage->data)->filename
    If tiko_LanguageFilenameIsValid(selectedLanguage) = 0 Then
        tiko_SetStatus("Select a supported language")
        Return 0
    End If
    If keywordCaseData->selected_index < TIKO_KEYWORD_CASE_LOWER OrElse _
       keywordCaseData->selected_index > TIKO_KEYWORD_CASE_ORIGINAL Then
        tiko_SetStatus("Choose a valid keyword display case")
        Return 0
    End If

    editorFontData = Cast( _
        ListBoxData Ptr, dialogData->editorFontList->data _
    )
    selectedFont = tiko_EditorFontOptionId(editorFontData->selected_index)
    If selectedFont < 0 Then
        tiko_SetStatus("Choose a valid editor font")
        Return 0
    End If

    If tiko_LocalePageSave(dialogData->localizationPage) = 0 Then Return 0
    If dialogData->themeList <> 0 AndAlso _
       dialogData->themeList->data <> 0 Then
        themeListData = Cast(ListBoxData Ptr, dialogData->themeList->data)
        selectedTheme = tiko_ThemeCatalogFilename( _
            themeListData->selected_index _
        )
        If selectedTheme <> "" AndAlso _
           selectedTheme <> tiko_ThemeFilename Then
            If tiko_ApplyThemeFile(selectedTheme) = 0 Then
                tiko_SetStatus("Could not load the selected color theme")
                Return 0
            End If
            tiko_ThemeFilename = selectedTheme
        End If
    End If

    checkData = Cast( _
        CheckBoxData Ptr, dialogData->restoreWorkspaceCheck->data _
    )
    tiko_RestoreWorkspaceEnabled = IIf(checkData->checked <> 0, -1, 0)
    askExitData = Cast( _
        CheckBoxData Ptr, dialogData->askBeforeExitCheck->data _
    )
    tiko_AskBeforeExitEnabled = IIf(askExitData->checked <> 0, -1, 0)
    checkData = Cast( _
        CheckBoxData Ptr, dialogData->multipleInstancesCheck->data _
    )
    tiko_MultipleInstancesEnabled = IIf( _
        checkData->checked <> 0, -1, 0 _
    )
    compactMenusData = Cast( _
        CheckBoxData Ptr, dialogData->compactMenusCheck->data _
    )
    tiko_CompactMenusEnabled = _
        IIf(compactMenusData->checked <> 0, -1, 0)
    checkData = Cast( _
        CheckBoxData Ptr, dialogData->checkUpdatesCheck->data _
    )
    tiko_CheckUpdatesEnabled = _
        IIf(checkData->checked <> 0, -1, 0)
    disableCompileBeepData = Cast( _
        CheckBoxData Ptr, dialogData->disableCompileBeepCheck->data _
    )
    tiko_DisableCompileBeep = IIf( _
        disableCompileBeepData->checked <> 0, -1, 0 _
    )
    runViaTerminalData = Cast( _
        CheckBoxData Ptr, dialogData->runViaTerminalCheck->data _
    )
    tiko_RunViaTerminalEnabled = IIf( _
        runViaTerminalData->checked <> 0, -1, 0 _
    )
    compileAutoSaveData = Cast( _
        CheckBoxData Ptr, dialogData->compileAutoSaveCheck->data _
    )
    tiko_CompileAutoSaveEnabled = IIf( _
        compileAutoSaveData->checked <> 0, -1, 0 _
    )
    autoIndentData = Cast( _
        CheckBoxData Ptr, dialogData->autoIndentCheck->data _
    )
    tiko_AutoIndentEnabled = IIf(autoIndentData->checked <> 0, -1, 0)
    forNextVariableData = Cast( _
        CheckBoxData Ptr, dialogData->forNextVariableCheck->data _
    )
    tiko_ForNextVariableEnabled = IIf( _
        forNextVariableData->checked <> 0, -1, 0 _
    )
    tabIndentSpacesData = Cast( _
        CheckBoxData Ptr, dialogData->tabIndentSpacesCheck->data _
    )
    tiko_TabIndentSpacesEnabled = IIf( _
        tabIndentSpacesData->checked <> 0, -1, 0 _
    )
    characterCheckData = Cast( _
        CheckBoxData Ptr, dialogData->characterAutoCompleteCheck->data _
    )
    tiko_CharacterAutoCompleteEnabled = IIf( _
        characterCheckData->checked <> 0, -1, 0 _
    )
    autoCheckData = Cast( _
        CheckBoxData Ptr, dialogData->autoCompleteCheck->data _
    )
    tiko_AutoCompleteEnabled = IIf(autoCheckData->checked <> 0, -1, 0)
    codeTipsCheckData = Cast( _
        CheckBoxData Ptr, dialogData->codeTipsCheck->data _
    )
    tiko_CodeTipsEnabled = IIf(codeTipsCheckData->checked <> 0, -1, 0)
    syntaxHighlightingData = Cast( _
        CheckBoxData Ptr, dialogData->syntaxHighlightingCheck->data _
    )
    tiko_SyntaxHighlightingEnabled = IIf( _
        syntaxHighlightingData->checked <> 0, -1, 0 _
    )
    lineNumberingData = Cast( _
        CheckBoxData Ptr, dialogData->lineNumberingCheck->data _
    )
    tiko_LineNumberingEnabled = IIf( _
        lineNumberingData->checked <> 0, -1, 0 _
    )
    currentLineHighlightData = Cast( _
        CheckBoxData Ptr, dialogData->currentLineHighlightCheck->data _
    )
    tiko_CurrentLineHighlightEnabled = IIf( _
        currentLineHighlightData->checked <> 0, -1, 0 _
    )
    editorMarginData = Cast( _
        CheckBoxData Ptr, dialogData->editorMarginCheck->data _
    )
    tiko_EditorMarginEnabled = IIf( _
        editorMarginData->checked <> 0, -1, 0 _
    )
    foldMarginData = Cast( _
        CheckBoxData Ptr, dialogData->foldMarginCheck->data _
    )
    tiko_FoldMarginEnabled = IIf( _
        foldMarginData->checked <> 0, -1, 0 _
    )
    confineCaretData = Cast( _
        CheckBoxData Ptr, dialogData->confineCaretCheck->data _
    )
    tiko_ConfineCaretEnabled = IIf( _
        confineCaretData->checked <> 0, -1, 0 _
    )
    indentGuidesData = Cast( _
        CheckBoxData Ptr, dialogData->indentGuidesCheck->data _
    )
    tiko_IndentGuidesEnabled = IIf( _
        indentGuidesData->checked <> 0, -1, 0 _
    )
    rightEdgeData = Cast( _
        CheckBoxData Ptr, dialogData->rightEdgeCheck->data _
    )
    tiko_RightEdgeEnabled = IIf(rightEdgeData->checked <> 0, -1, 0)
    braceHighlightData = Cast( _
        CheckBoxData Ptr, dialogData->braceHighlightCheck->data _
    )
    tiko_BraceHighlightEnabled = IIf( _
        braceHighlightData->checked <> 0, -1, 0 _
    )
    occurrenceHighlightData = Cast( _
        CheckBoxData Ptr, dialogData->occurrenceHighlightCheck->data _
    )
    tiko_OccurrenceHighlightEnabled = IIf( _
        occurrenceHighlightData->checked <> 0, -1, 0 _
    )
    positionMiddleData = Cast( _
        CheckBoxData Ptr, dialogData->positionMiddleCheck->data _
    )
    tiko_PositionMiddle = IIf(positionMiddleData->checked <> 0, -1, 0)
    clickToggleBreakpointData = Cast( _
        CheckBoxData Ptr, dialogData->clickToggleBreakpointCheck->data _
    )
    tiko_ClickToggleBreakpoint = IIf( _
        clickToggleBreakpointData->checked <> 0, -1, 0 _
    )
    tiko_RightEdgeColumn = rightEdgeColumn
    tiko_GlobalCompilerIncludePaths = Cast( _
        TextBoxData Ptr, dialogData->compilerIncludePathsText->data _
    )->text
    tiko_KeywordCase = keywordCaseData->selected_index
    tiko_EditorFontId = selectedFont
    tiko_EditorFontSize = fontSize
    tiko_EditorLineSpacing = lineSpacing
    tiko_IndentWidth = indentWidth
    tiko_ConfiguredCompilerPath = compilerPath
    tiko_GlobalCompilerOptions = compilerSwitches
    tiko_ConfiguredHelpPath = helpPath
    For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
        tiko_KeywordLists(listIndex) = committedKeywords(listIndex)
    Next listIndex
    tiko_RebuildKeywordLookup
    languageChanged = IIf(selectedLanguage <> tiko_LanguageFile, -1, 0)
    tiko_LanguageFile = selectedLanguage
    If tiko_EditorPrimary <> 0 Then _
        tiko_ApplyEditorDisplayHandler(tiko_EditorPrimary)
    If tiko_EditorSecondary <> 0 Then _
        tiko_ApplyEditorDisplayHandler(tiko_EditorSecondary)
    tiko_ApplyEditorPreferences
    tiko_SaveNativeSettings
    If languageChanged <> 0 Then
        tiko_SetStatus("Language change saved. Restart Tiko to apply it")
    Else
        tiko_SetStatus("Environment options saved")
    End If
    Return -1

End Function

' end of tiko_native_options.bi
