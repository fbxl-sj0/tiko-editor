/'
    Project: Tiko Editor Native UI
    -----------------------------

    File: tiko_native_ui.bi

    Purpose:

        Build Tiko's main editor shell from omaGUI widgets and application-owned
        drawing callbacks.

    Responsibilities:

        - reproduce Tiko's menu, explorer, toolbar, document tabs, and statusbar
        - connect the visible native controls to editor operations
        - keep layout and appearance policy in the Tiko application layer

    This file intentionally does NOT contain:

        - generic widget behavior that belongs in omaGUI
        - platform window, input, or clipboard implementations
        - the Windows-only editor implementation
'/

#pragma once

Const TIKO_VISUAL_MENU_BAR As Integer = 1
Const TIKO_VISUAL_PANEL As Integer = 2
Const TIKO_VISUAL_TAB_STRIP As Integer = 3
Const TIKO_VISUAL_STATUS_BAR As Integer = 4
Const TIKO_VISUAL_OUTPUT_TABS As Integer = 5
Const TIKO_VISUAL_FIND_BAR As Integer = 6

Declare Function tiko_ExplorerCategoryAt(ByVal localY As Integer) As Integer
Declare Sub tiko_OutputTabsRender(ByVal w As Widget Ptr)
Declare Sub tiko_OutputTabsUpdate(ByVal w As Widget Ptr)
Declare Sub tiko_StatusBarUpdate(ByVal w As Widget Ptr)
Declare Sub tiko_FindBarRender(ByVal w As Widget Ptr)
Declare Sub tiko_ShowRecentSessions(ByVal parentItemIndex As Integer)
Declare Function tiko_OutputTabLeft(ByVal tabIndex As Integer) As Integer
Declare Function tiko_OutputTabWidth(ByVal tabIndex As Integer) As Integer

Function tiko_MenuBarHeight() As Integer

    If tiko_CompactMenusEnabled <> 0 Then _
        Return TIKO_MENU_HEIGHT_COMPACT
    Return TIKO_MENU_HEIGHT_NORMAL

End Function


Function tiko_MenuItemHeight() As Integer

    If tiko_CompactMenusEnabled <> 0 Then _
        Return TIKO_MENU_ITEM_HEIGHT_COMPACT
    Return TIKO_MENU_ITEM_HEIGHT_NORMAL

End Function


Function tiko_ExplorerRowHeight() As Integer

    If tiko_CompactMenusEnabled <> 0 Then _
        Return TIKO_EXPLORER_ROW_HEIGHT_COMPACT
    Return TIKO_EXPLORER_ROW_HEIGHT_NORMAL

End Function


Private Sub tiko_SetPopupMenuItemHeight()

    If tiko_PopupMenu = 0 Then Exit Sub
    menu_SetItemHeight(tiko_PopupMenu, tiko_MenuItemHeight())
    ' Match the reference popup's outer breathing room and shared columns.
    menu_SetInsets(tiko_PopupMenu, 10, 32, 32, 14)

End Sub

Private Function tiko_CanRunCurrentExecutable() As Integer

    Dim As Integer buildProfileIndex = tiko_ActiveBuildProfileIndex()
    Dim As String sourcePath

    If buildProfileIndex < 0 OrElse _
       tiko_BuildProfileOutputKind(buildProfileIndex) <> _
           TIKO_BUILD_OUTPUT_EXECUTABLE Then Return 0

    If tiko_ProjectActive <> 0 Then
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).file_type = 1 AndAlso _
               tiko_Documents(documentIndex).is_missing = 0 AndAlso _
               tiko_Documents(documentIndex).path <> "" Then
                sourcePath = tiko_Documents(documentIndex).path
                Exit For
            End If
        Next documentIndex
    Elseif tiko_HasActiveDocument() <> 0 Then
        sourcePath = tiko_Documents(tiko_ActiveDocument).path
    End If

    If sourcePath = "" Then Return 0
    Return tiko_NativeFileExists(tiko_OutputPathForSource(sourcePath))

End Function


Private Sub tiko_SetMenuItemDetails(ByVal menuWidget As Widget Ptr, ByVal itemIndex As Integer, ByVal actionId As Integer)

    Dim As Integer isEnabled = -1
    Dim As Integer isChecked
    Dim As Integer hasSubmenu
    Dim As Integer hasDocument = tiko_HasActiveDocument()
    Dim As Integer hasDocuments = tiko_HasLoadedDocuments()
    Dim As Integer hasBuildTarget = IIf( _
        tiko_ProjectActive <> 0 OrElse hasDocument <> 0, -1, 0 _
    )
    Dim As String shortcutText
    Dim As Integer profileIndex
    Dim As TextBoxData Ptr textData
    If tiko_Editor <> 0 Then textData = tiko_Editor->data
    Dim As Integer shortcutIndex = tiko_FindShortcutIndex(actionId)
    If shortcutIndex >= 0 Then shortcutText = tiko_ShortcutDisplayChord( _
        tiko_ShortcutEffectiveChord(tiko_NativeShortcuts(shortcutIndex)) _
    )

    Select Case actionId
    Case TIKO_ACTION_RECENT_FILES, TIKO_ACTION_RECENT_PROJECTS, _
         TIKO_ACTION_PREFERENCES_MENU, TIKO_ACTION_USER_TOOLS_MENU, TIKO_ACTION_BUILD_PROFILES_MENU
        hasSubmenu = -1
    Case TIKO_ACTION_RECENT_SESSIONS
        hasSubmenu = -1
        isEnabled = hasDocument
    Case TIKO_ACTION_CLOSE, TIKO_ACTION_CLOSE_ALL, TIKO_ACTION_SAVE, TIKO_ACTION_SAVE_ALL, _
         TIKO_ACTION_SAVE_AS, TIKO_ACTION_FIND, TIKO_ACTION_REPLACE, TIKO_ACTION_GOTO_LINE, _
         TIKO_ACTION_DUPLICATE_LINE, TIKO_ACTION_DELETE_LINE, TIKO_ACTION_SELECT_LINE, _
         TIKO_ACTION_SELECT_ALL, TIKO_ACTION_MOVE_LINE_UP, TIKO_ACTION_MOVE_LINE_DOWN, _
         TIKO_ACTION_COMMENT_BLOCK, TIKO_ACTION_UNCOMMENT_BLOCK, TIKO_ACTION_BOOKMARK_TOGGLE, _
         TIKO_ACTION_BOOKMARK_NEXT, TIKO_ACTION_BOOKMARK_PREVIOUS, _
         TIKO_ACTION_BOOKMARK_CLEAR, TIKO_ACTION_TOGGLE_BREAKPOINT, _
         TIKO_ACTION_DELETE_BREAKPOINTS, TIKO_ACTION_FOLD_TOGGLE, _
         TIKO_ACTION_FOLD_BELOW, TIKO_ACTION_FOLD_ALL, TIKO_ACTION_UNFOLD_ALL, _
         TIKO_ACTION_GOTO_DEFINITION, TIKO_ACTION_LAST_POSITION, _
         TIKO_ACTION_NEXT_FUNCTION, _
         TIKO_ACTION_PREVIOUS_FUNCTION, TIKO_ACTION_NEXT_COMPILER_DIAGNOSTIC, _
         TIKO_ACTION_PREVIOUS_COMPILER_DIAGNOSTIC, _
         TIKO_ACTION_VIEW_TODO, TIKO_ACTION_VIEW_NOTES, _
         TIKO_ACTION_ZOOM_IN, TIKO_ACTION_ZOOM_OUT, TIKO_ACTION_ZOOM_RESET, _
         TIKO_ACTION_SPLIT_LEFT_RIGHT, TIKO_ACTION_SPLIT_TOP_BOTTOM, _
         TIKO_ACTION_CLOSE_OTHERS, TIKO_ACTION_CLOSE_TABS_LEFT, _
         TIKO_ACTION_CLOSE_TABS_RIGHT
        isEnabled = hasDocument
    Case TIKO_ACTION_FIND_IN_FILES
        isEnabled = hasDocuments
    Case TIKO_ACTION_GOTO_HEADER
        isEnabled = IIf( _
            hasDocument <> 0 AndAlso _
            tiko_FindRelatedDocument(tiko_ActiveDocument, 0) >= 0, -1, 0 _
        )
    Case TIKO_ACTION_GOTO_SOURCE
        isEnabled = IIf( _
            hasDocument <> 0 AndAlso _
            tiko_FindRelatedDocument(tiko_ActiveDocument, 1) >= 0, -1, 0 _
        )
    Case TIKO_ACTION_GOTO_MAIN
        isEnabled = IIf( _
            hasDocument <> 0 AndAlso _
            tiko_FindRelatedDocument(tiko_ActiveDocument, 2) >= 0, -1, 0 _
        )
    Case TIKO_ACTION_GOTO_RESOURCE
        isEnabled = IIf( _
            hasDocument <> 0 AndAlso _
            tiko_FindRelatedDocument(tiko_ActiveDocument, 3) >= 0, -1, 0 _
        )
    Case TIKO_ACTION_BUILD, TIKO_ACTION_BUILD_RUN, TIKO_ACTION_REBUILD_ALL, _
         TIKO_ACTION_COMMAND_LINE, TIKO_ACTION_DEBUG_START
        isEnabled = hasBuildTarget
    Case TIKO_ACTION_BUILD_ANDROID_APK
#If Defined(__FB_ANDROID__)
        isEnabled = tiko_CanBuildAndroidApk()
#Else
        isEnabled = 0
#EndIf
    Case TIKO_ACTION_QUICK_RUN
        isEnabled = IIf( _
            tiko_ProjectActive = 0 AndAlso hasDocument <> 0, -1, 0 _
        )
    Case TIKO_ACTION_RUN_EXECUTABLE
        isEnabled = tiko_CanRunCurrentExecutable()
    Case TIKO_ACTION_RENAME
        isEnabled = 0
        If hasDocument <> 0 Then isEnabled = IIf(tiko_Documents(tiko_ActiveDocument).path <> "", -1, 0)
    Case TIKO_ACTION_UNDO
        isEnabled = 0
        If hasDocument <> 0 AndAlso textData <> 0 Then _
            isEnabled = IIf(textData->undoCount > 0, -1, 0)
    Case TIKO_ACTION_REDO
        isEnabled = 0
        If hasDocument <> 0 AndAlso textData <> 0 Then _
            isEnabled = IIf(textData->redoCount > 0, -1, 0)
    Case TIKO_ACTION_CUT, TIKO_ACTION_COPY
        isEnabled = 0
        If hasDocument <> 0 AndAlso textData <> 0 Then _
            isEnabled = IIf(textData->sel_start <> textData->sel_end OrElse _
            textData->sel_start_virtual_space <> textData->sel_end_virtual_space, -1, 0)
    Case TIKO_ACTION_PASTE
        isEnabled = IIf( _
            hasDocument <> 0 AndAlso clipboard_GetText() <> "", -1, 0 _
        )
    Case TIKO_ACTION_PROJECT_CLOSE, TIKO_ACTION_PROJECT_SAVE, TIKO_ACTION_PROJECT_SAVE_AS, _
         TIKO_ACTION_PROJECT_ADD_FILE, TIKO_ACTION_PROJECT_OPTIONS
        isEnabled = tiko_ProjectActive
    Case TIKO_ACTION_SESSION_SAVE
        isEnabled = IIf( _
            hasDocument <> 0 AndAlso tiko_ProjectActive = 0, -1, 0 _
        )
    Case TIKO_ACTION_SESSION_CLOSE
        isEnabled = IIf( _
            hasDocument <> 0 AndAlso tiko_SessionActive <> 0, -1, 0 _
        )
    Case TIKO_ACTION_DEBUG_STOP, TIKO_ACTION_DEBUG_STEP_INTO, TIKO_ACTION_DEBUG_STEP_OVER, _
         TIKO_ACTION_DEBUG_STEP_OUT, TIKO_ACTION_DEBUG_RUN_TO_CURSOR
        isEnabled = tiko_DebuggerActive
    Case TIKO_ACTION_TOGGLE_PANEL
        isChecked = tiko_ShowSidePanel
    Case TIKO_ACTION_EXPLORER
        isChecked = IIf(tiko_ShowSidePanel <> 0 AndAlso tiko_SidePanelPage = 0, -1, 0)
    Case TIKO_ACTION_FUNCTIONS
        isEnabled = hasDocument
        isChecked = IIf(tiko_ShowSidePanel <> 0 AndAlso tiko_SidePanelPage = 1, -1, 0)
    Case TIKO_ACTION_BOOKMARKS
        isEnabled = hasDocument
        isChecked = IIf(tiko_ShowSidePanel <> 0 AndAlso tiko_SidePanelPage = 2, -1, 0)
    Case TIKO_ACTION_TOGGLE_OUTPUT
        isChecked = tiko_ShowOutput
    Case TIKO_ACTION_BUILD_PROFILE_BASE To TIKO_ACTION_BUILD_PROFILE_BASE + TIKO_MAX_BUILD_PROFILES - 1
        profileIndex = actionId - TIKO_ACTION_BUILD_PROFILE_BASE
        isChecked = IIf(profileIndex = tiko_ActiveBuildProfileIndex(), -1, 0)
        If profileIndex >= 0 AndAlso _
           profileIndex < tiko_BuildProfileCount Then _
            shortcutText = tiko_ShortcutDisplayChord( _
                tiko_BuildProfiles(profileIndex).shortcut _
            )
    End Select
    menu_SetItemDetails(menuWidget, itemIndex, shortcutText, isEnabled, isChecked, hasSubmenu)

End Sub

Private Sub tiko_MenuBarSwitch(ByVal context As Any Ptr, ByVal direction As Integer)
    ' A zero direction reports a closed popup. Clear the bar highlight.
    If direction = 0 Then
        tiko_ActiveMenuIndex = -1
        Exit Sub
    End If
    If tiko_ActiveMenuIndex < 0 OrElse tiko_ActiveMenuIndex >= TIKO_MENU_COUNT Then Exit Sub
    Dim As Integer menuIndex = tiko_ActiveMenuIndex + direction
    If menuIndex < 0 Then menuIndex = TIKO_MENU_COUNT - 1
    If menuIndex >= TIKO_MENU_COUNT Then menuIndex = 0
    tiko_ShowMenu(menuIndex, tiko_MenuLeft(menuIndex))
    If tiko_PopupMenu = 0 Then Exit Sub
    menu_ShowAt(tiko_PopupMenu, tiko_PopupMenu->ax, tiko_PopupMenu->ay, -1)
End Sub

Private Sub tiko_SubmenuAddCommand(ByVal submenuWidget As Widget Ptr, ByVal caption As String, ByVal actionId As Integer)
    Dim As MenuData Ptr d = submenuWidget->data
    Dim As Integer itemIndex = d->count
    menu_AddDisplayCommand(submenuWidget, tiko_TranslateUI(caption), actionId)
    If d->count > itemIndex Then tiko_SetMenuItemDetails(submenuWidget, itemIndex, actionId)
End Sub

Private Sub tiko_AttachMenuSubmenus()

    Dim As MenuData Ptr parentData = tiko_PopupMenu->data
    For parentItem As Integer = 0 To parentData->count - 1
        If parentData->item_submenu(parentItem) = 0 Then Continue For
        Dim As Widget Ptr submenuWidget = menu_Create("tiko_popup_submenu_" & LTrim(Str(parentItem)), 0, 0)
        If submenuWidget = 0 Then Continue For
        menu_BeginUpdate(submenuWidget)
        menu_SetItemHeight(submenuWidget, tiko_MenuItemHeight())
        menu_SetInsets(submenuWidget, 10, 32, 32, 14)
        menu_SetSelectionHandler(submenuWidget, @tiko_OnMenuSelection, submenuWidget)
        Dim As Integer actionId = tiko_CurrentMenuActions(parentItem)
        Select Case actionId
        Case TIKO_ACTION_PREFERENCES_MENU
            tiko_SubmenuAddCommand(submenuWidget, "Environment Options...", TIKO_ACTION_ENVIRONMENT_OPTIONS)
            tiko_SubmenuAddCommand(submenuWidget, "Keyboard Shortcuts...", TIKO_ACTION_KEYBOARD_SHORTCUTS)
            tiko_SubmenuAddCommand(submenuWidget, "Build Configurations...", TIKO_ACTION_BUILD_PROFILE_CONFIGURE)
            tiko_SubmenuAddCommand(submenuWidget, "Explorer Categories...", TIKO_ACTION_EXPLORER_CATEGORIES)
        Case TIKO_ACTION_USER_TOOLS_MENU
            tiko_SubmenuAddCommand(submenuWidget, "User Tools...", TIKO_ACTION_USER_TOOLS)
            For toolIndex As Integer = 0 To tiko_UserToolCount - 1
                If tiko_UserTools(toolIndex).display_menu <> 0 AndAlso _
                   tiko_UserTools(toolIndex).action = TIKO_USER_TOOL_SELECTED Then _
                    tiko_SubmenuAddCommand(submenuWidget, tiko_UserTools(toolIndex).description, TIKO_USER_TOOL_MENU_ACTION_BASE + toolIndex)
            Next toolIndex
        Case TIKO_ACTION_BUILD_PROFILES_MENU
            tiko_SubmenuAddCommand(submenuWidget, "Build Configurations...", TIKO_ACTION_BUILD_PROFILE_CONFIGURE)
            For profileIndex As Integer = 0 To tiko_BuildProfileCount - 1
                tiko_SubmenuAddCommand(submenuWidget, tiko_BuildProfiles(profileIndex).description, TIKO_ACTION_BUILD_PROFILE_BASE + profileIndex)
            Next profileIndex
        Case TIKO_ACTION_RECENT_FILES, TIKO_ACTION_RECENT_PROJECTS, TIKO_ACTION_RECENT_SESSIONS
            Dim As Integer recentCount
            Dim As Integer recentCapacity = TIKO_RECENT_PATH_COUNT
            If actionId = TIKO_ACTION_RECENT_SESSIONS Then recentCapacity = TIKO_RECENT_SESSION_COUNT
            For recentIndex As Integer = 0 To recentCapacity - 1
                Dim As String recentPath
                Dim As Integer recentAction
                Select Case actionId
                Case TIKO_ACTION_RECENT_FILES
                    recentPath = tiko_RecentFiles(recentIndex)
                    recentAction = TIKO_ACTION_FILE_RECENT_BASE + recentIndex
                Case TIKO_ACTION_RECENT_PROJECTS
                    recentPath = tiko_RecentProjects(recentIndex)
                    recentAction = TIKO_ACTION_PROJECT_RECENT_BASE + recentIndex
                Case Else
                    recentPath = tiko_RecentSessions(recentIndex)
                    recentAction = TIKO_ACTION_SESSION_RECENT_BASE + recentIndex
                End Select
                If recentPath <> "" Then
                    tiko_SubmenuAddCommand(submenuWidget, recentPath, recentAction)
                    recentCount += 1
                End If
            Next recentIndex
            If recentCount = 0 Then
                tiko_SubmenuAddCommand(submenuWidget, "No recent items", TIKO_ACTION_NONE)
                menu_SetItemDetails(submenuWidget, 0, "", 0)
            Else
                menu_AddSeparator(submenuWidget)
                Select Case actionId
                Case TIKO_ACTION_RECENT_FILES: tiko_SubmenuAddCommand(submenuWidget, "Clear List", TIKO_ACTION_CLEAR_RECENT_FILES)
                Case TIKO_ACTION_RECENT_PROJECTS: tiko_SubmenuAddCommand(submenuWidget, "Clear List", TIKO_ACTION_CLEAR_RECENT_PROJECTS)
                Case Else: tiko_SubmenuAddCommand(submenuWidget, "Clear List", TIKO_ACTION_CLEAR_RECENT_SESSIONS)
                End Select
            End If
        End Select
        menu_EndUpdate(submenuWidget)
        If menu_SetSubmenu(tiko_PopupMenu, parentItem, submenuWidget) = 0 Then
            menu_Destroy(submenuWidget)
            Delete submenuWidget
        End If
    Next parentItem

End Sub

Const TIKO_OUTPUT_TAB_COUNT As Integer = 5
Dim Shared As ZString * 24 tiko_OutputTabNames(0 To TIKO_OUTPUT_TAB_COUNT - 1) = _
    {"COMPILER RESULTS", "COMPILER LOG FILE", "SEARCH RESULTS", "TODO", "NOTES"}

Private Function tiko_OutputTabCaption(ByVal tabIndex As Integer) As String

    If tabIndex < 0 OrElse tabIndex >= TIKO_OUTPUT_TAB_COUNT Then Return ""
    Select Case tabIndex
    Case 0
        Return tiko_TranslateUIKey(tiko_OutputTabNames(tabIndex), 191)
    Case 1
        Return tiko_TranslateUIKey(tiko_OutputTabNames(tabIndex), 252)
    Case 2
        Return tiko_TranslateUIKey(tiko_OutputTabNames(tabIndex), 262)
    Case 3
        Return tiko_TranslateUIKey(tiko_OutputTabNames(tabIndex), 263)
    Case 4
        Return tiko_TranslateUIKey(tiko_OutputTabNames(tabIndex), 264)
    End Select

    Return tiko_OutputTabNames(tabIndex)

End Function

Function tiko_CreateVisualWidget( _
    ByVal widgetName As String, ByVal x As Integer, ByVal y As Integer, _
    ByVal widgetWidth As Integer, ByVal widgetHeight As Integer, _
    ByVal controlKind As Integer _
) As Widget Ptr

    Dim As Widget Ptr wgt = New Widget
    Dim As TikoVisualData Ptr visualData = New TikoVisualData

    If wgt = 0 OrElse visualData = 0 Then
        If wgt <> 0 Then Delete wgt
        If visualData <> 0 Then Delete visualData
        Return 0
    End If

    wgt->name = widgetName
    wgt->x = x
    wgt->y = y
    wgt->w = widgetWidth
    wgt->h = widgetHeight
    wgt->visible = -1
    wgt->enabled = -1
    wgt->data = visualData
    wgt->destroy = @tiko_VisualDestroy

    Select Case controlKind
    Case TIKO_VISUAL_MENU_BAR
        wgt->render = @tiko_MenuBarRender
        wgt->update = @tiko_MenuBarUpdate
    Case TIKO_VISUAL_PANEL
        wgt->render = @tiko_PanelRender
        wgt->update = @tiko_PanelUpdate
    Case TIKO_VISUAL_TAB_STRIP
        wgt->render = @tiko_TabStripRender
        wgt->update = @tiko_TabStripUpdate
    Case TIKO_VISUAL_STATUS_BAR
        wgt->render = @tiko_StatusBarRender
        wgt->update = @tiko_StatusBarUpdate
    Case TIKO_VISUAL_OUTPUT_TABS
        wgt->render = @tiko_OutputTabsRender
        wgt->update = @tiko_OutputTabsUpdate
    Case TIKO_VISUAL_FIND_BAR
        wgt->render = @tiko_FindBarRender
        wgt->update = 0
    Case Else
        Delete visualData
        Delete wgt
        Return 0
    End Select

    Return wgt

End Function


Sub tiko_VisualDestroy(ByVal w As Widget Ptr)
    If w <> 0 AndAlso w->data <> 0 Then Delete Cast(TikoVisualData Ptr, w->data)
End Sub


Private Function tiko_MenuCaption(ByVal menuIndex As Integer) As String

    If menuIndex < 0 OrElse menuIndex >= TIKO_MENU_COUNT Then Return ""
    Select Case menuIndex
    Case 0: Return tiko_TranslateUIKey(tiko_MenuNames(menuIndex), 2)
    Case 1: Return tiko_TranslateUIKey(tiko_MenuNames(menuIndex), 14)
    Case 2: Return tiko_TranslateUIKey(tiko_MenuNames(menuIndex), 42)
    Case 3: Return tiko_TranslateUIKey(tiko_MenuNames(menuIndex), 54)
    Case 4: Return tiko_TranslateUIKey(tiko_MenuNames(menuIndex), 63)
    Case 5: Return tiko_TranslateUIKey(tiko_MenuNames(menuIndex), 64)
    Case 6: Return tiko_TranslateUIKey(tiko_MenuNames(menuIndex), 309)
    Case 7: Return tiko_TranslateUIKey(tiko_MenuNames(menuIndex), 73)
    End Select

    Return tiko_MenuNames(menuIndex)

End Function


Function tiko_MenuLeft(ByVal menuIndex As Integer) As Integer

    Dim As Integer leftPosition = 4

    If menuIndex < 0 OrElse menuIndex >= TIKO_MENU_COUNT Then Return leftPosition

    For itemIndex As Integer = 0 To menuIndex - 1
        leftPosition += backend_GetTextWidth(tiko_MenuCaption(itemIndex)) + 16
    Next itemIndex

    Return leftPosition

End Function


Function tiko_MenuIndexAt(ByVal mouseX As Integer, ByVal mouseY As Integer) As Integer

    If mouseY < 0 OrElse mouseY >= tiko_MenuBarHeight() Then Return -1

    For itemIndex As Integer = 0 To TIKO_MENU_COUNT - 1
        Dim As Integer itemLeft = tiko_MenuLeft(itemIndex)
        Dim As Integer itemRight = itemLeft + _
            backend_GetTextWidth(tiko_MenuCaption(itemIndex)) + 16
        If mouseX >= itemLeft AndAlso mouseX < itemRight Then Return itemIndex
    Next itemIndex

    Return -1

End Function


Sub tiko_MenuBarRender(ByVal w As Widget Ptr)

    Dim As Integer mouseX = input_MouseX()
    Dim As Integer mouseY = input_MouseY()

    backend_Rect(w->ax, w->ay, w->w, w->h, tiko_ColorMenu, -1)

    For itemIndex As Integer = 0 To TIKO_MENU_COUNT - 1
        Dim As Integer itemLeft = tiko_MenuLeft(itemIndex)
        Dim As String itemCaption = tiko_MenuCaption(itemIndex)
        Dim As Integer itemWidth = backend_GetTextWidth(itemCaption) + 16
        Dim As ULong itemColor = tiko_ColorMenu
        Dim As ULong itemTextColor = tiko_ColorMenuText

        If tiko_ActiveMenuIndex = itemIndex OrElse _
           (mouseY >= w->ay AndAlso mouseY < w->ay + w->h AndAlso _
            mouseX >= itemLeft AndAlso mouseX < itemLeft + itemWidth) Then
            itemColor = tiko_ColorMenuHot
            itemTextColor = tiko_ColorMenuHotText
        End If

        backend_Rect(itemLeft, w->ay + 2, itemWidth, w->h - 4, itemColor, -1)
        backend_Print( _
            itemLeft + 6, w->ay + (w->h - backend_GetTextHeight()) \ 2, _
            itemTextColor, itemCaption _
        )
    Next itemIndex

    backend_Line(w->ax, w->ay + w->h - 1, w->ax + w->w - 1, _
        w->ay + w->h - 1, tiko_ColorLine)

End Sub


Sub tiko_MenuBarUpdate(ByVal w As Widget Ptr)

    Dim As TikoVisualData Ptr visualData = Cast(TikoVisualData Ptr, w->data)
    Dim As Integer mouseButtons = input_MouseButtons()

    If mouseButtons = 0 AndAlso tiko_ActiveMenuIndex >= 0 Then
        Dim As Integer hoveredMenu = tiko_MenuIndexAt(input_MouseX(), input_MouseY())
        If hoveredMenu >= 0 AndAlso hoveredMenu <> tiko_ActiveMenuIndex Then _
            tiko_ShowMenu(hoveredMenu, tiko_MenuLeft(hoveredMenu))
    End If
    If mouseButtons And 1 Then
        If visualData->pointer_down = 0 Then
            Dim As Integer menuIndex = tiko_MenuIndexAt(input_MouseX(), input_MouseY())
            visualData->pointer_down = -1

            If menuIndex >= 0 Then
                If menuIndex = tiko_ActiveMenuIndex AndAlso _
                   tiko_PopupMenu <> 0 AndAlso tiko_PopupMenu->visible <> 0 Then
                    tiko_CloseMenu
                Else
                    tiko_ShowMenu(menuIndex, tiko_MenuLeft(menuIndex))
                End If
            End If
        End If
    Else
        visualData->pointer_down = 0
    End If

End Sub


Sub tiko_DismissMenuOnOutsideClick()

    Static As Integer previousButtons
    Dim As Integer mouseButtons = input_MouseButtons()

    If mouseButtons = 0 Then
        previousButtons = 0
        Exit Sub
    End If
    If previousButtons <> 0 Then Exit Sub
    previousButtons = -1

    If tiko_ActiveMenuIndex < 0 OrElse tiko_PopupMenu = 0 OrElse _
       tiko_PopupMenu->visible = 0 Then Exit Sub

    Dim As Integer mouseX = input_MouseX()
    Dim As Integer mouseY = input_MouseY()
    If (mouseX >= tiko_PopupMenu->ax AndAlso _
        mouseX < tiko_PopupMenu->ax + tiko_PopupMenu->w AndAlso _
        mouseY >= tiko_PopupMenu->ay AndAlso _
        mouseY < tiko_PopupMenu->ay + tiko_PopupMenu->h) Then Exit Sub
    Dim As Widget Ptr branch = tiko_PopupMenu
    For menuDepth As Integer = 0 To MENU_MAX_NESTING - 1
        If branch = 0 OrElse branch->visible = 0 Then Exit For
        If mouseX >= branch->ax AndAlso mouseX < branch->ax + branch->w AndAlso _
           mouseY >= branch->ay AndAlso mouseY < branch->ay + branch->h Then Exit Sub
        Dim As MenuData Ptr branchData = branch->data
        If branchData->open_submenu < 0 OrElse branchData->open_submenu >= branchData->count Then Exit For
        branch = branchData->submenus(branchData->open_submenu)
    Next menuDepth
    If mouseY >= 0 AndAlso mouseY < tiko_MenuBarHeight() Then Exit Sub

    tiko_CloseMenu

End Sub


Sub tiko_AddPopupItem(ByVal labelText As String, ByVal actionId As Integer)

    If tiko_PopupMenu = 0 OrElse _
       tiko_CurrentMenuActionCount >= UBound(tiko_CurrentMenuActions) + 1 Then Exit Sub

    tiko_CurrentMenuActions(tiko_CurrentMenuActionCount) = actionId
    menu_AddDisplayItem( _
        tiko_PopupMenu, tiko_TranslateUI(labelText), 0 _
    )
    tiko_SetMenuItemDetails(tiko_PopupMenu, tiko_CurrentMenuActionCount, actionId)
    tiko_CurrentMenuActionCount += 1

End Sub


Sub tiko_AddPopupSeparator()

    If tiko_PopupMenu = 0 OrElse _
       tiko_CurrentMenuActionCount >= UBound(tiko_CurrentMenuActions) + 1 Then Exit Sub

    tiko_CurrentMenuActions(tiko_CurrentMenuActionCount) = TIKO_ACTION_NONE
    menu_AddSeparator(tiko_PopupMenu)
    tiko_CurrentMenuActionCount += 1

End Sub


Private Function tiko_ContextIncludePathForEditor( _
    ByVal editorWidget As Widget Ptr _
) As String

    Dim As TextBoxData Ptr textData
    Dim As Integer lineStart
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer filenameStart
    Dim As Integer closingPosition
    Dim As Integer isAbsolute
    Dim As String sourceLine
    Dim As String includeText
    Dim As String includeName
    Dim As String sourcePath
    Dim As String sourceDirectory
    Dim As String candidatePath

    If tiko_IsEditorWidget(editorWidget) = 0 OrElse _
       editorWidget->data = 0 OrElse _
       tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return ""

    textData = Cast(TextBoxData Ptr, editorWidget->data)
    lineStart = tiko_LineStartAt(textData->text, textData->cursor_pos)
    tiko_GetLineRange(textData->text, lineStart, lineEnd, lineAfter)
    sourceLine = Trim(Mid( _
        textData->text, lineStart + 1, lineEnd - lineStart _
    ))

    If UCase(Left(sourceLine, 14)) = "#INCLUDE ONCE " Then
        includeText = Trim(Mid(sourceLine, 15))
    Elseif UCase(Left(sourceLine, 9)) = "#INCLUDE " Then
        includeText = Trim(Mid(sourceLine, 10))
    Else
        Return ""
    End If

    If Left(includeText, 1) = Chr(34) Then
        closingPosition = Instr(2, includeText, Chr(34))
        If closingPosition <= 2 Then Return ""
        includeName = Mid(includeText, 2, closingPosition - 2)
    Elseif Left(includeText, 1) = "<" Then
        closingPosition = Instr(2, includeText, ">")
        If closingPosition <= 2 Then Return ""
        includeName = Mid(includeText, 2, closingPosition - 2)
    Else
        closingPosition = Instr(includeText, "'")
        If closingPosition > 0 Then _
            includeText = Left(includeText, closingPosition - 1)
        includeName = Trim(includeText)
        filenameStart = Instr(includeName, " ")
        If filenameStart > 0 Then _
            includeName = Left(includeName, filenameStart - 1)
    End If
    If includeName = "" Then Return ""

    isAbsolute = IIf(Left(includeName, 1) = "/", -1, 0)
#If Defined(__FB_WIN32__)
    If Len(includeName) >= 3 AndAlso Mid(includeName, 2, 1) = ":" Then _
        isAbsolute = -1
    If Left(includeName, 2) = Chr(92) & Chr(92) Then isAbsolute = -1
#EndIf
    If isAbsolute <> 0 Then
        If tiko_NativeFileExists(includeName) <> 0 Then Return includeName
        Return ""
    End If

    sourcePath = tiko_Documents(tiko_ActiveDocument).path
    sourceDirectory = tiko_ProjectDirectory(sourcePath)
#If Defined(__FB_WIN32__)
    If Right(sourceDirectory, 1) = "/" OrElse _
       Right(sourceDirectory, 1) = Chr(92) Then
        candidatePath = sourceDirectory & includeName
    Else
        candidatePath = sourceDirectory & Chr(92) & includeName
    End If
#Else
    If sourceDirectory = "." OrElse Right(sourceDirectory, 1) = "/" Then
        candidatePath = sourceDirectory & includeName
    Else
        candidatePath = sourceDirectory & "/" & includeName
    End If
#EndIf
    If tiko_NativeFileExists(candidatePath) <> 0 Then Return candidatePath
    If tiko_NativeFileExists(includeName) <> 0 Then Return includeName

    Return ""

End Function


Sub tiko_ShowEditorContextMenu( _
    ByVal editorWidget As Widget Ptr, _
    ByVal mouseX As Integer, _
    ByVal mouseY As Integer _
)

    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer menuX = mouseX
    Dim As Integer menuY = mouseY

    If tiko_PopupMenu = 0 Then Exit Sub
    If tiko_IsEditorWidget(editorWidget) = 0 Then Exit Sub

    tiko_ExplorerContextDocument = -1
    tiko_BookmarkContextDocument = -1
    tiko_BookmarkContextIndex = -1
    tiko_Editor = editorWidget
    tiko_LastEditorFocus = editorWidget
    gui_SetFocus(editorWidget)
    tiko_ContextIncludePath = _
        tiko_ContextIncludePathForEditor(editorWidget)

    menu_ClearItems(tiko_PopupMenu)
    tiko_SetPopupMenuItemHeight()
    tiko_CurrentMenuActionCount = 0

    If tiko_ContextIncludePath <> "" Then
        tiko_AddPopupItem( _
            "Open " & Chr(34) & _
                tiko_GetBaseName(tiko_ContextIncludePath) & Chr(34), _
            TIKO_ACTION_OPEN_INCLUDE _
        )
        tiko_AddPopupSeparator
    End If

    tiko_AddPopupItem("Undo", TIKO_ACTION_UNDO)
    tiko_AddPopupItem("Redo", TIKO_ACTION_REDO)
    tiko_AddPopupSeparator
    tiko_AddPopupItem("Cut", TIKO_ACTION_CUT)
    tiko_AddPopupItem("Copy", TIKO_ACTION_COPY)
    tiko_AddPopupItem("Paste", TIKO_ACTION_PASTE)
    tiko_AddPopupSeparator
    tiko_AddPopupItem("Toggle Breakpoint", TIKO_ACTION_TOGGLE_BREAKPOINT)
    If tiko_DebuggerActive <> 0 Then _
        tiko_AddPopupItem("Run to Cursor", TIKO_ACTION_DEBUG_RUN_TO_CURSOR)
    tiko_AddPopupSeparator
    tiko_AddPopupItem("Block Indent", TIKO_ACTION_INDENT_BLOCK)
    tiko_AddPopupItem("Block Unindent", TIKO_ACTION_UNINDENT_BLOCK)
    tiko_AddPopupSeparator
    tiko_AddPopupItem("Block Comment", TIKO_ACTION_COMMENT_BLOCK)
    tiko_AddPopupItem("Block Uncomment", TIKO_ACTION_UNCOMMENT_BLOCK)
    tiko_AddPopupSeparator
    tiko_AddPopupItem("Select All", TIKO_ACTION_SELECT_ALL)

    backend_GetSize screenWidth, screenHeight
    If menuX + tiko_PopupMenu->w > screenWidth Then _
        menuX = screenWidth - tiko_PopupMenu->w
    If menuY + tiko_PopupMenu->h > screenHeight Then _
        menuY = screenHeight - tiko_PopupMenu->h
    If menuX < 0 Then menuX = 0
    If menuY < 0 Then menuY = 0

    tiko_PopupMenu->x = menuX
    tiko_PopupMenu->y = menuY
    menu_ShowAt(tiko_PopupMenu, tiko_PopupMenu->x, tiko_PopupMenu->y)
    tiko_ActiveMenuIndex = TIKO_CONTEXT_MENU_INDEX
    gui_BringToFront(tiko_PopupMenu)

End Sub


Private Sub tiko_ShowPanelContextMenu( _
    ByVal mouseX As Integer, ByVal mouseY As Integer _
)

    Dim As Integer screenHeight
    Dim As Integer screenWidth

    If tiko_PopupMenu = 0 OrElse tiko_ActiveDialog <> 0 OrElse _
       gui_IsModalOpen() <> 0 Then Exit Sub

    tiko_ExplorerContextDocument = -1
    tiko_BookmarkContextDocument = -1
    tiko_BookmarkContextIndex = -1
    menu_ClearItems(tiko_PopupMenu)
    tiko_SetPopupMenuItemHeight()
    tiko_CurrentMenuActionCount = 0

    Select Case tiko_SidePanelPage
    Case 1
        tiko_AddPopupItem("Expand All", TIKO_ACTION_FUNCTIONS_EXPAND_ALL)
        tiko_AddPopupItem("Collapse All", TIKO_ACTION_FUNCTIONS_COLLAPSE_ALL)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("View as Tree", TIKO_ACTION_FUNCTIONS_VIEW_TREE)
        tiko_AddPopupItem("View as List", TIKO_ACTION_FUNCTIONS_VIEW_LIST)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Close", TIKO_ACTION_CLOSE_PANEL)
    Case 2
        tiko_AddPopupItem("Expand All", TIKO_ACTION_BOOKMARKS_EXPAND_ALL)
        tiko_AddPopupItem("Collapse All", TIKO_ACTION_BOOKMARKS_COLLAPSE_ALL)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Clear Bookmarks", TIKO_ACTION_BOOKMARKS_CLEAR_ALL)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Close", TIKO_ACTION_CLOSE_PANEL)
    Case Else
        tiko_AddPopupItem("Expand All", TIKO_ACTION_EXPLORER_EXPAND_ALL)
        tiko_AddPopupItem("Collapse All", TIKO_ACTION_EXPLORER_COLLAPSE_ALL)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Close", TIKO_ACTION_CLOSE_PANEL)
    End Select

    backend_GetSize screenWidth, screenHeight
    If mouseX + tiko_PopupMenu->w > screenWidth Then _
        mouseX = screenWidth - tiko_PopupMenu->w
    If mouseY + tiko_PopupMenu->h > screenHeight Then _
        mouseY = screenHeight - tiko_PopupMenu->h
    If mouseX < 0 Then mouseX = 0
    If mouseY < 0 Then mouseY = 0
    tiko_PopupMenu->x = mouseX
    tiko_PopupMenu->y = mouseY
    menu_ShowAt(tiko_PopupMenu, tiko_PopupMenu->x, tiko_PopupMenu->y)
    tiko_ActiveMenuIndex = TIKO_CONTEXT_MENU_INDEX
    gui_BringToFront(tiko_PopupMenu)

End Sub


Sub tiko_ShowExplorerDocumentContextMenu( _
    ByVal documentIndex As Integer, ByVal mouseX As Integer, _
    ByVal mouseY As Integer _
)

    Dim As Integer screenHeight
    Dim As Integer screenWidth

    If tiko_PopupMenu = 0 OrElse tiko_ActiveDialog <> 0 OrElse _
       gui_IsModalOpen() <> 0 Then Exit Sub
    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then _
        Exit Sub

    menu_ClearItems(tiko_PopupMenu)
    tiko_SetPopupMenuItemHeight()
    tiko_CurrentMenuActionCount = 0
    tiko_ExplorerContextDocument = documentIndex
    tiko_BookmarkContextDocument = -1
    tiko_BookmarkContextIndex = -1

    If tiko_ProjectActive <> 0 Then
        tiko_AddPopupItem("Open", TIKO_ACTION_FOCUS_EDITOR)
        tiko_AddPopupSeparator
        If tiko_Documents(documentIndex).tab_visible <> 0 Then
            tiko_AddPopupItem("Close File", TIKO_ACTION_CLOSE)
            tiko_AddPopupSeparator
        End If
        tiko_AddPopupItem("Save", TIKO_ACTION_SAVE)
        tiko_AddPopupItem("Save As...", TIKO_ACTION_SAVE_AS)
        tiko_AddPopupItem("Rename...", TIKO_ACTION_RENAME)
        tiko_AddPopupSeparator
        tiko_AddPopupItem( _
            "Remove from Project", TIKO_ACTION_REMOVE_PROJECT_FILE _
        )
        tiko_AddPopupSeparator
        tiko_AddProjectFileTypeItems(documentIndex)
    Else
        tiko_AddPopupItem("Close File", TIKO_ACTION_CLOSE)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Save", TIKO_ACTION_SAVE)
        tiko_AddPopupItem("Save As...", TIKO_ACTION_SAVE_AS)
        tiko_AddPopupItem("Rename...", TIKO_ACTION_RENAME)
    End If

    backend_GetSize screenWidth, screenHeight
    If mouseX + tiko_PopupMenu->w > screenWidth Then _
        mouseX = screenWidth - tiko_PopupMenu->w
    If mouseY + tiko_PopupMenu->h > screenHeight Then _
        mouseY = screenHeight - tiko_PopupMenu->h
    If mouseX < 0 Then mouseX = 0
    If mouseY < 0 Then mouseY = 0
    tiko_PopupMenu->x = mouseX
    tiko_PopupMenu->y = mouseY
    menu_ShowAt(tiko_PopupMenu, tiko_PopupMenu->x, tiko_PopupMenu->y)
    tiko_ActiveMenuIndex = TIKO_CONTEXT_MENU_INDEX
    gui_BringToFront(tiko_PopupMenu)

End Sub


Sub tiko_ShowBookmarkContextMenu( _
    ByVal documentIndex As Integer, ByVal bookmarkIndex As Integer, _
    ByVal mouseX As Integer, ByVal mouseY As Integer _
)

    Dim As Integer screenHeight
    Dim As Integer screenWidth

    If tiko_PopupMenu = 0 OrElse tiko_ActiveDialog <> 0 OrElse _
       gui_IsModalOpen() <> 0 Then Exit Sub
    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then _
        Exit Sub
    If bookmarkIndex < -1 OrElse _
       bookmarkIndex >= tiko_Documents(documentIndex).bookmark_count Then _
        Exit Sub

    menu_ClearItems(tiko_PopupMenu)
    tiko_SetPopupMenuItemHeight()
    tiko_CurrentMenuActionCount = 0
    tiko_ExplorerContextDocument = -1
    tiko_BookmarkContextDocument = documentIndex
    tiko_BookmarkContextIndex = bookmarkIndex

    If bookmarkIndex < 0 Then
        tiko_AddPopupItem( _
            "Clear Bookmarks", TIKO_ACTION_BOOKMARK_CLEAR_DOCUMENT _
        )
    Else
        tiko_AddPopupItem( _
            "Remove Bookmark", TIKO_ACTION_BOOKMARK_REMOVE_ENTRY _
        )
    End If

    backend_GetSize screenWidth, screenHeight
    If mouseX + tiko_PopupMenu->w > screenWidth Then _
        mouseX = screenWidth - tiko_PopupMenu->w
    If mouseY + tiko_PopupMenu->h > screenHeight Then _
        mouseY = screenHeight - tiko_PopupMenu->h
    If mouseX < 0 Then mouseX = 0
    If mouseY < 0 Then mouseY = 0
    tiko_PopupMenu->x = mouseX
    tiko_PopupMenu->y = mouseY
    menu_ShowAt(tiko_PopupMenu, tiko_PopupMenu->x, tiko_PopupMenu->y)
    tiko_ActiveMenuIndex = TIKO_CONTEXT_MENU_INDEX
    gui_BringToFront(tiko_PopupMenu)

End Sub


Sub tiko_ShowMenu(ByVal menuIndex As Integer, ByVal menuX As Integer)

    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer visibleToolCount
    Dim As Integer activeBuildProfile
    Dim As String debugStartLabel
    Dim As String explorerPositionLabel
    Dim As String toolLabel

    If tiko_PopupMenu = 0 OrElse menuIndex < 0 OrElse _
       menuIndex >= TIKO_MENU_COUNT Then Exit Sub

    tiko_ExplorerContextDocument = -1
    tiko_BookmarkContextDocument = -1
    tiko_BookmarkContextIndex = -1
    ' Publish popup metrics once after all captions and shortcuts are ready.
    ' Repeated width scans while adding each item dominate DOS menu opening.
    ' This controlled construction does not run commands or change English
    ' catalog entries. Validate those slots once for all of its captions.
    Dim As Integer localeReadStarted = tiko_LocaleBeginRead()
    menu_BeginUpdate(tiko_PopupMenu)
    menu_ClearItems(tiko_PopupMenu)
    tiko_SetPopupMenuItemHeight()
    tiko_CurrentMenuActionCount = 0

    Select Case menuIndex
    Case 0
        tiko_AddPopupItem("New File", TIKO_ACTION_NEW)
        tiko_AddPopupItem("Open File...", TIKO_ACTION_OPEN)
        tiko_AddPopupItem("Open File As Template...", TIKO_ACTION_OPEN_TEMPLATE)
        tiko_AddPopupItem("Open Recent", TIKO_ACTION_RECENT_FILES)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Close File", TIKO_ACTION_CLOSE)
        tiko_AddPopupItem("Close All Files", TIKO_ACTION_CLOSE_ALL)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Save", TIKO_ACTION_SAVE)
        tiko_AddPopupItem("Save All", TIKO_ACTION_SAVE_ALL)
        tiko_AddPopupItem("Save As...", TIKO_ACTION_SAVE_AS)
        tiko_AddPopupItem("Rename...", TIKO_ACTION_RENAME)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Load Session...", TIKO_ACTION_SESSION_LOAD)
        tiko_AddPopupItem("Save Session...", TIKO_ACTION_SESSION_SAVE)
        tiko_AddPopupItem("Close Session", TIKO_ACTION_SESSION_CLOSE)
        tiko_AddPopupItem("Recent Sessions", TIKO_ACTION_RECENT_SESSIONS)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("User Tools", TIKO_ACTION_USER_TOOLS_MENU)
        tiko_AddPopupItem("Preferences", TIKO_ACTION_PREFERENCES_MENU)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Exit", TIKO_ACTION_EXIT)
    Case 1
        tiko_AddPopupItem("Undo", TIKO_ACTION_UNDO)
        tiko_AddPopupItem("Redo", TIKO_ACTION_REDO)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Cut", TIKO_ACTION_CUT)
        tiko_AddPopupItem("Copy", TIKO_ACTION_COPY)
        tiko_AddPopupItem("Paste", TIKO_ACTION_PASTE)
        tiko_AddPopupItem("Delete Line", TIKO_ACTION_DELETE_LINE)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Find...", TIKO_ACTION_FIND)
        tiko_AddPopupItem("Find In Files...", TIKO_ACTION_FIND_IN_FILES)
        tiko_AddPopupItem("Replace...", TIKO_ACTION_REPLACE)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Duplicate Line", TIKO_ACTION_DUPLICATE_LINE)
        tiko_AddPopupItem("Move Line Up", TIKO_ACTION_MOVE_LINE_UP)
        tiko_AddPopupItem("Move Line Down", TIKO_ACTION_MOVE_LINE_DOWN)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Comment Block", TIKO_ACTION_COMMENT_BLOCK)
        tiko_AddPopupItem("UnComment Block", TIKO_ACTION_UNCOMMENT_BLOCK)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Select Line", TIKO_ACTION_SELECT_LINE)
        tiko_AddPopupItem("Select All", TIKO_ACTION_SELECT_ALL)
    Case 2
        tiko_AddPopupItem("Sub/Function Definition", TIKO_ACTION_GOTO_DEFINITION)
        tiko_AddPopupItem("Last Position", TIKO_ACTION_LAST_POSITION)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Next Function", TIKO_ACTION_NEXT_FUNCTION)
        tiko_AddPopupItem("Previous Function", TIKO_ACTION_PREVIOUS_FUNCTION)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Goto Header File", TIKO_ACTION_GOTO_HEADER)
        tiko_AddPopupItem("Goto Code File", TIKO_ACTION_GOTO_SOURCE)
        tiko_AddPopupItem("Goto Main File", TIKO_ACTION_GOTO_MAIN)
        tiko_AddPopupItem("Goto Resource File", TIKO_ACTION_GOTO_RESOURCE)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Toggle Bookmark", TIKO_ACTION_BOOKMARK_TOGGLE)
        tiko_AddPopupItem("Next Bookmark", TIKO_ACTION_BOOKMARK_NEXT)
        tiko_AddPopupItem("Previous Bookmark", TIKO_ACTION_BOOKMARK_PREVIOUS)
        tiko_AddPopupItem("Clear Bookmarks", TIKO_ACTION_BOOKMARK_CLEAR)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Goto Line...", TIKO_ACTION_GOTO_LINE)
        tiko_AddPopupSeparator
        tiko_AddPopupItem( _
            "Next Compiler Message", TIKO_ACTION_NEXT_COMPILER_DIAGNOSTIC _
        )
        tiko_AddPopupItem( _
            "Previous Compiler Message", _
            TIKO_ACTION_PREVIOUS_COMPILER_DIAGNOSTIC _
        )
    Case 3
        tiko_AddPopupItem("View Side Panel", TIKO_ACTION_TOGGLE_PANEL)
        tiko_AddPopupItem("View Explorer Window", TIKO_ACTION_EXPLORER)
        tiko_AddPopupItem( _
            "Explorer Categories...", TIKO_ACTION_EXPLORER_CATEGORIES _
        )
        tiko_AddPopupItem("View Output Window", TIKO_ACTION_TOGGLE_OUTPUT)
        tiko_AddPopupItem("TODO", TIKO_ACTION_VIEW_TODO)
        tiko_AddPopupItem("Notes", TIKO_ACTION_VIEW_NOTES)
        tiko_AddPopupItem("View Function List", TIKO_ACTION_FUNCTIONS)
        tiko_AddPopupItem("View Bookmarks List", TIKO_ACTION_BOOKMARKS)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Zoom In", TIKO_ACTION_ZOOM_IN)
        tiko_AddPopupItem("Zoom Out", TIKO_ACTION_ZOOM_OUT)
        tiko_AddPopupItem("Zoom Reset", TIKO_ACTION_ZOOM_RESET)
        tiko_AddPopupSeparator
        tiko_AddPopupItem( _
            "Toggle Split Editor Left/Right", TIKO_ACTION_SPLIT_LEFT_RIGHT _
        )
        tiko_AddPopupItem( _
            "Toggle Split Editor Top/Bottom", TIKO_ACTION_SPLIT_TOP_BOTTOM _
        )
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Toggle Current Fold Point", TIKO_ACTION_FOLD_TOGGLE)
        tiko_AddPopupItem("Toggle Current And All Below", TIKO_ACTION_FOLD_BELOW)
        tiko_AddPopupItem("Fold All", TIKO_ACTION_FOLD_ALL)
        tiko_AddPopupItem("Unfold All", TIKO_ACTION_UNFOLD_ALL)
        tiko_AddPopupSeparator
        explorerPositionLabel = "Move Explorer Window "
        If tiko_SidePanelRight <> 0 Then
            explorerPositionLabel &= "Left"
        Else
            explorerPositionLabel &= "Right"
        End If
        tiko_AddPopupItem(explorerPositionLabel, TIKO_ACTION_EXPLORER_POSITION)
        tiko_AddPopupItem("Restore Main Window Size", TIKO_ACTION_RESTORE_WINDOW)
    Case 4
        tiko_AddPopupItem("New Project", TIKO_ACTION_PROJECT_NEW)
        tiko_AddPopupItem("Open Project...", TIKO_ACTION_PROJECT_OPEN)
        tiko_AddPopupItem("Recent Projects", TIKO_ACTION_RECENT_PROJECTS)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Close Project", TIKO_ACTION_PROJECT_CLOSE)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Save Project As...", TIKO_ACTION_PROJECT_SAVE_AS)
        tiko_AddPopupItem("Save Project", TIKO_ACTION_PROJECT_SAVE)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Add Files to Project...", TIKO_ACTION_PROJECT_ADD_FILE)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Project Options...", TIKO_ACTION_PROJECT_OPTIONS)
    Case 5
        tiko_AddPopupItem("Build And Execute", TIKO_ACTION_BUILD_RUN)
        tiko_AddPopupItem("Compile", TIKO_ACTION_BUILD)
        tiko_AddPopupItem("Rebuild All", TIKO_ACTION_REBUILD_ALL)
#If Defined(__FB_ANDROID__)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Build Android APK...", TIKO_ACTION_BUILD_ANDROID_APK)
#EndIf
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Quick Run", TIKO_ACTION_QUICK_RUN)
        tiko_AddPopupItem("Run Executable", TIKO_ACTION_RUN_EXECUTABLE)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Command Line...", TIKO_ACTION_COMMAND_LINE)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Build Configurations", TIKO_ACTION_BUILD_PROFILES_MENU)
    Case 6
        debugStartLabel = "Start Debugging"
        If tiko_DebuggerActive <> 0 Then _
            debugStartLabel = "Continue Debugging"
        tiko_AddPopupItem(debugStartLabel, TIKO_ACTION_DEBUG_START)
        tiko_AddPopupItem("Stop Debugging", TIKO_ACTION_DEBUG_STOP)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Step Into", TIKO_ACTION_DEBUG_STEP_INTO)
        tiko_AddPopupItem("Step Over", TIKO_ACTION_DEBUG_STEP_OVER)
        tiko_AddPopupItem("Step Out", TIKO_ACTION_DEBUG_STEP_OUT)
        tiko_AddPopupItem("Run to Cursor", TIKO_ACTION_DEBUG_RUN_TO_CURSOR)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Toggle Breakpoint", TIKO_ACTION_TOGGLE_BREAKPOINT)
        tiko_AddPopupItem("Delete All Breakpoints", TIKO_ACTION_DELETE_BREAKPOINTS)
    Case 7
        tiko_AddPopupItem("FreeBASIC Help", TIKO_ACTION_FREEBASIC_HELP)
        tiko_AddPopupItem("Tiko Editor Help", TIKO_ACTION_TIKO_HELP)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Check for Updates", TIKO_ACTION_CHECK_UPDATES)
        If tiko_UpdateAvailable <> 0 Then _
            tiko_AddPopupItem("Update Available", TIKO_ACTION_OPEN_RELEASES)
        tiko_AddPopupSeparator
        tiko_AddPopupItem("About", TIKO_ACTION_ABOUT)
    End Select

    tiko_AttachMenuSubmenus
    menu_EndUpdate(tiko_PopupMenu)
    If localeReadStarted <> 0 Then tiko_LocaleEndRead()
    backend_GetSize screenWidth, screenHeight
    If menuX + tiko_PopupMenu->w > screenWidth Then _
        menuX = screenWidth - tiko_PopupMenu->w
    If menuX < 0 Then menuX = 0
    tiko_PopupMenu->x = menuX
    tiko_PopupMenu->y = tiko_MenuBarHeight()
    If tiko_PopupMenu->h > screenHeight - tiko_MenuBarHeight() Then _
        menu_SetItemHeight( _
            tiko_PopupMenu, MENU_MINIMUM_ITEM_HEIGHT _
        )
    menu_SetMenuBarOwner(tiko_PopupMenu, tiko_MenuBar)
    menu_SetMenuBarHandler(tiko_PopupMenu, @tiko_MenuBarSwitch)
    menu_ShowAt(tiko_PopupMenu, tiko_PopupMenu->x, tiko_PopupMenu->y)
    tiko_ActiveMenuIndex = menuIndex
    gui_BringToFront(tiko_PopupMenu)

End Sub


Sub tiko_CloseMenu()
    menu_CloseTree(tiko_PopupMenu)
    If tiko_PopupMenu <> 0 Then tiko_PopupMenu->visible = 0
    tiko_ActiveMenuIndex = -1
    tiko_ExplorerContextDocument = -1
    tiko_BookmarkContextDocument = -1
    tiko_BookmarkContextIndex = -1
End Sub


' Explorer project rows can refer to documents with no visible tab. Reuse
' active-document commands without changing tab visibility, then restore the
' previous editor document when the action completes.
Sub tiko_BeginExplorerDocumentAction(ByVal documentIndex As Integer)

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then Return
    If tiko_ExplorerActionRestorePending <> 0 Then Return

    tiko_CaptureActiveDocument
    tiko_ExplorerActionOriginalPath = ""
    tiko_ExplorerActionOriginalTitle = ""
    If tiko_ActiveDocument >= 0 AndAlso _
       tiko_ActiveDocument < tiko_DocumentCount Then
        tiko_ExplorerActionOriginalPath = _
            tiko_Documents(tiko_ActiveDocument).path
        tiko_ExplorerActionOriginalTitle = _
            tiko_Documents(tiko_ActiveDocument).title
    End If
    tiko_ExplorerActionRestorePending = -1
    tiko_DisplayDocument(documentIndex)

End Sub


Sub tiko_EndExplorerDocumentAction()

    Dim As Integer originalDocument = -1

    If tiko_ExplorerActionRestorePending = 0 Then Return
    tiko_ExplorerActionRestorePending = 0

    If tiko_ExplorerActionOriginalPath <> "" Then
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_PathsEqual( _
                tiko_Documents(documentIndex).path, _
                tiko_ExplorerActionOriginalPath _
            ) <> 0 Then
                originalDocument = documentIndex
                Exit For
            End If
        Next documentIndex
    Elseif tiko_ExplorerActionOriginalTitle <> "" Then
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).path = "" AndAlso _
               tiko_Documents(documentIndex).title = _
                    tiko_ExplorerActionOriginalTitle Then
                originalDocument = documentIndex
                Exit For
            End If
        Next documentIndex
    End If

    If originalDocument >= 0 AndAlso _
       originalDocument <> tiko_ActiveDocument Then _
        tiko_DisplayDocument(originalDocument)

    tiko_ExplorerActionOriginalPath = ""
    tiko_ExplorerActionOriginalTitle = ""

End Sub


Private Function tiko_FirstMenuItem() As Integer

    Dim As MenuData Ptr menuData

    tiko_FirstMenuItem = -1
    If tiko_PopupMenu = 0 OrElse tiko_PopupMenu->data = 0 Then Return -1
    menuData = Cast(MenuData Ptr, tiko_PopupMenu->data)
    For itemIndex As Integer = 0 To menuData->count - 1
        If menuData->item_kinds(itemIndex) = MENU_ITEM_KIND_NORMAL AndAlso _
           menuData->item_enabled(itemIndex) <> 0 Then _
            Return itemIndex
    Next itemIndex

End Function


Private Sub tiko_MoveMenuSelection(ByVal direction As Integer)

    Dim As MenuData Ptr menuData
    Dim As Integer candidate

    If tiko_PopupMenu = 0 OrElse tiko_PopupMenu->data = 0 Then Exit Sub
    menuData = Cast(MenuData Ptr, tiko_PopupMenu->data)
    If menuData->count <= 0 Then Exit Sub

    candidate = menuData->selected
    For attempt As Integer = 0 To menuData->count - 1
        candidate += direction
        If candidate < 0 Then candidate = menuData->count - 1
        If candidate >= menuData->count Then candidate = 0
        If menuData->item_kinds(candidate) = MENU_ITEM_KIND_NORMAL AndAlso _
           menuData->item_enabled(candidate) <> 0 Then
            menuData->selected = candidate
            Exit Sub
        End If
    Next attempt
    menuData->selected = -1

End Sub


Sub tiko_ShowRecentSessions(ByVal parentItemIndex As Integer)
    menu_OpenSubmenu(tiko_PopupMenu, parentItemIndex, -1)
End Sub

Sub tiko_ShowRecentPaths(ByVal parentItemIndex As Integer, ByVal listKind As Integer)
    menu_OpenSubmenu(tiko_PopupMenu, parentItemIndex, -1)
End Sub


Private Sub tiko_FocusActiveDocument()

    If tiko_HasActiveDocument() <> 0 AndAlso tiko_Editor <> 0 Then
        gui_SetFocus(tiko_Editor)
    Else
        gui_SetFocus(0)
    End If

End Sub


Sub tiko_OnMenuSelection(ByVal context As Any Ptr, ByVal itemIndex As Integer)

    Dim As MenuData Ptr menuData
    Dim As String itemText
    Dim As Integer actionId
    Dim As Integer contextDocumentIndex
    Dim As Integer contextBookmarkDocument
    Dim As Integer contextBookmarkIndex

    Dim As Widget Ptr selectedMenu = tiko_PopupMenu
    If context <> 0 Then selectedMenu = Cast(Widget Ptr, context)
    If selectedMenu = 0 OrElse selectedMenu->data = 0 Then Return
    menuData = selectedMenu->data
    If itemIndex < 0 OrElse itemIndex >= menuData->count Then Return
    itemText = menuData->items(itemIndex)
    If context = 0 Then
        If itemIndex >= tiko_CurrentMenuActionCount Then Return
        actionId = tiko_CurrentMenuActions(itemIndex)
    Else
        actionId = menuData->command_ids(itemIndex)
    End If
    If menuData->item_enabled(itemIndex) = 0 Then Return

    contextBookmarkDocument = tiko_BookmarkContextDocument
    contextBookmarkIndex = tiko_BookmarkContextIndex
    If contextBookmarkDocument >= 0 Then
        tiko_BookmarkContextDocument = -1
        tiko_BookmarkContextIndex = -1
        If contextBookmarkDocument < tiko_DocumentCount Then
            Select Case actionId
            Case TIKO_ACTION_BOOKMARK_CLEAR_DOCUMENT
                tiko_ClearBookmarksAt(contextBookmarkDocument)
            Case TIKO_ACTION_BOOKMARK_REMOVE_ENTRY
                tiko_RemoveBookmarkAt( _
                    contextBookmarkDocument, contextBookmarkIndex _
                )
            End Select
        End If
        tiko_CloseMenu
        If gui_IsModalOpen() = 0 Then tiko_FocusActiveDocument
        Return
    End If

    contextDocumentIndex = tiko_ExplorerContextDocument
    If contextDocumentIndex >= 0 Then
        tiko_ExplorerContextDocument = -1
        If contextDocumentIndex >= tiko_DocumentCount Then
            tiko_CloseMenu
            Return
        End If

        If actionId = TIKO_ACTION_FOCUS_EDITOR Then
            If tiko_Documents(contextDocumentIndex).is_missing <> 0 Then
                tiko_SetStatus( _
                    "Cannot open missing source " & _
                    tiko_Documents(contextDocumentIndex).title _
                )
            Else
                tiko_ActivateDocument(contextDocumentIndex)
            End If
        Else
            tiko_BeginExplorerDocumentAction(contextDocumentIndex)
            tiko_ExecuteMenuAction(actionId, itemText)
            If tiko_ActiveDialog = 0 Then _
                tiko_EndExplorerDocumentAction
        End If

        tiko_CloseMenu
        If gui_IsModalOpen() = 0 Then tiko_FocusActiveDocument
        Return
    End If

    tiko_ExecuteMenuAction(actionId, itemText)
    tiko_CloseMenu
    If gui_IsModalOpen() = 0 Then
        If tiko_ShowFindBar <> 0 AndAlso tiko_FindBox <> 0 Then
            gui_SetFocus(tiko_FindBox)
        Else
            tiko_FocusActiveDocument
        End If
    End If

End Sub


Sub tiko_ExecuteMenuAction(ByVal actionId As Integer, ByVal itemText As String)

    Dim As TextBoxData Ptr textData

    Select Case actionId
    Case TIKO_ACTION_TAB_SELECT_BASE To _
         TIKO_ACTION_TAB_SELECT_BASE + TIKO_MAX_DOCUMENTS - 1
        Dim As Integer documentIndex = _
            actionId - TIKO_ACTION_TAB_SELECT_BASE
        If documentIndex >= 0 AndAlso _
           documentIndex < tiko_DocumentCount AndAlso _
           tiko_Documents(documentIndex).tab_visible <> 0 Then _
            tiko_ActivateDocument(documentIndex)
    Case TIKO_ACTION_FILE_ENCODING_BASE To _
         TIKO_ACTION_FILE_ENCODING_BASE + 3
        tiko_SetFileEncoding(actionId - TIKO_ACTION_FILE_ENCODING_BASE)
    Case TIKO_ACTION_PROJECT_FILETYPE_BASE + 1 To _
         TIKO_ACTION_PROJECT_FILETYPE_BASE + _
            TIKO_MAX_EXPLORER_CATEGORIES - 1
        tiko_SetProjectFileTypeCategory( _
            actionId - TIKO_ACTION_PROJECT_FILETYPE_BASE _
        )
    Case TIKO_ACTION_INDENT_WIDTH_BASE To _
         TIKO_ACTION_INDENT_WIDTH_BASE + 8
        tiko_SetIndentWidth(actionId - TIKO_ACTION_INDENT_WIDTH_BASE)
    Case TIKO_ACTION_TOGGLE_TAB_INDENT
        tiko_SetTabIndentSpaces(IIf(tiko_TabIndentSpacesEnabled = 0, -1, 0))
    Case TIKO_ACTION_BUILD_PROFILE_BASE To _
         TIKO_ACTION_BUILD_PROFILE_BASE + TIKO_MAX_BUILD_PROFILES - 1
        tiko_SelectBuildProfile(actionId - TIKO_ACTION_BUILD_PROFILE_BASE)
    Case TIKO_USER_TOOL_MENU_ACTION_BASE To _
         TIKO_USER_TOOL_MENU_ACTION_BASE + TIKO_MAX_USER_TOOLS - 1
        tiko_RunUserTool(actionId - TIKO_USER_TOOL_MENU_ACTION_BASE)
    Case TIKO_ACTION_SESSION_RECENT_BASE To _
         TIKO_ACTION_SESSION_RECENT_BASE + TIKO_RECENT_SESSION_COUNT - 1
        Dim As Integer recentIndex = actionId - TIKO_ACTION_SESSION_RECENT_BASE
        If recentIndex >= 0 AndAlso _
           recentIndex < TIKO_RECENT_SESSION_COUNT AndAlso _
           tiko_RecentSessions(recentIndex) <> "" Then
            tiko_LoadSession(tiko_RecentSessions(recentIndex))
        End If
    Case TIKO_ACTION_FILE_RECENT_BASE To _
         TIKO_ACTION_FILE_RECENT_BASE + TIKO_RECENT_PATH_COUNT - 1
        Dim As Integer recentIndex = actionId - TIKO_ACTION_FILE_RECENT_BASE
        If recentIndex >= 0 AndAlso _
           recentIndex < TIKO_RECENT_PATH_COUNT AndAlso _
           tiko_RecentFiles(recentIndex) <> "" Then
            tiko_OpenDocument(tiko_RecentFiles(recentIndex))
        End If
    Case TIKO_ACTION_PROJECT_RECENT_BASE To _
         TIKO_ACTION_PROJECT_RECENT_BASE + TIKO_RECENT_PATH_COUNT - 1
        Dim As Integer recentIndex = _
            actionId - TIKO_ACTION_PROJECT_RECENT_BASE
        If recentIndex >= 0 AndAlso _
           recentIndex < TIKO_RECENT_PATH_COUNT AndAlso _
           tiko_RecentProjects(recentIndex) <> "" Then
            tiko_LoadProject(tiko_RecentProjects(recentIndex))
        End If
    Case TIKO_ACTION_NEW
        tiko_CreateDocument
    Case TIKO_ACTION_OPEN
        tiko_OpenFileDialog
    Case TIKO_ACTION_OPEN_TEMPLATE
        tiko_OpenTemplateDialog
    Case TIKO_ACTION_RENAME
        tiko_OpenRenameDialog
    Case TIKO_ACTION_ENVIRONMENT_OPTIONS
        tiko_OpenEnvironmentOptions
    Case TIKO_ACTION_EXPLORER_CATEGORIES
        tiko_OpenExplorerCategoriesDialog
    Case TIKO_ACTION_KEYBOARD_SHORTCUTS
        tiko_OpenKeyboardShortcuts
    Case TIKO_ACTION_USER_TOOLS
        tiko_OpenUserToolsDialog
    Case TIKO_ACTION_GOTO_HEADER
        tiko_GotoRelatedFile(0)
    Case TIKO_ACTION_GOTO_SOURCE
        tiko_GotoRelatedFile(1)
    Case TIKO_ACTION_GOTO_MAIN
        tiko_GotoRelatedFile(2)
    Case TIKO_ACTION_GOTO_RESOURCE
        tiko_GotoRelatedFile(3)
    Case TIKO_ACTION_SAVE
        tiko_SaveCurrentDocument
    Case TIKO_ACTION_SAVE_AS
        tiko_SaveCurrentAs
    Case TIKO_ACTION_SAVE_ALL
        tiko_SaveAllDocuments
    Case TIKO_ACTION_CLOSE_ALL
        tiko_CloseAllDocuments
    Case TIKO_ACTION_CLOSE_OTHERS
        tiko_CloseOtherDocuments
    Case TIKO_ACTION_CLOSE_TABS_LEFT
        tiko_CloseTabsOnLeft
    Case TIKO_ACTION_CLOSE_TABS_RIGHT
        tiko_CloseTabsOnRight
    Case TIKO_ACTION_REMOVE_PROJECT_FILE
        tiko_RequestRemoveProjectDocument
    Case TIKO_ACTION_CLOSE
        tiko_RequestCloseDocument
    Case TIKO_ACTION_EXIT
        tiko_RequestExit
    Case TIKO_ACTION_BUILD, TIKO_ACTION_REBUILD_ALL
        tiko_RequestBuild(0)
    Case TIKO_ACTION_BUILD_RUN
        tiko_RequestBuild(-1)
    Case TIKO_ACTION_BUILD_ANDROID_APK
#If Defined(__FB_ANDROID__)
        tiko_RequestAndroidApk
#EndIf
    Case TIKO_ACTION_QUICK_RUN
        tiko_RequestQuickRun
    Case TIKO_ACTION_BUILD_PROFILE_CONFIGURE
        tiko_OpenBuildProfilesDialog
    Case TIKO_ACTION_EOL_CRLF
        tiko_SetCurrentLineEnding(1)
    Case TIKO_ACTION_EOL_LF
        tiko_SetCurrentLineEnding(0)
    Case TIKO_ACTION_TABS_TO_SPACES
        tiko_ConvertTabsToSpaces
    Case TIKO_ACTION_DEBUG_START
        tiko_RequestDebugging
    Case TIKO_ACTION_DEBUG_STOP
        tiko_DebuggerStop
    Case TIKO_ACTION_DEBUG_STEP_INTO
        tiko_DebuggerStepInto
    Case TIKO_ACTION_DEBUG_STEP_OVER
        tiko_DebuggerStepOver
    Case TIKO_ACTION_DEBUG_STEP_OUT
        tiko_DebuggerStepOut
    Case TIKO_ACTION_DEBUG_RUN_TO_CURSOR
        tiko_DebuggerRunToCursor
    Case TIKO_ACTION_RUN_EXECUTABLE
        tiko_RunCurrentExecutable
    Case TIKO_ACTION_FIND
        tiko_ShowFind
    Case TIKO_ACTION_FIND_IN_FILES
        tiko_ShowFindInFiles
    Case TIKO_ACTION_REPLACE
        tiko_ShowReplace
    Case TIKO_ACTION_FIND_NEXT
        tiko_FindNext
    Case TIKO_ACTION_FIND_PREVIOUS
        tiko_FindPrevious
    Case TIKO_ACTION_GOTO_LINE
        tiko_ShowGotoLine
    Case TIKO_ACTION_NEXT_FUNCTION
        tiko_GotoNextFunction
    Case TIKO_ACTION_PREVIOUS_FUNCTION
        tiko_GotoPreviousFunction
    Case TIKO_ACTION_NEXT_COMPILER_DIAGNOSTIC
        tiko_MoveToCompilerMessage(1)
    Case TIKO_ACTION_PREVIOUS_COMPILER_DIAGNOSTIC
        tiko_MoveToCompilerMessage(-1)
    Case TIKO_ACTION_GOTO_DEFINITION
        tiko_GotoDefinition
    Case TIKO_ACTION_LAST_POSITION
        tiko_GotoLastPosition
    Case TIKO_ACTION_NEXT_DOCUMENT
        tiko_ActivateRelativeDocument(1)
    Case TIKO_ACTION_PREVIOUS_DOCUMENT
        tiko_ActivateRelativeDocument(-1)
    Case TIKO_ACTION_UNDO
        If textbox_Undo(tiko_Editor) = 0 Then tiko_SetStatus("Nothing to undo")
    Case TIKO_ACTION_REDO
        If textbox_Redo(tiko_Editor) = 0 Then tiko_SetStatus("Nothing to redo")
    Case TIKO_ACTION_CUT
        tiko_CutSelection
    Case TIKO_ACTION_COPY
        tiko_CopySelection
    Case TIKO_ACTION_PASTE
        tiko_PasteSelection
    Case TIKO_ACTION_DELETE_LINE
        tiko_DeleteCurrentLine
    Case TIKO_ACTION_DUPLICATE_LINE
        tiko_DuplicateLineOrSelection
    Case TIKO_ACTION_MOVE_LINE_UP
        tiko_MoveCurrentLine(-1)
    Case TIKO_ACTION_MOVE_LINE_DOWN
        tiko_MoveCurrentLine(1)
    Case TIKO_ACTION_COMMENT_BLOCK
        tiko_CommentSelectedLines(-1)
    Case TIKO_ACTION_UNCOMMENT_BLOCK
        tiko_CommentSelectedLines(0)
    Case TIKO_ACTION_SELECT_LINE
        tiko_SelectCurrentLine
    Case TIKO_ACTION_BOOKMARK_TOGGLE
        tiko_ToggleBookmark
    Case TIKO_ACTION_TOGGLE_BREAKPOINT
        tiko_ToggleBreakpoint
    Case TIKO_ACTION_DELETE_BREAKPOINTS
        tiko_RequestDeleteAllBreakpoints
    Case TIKO_ACTION_OPEN_INCLUDE
        If tiko_ContextIncludePath <> "" Then
            tiko_OpenDocument(tiko_ContextIncludePath)
        End If
    Case TIKO_ACTION_INSERT_FILE
        tiko_OpenInsertFileDialog
    Case TIKO_ACTION_INDENT_BLOCK
        tiko_IndentSelectedLines(1)
    Case TIKO_ACTION_UNINDENT_BLOCK
        tiko_IndentSelectedLines(0)
    Case TIKO_ACTION_TO_UPPERCASE
        tiko_ChangeSelectionCase(1)
    Case TIKO_ACTION_TO_LOWERCASE
        tiko_ChangeSelectionCase(2)
    Case TIKO_ACTION_TO_MIXEDCASE
        tiko_ChangeSelectionCase(3)
    Case TIKO_ACTION_NEWLINE_BELOW
        tiko_NewLineBelowCurrent
    Case TIKO_ACTION_FOCUS_EDITOR
        gui_SetFocus(tiko_Editor)
    Case TIKO_ACTION_ZOOM_IN
        tiko_AdjustEditorZoom(10)
    Case TIKO_ACTION_ZOOM_OUT
        tiko_AdjustEditorZoom(-10)
    Case TIKO_ACTION_ZOOM_RESET
        tiko_ResetEditorZoom
    Case TIKO_ACTION_FOLD_TOGGLE
        tiko_ToggleCurrentFold
    Case TIKO_ACTION_FOLD_BELOW
        tiko_ToggleFoldsBelow
    Case TIKO_ACTION_FOLD_ALL
        tiko_FoldAll
    Case TIKO_ACTION_UNFOLD_ALL
        tiko_UnfoldAll
    Case TIKO_ACTION_BOOKMARK_NEXT
        tiko_MoveToBookmark(1)
    Case TIKO_ACTION_BOOKMARK_PREVIOUS
        tiko_MoveToBookmark(-1)
    Case TIKO_ACTION_BOOKMARK_CLEAR
        tiko_ClearBookmarks
    Case TIKO_ACTION_SELECT_ALL
        If tiko_Editor <> 0 AndAlso tiko_Editor->data <> 0 Then
            textData = Cast(TextBoxData Ptr, tiko_Editor->data)
            textbox_ClearVirtualSpace(tiko_Editor)
            textData->sel_start = 0
            textData->sel_end = Len(textData->text)
            textData->selection_anchor = 0
            textData->cursor_pos = textData->sel_end
            textData->viewport_dirty = -1
            gui_SetFocus(tiko_Editor)
        End If
    Case TIKO_ACTION_TOGGLE_PANEL
        tiko_ShowSidePanel = IIf(tiko_ShowSidePanel <> 0, 0, -1)
        tiko_ResizeWidgets
    Case TIKO_ACTION_TOGGLE_OUTPUT
        tiko_ShowOutput = IIf(tiko_ShowOutput <> 0, 0, -1)
        tiko_ResizeWidgets
    Case TIKO_ACTION_VIEW_TODO
        tiko_ToggleOutputPage(TIKO_OUTPUT_PAGE_TODO)
    Case TIKO_ACTION_VIEW_NOTES
        tiko_ToggleOutputPage(TIKO_OUTPUT_PAGE_NOTES)
    Case TIKO_ACTION_EXPLORER
        tiko_SidePanelPage = 0
        tiko_ShowSidePanel = -1
        tiko_ResizeWidgets
    Case TIKO_ACTION_EXPLORER_EXPAND_ALL
        For categoryIndex As Integer = 0 To UBound(tiko_CategoryExpanded)
            tiko_CategoryExpanded(categoryIndex) = -1
        Next categoryIndex
        tiko_ExplorerScroll = 0
    Case TIKO_ACTION_EXPLORER_COLLAPSE_ALL
        For categoryIndex As Integer = 0 To UBound(tiko_CategoryExpanded)
            tiko_CategoryExpanded(categoryIndex) = 0
        Next categoryIndex
        tiko_ExplorerScroll = 0
    Case TIKO_ACTION_FUNCTIONS_EXPAND_ALL
        tiko_FunctionsSetExpanded(-1)
        tiko_FunctionScroll = 0
    Case TIKO_ACTION_FUNCTIONS_COLLAPSE_ALL
        tiko_FunctionsSetExpanded(0)
        tiko_FunctionScroll = 0
    Case TIKO_ACTION_FUNCTIONS_VIEW_TREE
        tiko_FunctionsSetViewMode(TIKO_FUNCTIONS_VIEW_TREE)
    Case TIKO_ACTION_FUNCTIONS_VIEW_LIST
        tiko_FunctionsSetViewMode(TIKO_FUNCTIONS_VIEW_LIST)
    Case TIKO_ACTION_BOOKMARKS_EXPAND_ALL
        tiko_BookmarksSetExpanded(-1)
    Case TIKO_ACTION_BOOKMARKS_COLLAPSE_ALL
        tiko_BookmarksSetExpanded(0)
    Case TIKO_ACTION_BOOKMARKS_CLEAR_ALL
        tiko_RequestClearAllBookmarks
    Case TIKO_ACTION_CLOSE_PANEL
        tiko_ShowSidePanel = 0
        tiko_ResizeWidgets
    Case TIKO_ACTION_EXPLORER_POSITION
        tiko_SidePanelRight = IIf(tiko_SidePanelRight <> 0, 0, -1)
        tiko_ResizeWidgets
        tiko_SetStatus(IIf( _
            tiko_SidePanelRight <> 0, _
            "Moved explorer to right", "Moved explorer to left" _
        ))
    Case TIKO_ACTION_RESTORE_WINDOW
        If backend_SetWindowMode( _
            TIKO_INITIAL_WIDTH, TIKO_INITIAL_HEIGHT, _
            BACKEND_WINDOW_RESIZABLE _
        ) <> 0 Then
            tiko_ResizeWidgets
            tiko_SetStatus("Restored main window size")
        Else
            tiko_SetStatus("Could not restore main window size")
        End If
    Case TIKO_ACTION_SPLIT_LEFT_RIGHT
        tiko_ToggleEditorSplit(TIKO_SPLIT_LEFT_RIGHT)
    Case TIKO_ACTION_SPLIT_TOP_BOTTOM
        tiko_ToggleEditorSplit(TIKO_SPLIT_TOP_BOTTOM)
    Case TIKO_ACTION_FUNCTIONS
        tiko_SidePanelPage = 1
        tiko_ShowSidePanel = -1
        tiko_ResizeWidgets
    Case TIKO_ACTION_BOOKMARKS
        tiko_SidePanelPage = 2
        tiko_ShowSidePanel = -1
        tiko_ResizeWidgets
    Case TIKO_ACTION_ABOUT
        tiko_ShowHelp(TIKO_HELP_ABOUT)
    Case TIKO_ACTION_FREEBASIC_HELP
        tiko_ShowHelp(TIKO_HELP_FREEBASIC)
    Case TIKO_ACTION_TIKO_HELP
        tiko_ShowHelp(TIKO_HELP_EDITOR)
    Case TIKO_ACTION_CHECK_UPDATES
        tiko_CheckForUpdates(-1)
    Case TIKO_ACTION_OPEN_RELEASES
        tiko_OpenReleasePage()
    Case TIKO_ACTION_PROJECT_NEW
        tiko_NewProject
    Case TIKO_ACTION_PROJECT_OPEN
        tiko_OpenProjectDialog
    Case TIKO_ACTION_PROJECT_CLOSE
        tiko_CloseProject
    Case TIKO_ACTION_PROJECT_SAVE
        tiko_SaveProject
    Case TIKO_ACTION_PROJECT_SAVE_AS
        tiko_SaveProjectAs
    Case TIKO_ACTION_PROJECT_ADD_FILE
        tiko_OpenProjectAddFilesDialog
    Case TIKO_ACTION_PROJECT_OPTIONS
        tiko_OpenProjectOptions
    Case TIKO_ACTION_COMMAND_LINE
        tiko_OpenCommandLineDialog
    Case TIKO_ACTION_CLEAR_RECENT_FILES
        tiko_ClearRecentPaths(0)
        tiko_SetStatus("Cleared recent files")
    Case TIKO_ACTION_CLEAR_RECENT_PROJECTS
        tiko_ClearRecentPaths(1)
        tiko_SetStatus("Cleared recent projects")
    Case TIKO_ACTION_CLEAR_RECENT_SESSIONS
        tiko_ClearRecentSessions
        tiko_SetStatus("Cleared recent sessions")
    Case TIKO_ACTION_SESSION_LOAD
        tiko_OpenSessionDialog
    Case TIKO_ACTION_SESSION_SAVE
        tiko_SaveSession
    Case TIKO_ACTION_SESSION_CLOSE
        tiko_CloseSession
    Case TIKO_ACTION_NONE
        If itemText = "No recent sessions" Then
            tiko_SetStatus("No recent sessions")
        Elseif itemText <> "" Then
            tiko_SetStatus(itemText & " is not ported to the native editor yet")
        End If
    Case Else
        If itemText <> "" Then _
            tiko_SetStatus(itemText & " is not ported to the native editor yet")
    End Select

End Sub


Sub tiko_ShowFind()

    If tiko_FindBox = 0 Then Exit Sub
    If tiko_Editor <> 0 AndAlso tiko_Editor->data <> 0 Then
        Dim As TextBoxData Ptr editorData = _
            Cast(TextBoxData Ptr, tiko_Editor->data)
        If editorData->sel_end > editorData->sel_start Then
            Dim As String selectionText = Mid( _
                editorData->text, editorData->sel_start + 1, _
                editorData->sel_end - editorData->sel_start _
            )
            If Instr(selectionText, Chr(10)) = 0 Then
                textbox_SetText(tiko_FindBox, selectionText, -1)
            Else
                tiko_CaptureFindSelection
            End If
        End If
    End If
    tiko_SetFindBarMode(TIKO_FIND_MODE_FIND)
    tiko_SetStatus("Find in current document")

End Sub


Sub tiko_ShowReplace()
    tiko_SetFindBarMode(TIKO_FIND_MODE_REPLACE)
    tiko_SetStatus("Replace in current document")
End Sub


Sub tiko_ShowFindInFiles()
    tiko_OpenFindInFilesDialog
End Sub


Sub tiko_ShowGotoLine()
    Dim As TextBoxData Ptr editorData

    If tiko_Editor <> 0 AndAlso tiko_Editor->data <> 0 AndAlso _
       tiko_FindBox <> 0 Then
        editorData = Cast(TextBoxData Ptr, tiko_Editor->data)
        textbox_SetText(tiko_FindBox, _
            LTrim(Str(tiko_LineNumberAt( _
                editorData->text, editorData->cursor_pos _
            ))), -1)
    End If
    tiko_SetFindBarMode(TIKO_FIND_MODE_GOTO)
    tiko_SetStatus("Go to source line")
End Sub


Private Sub tiko_SetButtonText( _
    ByVal buttonWidget As Widget Ptr, ByVal textValue As String _
)
    If buttonWidget <> 0 AndAlso buttonWidget->data <> 0 Then _
        Cast(ButtonData Ptr, buttonWidget->data)->text = _
            tiko_TranslateUI(textValue)
End Sub


Sub tiko_SetFindBarMode(ByVal mode As Integer)

    Dim As String cueText = tiko_TranslateUI("Find")

    If mode < TIKO_FIND_MODE_FIND OrElse mode > TIKO_FIND_MODE_FILES Then _
        mode = TIKO_FIND_MODE_FIND
    tiko_FindMode = mode
    tiko_ShowFindBar = -1

    If tiko_FindBar <> 0 Then tiko_FindBar->visible = -1
    If tiko_FindBox <> 0 Then tiko_FindBox->visible = -1
    If tiko_FindLabel <> 0 Then tiko_FindLabel->visible = -1
    If tiko_FindNextButton <> 0 Then tiko_FindNextButton->visible = -1
    If tiko_FindMatchCaseButton <> 0 Then _
        tiko_FindMatchCaseButton->visible = IIf( _
            mode <= TIKO_FIND_MODE_REPLACE, -1, 0 _
        )
    If tiko_FindWholeWordButton <> 0 Then _
        tiko_FindWholeWordButton->visible = IIf( _
            mode <= TIKO_FIND_MODE_REPLACE, -1, 0 _
        )
    If tiko_FindSelectionButton <> 0 Then _
        tiko_FindSelectionButton->visible = IIf( _
            mode <= TIKO_FIND_MODE_REPLACE, -1, 0 _
        )
    If tiko_FindPreserveCaseButton <> 0 Then _
        tiko_FindPreserveCaseButton->visible = IIf( _
            mode = TIKO_FIND_MODE_REPLACE, -1, 0 _
        )
    If tiko_FindPreviousButton <> 0 Then _
        tiko_FindPreviousButton->visible = IIf( _
            mode <= TIKO_FIND_MODE_REPLACE, -1, 0 _
        )
    If tiko_ReplaceBox <> 0 Then _
        tiko_ReplaceBox->visible = IIf( _
            mode = TIKO_FIND_MODE_REPLACE, -1, 0 _
        )
    If tiko_ReplaceButton <> 0 Then _
        tiko_ReplaceButton->visible = IIf( _
            mode = TIKO_FIND_MODE_REPLACE, -1, 0 _
        )
    If tiko_ReplaceAllButton <> 0 Then _
        tiko_ReplaceAllButton->visible = IIf( _
            mode = TIKO_FIND_MODE_REPLACE, -1, 0 _
        )
    If tiko_FindCloseButton <> 0 Then tiko_FindCloseButton->visible = -1

    If tiko_FindLabel <> 0 AndAlso tiko_FindLabel->data <> 0 Then
        Dim As String labelText = tiko_TranslateUI("Find")
        Select Case mode
        Case TIKO_FIND_MODE_GOTO
            labelText = tiko_TranslateUI("Line")
            cueText = tiko_TranslateUI("Line")
        Case TIKO_FIND_MODE_FILES
            labelText = tiko_TranslateUI("Find In Files")
            cueText = tiko_TranslateUI("Find In Files")
        End Select
        Cast(LabelData Ptr, tiko_FindLabel->data)->text = labelText
    End If
    If tiko_FindBox <> 0 Then _
        textbox_SetCueBanner(tiko_FindBox, cueText, tiko_ColorFindCueBanner)
    If tiko_ReplaceBox <> 0 Then _
        textbox_SetCueBanner( _
            tiko_ReplaceBox, tiko_TranslateUI("Replace with"), _
            tiko_ColorFindCueBanner _
        )

    Select Case mode
    Case TIKO_FIND_MODE_FIND, TIKO_FIND_MODE_REPLACE
        tiko_SetButtonText(tiko_FindNextButton, "Find Next")
    Case TIKO_FIND_MODE_GOTO
        tiko_SetButtonText(tiko_FindNextButton, "Go To Line")
    Case TIKO_FIND_MODE_FILES
        tiko_SetButtonText(tiko_FindNextButton, "Find Files")
    End Select

    tiko_ResizeWidgets
    gui_SetFocus(tiko_FindBox)

End Sub


Sub tiko_HideFindBar()

    tiko_ShowFindBar = 0
    If tiko_FindBar <> 0 Then tiko_FindBar->visible = 0
    If tiko_FindBox <> 0 Then tiko_FindBox->visible = 0
    If tiko_FindLabel <> 0 Then tiko_FindLabel->visible = 0
    If tiko_FindNextButton <> 0 Then tiko_FindNextButton->visible = 0
    If tiko_FindMatchCaseButton <> 0 Then _
        tiko_FindMatchCaseButton->visible = 0
    If tiko_FindWholeWordButton <> 0 Then _
        tiko_FindWholeWordButton->visible = 0
    If tiko_FindSelectionButton <> 0 Then _
        tiko_FindSelectionButton->visible = 0
    If tiko_FindPreserveCaseButton <> 0 Then _
        tiko_FindPreserveCaseButton->visible = 0
    If tiko_FindPreviousButton <> 0 Then tiko_FindPreviousButton->visible = 0
    If tiko_ReplaceBox <> 0 Then tiko_ReplaceBox->visible = 0
    If tiko_ReplaceButton <> 0 Then tiko_ReplaceButton->visible = 0
    If tiko_ReplaceAllButton <> 0 Then tiko_ReplaceAllButton->visible = 0
    If tiko_FindCloseButton <> 0 Then tiko_FindCloseButton->visible = 0
    tiko_ResizeWidgets
    gui_SetFocus(tiko_Editor)

End Sub


Sub tiko_FindBarRender(ByVal w As Widget Ptr)
    backend_Rect(w->ax, w->ay, w->w, w->h, tiko_ColorFindPanel, -1)
    backend_Line(w->ax, w->ay, w->ax, w->ay + w->h - 1, _
        tiko_ColorFindLeftEdge)
    backend_Line(w->ax, w->ay + w->h - 1, _
        w->ax + w->w - 1, w->ay + w->h - 1, tiko_ColorFindLeftEdge)
End Sub


Private Function tiko_DocumentCategory(ByVal documentIndex As Integer) As Integer

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then Return 0
    If tiko_ProjectActive = 0 Then Return 0
    Return tiko_ExplorerCategoryFind( _
        tiko_DocumentFileTypeId(documentIndex) _
    )

End Function


Private Function tiko_CategoryHasDocuments(ByVal categoryIndex As Integer) As Integer

    If tiko_ProjectActive <> 0 Then
        Return IIf( _
            categoryIndex >= 1 AndAlso _
            categoryIndex < tiko_ExplorerCategoryCount, -1, 0 _
        )
    End If
    If categoryIndex <> 0 Then Return 0
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_DocumentCategory(documentIndex) = categoryIndex Then Return -1
    Next documentIndex

    Return 0

End Function


Private Function tiko_ExplorerCategoryAt(ByVal localY As Integer) As Integer

    Dim As Integer rowHeight = tiko_ExplorerRowHeight()
    Dim As Integer rowY = 88 - tiko_ExplorerScroll * rowHeight
    Dim As Integer firstCategory = IIf(tiko_ProjectActive <> 0, 1, 0)
    Dim As Integer categoryCount = IIf( _
        tiko_ProjectActive <> 0, tiko_ExplorerCategoryCount, 1 _
    )

    tiko_ExplorerCategoryAt = -1
    If tiko_SidePanelPage <> 0 Then Return -1

    For categoryIndex As Integer = firstCategory To categoryCount - 1
        If tiko_CategoryHasDocuments(categoryIndex) = 0 Then Continue For
        If localY >= rowY AndAlso localY < rowY + rowHeight Then _
            Return categoryIndex
        rowY += rowHeight

        If tiko_CategoryExpanded(categoryIndex) = 0 Then Continue For
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_DocumentCategory(documentIndex) <> categoryIndex Then Continue For
            rowY += rowHeight
        Next documentIndex
    Next categoryIndex

    Return -1

End Function


Function tiko_ExplorerDocumentAt(ByVal localY As Integer) As Integer

    Dim As Integer rowHeight = tiko_ExplorerRowHeight()
    Dim As Integer rowY = 88 - tiko_ExplorerScroll * rowHeight
    Dim As Integer firstCategory = IIf(tiko_ProjectActive <> 0, 1, 0)
    Dim As Integer categoryCount = IIf( _
        tiko_ProjectActive <> 0, tiko_ExplorerCategoryCount, 1 _
    )

    If tiko_SidePanelPage <> 0 Then Return -1

    For categoryIndex As Integer = firstCategory To categoryCount - 1
        If tiko_CategoryHasDocuments(categoryIndex) = 0 Then Continue For
        If localY >= rowY AndAlso localY < rowY + rowHeight Then Return -1
        rowY += rowHeight

        If tiko_CategoryExpanded(categoryIndex) = 0 Then Continue For
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_DocumentCategory(documentIndex) <> categoryIndex Then Continue For
            If localY >= rowY AndAlso localY < rowY + rowHeight Then _
                Return documentIndex
            rowY += rowHeight
        Next documentIndex
    Next categoryIndex

    Return -1

End Function


Private Sub tiko_DrawToolbarIcon( _
    ByVal iconIndex As Integer, ByVal iconX As Integer, ByVal iconY As Integer, _
    ByVal hot As Integer, ByVal active As Integer _
)

    Dim As ULong iconColor = tiko_ColorPanelButtonText
    If iconIndex < 0 OrElse iconIndex > 8 Then Exit Sub

    If active <> 0 Then iconColor = tiko_ColorAccent
    If hot <> 0 Then
        backend_Rect(iconX, iconY, 24, 24, tiko_ColorPanelButtonHot, -1)
        iconColor = tiko_ColorPanelButtonHotText
    Elseif active <> 0 Then
        backend_Rect(iconX + 1, iconY + 1, 22, 22, tiko_ColorPanelButtonHot, -1)
    End If

    ' The generated table maps the Win32 Fluent code points to ASCII slots.
    backend_PrintFont(iconX + 2, iconY + 2, iconColor, _
        Chr(Asc("A") + iconIndex), BACKEND_FONT_CUSTOM)

End Sub


Private Sub tiko_FindBarAction(ByVal w As Widget Ptr)

    Select Case tiko_FindMode
    Case TIKO_FIND_MODE_FIND
        tiko_FindNext
    Case TIKO_FIND_MODE_REPLACE
        tiko_FindNext
    Case TIKO_FIND_MODE_GOTO
        tiko_GotoLine
    Case TIKO_FIND_MODE_FILES
        tiko_FindInFiles
    End Select

End Sub


Private Sub tiko_ToggleFindMatchCaseAction(ByVal w As Widget Ptr)

    tiko_FindMatchCase = IIf(tiko_FindMatchCase <> 0, 0, -1)
    button_SetSelected(tiko_FindMatchCaseButton, tiko_FindMatchCase)
    If tiko_FindBox <> 0 AndAlso tiko_FindBox->data <> 0 Then
        If Cast(TextBoxData Ptr, tiko_FindBox->data)->text <> "" Then _
            tiko_FindNext
    End If
    gui_SetFocus(tiko_FindBox)

End Sub


Private Sub tiko_ToggleFindWholeWordAction(ByVal w As Widget Ptr)

    tiko_FindWholeWord = IIf(tiko_FindWholeWord <> 0, 0, -1)
    button_SetSelected(tiko_FindWholeWordButton, tiko_FindWholeWord)
    If tiko_FindBox <> 0 AndAlso tiko_FindBox->data <> 0 Then
        If Cast(TextBoxData Ptr, tiko_FindBox->data)->text <> "" Then _
            tiko_FindNext
    End If
    gui_SetFocus(tiko_FindBox)

End Sub


Private Sub tiko_ToggleFindSelectionAction(ByVal w As Widget Ptr)

    If tiko_FindSelectionIsValid() <> 0 Then
        tiko_ClearFindSelection
    Elseif tiko_CaptureFindSelection() = 0 Then
        tiko_SetStatus("Select multiple lines to search a selection")
    End If

    gui_SetFocus(tiko_FindBox)

End Sub


Private Sub tiko_ToggleFindPreserveCaseAction(ByVal w As Widget Ptr)

    tiko_FindPreserveCase = IIf(tiko_FindPreserveCase <> 0, 0, -1)
    button_SetSelected(tiko_FindPreserveCaseButton, tiko_FindPreserveCase)
    gui_SetFocus(tiko_ReplaceBox)

End Sub


Private Sub tiko_ReplaceAction(ByVal w As Widget Ptr)
    tiko_ReplaceCurrent
End Sub


Private Sub tiko_FindPreviousAction(ByVal w As Widget Ptr)
    tiko_FindPrevious
End Sub


Private Sub tiko_ReplaceAllAction(ByVal w As Widget Ptr)
    tiko_ReplaceAll
End Sub


Private Sub tiko_HideFindAction(ByVal w As Widget Ptr)
    tiko_HideFindBar
End Sub


Sub tiko_PanelRender(ByVal w As Widget Ptr)

    Dim As Integer iconY = w->ay + 8
    Dim As Integer explorerRowHeight = tiko_ExplorerRowHeight()
    Dim As Integer mainRowY = _
        88 - tiko_ExplorerScroll * explorerRowHeight

    backend_Rect(w->ax, w->ay, w->w, w->h, tiko_ColorPanel, -1)
    backend_Rect(w->ax, w->ay, w->w, TIKO_PANEL_TOOLBAR_HEIGHT, tiko_ColorToolbar, -1)
    backend_Line(w->ax, w->ay + TIKO_PANEL_TOOLBAR_HEIGHT - 1, _
        w->ax + w->w - 1, w->ay + TIKO_PANEL_TOOLBAR_HEIGHT - 1, tiko_ColorLine)
    backend_Line(w->ax + w->w - 1, w->ay, w->ax + w->w - 1, _
        w->ay + w->h - 1, tiko_ColorLine)

    For iconIndex As Integer = 0 To 3
        Dim As Integer iconX = w->ax + 10 + iconIndex * 24
        Dim As Integer hot = IIf(input_MouseX() >= iconX AndAlso _
            input_MouseX() < iconX + 24 AndAlso input_MouseY() >= iconY AndAlso _
            input_MouseY() < iconY + 24, -1, 0)
        tiko_DrawToolbarIcon(iconIndex, iconX, iconY, hot, _
            IIf(tiko_SidePanelPage = iconIndex AndAlso iconIndex < 3, -1, 0))
    Next iconIndex

    Dim As Integer rightStart = w->ax + w->w - 10 - 2 * 24
    For buttonIndex As Integer = 0 To 1
        Dim As Integer iconIndex = buttonIndex + 7
        Dim As Integer iconX = rightStart + buttonIndex * 24
        Dim As Integer hot = IIf(input_MouseX() >= iconX AndAlso _
            input_MouseX() < iconX + 24 AndAlso input_MouseY() >= iconY AndAlso _
            input_MouseY() < iconY + 24, -1, 0)
        tiko_DrawToolbarIcon(iconIndex, iconX, iconY, hot, 0)
    Next buttonIndex

    Select Case tiko_SidePanelPage
    Case 1
        tiko_RebuildFunctionList
        backend_Print( _
            w->ax + 12, w->ay + 64, tiko_ColorPanelText, _
            tiko_TranslateUI("Function List") _
        )
        If tiko_FunctionCount = 0 Then
            backend_Print(w->ax + 12, w->ay + 100, tiko_ColorMuted, _
                IIf( _
                    tiko_FunctionViewMode = TIKO_FUNCTIONS_VIEW_LIST, _
                    "No Sub or Function declarations", "No open source files" _
                ) _
            )
        Else
            Dim As TextBoxData Ptr textData
            Dim As Integer rowY = 88
            Dim As Integer activeLine = -1
            If tiko_Editor <> 0 AndAlso tiko_Editor->data <> 0 Then
                textData = Cast(TextBoxData Ptr, tiko_Editor->data)
                activeLine = tiko_LineNumberAt( _
                    textData->text, textData->cursor_pos _
                )
            End If

            For functionIndex As Integer = tiko_FunctionScroll To _
                tiko_FunctionCount - 1
                If rowY >= w->h - 76 Then Exit For
                Dim As TikoFunctionEntry Ptr entry = _
                    @tiko_FunctionEntries(functionIndex)
                Dim As Integer itemY = w->ay + rowY
                Dim As Integer rowHovered = _
                    input_MouseX() >= w->ax AndAlso _
                    input_MouseX() < w->ax + w->w AndAlso _
                    input_MouseY() >= itemY AndAlso _
                    input_MouseY() < itemY + tiko_ExplorerRowHeight()

                If entry->is_document_header <> 0 Then
                    If entry->document_index = tiko_ActiveDocument Then
                        backend_Rect( _
                            w->ax + 1, itemY, w->w - 3, _
                            tiko_ExplorerRowHeight(), tiko_ColorActive, -1 _
                        )
                    Elseif rowHovered <> 0 Then
                        backend_Rect( _
                            w->ax + 1, itemY, w->w - 3, _
                            tiko_ExplorerRowHeight(), tiko_ColorPanelHot, -1 _
                        )
                    Else
                        backend_Rect( _
                            w->ax + 1, itemY, w->w - 3, _
                            tiko_ExplorerRowHeight(), _
                            tiko_ColorPanelTextBackground, -1 _
                        )
                    End If
                    Dim As String documentName = entry->name
                    While Len(documentName) > 0 AndAlso _
                          backend_GetTextWidth(documentName) > w->w - 32
                        documentName = Left(documentName, Len(documentName) - 1)
                    Wend
                    backend_Print( _
                        w->ax + 8, itemY + 6, tiko_ColorMuted, _
                        IIf( _
                            tiko_Documents(entry->document_index).functions_collapsed <> 0, _
                            ">", "v" _
                        ) _
                    )
                    backend_Print( _
                        w->ax + 22, itemY + 6, tiko_ColorAccent, documentName _
                    )
                Else
                    If entry->document_index = tiko_ActiveDocument AndAlso _
                       entry->line_number = activeLine Then
                        backend_Rect( _
                            w->ax + 1, itemY, w->w - 3, _
                            tiko_ExplorerRowHeight(), tiko_ColorActive, -1 _
                        )
                    Elseif rowHovered <> 0 Then
                        backend_Rect( _
                            w->ax + 1, itemY, w->w - 3, _
                            tiko_ExplorerRowHeight(), tiko_ColorPanelHot, -1 _
                        )
                    End If
                    Dim As Integer functionIndent = _
                        IIf(tiko_FunctionViewMode = TIKO_FUNCTIONS_VIEW_TREE, 12, 0)
                    backend_Print(w->ax + 10 + functionIndent, itemY + 6, tiko_ColorMuted, _
                        LTrim(Str(entry->line_number)))
                    Dim As String functionName = entry->name
                    Dim As Integer maximumWidth = w->w - 56 - functionIndent
                    While Len(functionName) > 0 AndAlso _
                          backend_GetTextWidth(functionName) > maximumWidth
                        functionName = Left(functionName, Len(functionName) - 1)
                    Wend
                    backend_Print( _
                        w->ax + 43 + functionIndent, itemY + 6, _
                        IIf(rowHovered <> 0, tiko_ColorPanelHotText, tiko_ColorPanelText), _
                        functionName _
                    )
                End If
                rowY += tiko_ExplorerRowHeight()
            Next functionIndex
        End If
    Case 2
        backend_Print( _
            w->ax + 12, w->ay + 64, tiko_ColorPanelText, _
            tiko_TranslateUI("Bookmarks") _
        )
        If tiko_BookmarkPanelRowCount() = 0 Then
            backend_Print(w->ax + 12, w->ay + 100, tiko_ColorMuted, _
                "No bookmarks in open documents")
        Else
            Dim As Integer rowY = 88
            For visibleRow As Integer = 0 To _
                TIKO_MAX_DOCUMENTS * (TIKO_MAX_BOOKMARKS + 1) - 1
                If rowY >= w->h - 76 Then Exit For
                Dim As Integer documentIndex
                Dim As Integer bookmarkIndex
                Dim As Integer entryKind = tiko_BookmarkEntryAtPanelRow( _
                    rowY, documentIndex, bookmarkIndex _
                )
                If entryKind = 0 Then Exit For
                Dim As Integer itemY = w->ay + rowY
                Dim As Integer rowHovered = IIf( _
                    input_MouseX() >= w->ax AndAlso _
                    input_MouseX() < w->ax + w->w AndAlso _
                    input_MouseY() >= itemY AndAlso _
                    input_MouseY() < _
                        itemY + tiko_ExplorerRowHeight(), -1, 0 _
                )

                If entryKind = 1 Then
                    If documentIndex = tiko_ActiveDocument Then
                        backend_Rect( _
                            w->ax + 1, itemY, w->w - 3, _
                            tiko_ExplorerRowHeight(), tiko_ColorActive, -1 _
                        )
                    Elseif rowHovered <> 0 Then
                        backend_Rect( _
                            w->ax + 1, itemY, w->w - 3, _
                            tiko_ExplorerRowHeight(), tiko_ColorPanelHot, -1 _
                        )
                    Else
                        backend_Rect( _
                            w->ax + 1, itemY, w->w - 3, _
                            tiko_ExplorerRowHeight(), _
                            tiko_ColorPanelTextBackground, -1 _
                        )
                    End If
                    backend_Print( _
                        w->ax + 8, itemY + 7, tiko_ColorMuted, _
                        IIf( _
                            tiko_Documents(documentIndex).bookmarks_collapsed <> 0, _
                            ">", "v" _
                        ) _
                    )
                    Dim As String documentName = _
                        tiko_Documents(documentIndex).title
                    While Len(documentName) > 0 AndAlso _
                          backend_GetTextWidth(documentName) > w->w - 32
                        documentName = Left(documentName, Len(documentName) - 1)
                    Wend
                    backend_Print( _
                        w->ax + 22, itemY + 7, tiko_ColorAccent, documentName _
                    )
                Else
                    Dim As String sourceText = tiko_Documents(documentIndex).text
                    Dim As Integer lineStart = _
                        tiko_Documents(documentIndex).bookmark_offsets(bookmarkIndex)
                    If lineStart < 0 Then lineStart = 0
                    If lineStart > Len(sourceText) Then lineStart = Len(sourceText)
                    Dim As Integer lineEnd
                    Dim As Integer lineAfter
                    Dim As String lineText
                    tiko_GetLineRange sourceText, lineStart, lineEnd, lineAfter
                    lineText = Trim(Mid( _
                        sourceText, lineStart + 1, lineEnd - lineStart _
                    ))
                    If lineText = "" Then lineText = "(blank line)"
                    If Len(lineText) > 24 Then lineText = Left(lineText, 24)
                    If rowHovered <> 0 Then _
                        backend_Rect( _
                            w->ax + 1, itemY, w->w - 3, _
                            tiko_ExplorerRowHeight(), tiko_ColorPanelHot, -1 _
                        )
                    backend_Print(w->ax + 22, itemY + 7, tiko_ColorMuted, _
                        LTrim(Str(tiko_LineNumberAt(sourceText, lineStart))) & ":")
                    backend_Print( _
                        w->ax + 54, itemY + 7, _
                        IIf(rowHovered <> 0, tiko_ColorPanelHotText, tiko_ColorPanelText), _
                        lineText _
                    )
                End If
                rowY += tiko_ExplorerRowHeight()
            Next visibleRow
        End If
    Case Else
        backend_Print( _
            w->ax + 12, w->ay + 64, tiko_ColorPanelText, _
            tiko_TranslateUI("EXPLORER") _
        )
        backend_PrintFont(w->ax + w->w - 29, w->ay + 60, _
            tiko_ColorMuted, "M", BACKEND_FONT_CUSTOM)

        Dim As Integer firstCategory = IIf(tiko_ProjectActive <> 0, 1, 0)
        Dim As Integer categoryCount = IIf( _
            tiko_ProjectActive <> 0, tiko_ExplorerCategoryCount, 1 _
        )
        For categoryIndex As Integer = firstCategory To categoryCount - 1
            If tiko_CategoryHasDocuments(categoryIndex) = 0 Then Continue For
            Dim As String categoryName = _
                tiko_ExplorerCategories(categoryIndex).description

            If mainRowY >= 82 AndAlso mainRowY < w->h - 76 Then
                backend_PrintFont(w->ax + 4, w->ay + mainRowY + 1, _
                    tiko_ColorMuted, _
                    IIf(tiko_CategoryExpanded(categoryIndex) <> 0, "P", "O"), _
                    BACKEND_FONT_CUSTOM)
                backend_Print( _
                    w->ax + 30, w->ay + mainRowY + 6, _
                    tiko_ColorPanelText, categoryName _
                )
            End If
            mainRowY += explorerRowHeight

            If tiko_CategoryExpanded(categoryIndex) = 0 Then Continue For
            For documentIndex As Integer = 0 To tiko_DocumentCount - 1
                If tiko_DocumentCategory(documentIndex) <> categoryIndex Then Continue For
                If mainRowY < 82 Then
                    mainRowY += explorerRowHeight
                    Continue For
                End If
                If mainRowY >= w->h - 76 Then Exit For

                Dim As Integer itemY = w->ay + mainRowY
                Dim As Integer documentHovered = _
                    input_MouseX() >= w->ax AndAlso _
                    input_MouseX() < w->ax + w->w AndAlso _
                    input_MouseY() >= itemY AndAlso _
                    input_MouseY() < itemY + explorerRowHeight
                If documentIndex = tiko_ActiveDocument Then
                    backend_Rect( _
                        w->ax + 1, itemY, w->w - 3, explorerRowHeight, _
                        tiko_ColorPanelHot, -1 _
                    )
                Elseif documentHovered <> 0 Then
                    backend_Rect( _
                        w->ax + 1, itemY, w->w - 3, explorerRowHeight, _
                        tiko_ColorPanelHot, -1 _
                    )
                End If
                backend_Circle(w->ax + 43, itemY + 10, 2, tiko_ColorMuted, -1)
                backend_Print(w->ax + 54, itemY + 6, _
                    IIf( _
                        documentIndex = tiko_ActiveDocument, tiko_ColorPanelHotText, _
                        IIf(documentHovered <> 0, tiko_ColorPanelHotText, tiko_ColorMuted) _
                    ), _
                    tiko_Documents(documentIndex).title & _
                    IIf(tiko_Documents(documentIndex).dirty <> 0, " *", "") & _
                    IIf(tiko_Documents(documentIndex).is_missing <> 0, " (missing)", ""))
                mainRowY += explorerRowHeight
            Next documentIndex
        Next categoryIndex
    End Select

    ' The two panel selectors use the same full-width rows as frmPanel.
    Dim As String firstPage = IIf(tiko_SidePanelPage = 0, _
        "Function List", "EXPLORER")
    Dim As String secondPage = IIf(tiko_SidePanelPage = 2, _
        "Function List", "Bookmarks")
    firstPage = tiko_TranslateUI(firstPage)
    secondPage = tiko_TranslateUI(secondPage)
    Dim As Integer firstY = w->ay + w->h - 72
    Dim As Integer secondY = w->ay + w->h - 36
    backend_Rect(w->ax + 1, firstY, w->w - 2, 36, tiko_ColorToolbar, -1)
    backend_Rect(w->ax + 1, secondY, w->w - 2, 36, tiko_ColorToolbar, -1)
    backend_Line(w->ax + 1, firstY, w->ax + w->w - 2, firstY, tiko_ColorLine)
    backend_Line(w->ax + 1, secondY, w->ax + w->w - 2, secondY, tiko_ColorLine)
    backend_Print(w->ax + (w->w - backend_GetTextWidth(firstPage)) \ 2, _
        firstY + 11, tiko_ColorText, firstPage)
    backend_Print(w->ax + (w->w - backend_GetTextWidth(secondPage)) \ 2, _
        secondY + 11, tiko_ColorText, secondPage)

End Sub


Sub tiko_PanelUpdate(ByVal w As Widget Ptr)

    Dim As TikoVisualData Ptr visualData = Cast(TikoVisualData Ptr, w->data)
    Dim As Integer mouseButtons = input_MouseButtons()
    Dim As Integer mouseX = input_MouseX()
    Dim As Integer mouseY = input_MouseY()

    If (mouseButtons And TIKO_MOUSE_BUTTON_RIGHT) = 0 Then
        visualData->right_pointer_down = 0
    Elseif visualData->right_pointer_down = 0 Then
        visualData->right_pointer_down = -1
        If mouseX >= w->ax AndAlso mouseX < w->ax + w->w AndAlso _
           mouseY >= w->ay AndAlso mouseY < w->ay + w->h Then
            Dim As Integer localY = mouseY - w->ay
            If tiko_SidePanelPage = 0 AndAlso localY >= 88 AndAlso _
               localY < w->h - 76 Then
                Dim As Integer documentIndex = _
                    tiko_ExplorerDocumentAt(localY)
                If documentIndex >= 0 Then
                    tiko_ShowExplorerDocumentContextMenu( _
                        documentIndex, mouseX, mouseY _
                    )
                Else
                    tiko_ShowPanelContextMenu(mouseX, mouseY)
                End If
            Elseif tiko_SidePanelPage = 2 AndAlso localY >= 88 AndAlso _
                   localY < w->h - 76 Then
                Dim As Integer documentIndex
                Dim As Integer bookmarkIndex
                Dim As Integer entryKind = tiko_BookmarkEntryAtPanelRow( _
                    localY, documentIndex, bookmarkIndex _
                )
                If entryKind > 0 Then
                    tiko_ShowBookmarkContextMenu( _
                        documentIndex, _
                        IIf(entryKind = 1, -1, bookmarkIndex), _
                        mouseX, mouseY _
                    )
                Else
                    tiko_ShowPanelContextMenu(mouseX, mouseY)
                End If
            Else
                tiko_ShowPanelContextMenu(mouseX, mouseY)
            End If
        End If
    End If

    If input_MouseWheel() <> 0 AndAlso _
       mouseX >= w->ax AndAlso mouseX < w->ax + w->w AndAlso _
       mouseY >= w->ay + 80 AndAlso mouseY < w->ay + w->h - 60 Then
        If tiko_SidePanelPage = 1 Then
            tiko_RebuildFunctionList
            tiko_FunctionScroll -= input_MouseWheel() * 3
            If tiko_FunctionScroll < 0 Then tiko_FunctionScroll = 0
            If tiko_FunctionCount = 0 Then
                tiko_FunctionScroll = 0
            Elseif tiko_FunctionScroll >= tiko_FunctionCount Then _
                tiko_FunctionScroll = tiko_FunctionCount - 1
            End If
        Elseif tiko_SidePanelPage = 2 Then
            tiko_BookmarkScroll -= input_MouseWheel() * 3
            If tiko_BookmarkScroll < 0 Then tiko_BookmarkScroll = 0
            Dim As Integer visibleBookmarkRows = _
                (w->h - 76 - 88 + tiko_ExplorerRowHeight() - 1) \ _
                tiko_ExplorerRowHeight()
            Dim As Integer maximumBookmarkScroll = _
                tiko_BookmarkPanelRowCount() - visibleBookmarkRows
            If visibleBookmarkRows < 1 Then maximumBookmarkScroll = _
                tiko_BookmarkPanelRowCount() - 1
            If maximumBookmarkScroll < 0 Then maximumBookmarkScroll = 0
            If tiko_BookmarkScroll > maximumBookmarkScroll Then _
                tiko_BookmarkScroll = maximumBookmarkScroll
        Else
            tiko_ExplorerScroll -= input_MouseWheel() * 3
            If tiko_ExplorerScroll < 0 Then tiko_ExplorerScroll = 0
            If tiko_ExplorerScroll > TIKO_MAX_DOCUMENTS Then _
                tiko_ExplorerScroll = TIKO_MAX_DOCUMENTS
        End If
        Return
    End If

    If mouseButtons And 1 Then
        If visualData->pointer_down = 0 Then
            Dim As Integer localY = mouseY - w->ay
            visualData->pointer_down = -1

            If localY >= 8 AndAlso localY < 32 Then
                For iconIndex As Integer = 0 To 3
                    Dim As Integer iconLeft = w->ax + 10 + iconIndex * 24
                    If mouseX >= iconLeft AndAlso mouseX < iconLeft + 24 Then
                        If iconIndex < 3 Then
                            tiko_SidePanelPage = iconIndex
                        Else
                            tiko_OpenEnvironmentOptions
                        End If
                        Return
                    End If
                Next iconIndex

                Dim As Integer rightStart = w->ax + w->w - 10 - 2 * 24
                For buttonIndex As Integer = 0 To 1
                    Dim As Integer iconLeft = rightStart + buttonIndex * 24
                    If mouseX < iconLeft OrElse mouseX >= iconLeft + 24 Then _
                        Continue For
                    Select Case buttonIndex
                    Case 0: tiko_OpenBuildProfilesDialog
                    Case 1: tiko_RequestBuild(-1)
                    End Select
                    Return
                Next buttonIndex
            End If

            If localY >= w->h - 72 AndAlso localY < w->h - 36 Then
                tiko_SidePanelPage = IIf(tiko_SidePanelPage = 0, 1, 0)
                tiko_FunctionScroll = 0
                Return
            Elseif localY >= w->h - 36 Then
                tiko_SidePanelPage = IIf(tiko_SidePanelPage = 2, 1, 2)
                Return
            End If

            If tiko_SidePanelPage = 2 Then
                If localY < w->h - 76 Then
                    Dim As Integer documentIndex
                    Dim As Integer bookmarkIndex
                    Dim As Integer entryKind = tiko_BookmarkEntryAtPanelRow( _
                        localY, documentIndex, bookmarkIndex _
                    )
                    If entryKind = 1 Then
                        tiko_Documents(documentIndex).bookmarks_collapsed = _
                            IIf( _
                                tiko_Documents(documentIndex).bookmarks_collapsed <> 0, _
                                0, -1 _
                            )
                        Dim As Integer visibleBookmarkRows = _
                            (w->h - 76 - 88 + tiko_ExplorerRowHeight() - 1) \ _
                            tiko_ExplorerRowHeight()
                        Dim As Integer maximumBookmarkScroll = _
                            tiko_BookmarkPanelRowCount() - visibleBookmarkRows
                        If maximumBookmarkScroll < 0 Then maximumBookmarkScroll = 0
                        If tiko_BookmarkScroll > maximumBookmarkScroll Then _
                            tiko_BookmarkScroll = maximumBookmarkScroll
                        Return
                    Elseif entryKind = 2 Then
                        tiko_ActivateDocument(documentIndex)
                        tiko_GotoBookmarkByIndex(bookmarkIndex)
                        Return
                    End If
                End If
            Elseif tiko_SidePanelPage = 1 Then
                tiko_RebuildFunctionList
                If localY >= 88 AndAlso localY < w->h - 76 Then
                    Dim As Integer functionIndex = tiko_FunctionScroll + _
                        (localY - 88) \ 23
                    If functionIndex >= 0 AndAlso _
                       functionIndex < tiko_FunctionCount Then
                        tiko_GotoFunctionIndex(functionIndex)
                        Return
                    End If
                End If
            End If

            Dim As Integer categoryIndex = tiko_ExplorerCategoryAt(localY)
            If categoryIndex >= 0 Then
                tiko_CategoryExpanded(categoryIndex) = _
                    IIf(tiko_CategoryExpanded(categoryIndex) <> 0, 0, -1)
                Return
            End If

            Dim As Integer documentIndex = tiko_ExplorerDocumentAt(localY)
            If documentIndex >= 0 AndAlso tiko_FileList <> 0 Then
                Cast(ListBoxData Ptr, tiko_FileList->data)->selected_index = documentIndex
                tiko_LastListSelection = documentIndex
            End If
        End If
    Else
        visualData->pointer_down = 0
    End If

End Sub


Function tiko_TabVisibleDocumentAt(ByVal tabIndex As Integer) As Integer

    Dim As Integer visibleIndex

    If tabIndex < 0 Then Return -1
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).tab_visible = 0 OrElse _
           tiko_Documents(documentIndex).is_missing <> 0 Then Continue For
        If visibleIndex = tabIndex Then Return documentIndex
        visibleIndex += 1
    Next documentIndex

    Return -1

End Function


Private Function tiko_TabLeft(ByVal tabIndex As Integer) As Integer

    Dim As Integer tabLeft

    If tiko_TabStrip = 0 Then Return TIKO_SIDEBAR_WIDTH
    tabLeft = tiko_TabStrip->ax + 4

    If tabIndex < tiko_TabFirstVisible Then Return tabLeft
    For index As Integer = tiko_TabFirstVisible To tabIndex - 1
        Dim As Integer documentIndex = tiko_TabVisibleDocumentAt(index)
        If documentIndex < 0 Then Exit For
        Dim As Integer tabWidth = backend_GetTextWidth(tiko_Documents(documentIndex).title) + 48
        If tabWidth < 112 Then tabWidth = 112
        If tabWidth > 220 Then tabWidth = 220
        tabLeft += tabWidth
    Next index

    Return tabLeft

End Function


Private Function tiko_TabWidth(ByVal tabIndex As Integer) As Integer

    Dim As Integer documentIndex = tiko_TabVisibleDocumentAt(tabIndex)
    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then Return 0
    Dim As Integer tabWidth = backend_GetTextWidth(tiko_Documents(documentIndex).title) + 48
    If tabWidth < 112 Then tabWidth = 112
    If tabWidth > 220 Then tabWidth = 220
    Return tabWidth

End Function


Sub tiko_EnsureActiveTabVisible()

    Dim As Integer visibleCount
    Dim As Integer activeTabIndex = -1
    Dim As Integer rightEdge

    If tiko_TabStrip = 0 Then Return
    For tabIndex As Integer = 0 To tiko_DocumentCount - 1
        Dim As Integer documentIndex = tiko_TabVisibleDocumentAt(tabIndex)
        If documentIndex < 0 Then Exit For
        visibleCount += 1
        If documentIndex = tiko_ActiveDocument Then activeTabIndex = tabIndex
    Next tabIndex

    If visibleCount <= 0 Then
        tiko_TabFirstVisible = 0
        Return
    End If
    If tiko_TabFirstVisible < 0 Then tiko_TabFirstVisible = 0
    If tiko_TabFirstVisible >= visibleCount Then _
        tiko_TabFirstVisible = visibleCount - 1
    If activeTabIndex < 0 Then Return
    If activeTabIndex < tiko_TabFirstVisible Then _
        tiko_TabFirstVisible = activeTabIndex

    rightEdge = tiko_TabStrip->ax + tiko_TabStrip->w - 104
    While tiko_TabFirstVisible < activeTabIndex
        If tiko_TabLeft(activeTabIndex) + tiko_TabWidth(activeTabIndex) <= _
           rightEdge Then Exit While
        tiko_TabFirstVisible += 1
    Wend

End Sub


Sub tiko_ShowTabListMenu(ByVal menuX As Integer, ByVal menuY As Integer)

    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer rightEdge
    Dim As Integer visibleTabCount
    Dim As Integer firstTab
    Dim As Integer maximumMenuRows
    Dim As Integer showAllTabs

    If tiko_PopupMenu = 0 OrElse tiko_ActiveDialog <> 0 OrElse _
       gui_IsModalOpen() <> 0 OrElse tiko_TabStrip = 0 Then Return

    tiko_EnsureActiveTabVisible
    backend_GetSize screenWidth, screenHeight
    For tabIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_TabVisibleDocumentAt(tabIndex) < 0 Then Exit For
        visibleTabCount += 1
    Next tabIndex
    If visibleTabCount <= 0 Then Return

    menu_ClearItems(tiko_PopupMenu)
    tiko_SetPopupMenuItemHeight()
    tiko_CurrentMenuActionCount = 0
    tiko_ExplorerContextDocument = -1
    tiko_BookmarkContextDocument = -1
    tiko_BookmarkContextIndex = -1
    rightEdge = tiko_TabStrip->ax + tiko_TabStrip->w - 104
    maximumMenuRows = (screenHeight - 8) \ tiko_MenuItemHeight()
    If maximumMenuRows < 1 Then maximumMenuRows = 1
    showAllTabs = visibleTabCount <= maximumMenuRows AndAlso _
        visibleTabCount <= UBound(tiko_CurrentMenuActions) + 1
    firstTab = IIf(showAllTabs <> 0, 0, tiko_TabFirstVisible)

    For tabIndex As Integer = firstTab To visibleTabCount - 1
        Dim As Integer documentIndex = tiko_TabVisibleDocumentAt(tabIndex)
        If documentIndex < 0 Then Exit For
        If showAllTabs = 0 Then
            Dim As Integer tabLeft = tiko_TabLeft(tabIndex)
            Dim As Integer tabWidth = tiko_TabWidth(tabIndex)
            If tabLeft + tabWidth > rightEdge AndAlso _
               tiko_CurrentMenuActionCount > 0 Then Exit For
        End If

        Dim As String itemText = tiko_Documents(documentIndex).title & _
            IIf(tiko_Documents(documentIndex).dirty <> 0, " *", "")
        If documentIndex = tiko_ActiveDocument Then itemText &= "  (Active)"
        tiko_AddPopupItem( _
            itemText, TIKO_ACTION_TAB_SELECT_BASE + documentIndex _
        )
    Next tabIndex

    If tiko_CurrentMenuActionCount <= 0 Then Return

    If menuX + tiko_PopupMenu->w > screenWidth Then _
        menuX = screenWidth - tiko_PopupMenu->w
    If menuY + tiko_PopupMenu->h > screenHeight Then _
        menuY = screenHeight - tiko_PopupMenu->h
    If menuX < 0 Then menuX = 0
    If menuY < 0 Then menuY = 0
    tiko_PopupMenu->x = menuX
    tiko_PopupMenu->y = menuY
    menu_ShowAt(tiko_PopupMenu, tiko_PopupMenu->x, tiko_PopupMenu->y)
    tiko_ActiveMenuIndex = TIKO_CONTEXT_MENU_INDEX
    gui_BringToFront(tiko_PopupMenu)

End Sub


Sub tiko_TabStripRender(ByVal w As Widget Ptr)

    backend_Rect(w->ax, w->ay, w->w, w->h, tiko_ColorTab, -1)

    For tabIndex As Integer = tiko_TabFirstVisible To tiko_DocumentCount - 1
        Dim As Integer documentIndex = tiko_TabVisibleDocumentAt(tabIndex)
        If documentIndex < 0 Then Exit For
        Dim As Integer tabLeft = tiko_TabLeft(tabIndex)
        Dim As Integer tabWidth = tiko_TabWidth(tabIndex)
        Dim As Integer tabHovered = _
            input_MouseY() >= w->ay AndAlso _
            input_MouseY() < w->ay + w->h AndAlso _
            input_MouseX() >= tabLeft AndAlso _
            input_MouseX() < tabLeft + tabWidth
        If tabLeft + tabWidth > w->ax + w->w - 104 Then Exit For

        If documentIndex = tiko_ActiveDocument Then
            backend_Rect(tabLeft, w->ay, tabWidth, w->h - 1, tiko_ColorEditor, -1)
        Elseif tabHovered <> 0 Then
            backend_Rect( _
                tabLeft, w->ay, tabWidth, w->h - 1, tiko_ColorTabHot, -1 _
            )
        Else
            backend_Rect( _
                tabLeft, w->ay, tabWidth, w->h - 1, _
                tiko_ColorTabTextBackground, -1 _
            )
        End If
        backend_Line(tabLeft, w->ay + 2, tabLeft, w->ay + w->h - 2, tiko_ColorLine)
        backend_Line(tabLeft + tabWidth - 1, w->ay + 2, tabLeft + tabWidth - 1, _
            w->ay + w->h - 2, tiko_ColorLine)
        backend_Print(tabLeft + 12, w->ay + (w->h - 12) \ 2, _
            IIf( _
                documentIndex = tiko_ActiveDocument, tiko_ColorText, _
                IIf(tabHovered <> 0, tiko_ColorTabHotText, tiko_ColorTabText) _
            ), _
            tiko_Documents(documentIndex).title & _
            IIf(tiko_Documents(documentIndex).dirty <> 0, " *", ""))
        If tabHovered <> 0 AndAlso _
           input_MouseX() >= tabLeft + tabWidth - 28 AndAlso _
           input_MouseX() < tabLeft + tabWidth - 4 Then
            backend_Rect( _
                tabLeft + tabWidth - 28, w->ay + 4, 22, w->h - 8, _
                tiko_ColorTabCloseHot, -1 _
            )
        End If
        backend_PrintFont(tabLeft + tabWidth - 23, w->ay + (w->h - 20) \ 2, _
            IIf(tabHovered <> 0, tiko_ColorTabHotText, tiko_ColorTabText), _
            "N", BACKEND_FONT_CUSTOM)
    Next tabIndex

    backend_Line(w->ax, w->ay + w->h - 1, w->ax + w->w - 1, _
        w->ay + w->h - 1, tiko_ColorLine)
    For iconIndex As Integer = 0 To 3
        backend_PrintFont(w->ax + w->w - 100 + iconIndex * 24, _
            w->ay + (w->h - 20) \ 2, tiko_ColorMuted, _
            Chr(Asc("J") + iconIndex), BACKEND_FONT_CUSTOM)
    Next iconIndex

End Sub


Private Sub tiko_NavigateTabStrip(ByVal direction As Integer)

    Dim As Integer visibleCount
    Dim As Integer targetTab = -1
    Dim As Integer rightEdge

    If tiko_TabStrip = 0 Then Return
    tiko_EnsureActiveTabVisible
    For tabIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_TabVisibleDocumentAt(tabIndex) < 0 Then Exit For
        visibleCount += 1
    Next tabIndex
    If visibleCount <= 0 Then
        tiko_TabFirstVisible = 0
        Return
    End If

    If direction < 0 Then
        targetTab = tiko_TabFirstVisible - 1
        If targetTab < 0 Then targetTab = 0
    Else
        targetTab = visibleCount - 1
        rightEdge = tiko_TabStrip->ax + tiko_TabStrip->w - 104
        For tabIndex As Integer = tiko_TabFirstVisible To visibleCount - 1
            If tiko_TabLeft(tabIndex) > rightEdge Then
                targetTab = tabIndex
                Exit For
            End If
        Next tabIndex
    End If

    Dim As Integer documentIndex = tiko_TabVisibleDocumentAt(targetTab)
    If documentIndex >= 0 Then tiko_ActivateDocument(documentIndex)

End Sub


Sub tiko_AddProjectFileTypeItems(ByVal documentIndex As Integer)

    If tiko_ProjectActive = 0 OrElse documentIndex < 0 OrElse _
       documentIndex >= tiko_DocumentCount Then Return

    For categoryIndex As Integer = 1 To tiko_ExplorerCategoryCount - 1
        Dim As String categoryId = _
            tiko_ExplorerCategories(categoryIndex).fileTypeId
        Dim As String itemText = _
            tiko_ExplorerCategories(categoryIndex).description
        If LCase(tiko_DocumentFileTypeId(documentIndex)) = _
           LCase(categoryId) Then _
            itemText &= "  (Current)"
        tiko_AddPopupItem( _
            itemText, TIKO_ACTION_PROJECT_FILETYPE_BASE + categoryIndex _
        )
    Next categoryIndex

End Sub


Private Sub tiko_ShowTabContextMenu( _
    ByVal documentIndex As Integer, ByVal mouseX As Integer, _
    ByVal mouseY As Integer _
)

    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer visibleTabCount
    Dim As Integer activeTabIndex = -1
    Dim As Integer menuX = mouseX
    Dim As Integer menuY = mouseY

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount OrElse _
       tiko_PopupMenu = 0 Then Return

    tiko_ExplorerContextDocument = -1
    tiko_BookmarkContextDocument = -1
    tiko_BookmarkContextIndex = -1
    ' The legacy tab menu selects the clicked tab before its commands run.
    tiko_ActivateDocument(documentIndex)
    menu_ClearItems(tiko_PopupMenu)
    tiko_SetPopupMenuItemHeight()
    tiko_CurrentMenuActionCount = 0

    tiko_AddPopupItem("Close File", TIKO_ACTION_CLOSE)
    tiko_AddPopupSeparator
    tiko_AddPopupItem("Save", TIKO_ACTION_SAVE)
    tiko_AddPopupItem("Save As...", TIKO_ACTION_SAVE_AS)
    tiko_AddPopupItem("Rename...", TIKO_ACTION_RENAME)

    For tabIndex As Integer = 0 To tiko_DocumentCount - 1
        Dim As Integer visibleDocument = tiko_TabVisibleDocumentAt(tabIndex)
        If visibleDocument < 0 Then Exit For
        If visibleDocument = documentIndex Then activeTabIndex = tabIndex
        visibleTabCount += 1
    Next tabIndex
    If visibleTabCount > 1 Then
        tiko_AddPopupSeparator
        tiko_AddPopupItem("Close All Files", TIKO_ACTION_CLOSE_ALL)
        tiko_AddPopupItem("Close Others", TIKO_ACTION_CLOSE_OTHERS)
        If activeTabIndex > 0 Then _
            tiko_AddPopupItem( _
                "Close Tabs on the Left", TIKO_ACTION_CLOSE_TABS_LEFT _
            )
        If activeTabIndex >= 0 AndAlso _
           activeTabIndex < visibleTabCount - 1 Then _
            tiko_AddPopupItem( _
                "Close Tabs on the Right", TIKO_ACTION_CLOSE_TABS_RIGHT _
            )
    End If
    If tiko_ProjectActive <> 0 Then
        tiko_AddPopupSeparator
        tiko_AddProjectFileTypeItems(documentIndex)
        tiko_AddPopupSeparator
        tiko_AddPopupItem( _
            "Remove from Project", TIKO_ACTION_REMOVE_PROJECT_FILE _
        )
    End If

    backend_GetSize screenWidth, screenHeight
    If menuX + tiko_PopupMenu->w > screenWidth Then _
        menuX = screenWidth - tiko_PopupMenu->w
    If menuY + tiko_PopupMenu->h > screenHeight Then _
        menuY = screenHeight - tiko_PopupMenu->h
    If menuX < 0 Then menuX = 0
    If menuY < 0 Then menuY = 0

    tiko_PopupMenu->x = menuX
    tiko_PopupMenu->y = menuY
    menu_ShowAt(tiko_PopupMenu, tiko_PopupMenu->x, tiko_PopupMenu->y)
    tiko_ActiveMenuIndex = TIKO_CONTEXT_MENU_INDEX
    gui_BringToFront(tiko_PopupMenu)

End Sub


Sub tiko_TabStripUpdate(ByVal w As Widget Ptr)

    Dim As TikoVisualData Ptr visualData = Cast(TikoVisualData Ptr, w->data)
    Dim As Integer mouseButtons = input_MouseButtons()
    Dim As Integer mouseX = input_MouseX()
    Dim As Integer mouseY = input_MouseY()

    If (mouseButtons And TIKO_MOUSE_BUTTON_RIGHT) = 0 Then
        visualData->right_pointer_down = 0
    Elseif visualData->right_pointer_down = 0 Then
        visualData->right_pointer_down = -1
        If mouseY < w->ay OrElse mouseY >= w->ay + w->h OrElse _
           tiko_ActiveDialog <> 0 OrElse gui_IsModalOpen() <> 0 Then Return

        For tabIndex As Integer = tiko_TabFirstVisible To tiko_DocumentCount - 1
            Dim As Integer documentIndex = tiko_TabVisibleDocumentAt(tabIndex)
            If documentIndex < 0 Then Exit For
            Dim As Integer tabLeft = tiko_TabLeft(tabIndex)
            Dim As Integer tabWidth = tiko_TabWidth(tabIndex)
            If tabLeft + tabWidth > w->ax + w->w - 104 Then Exit For
            If mouseX >= tabLeft AndAlso mouseX < tabLeft + tabWidth Then
                tiko_ShowTabContextMenu(documentIndex, mouseX, mouseY)
                Return
            End If
        Next tabIndex
    End If

    If mouseButtons And 1 Then
        If visualData->pointer_down = 0 Then
            visualData->pointer_down = -1
            If mouseY < w->ay OrElse mouseY >= w->ay + w->h OrElse _
               tiko_ActiveDialog <> 0 OrElse gui_IsModalOpen() <> 0 Then _
                Return

            Dim As Integer iconStart = w->ax + w->w - 100
            If mouseX >= iconStart Then
                Dim As Integer iconIndex = (mouseX - iconStart) \ 24
                If iconIndex >= 0 AndAlso iconIndex <= 3 Then
                    Select Case iconIndex
                    Case 0
                        tiko_NavigateTabStrip(-1)
                    Case 1
                        tiko_NavigateTabStrip(1)
                    Case 2
                        If input_KeyPressed(FB.SC_ALT) <> 0 Then
                            tiko_ToggleEditorSplit(TIKO_SPLIT_TOP_BOTTOM)
                        Else
                            tiko_ToggleEditorSplit(TIKO_SPLIT_LEFT_RIGHT)
                        End If
                    Case 3
                        tiko_ShowTabListMenu(iconStart + 72, w->ay + w->h)
                    End Select
                    Return
                End If
            End If

            For tabIndex As Integer = tiko_TabFirstVisible To tiko_DocumentCount - 1
                Dim As Integer documentIndex = tiko_TabVisibleDocumentAt(tabIndex)
                If documentIndex < 0 Then Exit For
                Dim As Integer tabLeft = tiko_TabLeft(tabIndex)
                Dim As Integer tabWidth = tiko_TabWidth(tabIndex)
                If tabLeft + tabWidth > w->ax + w->w - 104 Then Exit For
                If mouseX >= tabLeft AndAlso mouseX < tabLeft + tabWidth Then
                    tiko_ActivateDocument(documentIndex)
                    If mouseX >= tabLeft + tabWidth - 25 Then _
                        tiko_RequestCloseDocument
                    Return
                End If
            Next tabIndex
        End If
    Else
        visualData->pointer_down = 0
    End If

End Sub


Private Function tiko_StatusBarFieldText(ByVal fieldIndex As Integer) As String

    Dim As Integer activeProfile

    If tiko_DocumentCount <= 0 OrElse tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return ""

    If fieldIndex = 0 Then
        activeProfile = tiko_ActiveBuildProfileIndex()
        If activeProfile < 0 Then Return ""
        Return tiko_BuildProfiles(activeProfile).description
    End If
    If fieldIndex = 1 Then Return "Build..."
    If fieldIndex = 2 Then Return "Themes"
    If fieldIndex = 3 AndAlso tiko_ProjectActive <> 0 Then _
        Return tiko_ProjectFileTypeNameById( _
            tiko_DocumentFileTypeId(tiko_ActiveDocument) _
        )
    If fieldIndex = 4 Then _
        Return IIf( _
            tiko_TabIndentSpacesEnabled <> 0, "Spaces: ", "Tabs: " _
        ) & LTrim(Str(tiko_IndentWidth))
    If fieldIndex = 5 Then
        Return tiko_EncodingName( _
            tiko_Documents(tiko_ActiveDocument).file_encoding _
        )
    End If
    If fieldIndex = 6 Then
        Select Case tiko_Documents(tiko_ActiveDocument).line_ending
        Case 1: Return "CRLF"
        Case 2: Return "CR"
        End Select
        Return "LF"
    End If
    Return ""

End Function


' The status bar historically counts LF rows and byte columns. Store row
' counts only immediately after LF, where the column is one for every tab
' width. Exact prefix checks allow a nearby caret query to resume safely
' without replaying the entire document. One bounded source snapshot is reused.
Private Sub tiko_StatusBarPosition(ByRef sourceText As Const String, _
    ByVal caretPosition As Integer, ByVal tabWidth As Integer, _
    ByRef lineNumber As Integer, ByRef columnNumber As Integer)
    Static As TikoLexicalScanCache rowCache
    Static As String cachedSource
    If caretPosition < 0 Then caretPosition = 0
    If caretPosition > Len(sourceText) Then caretPosition = Len(sourceText)
    If tabWidth < 1 OrElse tabWidth > 16 Then tabWidth = 4
    Dim As Integer scanPosition, rowCount
    tiko_LexicalCacheRestore rowCache, cachedSource, sourceText, caretPosition, scanPosition, rowCount
    lineNumber = rowCount + 1
    columnNumber = 1
    For charPosition As Integer = scanPosition To caretPosition - 1
        If sourceText[charPosition] = 10 Then
            lineNumber += 1
            columnNumber = 1
            tiko_LexicalCacheStore rowCache, cachedSource, charPosition + 1, lineNumber - 1
        ElseIf sourceText[charPosition] = 9 Then
            columnNumber = ((columnNumber - 1) \ tabWidth + 1) * tabWidth + 1
        Else
            columnNumber += 1
        End If
    Next charPosition
End Sub

Sub tiko_StatusBarRender(ByVal w As Widget Ptr)

    Dim As Integer lineNumber = 1
    Dim As Integer columnNumber = 1
    Dim As Integer caretPosition
    Dim As Integer tabWidth = 4
    Dim As Integer selectionLength
    Dim As Integer rightX
    Dim As Integer rightStart
    Dim As Integer remainingWidth
    Dim As Integer statusSummaryX
    Dim As Integer statusIconCenterY
    Dim As ULong statusSummaryColor = tiko_ColorStatusText
    Dim As ULong statusIconColor
    Dim As String statusSummary = tiko_StatusText
    Dim As String positionText
    Dim As String statusFields(0 To 6)

    If tiko_StatusNotFound <> 0 Then _
        statusSummaryColor = tiko_ColorFindNotFound

    backend_Rect(w->ax, w->ay, w->w, w->h, tiko_ColorStatusBar, -1)
    backend_Line(w->ax, w->ay, w->ax + w->w - 1, w->ay, tiko_ColorLine)

    If tiko_DocumentCount > 0 AndAlso tiko_Editor <> 0 AndAlso _
       tiko_Editor->data <> 0 Then
        Dim As TextBoxData Ptr textData = Cast(TextBoxData Ptr, tiko_Editor->data)
        caretPosition = textData->cursor_pos
        If caretPosition < 0 Then caretPosition = 0
        If caretPosition > Len(textData->text) Then caretPosition = Len(textData->text)
        tabWidth = textData->indent_width
        If tabWidth < 1 OrElse tabWidth > 16 Then tabWidth = 4

        tiko_StatusBarPosition textData->text, caretPosition, tabWidth, lineNumber, columnNumber
        positionText = "Ln " & Str(lineNumber) & ", Col " & Str(columnNumber)
        selectionLength = Abs(textData->sel_end - textData->sel_start)
        If selectionLength > 0 Then _
            positionText &= " (" & Str(selectionLength) & " selected)"
        backend_Print(w->ax + 11, w->ay + 7, tiko_ColorStatusText, positionText)
    End If

    backend_Line(w->ax + 146, w->ay + 4, w->ax + 146, w->ay + w->h - 4, tiko_ColorLine)

    For fieldIndex As Integer = LBound(statusFields) To UBound(statusFields)
        statusFields(fieldIndex) = tiko_StatusBarFieldText(fieldIndex)
    Next fieldIndex

    rightX = w->ax + w->w - 8
    For fieldIndex As Integer = UBound(statusFields) To LBound(statusFields) Step -1
        If statusFields(fieldIndex) = "" Then Continue For
        Dim As Integer fieldWidth = backend_GetTextWidth(statusFields(fieldIndex)) + 20
        rightX -= fieldWidth
        backend_Line(rightX - 7, w->ay + 4, rightX - 7, w->ay + w->h - 4, tiko_ColorLine)
        backend_Print(rightX, w->ay + 7, tiko_ColorStatusText, statusFields(fieldIndex))
    Next fieldIndex

    rightStart = rightX - 12
    statusSummaryX = w->ax + 164
    statusIconCenterY = w->ay + w->h \ 2

    Select Case tiko_BuildResultState
    Case TIKO_BUILD_RESULT_SUCCESS
        statusIconColor = tiko_ColorCompileSuccess
        backend_Line( _
            statusSummaryX, statusIconCenterY, _
            statusSummaryX + 3, statusIconCenterY + 3, statusIconColor _
        )
        backend_Line( _
            statusSummaryX + 3, statusIconCenterY + 3, _
            statusSummaryX + 10, statusIconCenterY - 4, statusIconColor _
        )
        statusSummaryX += 17
    Case TIKO_BUILD_RESULT_FAILURE
        statusIconColor = tiko_ColorCompileFailure
        backend_Line( _
            statusSummaryX, statusIconCenterY - 4, _
            statusSummaryX + 8, statusIconCenterY + 4, statusIconColor _
        )
        backend_Line( _
            statusSummaryX + 8, statusIconCenterY - 4, _
            statusSummaryX, statusIconCenterY + 4, statusIconColor _
        )
        statusSummaryX += 17
    End Select

    remainingWidth = rightStart - statusSummaryX
    If remainingWidth < 0 Then remainingWidth = 0
    If backend_GetTextWidth(statusSummary) > remainingWidth Then
        Dim As Integer allowedCharacters = remainingWidth \ 8
        If allowedCharacters < 4 Then
            statusSummary = ""
        Else
            statusSummary = Left(statusSummary, allowedCharacters - 3) & "..."
        End If
    End If
    backend_Print(statusSummaryX, w->ay + 7, statusSummaryColor, statusSummary)

End Sub


Private Sub tiko_ShowStatusBarMenu( _
    ByVal fieldIndex As Integer, ByVal mouseX As Integer, _
    ByVal mouseY As Integer _
)

    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer selectedWidth
    Dim As Integer activeProfile
    Dim As String menuLabel

    If tiko_PopupMenu = 0 Then Exit Sub
    menu_ClearItems(tiko_PopupMenu)
    tiko_SetPopupMenuItemHeight()
    tiko_CurrentMenuActionCount = 0

    If fieldIndex = 0 Then
        activeProfile = tiko_ActiveBuildProfileIndex()
        For profileIndex As Integer = 0 To tiko_BuildProfileCount - 1
            If tiko_BuildProfiles(profileIndex).exclude_from_statusbar <> 0 Then _
                Continue For
            menuLabel = tiko_BuildProfiles(profileIndex).description
            If profileIndex = activeProfile Then menuLabel &= "  (Active)"
            tiko_AddPopupItem( _
                menuLabel, TIKO_ACTION_BUILD_PROFILE_BASE + profileIndex _
            )
        Next profileIndex
    Elseif fieldIndex = 4 Then
        For selectedWidth = 0 To 8
            menuLabel = LTrim(Str(selectedWidth))
            If selectedWidth = tiko_IndentWidth Then _
                menuLabel &= "  (Current Tab Size)"
            tiko_AddPopupItem( _
                menuLabel, TIKO_ACTION_INDENT_WIDTH_BASE + selectedWidth _
            )
        Next selectedWidth
        tiko_AddPopupSeparator
        If tiko_IndentWidth > 0 Then
            tiko_AddPopupItem( _
                IIf( _
                    tiko_TabIndentSpacesEnabled <> 0, _
                    "Insert Tab Characters", "Treat Tab as spaces" _
                ), _
                TIKO_ACTION_TOGGLE_TAB_INDENT _
            )
            tiko_AddPopupSeparator
        End If
        tiko_AddPopupItem( _
            "Convert Tabs to Spaces", TIKO_ACTION_TABS_TO_SPACES _
        )
    Elseif fieldIndex = 6 Then
        tiko_AddPopupItem("Convert to CRLF", TIKO_ACTION_EOL_CRLF)
        tiko_AddPopupItem("Convert to LF", TIKO_ACTION_EOL_LF)
    Elseif fieldIndex = 5 AndAlso tiko_ActiveDocument >= 0 AndAlso _
           tiko_ActiveDocument < tiko_DocumentCount Then
        For fileEncoding As Integer = _
            TIKO_FILE_ENCODING_ANSI To TIKO_FILE_ENCODING_UTF16_BOM
            menuLabel = tiko_EncodingName(fileEncoding)
            If tiko_Documents(tiko_ActiveDocument).file_encoding = _
               fileEncoding Then menuLabel &= "  (Current)"
            tiko_AddPopupItem( _
                menuLabel, TIKO_ACTION_FILE_ENCODING_BASE + fileEncoding _
            )
        Next fileEncoding
    Elseif fieldIndex = 3 AndAlso tiko_ProjectActive <> 0 Then
        tiko_AddProjectFileTypeItems(tiko_ActiveDocument)
    Else
        Return
    End If

    backend_GetSize screenWidth, screenHeight
    If mouseX + tiko_PopupMenu->w > screenWidth Then _
        mouseX = screenWidth - tiko_PopupMenu->w
    If mouseY + tiko_PopupMenu->h > screenHeight Then _
        mouseY = screenHeight - tiko_PopupMenu->h
    If mouseX < 0 Then mouseX = 0
    If mouseY < 0 Then mouseY = 0
    tiko_PopupMenu->x = mouseX
    tiko_PopupMenu->y = mouseY
    menu_ShowAt(tiko_PopupMenu, tiko_PopupMenu->x, tiko_PopupMenu->y)
    tiko_ActiveMenuIndex = TIKO_CONTEXT_MENU_INDEX
    gui_BringToFront(tiko_PopupMenu)

End Sub


Sub tiko_StatusBarUpdate(ByVal w As Widget Ptr)

    Dim As Integer fieldLeft
    Dim As Integer fieldWidth
    Dim As Integer mouseButtons
    Dim As Integer mouseX
    Dim As Integer mouseY
    Dim As Integer rightX
    Dim As Integer rightStart
    Dim As String fieldText
    Dim As TikoVisualData Ptr visualData

    If w = 0 OrElse w->data = 0 Then Exit Sub
    visualData = Cast(TikoVisualData Ptr, w->data)
    mouseButtons = input_MouseButtons()
    If (mouseButtons And 1) = 0 Then
        visualData->pointer_down = 0
        Return
    End If
    If visualData->pointer_down <> 0 Then Return
    visualData->pointer_down = -1
    If tiko_ActiveDialog <> 0 OrElse gui_IsModalOpen() <> 0 Then Return

    mouseX = input_MouseX()
    mouseY = input_MouseY()
    If mouseY < w->ay OrElse mouseY >= w->ay + w->h Then Return
    If tiko_DocumentCount <= 0 Then Return

    If mouseX >= w->ax AndAlso mouseX < w->ax + 146 Then
        tiko_ShowGotoLine
        Return
    End If

    rightX = w->ax + w->w - 8
    For fieldIndex As Integer = 6 To 0 Step -1
        fieldText = tiko_StatusBarFieldText(fieldIndex)
        If fieldText = "" Then Continue For
        fieldWidth = backend_GetTextWidth(fieldText) + 20
        rightX -= fieldWidth
        fieldLeft = rightX
        If mouseX >= fieldLeft AndAlso _
           mouseX < fieldLeft + fieldWidth Then
            Select Case fieldIndex
            Case 0, 3, 4, 5, 6
                tiko_ShowStatusBarMenu(fieldIndex, mouseX, mouseY)
            Case 1
                tiko_OpenBuildProfilesDialog
            Case 2
                tiko_OpenEnvironmentOptionsPage( _
                    TIKO_ENVIRONMENT_PAGE_THEMES _
                )
            End Select
            Return
        End If
    Next fieldIndex

    rightStart = rightX - 12
    If mouseX >= w->ax + 164 AndAlso mouseX < rightStart Then
        tiko_ShowOutput = IIf(tiko_ShowOutput <> 0, 0, -1)
        tiko_ResizeWidgets
    End If

End Sub


Function tiko_OutputTabLeft(ByVal tabIndex As Integer) As Integer

    Dim As Integer leftPosition

    If tiko_OutputHeading = 0 Then Return 0
    leftPosition = tiko_OutputHeading->ax + 10
    For itemIndex As Integer = 0 To tabIndex - 1
        If itemIndex >= 0 AndAlso itemIndex < TIKO_OUTPUT_TAB_COUNT Then _
            leftPosition += backend_GetTextWidth( _
                tiko_OutputTabCaption(itemIndex) _
            ) + 24
    Next itemIndex
    Return leftPosition

End Function


Function tiko_OutputTabWidth(ByVal tabIndex As Integer) As Integer

    If tabIndex < 0 OrElse tabIndex >= TIKO_OUTPUT_TAB_COUNT Then Return 0
    Return backend_GetTextWidth(tiko_OutputTabCaption(tabIndex)) + 24

End Function


Sub tiko_OutputTabsRender(ByVal w As Widget Ptr)

    Dim As Integer mouseX = input_MouseX()
    Dim As Integer mouseY = input_MouseY()
    Dim As Integer closeLeft = w->ax + w->w - 32
    Dim As ULong tabTextColor

    backend_Rect( _
        w->ax, w->ay, w->w, w->h, tiko_ColorOutputTextBackground, -1 _
    )
    For tabIndex As Integer = 0 To TIKO_OUTPUT_TAB_COUNT - 1
        Dim As Integer tabLeft = tiko_OutputTabLeft(tabIndex)
        Dim As Integer tabWidth = tiko_OutputTabWidth(tabIndex)
        Dim As Integer tabRight = tabLeft + tabWidth
        If tabRight > closeLeft - 4 Then Exit For

        If tabIndex = tiko_OutputPage Then
            backend_Rect( _
                tabLeft, w->ay + 1, tabWidth, w->h - 1, _
                tiko_ColorOutputTextBackground, -1 _
            )
            backend_Line(tabLeft + 3, w->ay + w->h - 2, _
                tabRight - 4, w->ay + w->h - 2, tiko_ColorAccent)
        Elseif mouseY >= w->ay AndAlso mouseY < w->ay + w->h AndAlso _
               mouseX >= tabLeft AndAlso mouseX < tabRight Then
            backend_Rect( _
                tabLeft, w->ay + 1, tabWidth, w->h - 1, _
                tiko_ColorOutputHotBackground, -1 _
            )
        End If

        tabTextColor = tiko_ColorOutputText
        If tabIndex = tiko_OutputPage OrElse _
           (mouseY >= w->ay AndAlso mouseY < w->ay + w->h AndAlso _
            mouseX >= tabLeft AndAlso mouseX < tabRight) Then _
            tabTextColor = tiko_ColorOutputHotText
        backend_Print(tabLeft + 12, w->ay + 13, _
            tabTextColor, tiko_OutputTabCaption(tabIndex))
        backend_Line(tabRight - 1, w->ay + 7, tabRight - 1, _
            w->ay + w->h - 7, tiko_ColorOutputDivider)
    Next tabIndex

    If mouseX >= closeLeft AndAlso mouseX < closeLeft + 22 AndAlso _
       mouseY >= w->ay + 6 AndAlso mouseY < w->ay + w->h - 6 Then
        backend_Rect( _
            closeLeft - 2, w->ay + 5, 22, w->h - 10, _
            tiko_ColorOutputCloseHot, -1 _
        )
        backend_Print(closeLeft + 5, w->ay + 13, tiko_ColorOutputHotText, "x")
    Else
        backend_Print(closeLeft + 5, w->ay + 13, tiko_ColorOutputText, "x")
    End If

    backend_Line(w->ax, w->ay + w->h - 1, w->ax + w->w - 1, _
        w->ay + w->h - 1, tiko_ColorOutputDivider)

End Sub


Sub tiko_OutputTabsUpdate(ByVal w As Widget Ptr)

    Dim As TikoVisualData Ptr visualData = Cast(TikoVisualData Ptr, w->data)
    Dim As Integer mouseButtons = input_MouseButtons()

    If (mouseButtons And 1) = 0 Then
        visualData->pointer_down = 0
        Exit Sub
    End If
    If visualData->pointer_down <> 0 Then Exit Sub
    visualData->pointer_down = -1

    Dim As Integer mouseX = input_MouseX()
    Dim As Integer mouseY = input_MouseY()
    If mouseY < w->ay OrElse mouseY >= w->ay + w->h Then Exit Sub

    Dim As Integer closeLeft = w->ax + w->w - 32
    If mouseX >= closeLeft AndAlso mouseX < closeLeft + 22 Then
        tiko_ShowOutput = 0
        tiko_ResizeWidgets
        gui_SetFocus(tiko_Editor)
        Return
    End If

    For tabIndex As Integer = 0 To TIKO_OUTPUT_TAB_COUNT - 1
        Dim As Integer tabLeft = tiko_OutputTabLeft(tabIndex)
        Dim As Integer tabRight = tabLeft + tiko_OutputTabWidth(tabIndex)
        If tabRight > closeLeft - 4 Then Exit For
        If mouseX >= tabLeft AndAlso mouseX < tabRight Then
            tiko_ShowOutput = -1
            tiko_ShowOutputPage(tabIndex)
            tiko_ResizeWidgets
            If tabIndex = 4 Then
                gui_SetFocus(tiko_Output)
            Else
                gui_SetFocus(tiko_Editor)
            End If
            Return
        End If
    Next tabIndex

End Sub

' end of tiko_native_ui.bi
