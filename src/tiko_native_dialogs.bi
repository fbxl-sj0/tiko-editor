/'
    Project: Tiko Editor Native Dialogs
    -----------------------------------

    File: tiko_native_dialogs.bi

    Purpose:
        Keep the native settings windows consistent with Tiko's dialogs.

    Responsibilities:
        - apply the portable light dialog palette
        - draw the common footer separator
        - retain application layout policy outside omaGUI

    This file intentionally does NOT contain:
        - widget input or platform window handling
        - preference storage or individual dialog content
'/

#pragma once

Type TikoDialogGroupData
    As String caption
    As ULong captionColor
End Type

Private Sub tiko_DialogGroupRender(ByVal w As Widget Ptr)
    Dim As TikoDialogGroupData Ptr d = w->data
    If w->w < 2 OrElse w->h < 12 Then Exit Sub
    ' A group frame leaves a break under its caption, matching the original
    ' settings pages without assigning any input behavior to the border.
    backend_Rect(w->ax, w->ay + 8, w->w, w->h - 8, RGB(216, 216, 216), 0)
    Dim As Integer captionWidth = backend_GetTextWidth(d->caption) + 8
    If captionWidth > w->w - 16 Then captionWidth = w->w - 16
    If captionWidth > 0 Then
        backend_Rect(w->ax + 7, w->ay, captionWidth, backend_GetTextHeight(), current_theme.bg_face, 1)
        backend_SetClip(w->ax + 8, w->ay, w->w - 16, backend_GetTextHeight())
        backend_Print(w->ax + 11, w->ay, d->captionColor, d->caption)
        backend_ResetClip
    End If
End Sub

Private Sub tiko_DialogGroupDestroy(ByVal w As Widget Ptr)
    If w->data <> 0 Then Delete Cast(TikoDialogGroupData Ptr, w->data)
End Sub

Private Function tiko_CreateDialogGroup( _
    ByVal parent As Widget Ptr, ByVal widgetName As String, ByVal caption As String, _
    ByVal x As Integer, ByVal y As Integer, ByVal dialogWidth As Integer, ByVal height As Integer, _
    ByVal captionColor As ULong = RGB(0, 0, 0) _
) As Widget Ptr
    Dim As Widget Ptr groupWidget = New Widget
    Dim As TikoDialogGroupData Ptr d = New TikoDialogGroupData
    If groupWidget = 0 OrElse d = 0 Then
        If groupWidget <> 0 Then Delete groupWidget
        If d <> 0 Then Delete d
        Return 0
    End If
    groupWidget->name = widgetName
    groupWidget->x = x : groupWidget->y = y
    groupWidget->w = dialogWidth : groupWidget->h = height
    groupWidget->visible = -1 : groupWidget->enabled = -1
    groupWidget->data = d
    groupWidget->render = @tiko_DialogGroupRender
    groupWidget->destroy = @tiko_DialogGroupDestroy
    d->caption = caption
    d->captionColor = captionColor
    gui_AddGeneratedWidget(groupWidget)
    gui_SetParent(groupWidget, parent)
    Return groupWidget
End Function

Private Sub tiko_DialogWindowRender(ByVal w As Widget Ptr)

    subwindow_Render(w)
    If w->h > 160 Then
        backend_Line(w->ax + 12, w->ay + w->h - 56, _
            w->ax + w->w - 13, w->ay + w->h - 56, RGB(160, 160, 160))
        backend_Line(w->ax + 12, w->ay + w->h - 55, _
            w->ax + w->w - 13, w->ay + w->h - 55, RGB(255, 255, 255))
    End If

End Sub


Private Function tiko_CreateDialogWindow( _
    ByVal widgetName As String, ByVal title As String, _
    ByVal x As Integer, ByVal y As Integer, _
    ByVal dialogWidth As Integer, ByVal dialogHeight As Integer _
) As Widget Ptr

    Dim As Widget Ptr windowWidget = subwindow_Create( _
        widgetName, title, x, y, dialogWidth, dialogHeight _
    )
    If windowWidget = 0 Then Return 0
    subwindow_SetDialogStyle(windowWidget)
    subwindow_SetMoveParent(windowWidget, -1)
    windowWidget->render = @tiko_DialogWindowRender
    Return windowWidget

End Function

Private Function tiko_DialogBrowseFile( _
    ByVal owner As Widget Ptr, ByVal initialPath As String, _
    ByVal initialFilename As String = "", ByVal saveMode As Integer = 0, _
    ByVal directoryMode As Integer = 0 _
) As Widget Ptr

    If owner = 0 Then Return 0
    Dim As Widget Ptr fileDialog
    If directoryMode <> 0 Then
        fileDialog = filedialog_CreateFolderAtPath("tiko_dialog_browse", 0, 0, initialPath)
    ElseIf saveMode <> 0 Then
        fileDialog = filedialog_CreateSaveAtPath("tiko_dialog_browse", 0, 0, initialPath, initialFilename)
    Else
        fileDialog = filedialog_CreateAtPath("tiko_dialog_browse", 0, 0, initialPath)
    End If
    If fileDialog = 0 Then Return 0
    filedialog_SetDialogStyle(fileDialog)
    Dim As Integer screenWidth, screenHeight
    backend_GetSize screenWidth, screenHeight
    ' The browser root owns its window but has no drawable dimensions itself.
    Dim As Widget Ptr browserWindow = filedialog_GetWindow(fileDialog)
    If browserWindow = 0 Then
        gui_RemoveWidget(fileDialog->name)
        Return 0
    End If
    fileDialog->x = (screenWidth - browserWindow->w) \ 2 - owner->ax
    fileDialog->y = (screenHeight - browserWindow->h) \ 2 - owner->ay
    gui_AddWidget(fileDialog)
    gui_SetParent(fileDialog, owner)
    gui_BringToFront(fileDialog)
    Return fileDialog

End Function

Private Function tiko_DialogFinishBrowse( _
    ByVal owner As Widget Ptr, ByRef fileDialog As Widget Ptr, _
    ByVal targetText As Widget Ptr _
) As Integer

    If fileDialog = 0 Then Return -1
    Dim As Integer dialogResult = filedialog_GetResultState(fileDialog)
    If dialogResult = 0 Then Return 0
    If dialogResult > 0 Then textbox_SetText(targetText, filedialog_GetSelectedFile(fileDialog), -1)
    Dim As String dialogName = fileDialog->name
    fileDialog = 0
    gui_RemoveWidget(dialogName)
    gui_SetModalRoot(owner)
    gui_BringToFront(owner)
    gui_SetFocus(targetText)
    Return -1

End Function

' end of tiko_native_dialogs.bi
