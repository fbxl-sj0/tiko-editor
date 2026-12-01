/'
    Project: Tiko Editor Native About Dialog
    ---------------------------------------

    File: tiko_native_about.bi

    Purpose:
        Present Tiko's logo, version, copyright, and original credits.

    Responsibilities:
        - reproduce the compact About layout
        - retain one reusable dialog and its decoded logo
        - return focus when the dialog closes

    This file intentionally does NOT contain:
        - help topic navigation or document rendering
        - image decoding or platform-specific window code
'/

#pragma once

' The GUI registry owns the dialog and logo for the application lifetime.
Dim Shared As Widget Ptr tiko_AboutRoot

Private Sub tiko_AboutClose(ByVal w As Widget Ptr)
    If tiko_AboutRoot = 0 Then Exit Sub
    tiko_AboutRoot->visible = 0
    gui_ClearModalRoot(tiko_AboutRoot)
    If tiko_Editor <> 0 Then gui_SetFocus(tiko_Editor)
End Sub

Private Sub tiko_AboutDestroy(ByVal w As Widget Ptr)
    If tiko_AboutRoot = w Then tiko_AboutRoot = 0
End Sub

Private Sub tiko_ShowAbout()

    Dim As Integer screenWidth, screenHeight
    Dim As Integer dialogWidth = 580, dialogHeight = 306
    Dim As Widget Ptr root, windowWidget, logoWidget
    Dim As String captions(0 To 4) = { _
        "Tiko Editor", "Version " & TIKO_NATIVE_VERSION & IIf(SizeOf(Any Ptr) = 8, " (64-bit)", " (32-bit)"), _
        "Paul Squires, PlanetSquires Software, Copyright (C) 2016-2026", _
        "Special thanks to: José Roca (AfxNova Framework)", _
        "Paul Doe and ImortisInglorian for ideas and testing" _
    }
    Dim As Integer labelPositions(0 To 4) = {74, 98, 142, 174, 192}
    backend_GetSize screenWidth, screenHeight
    If tiko_AboutRoot <> 0 Then
        tiko_AboutRoot->visible = -1
        subwindow_Reopen(gui_FindWidget("tiko_about_window"))
        gui_SetModalRoot(tiko_AboutRoot)
        gui_BringToFront(tiko_AboutRoot)
        Return
    End If

    root = New Widget
    If root = 0 Then Exit Sub
    root->name = "tiko_about_root"
    root->x = (screenWidth - dialogWidth) \ 2
    root->y = (screenHeight - dialogHeight) \ 2
    root->w = dialogWidth
    root->h = dialogHeight
    root->visible = -1
    root->enabled = -1
    root->destroy = @tiko_AboutDestroy
    tiko_AboutRoot = root
    gui_AddWidget(root)

    windowWidget = tiko_CreateDialogWindow( _
        "tiko_about_window", tiko_TranslateUI("About"), 0, 0, dialogWidth, dialogHeight)
    If windowWidget = 0 Then Goto create_failed
    windowWidget->render = @subwindow_Render
    subwindow_SetCloseHandler(windowWidget, @tiko_AboutClose)
    ' About has a close box rather than a footer button. Give Escape the same
    ' action explicitly, so keyboard dismissal also releases the modal root.
    windowWidget->activate = @tiko_AboutClose
    gui_SetCancelAction(windowWidget, -1)
    gui_AddGeneratedWidget(windowWidget)
    gui_SetParent(windowWidget, root)

    For labelIndex As Integer = 0 To UBound(captions)
        Dim As Widget Ptr textLabel = label_Create("tiko_about_label_" & LTrim(Str(labelIndex)), _
            captions(labelIndex), 200, labelPositions(labelIndex), RGB(0, 0, 0))
        If textLabel = 0 Then Goto create_failed
        If labelIndex = 0 Then
            label_SetFont(textLabel, BACKEND_FONT_ARIAL_12_BOLD)
            label_SetFontScalePercent(textLabel, 100)
        End If
        gui_AddGeneratedWidget(textLabel)
        gui_SetParent(textLabel, windowWidget)
    Next labelIndex

    logoWidget = tiko_CreateLogoWidget("tiko_about_logo", 60, 76, 96)
    If logoWidget <> 0 Then
        gui_AddGeneratedWidget(logoWidget)
        gui_SetParent(logoWidget, windowWidget)
    End If
    gui_SetModalRoot(root)
    gui_BringToFront(root)
    Return

create_failed:
    gui_RemoveWidget(root->name)
    tiko_SetStatus("Could not open About")

End Sub

' end of tiko_native_about.bi
