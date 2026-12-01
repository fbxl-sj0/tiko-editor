/'
    Project: Tiko Editor Native Theme Editor
    ----------------------------------------

    File: tiko_native_theme_editor.bi

    Purpose:

        Edit a selected Tiko .theme file with native omaGUI controls.

    Responsibilities:

        - load a bounded theme source file into an editor dialog
        - validate RGB values and macros before replacing the saved file
        - publish the edited palette after a successful save

    This file intentionally does NOT contain:

        - theme parsing or application color mapping
        - project document or tab management
        - system font enumeration
'/ 

#pragma once

Type TikoThemeEditorData
    As Widget Ptr windowWidget
    As Widget Ptr sourceEditor
    As String filename
    As Integer result
End Type


Private Function tiko_ThemeEditorRoot(ByVal w As Widget Ptr) As Widget Ptr

    Dim As Widget Ptr current = w
    While current <> 0
        If current->parent = 0 Then Return current
        current = current->parent
    Wend
    Return 0

End Function


Private Sub tiko_ThemeEditorDestroy(ByVal w As Widget Ptr)

    If w <> 0 AndAlso w->data <> 0 Then _
        Delete Cast(TikoThemeEditorData Ptr, w->data)

End Sub


Private Sub tiko_ThemeEditorCancel(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_ThemeEditorRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoThemeEditorData Ptr, root->data)->result = -1

End Sub


Private Sub tiko_ThemeEditorAccept(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_ThemeEditorRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoThemeEditorData Ptr, root->data)->result = 1

End Sub


Private Function tiko_ThemeEditorCreate() As Widget Ptr

    Dim As Integer dialogHeight = 620
    Dim As Integer dialogWidth = 820
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Widget Ptr childWidget
    Dim As String errorText
    Dim As String sourceText
    Dim As Widget Ptr root = New Widget
    Dim As TikoThemeEditorData Ptr dialogData = New TikoThemeEditorData

    If root = 0 OrElse dialogData = 0 Then
        If root <> 0 Then Delete root
        If dialogData <> 0 Then Delete dialogData
        Return 0
    End If

    dialogData->filename = tiko_ThemeFilename
    If tiko_ThemeReadSource( _
        dialogData->filename, sourceText, errorText _
    ) = 0 Then
        tiko_SetStatus(errorText)
        Delete dialogData
        Delete root
        Return 0
    End If

    backend_GetSize screenWidth, screenHeight
    If dialogWidth > screenWidth - 16 Then dialogWidth = screenWidth - 16
    If dialogHeight > screenHeight - 16 Then dialogHeight = screenHeight - 16
    If dialogWidth < 360 Then dialogWidth = 360
    If dialogHeight < 300 Then dialogHeight = 300

    root->name = "tiko_theme_editor_root"
    root->x = (screenWidth - dialogWidth) \ 2
    root->y = (screenHeight - dialogHeight) \ 2
    root->w = dialogWidth
    root->h = dialogHeight
    root->visible = -1
    root->enabled = -1
    root->data = dialogData
    root->destroy = @tiko_ThemeEditorDestroy
    root->render = 0
    root->update = 0
    dialogData->result = 0

    gui_AddWidget(root)
    dialogData->windowWidget = tiko_CreateDialogWindow( _
        "tiko_theme_editor_window", _
        tiko_TranslateUI("Edit Theme File") & " - " & _
            dialogData->filename, _
        0, 0, dialogWidth, dialogHeight _
    )
    If dialogData->windowWidget = 0 Then Goto create_failed
    subwindow_SetCloseHandler( _
        dialogData->windowWidget, @tiko_ThemeEditorCancel _
    )
    gui_AddGeneratedWidget(dialogData->windowWidget)
    gui_SetParent(dialogData->windowWidget, root)

    childWidget = label_Create( _
        "tiko_theme_editor_description", _
        tiko_TranslateUI( _
            "Edit theme values. Supported native styles apply after saving." _
        ), _
        16, 32, RGB(0, 0, 0) _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    dialogData->sourceEditor = textbox_Create( _
        "tiko_theme_editor_source", sourceText, _
        16, 58, dialogWidth - 32, dialogHeight - 116, _
        -1, -1, TEXTBOX_SCROLLBAR_AUTO _
    )
    If dialogData->sourceEditor = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->sourceEditor, TIKO_MAX_THEME_FILE_BYTES _
    )
    gui_AddGeneratedWidget(dialogData->sourceEditor)
    gui_SetParent(dialogData->sourceEditor, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_theme_editor_save", tiko_TranslateUI("Save"), _
        dialogWidth - 190, dialogHeight - 48, 78, 28, _
        @tiko_ThemeEditorAccept _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_theme_editor_cancel", tiko_TranslateUI("Cancel"), _
        dialogWidth - 100, dialogHeight - 48, 78, 28, _
        @tiko_ThemeEditorCancel _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    gui_SetCancelAction(gui_FindWidget("tiko_theme_editor_cancel"), -1)
    gui_SetModalRoot(root)
    gui_BringToFront(root)
    Return root

create_failed:
    gui_RemoveWidget(root->name)
    tiko_SetStatus("Could not create the theme editor")
    Return 0

End Function


Sub tiko_OpenThemeEditor()

    If tiko_ActiveDialog <> 0 Then Return
    tiko_ActiveDialog = tiko_ThemeEditorCreate()
    If tiko_ActiveDialog = 0 Then Return
    tiko_ActiveDialogKind = TIKO_DIALOG_THEME_EDITOR

End Sub


Function tiko_ThemeEditorGetResult( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return -1
    Return Cast(TikoThemeEditorData Ptr, dialogRoot->data)->result

End Function


Function tiko_ThemeEditorCommit( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    Dim As TikoThemeEditorData Ptr dialogData
    Dim As TextBoxData Ptr editorData
    Dim As TikoThemePalette themeColors
    Dim As String errorText
    Dim As String sourceText
    Dim As String themePath

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return 0
    dialogData = Cast(TikoThemeEditorData Ptr, dialogRoot->data)
    If dialogData->sourceEditor = 0 OrElse _
       dialogData->sourceEditor->data = 0 Then Return 0
    editorData = Cast(TextBoxData Ptr, dialogData->sourceEditor->data)
    sourceText = editorData->text

    If Len(sourceText) > TIKO_MAX_THEME_FILE_BYTES Then
        tiko_SetStatus("Theme source exceeds the 256 KiB limit")
        Return 0
    End If
    If tiko_ThemeParseSource(sourceText, themeColors) = 0 Then
        tiko_SetStatus( _
            "Theme source is invalid; check RGB values, macros, and line lengths" _
        )
        Return 0
    End If

    themePath = tiko_ThemePath(dialogData->filename)
    If themePath = "" Then
        tiko_SetStatus("The selected theme path is invalid")
        Return 0
    End If
    If tiko_SaveFile(themePath, sourceText, errorText) = 0 Then
        tiko_SetStatus(errorText)
        Return 0
    End If

    tiko_ThemePublishEditedPalette(themeColors)
    tiko_ThemeCatalogRefresh
    tiko_SetStatus("Saved and applied " & dialogData->filename)
    Return -1

End Function

' end of tiko_native_theme_editor.bi
