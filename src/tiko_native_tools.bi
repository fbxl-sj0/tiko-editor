/'
    Project: Tiko Editor Native User Tools
    ---------------------------------------

    File: tiko_native_tools.bi

    Purpose:

        Port the original Tiko User Tools configuration and execution flow to
        native omaGUI controls and FreeBASIC runtime shell calls.

    Responsibilities:

        - edit a bounded list of external tools
        - preserve the original project, source, word, and executable macros
        - run manual and configured compile/startup actions
        - store tool settings in the native settings file

    This file intentionally does NOT contain:

        - platform process handles or Windows APIs
        - minimized-window behavior unavailable through the runtime shell
        - generic omaGUI widget behavior
'/

#pragma once

Const TIKO_USER_TOOL_FIELD_LIMIT As Integer = 512
Const TIKO_USER_TOOL_PARAMETER_LIMIT As Integer = 512
Const TIKO_USER_TOOL_TOTAL_FIELD_LIMIT As Integer = 1200

Type TikoUserToolsDialogData
    As Widget Ptr windowWidget, listWidget
    As Widget Ptr descriptionBox, commandBox, parametersBox, keyList
    As Widget Ptr workingFolderBox
    As Widget Ptr controlCheck, altCheck, shiftCheck
    As Widget Ptr displayMenuCheck, promptCheck, minimizedCheck, waitCheck, actionButton
    As Widget Ptr commandBrowseDialog
    As Widget Ptr folderBrowseDialog
    As Integer loadedIndex, result
End Type


Private Function tiko_ToolDialogRoot(ByVal w As Widget Ptr) As Widget Ptr
    Dim As Widget Ptr current = w
    While current <> 0
        If current->parent = 0 Then Return current
        current = current->parent
    Wend
    Return 0
End Function


Private Sub tiko_ToolDialogDestroy(ByVal w As Widget Ptr)
    If w <> 0 AndAlso w->data <> 0 Then _
        Delete Cast(TikoUserToolsDialogData Ptr, w->data)
End Sub


Private Sub tiko_ToolDialogCancel(ByVal w As Widget Ptr)
    Dim As Widget Ptr root = tiko_ToolDialogRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoUserToolsDialogData Ptr, root->data)->result = -1
End Sub


Private Sub tiko_ToolDialogAccept(ByVal w As Widget Ptr)
    Dim As Widget Ptr root = tiko_ToolDialogRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoUserToolsDialogData Ptr, root->data)->result = 1
End Sub


Private Function tiko_ToolActionLabel(ByVal actionCode As Integer) As String
    Select Case actionCode
    Case TIKO_USER_TOOL_PRECOMPILE: Return "Invoke during pre-compile"
    Case TIKO_USER_TOOL_POSTCOMPILE: Return "Invoke during post-compile"
    Case TIKO_USER_TOOL_STARTUP: Return "Invoke immediately after editor starts"
    Case Else: Return "Invoke only when selected by user"
    End Select
End Function


Private Sub tiko_ClearUserTool(ByRef tool As TikoUserTool)
    tool.description = ""
    tool.command = ""
    tool.parameters = ""
    tool.key = ""
    tool.working_folder = ""
    tool.key_control = 0
    tool.key_alt = 0
    tool.key_shift = 0
    tool.prompt_run = 0
    tool.run_minimized = 0
    tool.wait_finish = -1
    tool.display_menu = -1
    tool.action = TIKO_USER_TOOL_SELECTED
End Sub


Private Function tiko_ToolShortcutText( _
    ByRef tool As TikoUserTool _
) As String
    Dim As String shortcutText
    If tool.key_control <> 0 Then shortcutText &= "Ctrl+"
    If tool.key_shift <> 0 Then shortcutText &= "Shift+"
    If tool.key_alt <> 0 Then shortcutText &= "Alt+"
    Return shortcutText & UCase(Trim(tool.key))
End Function


Private Function tiko_ToolDialogAddChild( _
    ByVal childWidget As Widget Ptr, ByVal parentWidget As Widget Ptr _
) As Integer
    If childWidget = 0 OrElse parentWidget = 0 Then Return 0
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, parentWidget)
    Return -1
End Function


Private Function tiko_ToolDialogAddLabel( _
    ByVal nm As String, ByVal labelText As String, _
    ByVal x As Integer, ByVal y As Integer, _
    ByVal parentWidget As Widget Ptr _
) As Integer
    If x = 242 Then x = 325 - backend_GetTextWidth(tiko_TranslateUI(labelText))
    Dim As Widget Ptr childWidget = label_Create( _
        nm, tiko_TranslateUI(labelText), x, y, RGB(0, 0, 0) _
    )
    Return tiko_ToolDialogAddChild(childWidget, parentWidget)
End Function


Private Sub tiko_ToolDialogRefreshList( _
    ByVal dialogData As TikoUserToolsDialogData Ptr, ByVal selectedIndex As Integer _
)
    Dim As ListBoxData Ptr listData
    If dialogData = 0 OrElse dialogData->listWidget = 0 Then Exit Sub
    listbox_Clear(dialogData->listWidget)
    For toolIndex As Integer = 0 To tiko_UserToolCount - 1
        If tiko_UserTools(toolIndex).description <> "" Then
            listbox_AddItem( _
                dialogData->listWidget, tiko_UserTools(toolIndex).description _
            )
        Else
            listbox_AddItem(dialogData->listWidget, _
                "(Unnamed Tool " & LTrim(Str(toolIndex + 1)) & ")")
        End If
    Next toolIndex
    listData = Cast(ListBoxData Ptr, dialogData->listWidget->data)
    If listData <> 0 AndAlso selectedIndex >= 0 AndAlso _
       selectedIndex < tiko_UserToolCount Then _
        listData->selected_index = selectedIndex
End Sub


Private Sub tiko_ToolDialogSetActionButton( _
    ByVal dialogData As TikoUserToolsDialogData Ptr, ByVal actionCode As Integer _
)
    If dialogData = 0 OrElse dialogData->actionButton = 0 OrElse _
       dialogData->actionButton->data = 0 Then Exit Sub
    If actionCode < TIKO_USER_TOOL_SELECTED OrElse actionCode > TIKO_USER_TOOL_STARTUP Then _
        actionCode = TIKO_USER_TOOL_SELECTED
    Cast(ListBoxData Ptr, dialogData->actionButton->data)->selected_index = actionCode
End Sub


Private Sub tiko_ToolDialogLoadSelection( _
    ByVal dialogData As TikoUserToolsDialogData Ptr, ByVal toolIndex As Integer _
)
    If dialogData = 0 Then Exit Sub
    dialogData->loadedIndex = toolIndex
    If toolIndex < 0 OrElse toolIndex >= tiko_UserToolCount Then
        dialogData->loadedIndex = -1
        textbox_SetText(dialogData->descriptionBox, "", -1)
        textbox_SetText(dialogData->commandBox, "", -1)
        textbox_SetText(dialogData->parametersBox, "", -1)
        Cast(ListBoxData Ptr, dialogData->keyList->data)->selected_index = 0
        textbox_SetText(dialogData->workingFolderBox, "", -1)
        Cast(CheckBoxData Ptr, dialogData->controlCheck->data)->checked = 0
        Cast(CheckBoxData Ptr, dialogData->altCheck->data)->checked = 0
        Cast(CheckBoxData Ptr, dialogData->shiftCheck->data)->checked = 0
        Cast(CheckBoxData Ptr, dialogData->displayMenuCheck->data)->checked = 0
        Cast(CheckBoxData Ptr, dialogData->promptCheck->data)->checked = 0
        Cast(CheckBoxData Ptr, dialogData->minimizedCheck->data)->checked = 0
        Cast(CheckBoxData Ptr, dialogData->waitCheck->data)->checked = -1
        tiko_ToolDialogSetActionButton(dialogData, TIKO_USER_TOOL_SELECTED)
        Exit Sub
    End If
    With tiko_UserTools(toolIndex)
        textbox_SetText(dialogData->descriptionBox, .description, -1)
        textbox_SetText(dialogData->commandBox, .command, -1)
        textbox_SetText(dialogData->parametersBox, .parameters, -1)
        Dim As ListBoxData Ptr keyData = dialogData->keyList->data
        keyData->selected_index = 0
        For keyIndex As Integer = 0 To keyData->item_count - 1
            If keyData->items(keyIndex) = UCase(Trim(.key)) Then
                keyData->selected_index = keyIndex
                Exit For
            End If
        Next keyIndex
        textbox_SetText(dialogData->workingFolderBox, .working_folder, -1)
        Cast(CheckBoxData Ptr, dialogData->controlCheck->data)->checked = .key_control
        Cast(CheckBoxData Ptr, dialogData->altCheck->data)->checked = .key_alt
        Cast(CheckBoxData Ptr, dialogData->shiftCheck->data)->checked = .key_shift
        Cast(CheckBoxData Ptr, dialogData->displayMenuCheck->data)->checked = .display_menu
        Cast(CheckBoxData Ptr, dialogData->promptCheck->data)->checked = .prompt_run
        Cast(CheckBoxData Ptr, dialogData->minimizedCheck->data)->checked = .run_minimized
        Cast(CheckBoxData Ptr, dialogData->waitCheck->data)->checked = .wait_finish
        tiko_ToolDialogSetActionButton(dialogData, .action)
    End With
End Sub


Private Sub tiko_ToolDialogStoreSelection( _
    ByVal dialogData As TikoUserToolsDialogData Ptr _
)
    Dim As Integer toolIndex
    If dialogData = 0 Then Exit Sub
    toolIndex = dialogData->loadedIndex
    If toolIndex < 0 OrElse toolIndex >= tiko_UserToolCount Then Exit Sub
    If dialogData->descriptionBox = 0 OrElse dialogData->commandBox = 0 OrElse _
       dialogData->parametersBox = 0 OrElse dialogData->keyList = 0 OrElse _
       dialogData->workingFolderBox = 0 Then Exit Sub
    With tiko_UserTools(toolIndex)
        .description = Cast(TextBoxData Ptr, dialogData->descriptionBox->data)->text
        .command = Cast(TextBoxData Ptr, dialogData->commandBox->data)->text
        .parameters = Cast(TextBoxData Ptr, dialogData->parametersBox->data)->text
        .key = listbox_GetSelectedItem(dialogData->keyList)
        .working_folder = Cast(TextBoxData Ptr, dialogData->workingFolderBox->data)->text
        .key_control = IIf(Cast(CheckBoxData Ptr, dialogData->controlCheck->data)->checked, -1, 0)
        .key_alt = IIf(Cast(CheckBoxData Ptr, dialogData->altCheck->data)->checked, -1, 0)
        .key_shift = IIf(Cast(CheckBoxData Ptr, dialogData->shiftCheck->data)->checked, -1, 0)
        .display_menu = IIf( _
            Cast(CheckBoxData Ptr, dialogData->displayMenuCheck->data)->checked, _
            -1, 0 _
        )
        .prompt_run = IIf(Cast(CheckBoxData Ptr, dialogData->promptCheck->data)->checked, -1, 0)
        .run_minimized = IIf(Cast(CheckBoxData Ptr, dialogData->minimizedCheck->data)->checked, -1, 0)
        .wait_finish = IIf(Cast(CheckBoxData Ptr, dialogData->waitCheck->data)->checked, -1, 0)
        .action = listbox_GetSelectedIndex(dialogData->actionButton)
    End With
End Sub


Private Sub tiko_ToolDialogSelectionChanged(ByVal w As Widget Ptr)
    Dim As Widget Ptr root = tiko_ToolDialogRoot(w)
    Dim As TikoUserToolsDialogData Ptr dialogData
    Dim As Integer selectedIndex
    If root = 0 OrElse root->data = 0 Then Exit Sub
    dialogData = Cast(TikoUserToolsDialogData Ptr, root->data)
    selectedIndex = listbox_GetSelectedIndex(dialogData->listWidget)
    If selectedIndex = dialogData->loadedIndex Then Exit Sub
    tiko_ToolDialogStoreSelection(dialogData)
    tiko_ToolDialogRefreshList(dialogData, selectedIndex)
    tiko_ToolDialogLoadSelection(dialogData, selectedIndex)
End Sub


Private Sub tiko_ToolDialogInsert(ByVal w As Widget Ptr)
    Dim As Widget Ptr root = tiko_ToolDialogRoot(w)
    Dim As TikoUserToolsDialogData Ptr dialogData
    Dim As Integer insertIndex
    If root = 0 OrElse root->data = 0 Then Exit Sub
    dialogData = Cast(TikoUserToolsDialogData Ptr, root->data)
    tiko_ToolDialogSelectionChanged(w)
    tiko_ToolDialogStoreSelection(dialogData)
    If tiko_UserToolCount >= TIKO_MAX_USER_TOOLS Then
        tiko_SetStatus("The native editor supports up to 16 User Tools")
        Exit Sub
    End If
    insertIndex = dialogData->loadedIndex + 1
    If insertIndex < 0 Then insertIndex = 0
    For moveIndex As Integer = tiko_UserToolCount To insertIndex + 1 Step -1
        tiko_UserTools(moveIndex) = tiko_UserTools(moveIndex - 1)
    Next moveIndex
    tiko_ClearUserTool(tiko_UserTools(insertIndex))
    tiko_UserToolCount += 1
    tiko_ToolDialogRefreshList(dialogData, insertIndex)
    tiko_ToolDialogLoadSelection(dialogData, insertIndex)
End Sub


Private Sub tiko_ToolDialogDelete(ByVal w As Widget Ptr)
    Dim As Widget Ptr root = tiko_ToolDialogRoot(w)
    Dim As TikoUserToolsDialogData Ptr dialogData
    Dim As Integer selectedIndex
    If root = 0 OrElse root->data = 0 Then Exit Sub
    dialogData = Cast(TikoUserToolsDialogData Ptr, root->data)
    tiko_ToolDialogSelectionChanged(w)
    tiko_ToolDialogStoreSelection(dialogData)
    selectedIndex = dialogData->loadedIndex
    If selectedIndex < 0 OrElse selectedIndex >= tiko_UserToolCount Then Exit Sub
    For moveIndex As Integer = selectedIndex To tiko_UserToolCount - 2
        tiko_UserTools(moveIndex) = tiko_UserTools(moveIndex + 1)
    Next moveIndex
    tiko_ClearUserTool(tiko_UserTools(tiko_UserToolCount - 1))
    tiko_UserToolCount -= 1
    If selectedIndex >= tiko_UserToolCount Then selectedIndex = tiko_UserToolCount - 1
    tiko_ToolDialogRefreshList(dialogData, selectedIndex)
    tiko_ToolDialogLoadSelection(dialogData, selectedIndex)
End Sub


Private Sub tiko_ToolDialogMove(ByVal w As Widget Ptr, ByVal offset As Integer)
    Dim As Widget Ptr root = tiko_ToolDialogRoot(w)
    Dim As TikoUserToolsDialogData Ptr dialogData
    Dim As Integer selectedIndex, targetIndex
    Dim As TikoUserTool temporaryTool
    If root = 0 OrElse root->data = 0 Then Exit Sub
    dialogData = Cast(TikoUserToolsDialogData Ptr, root->data)
    tiko_ToolDialogSelectionChanged(w)
    tiko_ToolDialogStoreSelection(dialogData)
    selectedIndex = dialogData->loadedIndex
    targetIndex = selectedIndex + offset
    If selectedIndex < 0 OrElse selectedIndex >= tiko_UserToolCount OrElse _
       targetIndex < 0 OrElse targetIndex >= tiko_UserToolCount Then Exit Sub
    temporaryTool = tiko_UserTools(selectedIndex)
    tiko_UserTools(selectedIndex) = tiko_UserTools(targetIndex)
    tiko_UserTools(targetIndex) = temporaryTool
    tiko_ToolDialogRefreshList(dialogData, targetIndex)
    tiko_ToolDialogLoadSelection(dialogData, targetIndex)
End Sub


Private Sub tiko_ToolDialogMoveUp(ByVal w As Widget Ptr)
    tiko_ToolDialogMove(w, -1)
End Sub


Private Sub tiko_ToolDialogMoveDown(ByVal w As Widget Ptr)
    tiko_ToolDialogMove(w, 1)
End Sub


Private Sub tiko_ToolDialogBrowseCommand(ByVal w As Widget Ptr)
    Dim As Widget Ptr root = tiko_ToolDialogRoot(w)
    If root = 0 OrElse root->data = 0 Then Exit Sub
    Dim As TikoUserToolsDialogData Ptr dialogData = root->data
    If dialogData->commandBrowseDialog <> 0 OrElse dialogData->folderBrowseDialog <> 0 Then Exit Sub
    dialogData->commandBrowseDialog = tiko_DialogBrowseFile(root, CurDir)
End Sub

Private Sub tiko_ToolDialogBrowseWorkingFolder(ByVal w As Widget Ptr)
    Dim As Widget Ptr root = tiko_ToolDialogRoot(w)
    If root = 0 OrElse root->data = 0 Then Exit Sub
    Dim As TikoUserToolsDialogData Ptr dialogData = root->data
    If dialogData->commandBrowseDialog <> 0 OrElse dialogData->folderBrowseDialog <> 0 Then Exit Sub
    Dim As String initialPath = Cast(TextBoxData Ptr, dialogData->workingFolderBox->data)->text
    dialogData->folderBrowseDialog = tiko_DialogBrowseFile(root, initialPath, "", 0, -1)
End Sub

Private Function tiko_ToolDialogCreate() As Widget Ptr

    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer dialogHeight = 462
    Dim As Integer dialogWidth = 680
    Dim As Widget Ptr childWidget
    Dim As Widget Ptr root = New Widget
    Dim As TikoUserToolsDialogData Ptr dialogData = _
        New TikoUserToolsDialogData

    If root = 0 OrElse dialogData = 0 Then
        If root <> 0 Then Delete root
        If dialogData <> 0 Then Delete dialogData
        Return 0
    End If
    backend_GetSize screenWidth, screenHeight
    If dialogWidth > screenWidth - 16 Then dialogWidth = screenWidth - 16
    If dialogHeight > screenHeight - 16 Then dialogHeight = screenHeight - 16
    If dialogWidth < 640 OrElse dialogHeight < 430 Then
        Delete dialogData
        Delete root
        Return 0
    End If

    root->name = "tiko_user_tools_root"
    root->x = (screenWidth - dialogWidth) \ 2
    root->y = (screenHeight - dialogHeight) \ 2
    root->w = dialogWidth
    root->h = dialogHeight
    root->visible = -1
    root->enabled = -1
    root->data = dialogData
    root->destroy = @tiko_ToolDialogDestroy
    gui_AddWidget(root)
    dialogData->result = 0
    dialogData->loadedIndex = -1

    dialogData->windowWidget = tiko_CreateDialogWindow( _
        "tiko_user_tools_window", tiko_TranslateUI("User Tools"), _
        0, 0, dialogWidth, dialogHeight _
    )
    If dialogData->windowWidget = 0 Then Goto create_failed
    subwindow_SetCloseHandler( _
        dialogData->windowWidget, @tiko_ToolDialogCancel _
    )
    If tiko_ToolDialogAddChild(dialogData->windowWidget, root) = 0 Then _
        Goto create_failed

    dialogData->listWidget = listbox_Create( _
        "tiko_user_tools_list", 14, 32, 214, dialogHeight - 94 _
    )
    If tiko_ToolDialogAddChild(dialogData->listWidget, dialogData->windowWidget) = 0 Then _
        Goto create_failed

    If tiko_ToolDialogAddLabel( _
        "tiko_user_tools_name_label", "Tool Name:", 242, 54, _
        dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->descriptionBox = textbox_Create( _
        "tiko_user_tools_name", "", 335, 48, dialogWidth - 353, 24, 0, 0, _
        TEXTBOX_SCROLLBAR_NONE _
    )
    If tiko_ToolDialogAddChild( _
        dialogData->descriptionBox, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    textbox_SetMaxTextBytes(dialogData->descriptionBox, 128)

    If tiko_ToolDialogAddLabel( _
        "tiko_user_tools_command_label", "Command:", 242, 80, _
        dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->commandBox = textbox_Create( _
        "tiko_user_tools_command", "", 335, 74, dialogWidth - 391, 24, 0, 0, _
        TEXTBOX_SCROLLBAR_NONE _
    )
    If tiko_ToolDialogAddChild( _
        dialogData->commandBox, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    textbox_SetMaxTextBytes(dialogData->commandBox, TIKO_USER_TOOL_FIELD_LIMIT)

    If tiko_ToolDialogAddLabel( _
        "tiko_user_tools_parameters_label", "Parameters:", 242, 106, _
        dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->parametersBox = textbox_Create( _
        "tiko_user_tools_parameters", "", 335, 100, dialogWidth - 353, 24, 0, 0, _
        TEXTBOX_SCROLLBAR_NONE _
    )
    If tiko_ToolDialogAddChild( _
        dialogData->parametersBox, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->parametersBox, TIKO_USER_TOOL_PARAMETER_LIMIT _
    )

    If tiko_ToolDialogAddLabel( _
        "tiko_user_tools_macros", _
        "<P> Project Name  <S> Main Source File", _
        335, 130, dialogData->windowWidget _
    ) = 0 Then Goto create_failed

    If tiko_ToolDialogAddLabel( _
        "tiko_user_tools_working_folder_label", "Working Folder:", 242, 210, _
        dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->workingFolderBox = textbox_Create( _
        "tiko_user_tools_working_folder", "", 335, 204, dialogWidth - 402, 24, 0, 0, _
        TEXTBOX_SCROLLBAR_NONE _
    )
    If tiko_ToolDialogAddChild( _
        dialogData->workingFolderBox, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->workingFolderBox, TIKO_USER_TOOL_FIELD_LIMIT _
    )
    childWidget = button_Create("tiko_user_tools_folder_browse", "...", _
        dialogWidth - 48, 204, 32, 24, @tiko_ToolDialogBrowseWorkingFolder)
    If tiko_ToolDialogAddChild(childWidget, dialogData->windowWidget) = 0 Then Goto create_failed

    If tiko_ToolDialogAddLabel( _
        "tiko_user_tools_shortcut_label", "Accelerator:", 242, 238, _
        dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->controlCheck = checkbox_Create( _
        "tiko_user_tools_control", "Ctrl", 335, 232, 0 _
    )
    If tiko_ToolDialogAddChild( _
        dialogData->controlCheck, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->altCheck = checkbox_Create( _
        "tiko_user_tools_alt", "Alt", 391, 232, 0 _
    )
    If tiko_ToolDialogAddChild(dialogData->altCheck, dialogData->windowWidget) = 0 Then _
        Goto create_failed
    dialogData->shiftCheck = checkbox_Create( _
        "tiko_user_tools_shift", "Shift", 441, 232, 0 _
    )
    If tiko_ToolDialogAddChild( _
        dialogData->shiftCheck, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->keyList = listbox_Create( _
        "tiko_user_tools_key", 507, 226, 104, 24 _
    )
    If tiko_ToolDialogAddChild(dialogData->keyList, dialogData->windowWidget) = 0 Then _
        Goto create_failed
    listbox_SetDropdownStyle(dialogData->keyList)
    ' These are the keys accepted by the portable tool accelerator matcher.
    ' The empty first choice removes a tool's accelerator.
    listbox_AddItem(dialogData->keyList, "")
    For keyCode As Integer = Asc("0") To Asc("9")
        listbox_AddItem(dialogData->keyList, Chr(keyCode))
    Next keyCode
    For keyCode As Integer = Asc("A") To Asc("Z")
        listbox_AddItem(dialogData->keyList, Chr(keyCode))
    Next keyCode
    For functionKey As Integer = 1 To 12
        listbox_AddItem(dialogData->keyList, "F" & LTrim(Str(functionKey)))
    Next functionKey

    If tiko_ToolDialogAddLabel("tiko_user_tools_action_label", "Action:", _
        242, 260, dialogData->windowWidget) = 0 Then Goto create_failed
    dialogData->actionButton = listbox_Create("tiko_user_tools_action", _
        335, 254, dialogWidth - 353, 24)
    If dialogData->actionButton = 0 Then Goto create_failed
    listbox_SetDropdownStyle(dialogData->actionButton)
    For actionCode As Integer = TIKO_USER_TOOL_SELECTED To TIKO_USER_TOOL_STARTUP
        listbox_AddItem(dialogData->actionButton, tiko_TranslateUI(tiko_ToolActionLabel(actionCode)))
    Next actionCode
    If tiko_ToolDialogAddChild( _
        dialogData->actionButton, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->displayMenuCheck = checkbox_Create( _
        "tiko_user_tools_display_menu", _
        tiko_TranslateUI("Display this item in the editor menu"), 250, 356, -1 _
    )
    If tiko_ToolDialogAddChild( _
        dialogData->displayMenuCheck, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->promptCheck = checkbox_Create( _
        "tiko_user_tools_prompt", tiko_TranslateUI("Prompt for confirmation when Tool is invoked"), _
        250, 290, 0 _
    )
    If tiko_ToolDialogAddChild( _
        dialogData->promptCheck, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->minimizedCheck = checkbox_Create("tiko_user_tools_minimized", _
        tiko_TranslateUI("Run minimized"), 250, 312, 0)
    If tiko_ToolDialogAddChild(dialogData->minimizedCheck, dialogData->windowWidget) = 0 Then Goto create_failed
#If Not Defined(__FB_WIN32__)
    ' The portable shell has no window-state contract on these targets.
    dialogData->minimizedCheck->enabled = 0
#EndIf
    dialogData->waitCheck = checkbox_Create( _
        "tiko_user_tools_wait", _
        tiko_TranslateUI("Wait for Tool to complete before continuing"), 250, 334, -1 _
    )
    If tiko_ToolDialogAddChild( _
        dialogData->waitCheck, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    childWidget = button_Create( _
        "tiko_user_tools_insert", tiko_TranslateUI("Insert"), _
        14, dialogHeight - 42, 70, 26, _
        @tiko_ToolDialogInsert _
    )
    If tiko_ToolDialogAddChild(childWidget, dialogData->windowWidget) = 0 Then _
        Goto create_failed
    childWidget = button_Create( _
        "tiko_user_tools_delete", tiko_TranslateUI("Delete"), _
        90, dialogHeight - 42, 70, 26, _
        @tiko_ToolDialogDelete _
    )
    If tiko_ToolDialogAddChild(childWidget, dialogData->windowWidget) = 0 Then _
        Goto create_failed
    childWidget = button_Create( _
        "tiko_user_tools_up", tiko_TranslateUI("Up"), _
        166, dialogHeight - 42, 28, 26, @tiko_ToolDialogMoveUp _
    )
    If tiko_ToolDialogAddChild(childWidget, dialogData->windowWidget) = 0 Then _
        Goto create_failed
    childWidget = button_Create( _
        "tiko_user_tools_down", tiko_TranslateUI("Down"), 200, dialogHeight - 42, 28, 26, _
        @tiko_ToolDialogMoveDown _
    )
    If tiko_ToolDialogAddChild(childWidget, dialogData->windowWidget) = 0 Then _
        Goto create_failed
    childWidget = button_Create( _
        "tiko_user_tools_save", tiko_TranslateUI("OK"), _
        dialogWidth - 176, dialogHeight - 42, 72, 26, _
        @tiko_ToolDialogAccept _
    )
    If tiko_ToolDialogAddChild(childWidget, dialogData->windowWidget) = 0 Then _
        Goto create_failed
    childWidget = button_Create( _
        "tiko_user_tools_cancel", tiko_TranslateUI("Cancel"), _
        dialogWidth - 92, dialogHeight - 42, 72, 26, _
        @tiko_ToolDialogCancel _
    )
    If tiko_ToolDialogAddChild(childWidget, dialogData->windowWidget) = 0 Then _
        Goto create_failed

    childWidget = button_Create("tiko_user_tools_command_browse", "...", _
        dialogWidth - 48, 74, 32, 24, @tiko_ToolDialogBrowseCommand)
    If tiko_ToolDialogAddChild(childWidget, dialogData->windowWidget) = 0 Then Goto create_failed
    If tiko_ToolDialogAddLabel("tiko_user_tools_macro_hint_2", "<W> Current Word  <E> Executable Name", _
        335, 148, dialogData->windowWidget) = 0 Then Goto create_failed
    button_SetDefault(gui_FindWidget("tiko_user_tools_save"), -1)
    button_SetArrow(gui_FindWidget("tiko_user_tools_up"), -1)
    button_SetArrow(gui_FindWidget("tiko_user_tools_down"), 1)
    tiko_ToolDialogRefreshList(dialogData, 0)
    tiko_ToolDialogLoadSelection(dialogData, 0)
    gui_SetCancelAction(gui_FindWidget("tiko_user_tools_cancel"), -1)
    gui_SetModalRoot(root)
    gui_BringToFront(root)
    Return root

create_failed:
    gui_RemoveWidget(root->name)
    Return 0

End Function


Sub tiko_OpenUserToolsDialog()
    If tiko_ActiveDialog <> 0 Then Return
    tiko_UserToolsBackupCount = tiko_UserToolCount
    For toolIndex As Integer = 0 To TIKO_MAX_USER_TOOLS - 1
        tiko_UserToolsBackup(toolIndex) = tiko_UserTools(toolIndex)
    Next toolIndex
    tiko_ActiveDialog = tiko_ToolDialogCreate()
    If tiko_ActiveDialog = 0 Then
        For toolIndex As Integer = 0 To TIKO_MAX_USER_TOOLS - 1
            tiko_ClearUserTool(tiko_UserToolsBackup(toolIndex))
        Next toolIndex
        tiko_UserToolsBackupCount = 0
        tiko_SetStatus("Could not open User Tools")
        Return
    End If
    tiko_ActiveDialogKind = TIKO_DIALOG_USER_TOOLS
End Sub


Sub tiko_RestoreUserToolsDialog()
    tiko_UserToolCount = tiko_UserToolsBackupCount
    If tiko_UserToolCount < 0 Then tiko_UserToolCount = 0
    If tiko_UserToolCount > TIKO_MAX_USER_TOOLS Then _
        tiko_UserToolCount = TIKO_MAX_USER_TOOLS
    For toolIndex As Integer = 0 To TIKO_MAX_USER_TOOLS - 1
        tiko_UserTools(toolIndex) = tiko_UserToolsBackup(toolIndex)
        tiko_ClearUserTool(tiko_UserToolsBackup(toolIndex))
    Next toolIndex
    tiko_UserToolsBackupCount = 0
End Sub


Sub tiko_ProcessUserToolsDialog(ByVal dialogRoot As Widget Ptr)
    Dim As TikoUserToolsDialogData Ptr dialogData
    Dim As Integer selectedIndex
    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Exit Sub
    dialogData = Cast(TikoUserToolsDialogData Ptr, dialogRoot->data)
    If tiko_DialogFinishBrowse(dialogRoot, dialogData->commandBrowseDialog, dialogData->commandBox) = 0 Then Exit Sub
    If tiko_DialogFinishBrowse(dialogRoot, dialogData->folderBrowseDialog, dialogData->workingFolderBox) = 0 Then Exit Sub
    selectedIndex = listbox_GetSelectedIndex(dialogData->listWidget)
    If selectedIndex = dialogData->loadedIndex Then Exit Sub
    tiko_ToolDialogStoreSelection(dialogData)
    tiko_ToolDialogRefreshList(dialogData, selectedIndex)
    tiko_ToolDialogLoadSelection(dialogData, selectedIndex)
End Sub


Function tiko_UserToolsDialogGetResult(ByVal dialogRoot As Widget Ptr) As Integer
    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return -1
    Dim As TikoUserToolsDialogData Ptr dialogData = dialogRoot->data
    If tiko_DialogFinishBrowse(dialogRoot, dialogData->commandBrowseDialog, dialogData->commandBox) = 0 Then Return 0
    If tiko_DialogFinishBrowse(dialogRoot, dialogData->folderBrowseDialog, dialogData->workingFolderBox) = 0 Then Return 0
    Return dialogData->result
End Function


Function tiko_UserToolsDialogCommit(ByVal dialogRoot As Widget Ptr) As Integer
    Dim As TikoUserToolsDialogData Ptr dialogData
    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return 0
    dialogData = Cast(TikoUserToolsDialogData Ptr, dialogRoot->data)
    tiko_ToolDialogStoreSelection(dialogData)
    For toolIndex As Integer = 0 To tiko_UserToolCount - 1
        With tiko_UserTools(toolIndex)
            If Len(.description) > 128 OrElse Len(.key) > 12 OrElse _
               Len(.command) > TIKO_USER_TOOL_FIELD_LIMIT OrElse _
               Len(.working_folder) > TIKO_USER_TOOL_FIELD_LIMIT OrElse _
               Len(.parameters) > TIKO_USER_TOOL_PARAMETER_LIMIT Then
                tiko_SetStatus("A User Tool field exceeds its length limit")
                Return 0
            End If
            If Len(.description) + Len(.command) + Len(.parameters) + _
               Len(.key) + Len(.working_folder) > _
               TIKO_USER_TOOL_TOTAL_FIELD_LIMIT Then
                tiko_SetStatus("A User Tool uses too much settings space")
                Return 0
            End If
            If InStr(.description, Chr(10)) OrElse InStr(.description, Chr(13)) OrElse _
               InStr(.command, Chr(10)) OrElse InStr(.command, Chr(13)) OrElse _
               InStr(.parameters, Chr(10)) OrElse InStr(.parameters, Chr(13)) OrElse _
               InStr(.working_folder, Chr(10)) OrElse InStr(.working_folder, Chr(13)) Then
                tiko_SetStatus("User Tool fields must be single-line text")
                Return 0
            End If
            If Trim(.key) <> "" Then
                If tiko_ToolKeyCode(.key) = 0 Then
                    tiko_SetStatus("User Tool shortcuts use A-Z, 0-9, or F1-F12")
                    Return 0
                End If
                If .key_control = 0 AndAlso .key_alt = 0 AndAlso _
                   .key_shift = 0 Then
                    tiko_SetStatus("User Tool shortcuts need Ctrl, Alt, or Shift")
                    Return 0
                End If
                For otherIndex As Integer = toolIndex + 1 To tiko_UserToolCount - 1
                    If UCase(Trim(.key)) = _
                       UCase(Trim(tiko_UserTools(otherIndex).key)) AndAlso _
                       .key_control = tiko_UserTools(otherIndex).key_control AndAlso _
                       .key_alt = tiko_UserTools(otherIndex).key_alt AndAlso _
                       .key_shift = tiko_UserTools(otherIndex).key_shift Then
                        tiko_SetStatus("Two User Tools use the same shortcut")
                        Return 0
                    End If
                Next otherIndex
            End If
        End With
    Next toolIndex
    tiko_SaveNativeSettings
    For toolIndex As Integer = 0 To TIKO_MAX_USER_TOOLS - 1
        tiko_ClearUserTool(tiko_UserToolsBackup(toolIndex))
    Next toolIndex
    tiko_UserToolsBackupCount = 0
    tiko_SetStatus("User Tools saved")
    Return -1
End Function


Private Function tiko_EncodeToolSettingField(ByRef fieldText As String) As String
    Dim As String encodedText
    For charIndex As Integer = 1 To Len(fieldText)
        Select Case Asc(Mid(fieldText, charIndex, 1))
        Case 37: encodedText &= "%25"
        Case 9: encodedText &= "%09"
        Case 10: encodedText &= "%0A"
        Case 13: encodedText &= "%0D"
        Case 124: encodedText &= "%7C"
        Case Else: encodedText &= Mid(fieldText, charIndex, 1)
        End Select
    Next charIndex
    Return encodedText
End Function


Private Function tiko_DecodeToolSettingField(ByRef fieldText As String) As String
    Dim As Integer charIndex = 1
    Dim As String decodedText
    While charIndex <= Len(fieldText)
        If UCase(Mid(fieldText, charIndex, 3)) = "%25" Then
            decodedText &= "%": charIndex += 3
        Elseif UCase(Mid(fieldText, charIndex, 3)) = "%09" Then
            decodedText &= Chr(9): charIndex += 3
        Elseif UCase(Mid(fieldText, charIndex, 3)) = "%0A" Then
            decodedText &= Chr(10): charIndex += 3
        Elseif UCase(Mid(fieldText, charIndex, 3)) = "%0D" Then
            decodedText &= Chr(13): charIndex += 3
        Elseif UCase(Mid(fieldText, charIndex, 3)) = "%7C" Then
            decodedText &= "|": charIndex += 3
        Else
            decodedText &= Mid(fieldText, charIndex, 1): charIndex += 1
        End If
    Wend
    Return decodedText
End Function


Function tiko_AppendNativeUserToolSettings( _
    ByRef settingsText As String _
) As Integer
    If tiko_UserToolCount < 0 OrElse _
       tiko_UserToolCount > TIKO_MAX_USER_TOOLS Then Return 0

    settingsText &= "UserToolCount=" & LTrim(Str(tiko_UserToolCount)) & Chr(10)
    For toolIndex As Integer = 0 To tiko_UserToolCount - 1
        With tiko_UserTools(toolIndex)
            settingsText &= "UserTool" & _
                Right("00" & LTrim(Str(toolIndex)), 2) & "=" & _
                tiko_EncodeToolSettingField(.description) & "|-|" & _
                tiko_EncodeToolSettingField(.command) & "|-|" & _
                tiko_EncodeToolSettingField(.parameters) & "|-|" & _
                tiko_EncodeToolSettingField(.key) & "|-|" & _
                tiko_EncodeToolSettingField(.working_folder) & "|-|" & _
                .key_control & "|-|" & .key_alt & "|-|" & .key_shift & "|-|" & _
                .prompt_run & "|-|" & .wait_finish & "|-|" & _
                .display_menu & "|-|" & .action & "|-|" & IIf(.run_minimized <> 0, "1", "0") & Chr(10)
        End With
    Next toolIndex
    If Len(settingsText) > TIKO_MAX_NATIVE_SETTINGS_BYTES Then Return 0
    Return -1
End Function


Sub tiko_ResetNativeUserTools()
    tiko_UserToolCount = 0
    For toolIndex As Integer = 0 To TIKO_MAX_USER_TOOLS - 1
        tiko_ClearUserTool(tiko_UserTools(toolIndex))
    Next toolIndex
End Sub


Function tiko_ParseNativeUserToolSetting( _
    ByVal keyText As String, ByVal valueText As String _
) As Integer
    Dim As Integer fieldCount
    Dim As Integer fieldStart = 1
    Dim As Integer separatorPosition
    Dim As Integer toolIndex
    Dim As String fields(0 To 12)

    If keyText = "UserToolCount" Then
        tiko_UserToolCount = Val(valueText)
        If tiko_UserToolCount < 0 Then tiko_UserToolCount = 0
        If tiko_UserToolCount > TIKO_MAX_USER_TOOLS Then _
            tiko_UserToolCount = TIKO_MAX_USER_TOOLS
        Return -1
    End If
    If Left(keyText, 8) <> "UserTool" OrElse Len(keyText) <> 10 Then Return 0
    If Asc(Mid(keyText, 9, 1)) < 48 OrElse _
       Asc(Mid(keyText, 9, 1)) > 57 OrElse _
       Asc(Mid(keyText, 10, 1)) < 48 OrElse _
       Asc(Mid(keyText, 10, 1)) > 57 Then Return -1
    toolIndex = Val(Mid(keyText, 9, 2))
    If toolIndex < 0 OrElse toolIndex >= TIKO_MAX_USER_TOOLS Then Return -1

    For fieldIndex As Integer = 0 To UBound(fields)
        separatorPosition = InStr(fieldStart, valueText, "|-|")
        If separatorPosition = 0 Then
            fields(fieldIndex) = Mid(valueText, fieldStart)
            fieldCount = fieldIndex + 1
            Exit For
        End If
        fields(fieldIndex) = Mid( _
            valueText, fieldStart, separatorPosition - fieldStart _
        )
        fieldStart = separatorPosition + 3
        fieldCount = fieldIndex + 1
    Next fieldIndex
    If fieldCount < 12 Then Return -1
    If Len(fields(0)) > 384 OrElse Len(fields(1)) > 1536 OrElse _
       Len(fields(2)) > 1536 OrElse Len(fields(3)) > 36 OrElse _
       Len(fields(4)) > 1536 OrElse _
       Len(fields(0)) + Len(fields(1)) + Len(fields(2)) + _
       Len(fields(3)) + Len(fields(4)) > _
       TIKO_USER_TOOL_TOTAL_FIELD_LIMIT * 3 Then Return -1

    With tiko_UserTools(toolIndex)
        .description = tiko_DecodeToolSettingField(fields(0))
        .command = tiko_DecodeToolSettingField(fields(1))
        .parameters = tiko_DecodeToolSettingField(fields(2))
        .key = tiko_DecodeToolSettingField(fields(3))
        .working_folder = tiko_DecodeToolSettingField(fields(4))
        .key_control = IIf(Val(fields(5)) <> 0, -1, 0)
        .key_alt = IIf(Val(fields(6)) <> 0, -1, 0)
        .key_shift = IIf(Val(fields(7)) <> 0, -1, 0)
        .prompt_run = IIf(Val(fields(8)) <> 0, -1, 0)
        .wait_finish = IIf(Val(fields(9)) <> 0, -1, 0)
        .display_menu = IIf(Val(fields(10)) <> 0, -1, 0)
        .action = Val(fields(11))
        ' Field 12 is optional so existing twelve-field native settings load.
        .run_minimized = 0
        If fieldCount >= 13 Then .run_minimized = IIf(fields(12) = "1", -1, 0)
        If .action < TIKO_USER_TOOL_SELECTED OrElse _
           .action > TIKO_USER_TOOL_STARTUP Then _
            .action = TIKO_USER_TOOL_SELECTED
    End With
    If tiko_UserToolCount <= toolIndex Then tiko_UserToolCount = toolIndex + 1
    Return -1
End Function


Private Function tiko_ReplaceToolMacro( _
    ByVal sourceText As String, ByVal macroText As String, _
    ByVal replacementText As String _
) As String
    Dim As Integer scanPosition = 1
    Dim As Integer matchPosition
    Dim As String outputText
    Dim As String upperSource = UCase(sourceText)
    Dim As String upperMacro = UCase(macroText)
    While scanPosition <= Len(sourceText)
        matchPosition = InStr(scanPosition, upperSource, upperMacro)
        If matchPosition = 0 Then
            outputText &= Mid(sourceText, scanPosition)
            Exit While
        End If
        outputText &= Mid(sourceText, scanPosition, matchPosition - scanPosition)
        outputText &= replacementText
        scanPosition = matchPosition + Len(macroText)
    Wend
    Return outputText
End Function


Private Function tiko_CurrentToolWord() As String
    Const wordCharacters As String = _
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_"
    Dim As Integer cursorPosition
    Dim As Integer wordPosition
    Dim As Integer firstPosition
    Dim As Integer lastPosition
    Dim As TextBoxData Ptr editorData

    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return ""
    editorData = Cast(TextBoxData Ptr, tiko_Editor->data)
    cursorPosition = editorData->cursor_pos
    If cursorPosition < 0 Then cursorPosition = 0
    If cursorPosition > Len(editorData->text) Then _
        cursorPosition = Len(editorData->text)

    wordPosition = cursorPosition + 1
    If wordPosition > Len(editorData->text) OrElse _
       InStr(wordCharacters, Mid(editorData->text, wordPosition, 1)) = 0 Then
        wordPosition = cursorPosition
    End If
    If wordPosition < 1 OrElse wordPosition > Len(editorData->text) OrElse _
       InStr(wordCharacters, Mid(editorData->text, wordPosition, 1)) = 0 Then _
        Return ""

    firstPosition = wordPosition
    While firstPosition > 1 AndAlso _
        InStr(wordCharacters, Mid(editorData->text, firstPosition - 1, 1)) <> 0
        firstPosition -= 1
    Wend
    lastPosition = wordPosition
    While lastPosition <= Len(editorData->text) AndAlso _
        InStr(wordCharacters, Mid(editorData->text, lastPosition, 1)) <> 0
        lastPosition += 1
    Wend
    Return Mid(editorData->text, firstPosition, lastPosition - firstPosition)
End Function


Private Function tiko_ProjectMainSourcePath() As String
    If tiko_ProjectActive <> 0 Then
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).file_type = 1 AndAlso _
               tiko_Documents(documentIndex).is_missing = 0 AndAlso _
               tiko_Documents(documentIndex).path <> "" Then _
                Return tiko_Documents(documentIndex).path
        Next documentIndex
    End If
    If tiko_ActiveDocument >= 0 AndAlso _
       tiko_ActiveDocument < tiko_DocumentCount Then
        Return tiko_Documents(tiko_ActiveDocument).path
    End If
    Return ""
End Function


Private Function tiko_ProjectMacroName() As String
    Dim As String filename
    Dim As Integer dotPosition
    If tiko_ProjectActive = 0 OrElse tiko_ProjectPath = "" Then Return ""
    filename = tiko_GetBaseName(tiko_ProjectPath)
    dotPosition = InStrRev(filename, ".")
    If dotPosition > 1 Then filename = Left(filename, dotPosition - 1)
    Return filename
End Function


Private Function tiko_ToolKeyCode(ByRef keyName As String) As Integer
    Select Case UCase(Trim(keyName))
    Case "A": Return FB.SC_A
    Case "B": Return FB.SC_B
    Case "C": Return FB.SC_C
    Case "D": Return FB.SC_D
    Case "E": Return FB.SC_E
    Case "F": Return FB.SC_F
    Case "G": Return FB.SC_G
    Case "H": Return FB.SC_H
    Case "I": Return FB.SC_I
    Case "J": Return FB.SC_J
    Case "K": Return FB.SC_K
    Case "L": Return FB.SC_L
    Case "M": Return FB.SC_M
    Case "N": Return FB.SC_N
    Case "O": Return FB.SC_O
    Case "P": Return FB.SC_P
    Case "Q": Return FB.SC_Q
    Case "R": Return FB.SC_R
    Case "S": Return FB.SC_S
    Case "T": Return FB.SC_T
    Case "U": Return FB.SC_U
    Case "V": Return FB.SC_V
    Case "W": Return FB.SC_W
    Case "X": Return FB.SC_X
    Case "Y": Return FB.SC_Y
    Case "Z": Return FB.SC_Z
    Case "0": Return FB.SC_0
    Case "1": Return FB.SC_1
    Case "2": Return FB.SC_2
    Case "3": Return FB.SC_3
    Case "4": Return FB.SC_4
    Case "5": Return FB.SC_5
    Case "6": Return FB.SC_6
    Case "7": Return FB.SC_7
    Case "8": Return FB.SC_8
    Case "9": Return FB.SC_9
    Case "F1": Return FB.SC_F1
    Case "F2": Return FB.SC_F2
    Case "F3": Return FB.SC_F3
    Case "F4": Return FB.SC_F4
    Case "F5": Return FB.SC_F5
    Case "F6": Return FB.SC_F6
    Case "F7": Return FB.SC_F7
    Case "F8": Return FB.SC_F8
    Case "F9": Return FB.SC_F9
    Case "F10": Return FB.SC_F10
    Case "F11": Return FB.SC_F11
    Case "F12": Return FB.SC_F12
    End Select
    Return 0
End Function


Function tiko_UserToolIndexForKey( _
    ByVal keyCode As Integer, ByVal modifierFlags As Integer _
) As Integer

    For toolIndex As Integer = 0 To tiko_UserToolCount - 1
        If tiko_UserTools(toolIndex).action <> TIKO_USER_TOOL_SELECTED Then _
            Continue For
        If tiko_ToolKeyCode(tiko_UserTools(toolIndex).key) <> keyCode Then _
            Continue For
        If ((modifierFlags And INPUT_MODIFIER_CONTROL) <> 0) <> _
           (tiko_UserTools(toolIndex).key_control <> 0) Then Continue For
        If ((modifierFlags And INPUT_MODIFIER_ALT) <> 0) <> _
           (tiko_UserTools(toolIndex).key_alt <> 0) Then Continue For
        If ((modifierFlags And INPUT_MODIFIER_SHIFT) <> 0) <> _
           (tiko_UserTools(toolIndex).key_shift <> 0) Then Continue For
        Return toolIndex
    Next toolIndex

    Return -1

End Function


Private Sub tiko_RunUserToolNow(ByVal toolIndex As Integer)

    Dim As Integer attributes
    Dim As Integer commandResult
    Dim As String commandText
    Dim As String executableText
    Dim As String mainSource
    Dim As String parameterText
    Dim As String projectName
    Dim As String quotedValue
    Dim As String quotedWorkingFolder
    Dim As String shellCommand
    Dim As String workingFolder
    Dim As String wordText

    If toolIndex < 0 OrElse toolIndex >= tiko_UserToolCount OrElse _
       toolIndex >= TIKO_MAX_USER_TOOLS Then Return
    If Trim(tiko_UserTools(toolIndex).command) = "" Then
        tiko_SetStatus("Set a command for this User Tool first")
        Return
    End If

    tiko_CaptureActiveDocument
    mainSource = tiko_ProjectMainSourcePath()
    projectName = tiko_ProjectMacroName()
    wordText = tiko_CurrentToolWord()
    executableText = ""
    If mainSource <> "" Then executableText = tiko_OutputPathForSource(mainSource)
    parameterText = tiko_UserTools(toolIndex).parameters

    If projectName <> "" Then
        quotedValue = tiko_QuoteShellArgument(projectName)
        If quotedValue = "" Then
            tiko_SetStatus("Project name cannot be passed to this command")
            Return
        End If
        parameterText = tiko_ReplaceToolMacro(parameterText, "<P>", quotedValue)
    Else
        parameterText = tiko_ReplaceToolMacro(parameterText, "<P>", "")
    End If
    If mainSource <> "" Then
        quotedValue = tiko_QuoteShellArgument(mainSource)
        If quotedValue = "" Then
            tiko_SetStatus("Main source path cannot be passed to this command")
            Return
        End If
        parameterText = tiko_ReplaceToolMacro(parameterText, "<S>", quotedValue)
    Else
        parameterText = tiko_ReplaceToolMacro(parameterText, "<S>", "")
    End If
    If wordText <> "" Then
        quotedValue = tiko_QuoteShellArgument(wordText)
        If quotedValue = "" Then
            tiko_SetStatus("Current word cannot be passed to this command")
            Return
        End If
        parameterText = tiko_ReplaceToolMacro(parameterText, "<W>", quotedValue)
    Else
        parameterText = tiko_ReplaceToolMacro(parameterText, "<W>", "")
    End If
    If executableText <> "" Then
        quotedValue = tiko_QuoteShellArgument(executableText)
        If quotedValue = "" Then
            tiko_SetStatus("Executable path cannot be passed to this command")
            Return
        End If
        parameterText = tiko_ReplaceToolMacro(parameterText, "<E>", quotedValue)
    Else
        parameterText = tiko_ReplaceToolMacro(parameterText, "<E>", "")
    End If
    For charIndex As Integer = 1 To Len(parameterText)
        If Asc(Mid(parameterText, charIndex, 1)) < 32 AndAlso _
           Asc(Mid(parameterText, charIndex, 1)) <> 9 Then
            tiko_SetStatus("User Tool parameters contain a control character")
            Return
        End If
    Next charIndex

    commandText = tiko_QuoteShellArgument(Trim(tiko_UserTools(toolIndex).command))
    If commandText = "" Then
        tiko_SetStatus("The User Tool command contains unsupported characters")
        Return
    End If
    shellCommand = commandText
    If parameterText <> "" Then shellCommand &= " " & parameterText
    If Len(shellCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        tiko_SetStatus("User Tool command exceeds the native command limit")
        Return
    End If

    workingFolder = Trim(tiko_UserTools(toolIndex).working_folder)
    If workingFolder <> "" Then
        attributes = 0
        If system_IsDirectory(workingFolder) = 0 Then
            tiko_SetStatus("User Tool working folder does not exist")
            Return
        End If
        quotedWorkingFolder = tiko_QuoteShellArgument(workingFolder)
        If quotedWorkingFolder = "" Then
            tiko_SetStatus( _
                "User Tool working folder contains unsupported characters" _
            )
            Return
        End If
    End If

    /'
        Keep the tool's working directory inside its shell. ChDir changes the
        process-wide current directory and could race with build or run workers.
        FreeBASIC Shell waits for its command interpreter; Wait controls whether
        the launched program itself is detached by that interpreter.
    '/
    If tiko_UserTools(toolIndex).wait_finish = 0 Then
#If Defined(__FB_WIN32__)
        If tiko_UserTools(toolIndex).run_minimized <> 0 Then
            shellCommand = "start """" /MIN " & shellCommand
        Else
            shellCommand = "start """" /B " & shellCommand
        End If
#Else
        shellCommand &= " >/dev/null 2>&1 </dev/null &"
#EndIf
    End If
#If Defined(__FB_WIN32__)
    If tiko_UserTools(toolIndex).wait_finish <> 0 AndAlso tiko_UserTools(toolIndex).run_minimized <> 0 Then _
        shellCommand = "start """" /MIN /WAIT " & shellCommand
#EndIf
    If workingFolder <> "" Then
#If Defined(__FB_WIN32__)
        shellCommand = "cd /d " & quotedWorkingFolder & " && " & shellCommand
#Else
        shellCommand = "cd " & quotedWorkingFolder & " && " & shellCommand
#EndIf
    End If
    If Len(shellCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        tiko_SetStatus("User Tool command exceeds the native command limit")
        Return
    End If
    tiko_SetStatus("Running User Tool: " & tiko_UserTools(toolIndex).description)
    commandResult = Shell(shellCommand)
    If tiko_UserTools(toolIndex).wait_finish <> 0 Then
        If commandResult = 0 Then
            tiko_SetStatus("User Tool finished: " & _
                tiko_UserTools(toolIndex).description)
        Else
            tiko_SetStatus("User Tool failed with exit code " & _
                LTrim(Str(commandResult)))
        End If
    End If
End Sub


Sub tiko_RunUserTool(ByVal toolIndex As Integer, ByVal runPrompt As Integer)

    Dim As Integer dialogHeight = 150
    Dim As Integer dialogWidth = 440
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    If toolIndex < 0 OrElse toolIndex >= tiko_UserToolCount OrElse _
       toolIndex >= TIKO_MAX_USER_TOOLS OrElse tiko_ActiveDialog <> 0 Then Return
    If runPrompt <> 0 AndAlso tiko_UserTools(toolIndex).prompt_run <> 0 Then
        backend_GetSize screenWidth, screenHeight
        tiko_PendingUserTool = toolIndex
        tiko_ConfirmAction = TIKO_CONFIRM_USER_TOOL
        tiko_ActiveDialog = confirmdialog_Create( _
            "tiko_user_tool_confirm", tiko_TranslateUI("Confirm User Tool"), _
            tiko_TranslateUI("Run User Tool") & ": " & _
                tiko_UserTools(toolIndex).description & "?", _
            (screenWidth - dialogWidth) \ 2, _
            (screenHeight - dialogHeight) \ 2, tiko_TranslateUI("Run") _
        )
        If tiko_ActiveDialog <> 0 Then
            tiko_ActiveDialogKind = TIKO_DIALOG_CONFIRM
            gui_AddWidget(tiko_ActiveDialog)
        Else
            tiko_PendingUserTool = -1
            tiko_ConfirmAction = TIKO_CONFIRM_NONE
        End If
        Return
    End If
    tiko_RunUserToolNow(toolIndex)
End Sub


Sub tiko_RunUserToolsForAction(ByVal actionCode As Integer)
    If actionCode < TIKO_USER_TOOL_PRECOMPILE OrElse _
       actionCode > TIKO_USER_TOOL_STARTUP Then Return
    For toolIndex As Integer = 0 To tiko_UserToolCount - 1
        If tiko_UserTools(toolIndex).action = actionCode Then _
            tiko_RunUserTool(toolIndex, 0)
    Next toolIndex
End Sub


Sub tiko_ProcessUserToolHotkeys()
    Dim As Integer controlDown = IIf(input_KeyPressed(FB.SC_CONTROL), -1, 0)
    Dim As Integer altDown = IIf(input_KeyPressed(FB.SC_ALT), -1, 0)
    Dim As Integer shiftDown = IIf( _
        input_KeyPressed(FB.SC_LSHIFT) OrElse _
        input_KeyPressed(FB.SC_RSHIFT), -1, 0 _
    )
    tiko_UserToolHotkeyHandled = 0
    If tiko_PendingShortcutAction <> TIKO_ACTION_NONE Then Return
    If gui_IsModalOpen() <> 0 OrElse tiko_ActiveMenuIndex >= 0 Then Return
    If tiko_PendingUserToolHotkey >= 0 Then
        Dim As Integer toolIndex = tiko_PendingUserToolHotkey
        tiko_PendingUserToolHotkey = -1
        If toolIndex < tiko_UserToolCount AndAlso _
           tiko_UserTools(toolIndex).action = TIKO_USER_TOOL_SELECTED Then
            tiko_UserToolHotkeyHandled = -1
            tiko_RunUserTool(toolIndex)
        End If
        Return
    End If
    If altDown <> 0 AndAlso controlDown = 0 Then
        If input_KeyPressEvent(FB.SC_F) <> 0 OrElse _
           input_KeyPressEvent(FB.SC_E) <> 0 OrElse _
           input_KeyPressEvent(FB.SC_S) <> 0 OrElse _
           input_KeyPressEvent(FB.SC_V) <> 0 OrElse _
           input_KeyPressEvent(FB.SC_P) <> 0 OrElse _
           input_KeyPressEvent(FB.SC_C) <> 0 OrElse _
           input_KeyPressEvent(FB.SC_D) <> 0 OrElse _
           input_KeyPressEvent(FB.SC_H) <> 0 Then Return
    End If
    For toolIndex As Integer = 0 To tiko_UserToolCount - 1
        If tiko_UserTools(toolIndex).action <> TIKO_USER_TOOL_SELECTED Then _
            Continue For
        Dim As Integer keyCode = tiko_ToolKeyCode(tiko_UserTools(toolIndex).key)
        If keyCode = 0 OrElse input_KeyPressEvent(keyCode) = 0 Then Continue For
        If controlDown <> IIf(tiko_UserTools(toolIndex).key_control, -1, 0) OrElse _
           altDown <> IIf(tiko_UserTools(toolIndex).key_alt, -1, 0) OrElse _
           shiftDown <> IIf(tiko_UserTools(toolIndex).key_shift, -1, 0) Then _
            Continue For
        tiko_UserToolHotkeyHandled = -1
        tiko_RunUserTool(toolIndex)
        Return
    Next toolIndex
End Sub

' end of tiko_native_tools.bi
