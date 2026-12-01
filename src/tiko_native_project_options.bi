/'
    Project: Tiko Editor Native Build Options
    -----------------------------------------

    File: tiko_native_project_options.bi

    Purpose:

        Edit compiler options and run arguments through native omaGUI dialogs.

    Responsibilities:

        - reproduce the project options and command-line dialogs from Tiko
        - validate settings before writing project files or launching programs
        - keep dialog state separate until Save is accepted

    This file intentionally does NOT contain:

        - generic omaGUI widget or platform window behavior
        - build profile management or compiler invocation
        - project template file copying or project-file parsing
'/ 

#pragma once

Type TikoProjectOptionsData
    As Widget Ptr windowWidget
    As Widget Ptr projectPathBox
    As Widget Ptr options32Box
    As Widget Ptr options64Box
    As Widget Ptr pathBrowseDialog
    As Widget Ptr createResourceCheck
    As Integer new_project
    As Integer result
End Type


' -------------------------------------------------------------------------
' Project Options dialog
' -------------------------------------------------------------------------


Private Function tiko_ProjectOptionsRoot(ByVal w As Widget Ptr) As Widget Ptr

    Dim As Widget Ptr current = w

    While current <> 0
        If current->parent = 0 Then Return current
        current = current->parent
    Wend

    Return 0

End Function


Private Sub tiko_ProjectOptionsDestroy(ByVal w As Widget Ptr)

    If w <> 0 AndAlso w->data <> 0 Then _
        Delete Cast(TikoProjectOptionsData Ptr, w->data)

End Sub


Private Sub tiko_ProjectOptionsCancel(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_ProjectOptionsRoot(w)

    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoProjectOptionsData Ptr, root->data)->result = -1

End Sub


Private Sub tiko_ProjectOptionsAccept(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_ProjectOptionsRoot(w)

    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoProjectOptionsData Ptr, root->data)->result = 1

End Sub


Private Sub tiko_ProjectOptionsBrowsePath(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_ProjectOptionsRoot(w)
    If root = 0 OrElse root->data = 0 Then Exit Sub
    Dim As TikoProjectOptionsData Ptr dialogData = root->data
    If dialogData->pathBrowseDialog <> 0 Then Exit Sub
    dialogData->pathBrowseDialog = tiko_DialogBrowseFile(root, CurDir, tiko_ProjectName & ".tiko", -1)

End Sub


Private Function tiko_ProjectOptionsCreate(ByVal isNewProject As Integer = 0) As Widget Ptr

    Dim As Integer dialogHeight = 368
    Dim As Integer dialogWidth = 600
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Widget Ptr childWidget
    Dim As Integer resourceChecked = tiko_ProjectManifestEnabled
    Dim As String projectTitle = tiko_ProjectName
    Dim As String initialPath = tiko_ProjectPath
    Dim As String initialOptions32 = tiko_ProjectOther32
    Dim As String initialOptions64 = tiko_ProjectOther64
    Dim As Widget Ptr root = New Widget
    Dim As TikoProjectOptionsData Ptr dialogData = _
        New TikoProjectOptionsData

    If root = 0 OrElse dialogData = 0 Then
        If root <> 0 Then Delete root
        If dialogData <> 0 Then Delete dialogData
        Return 0
    End If

    backend_GetSize screenWidth, screenHeight
    If isNewProject <> 0 Then
        projectTitle = "New Project"
        initialPath = ""
        initialOptions32 = ""
        initialOptions64 = ""
        resourceChecked = 0
#If Defined(__FB_WIN32__)
        resourceChecked = -1
#EndIf
    End If
    If dialogWidth > screenWidth - 16 Then dialogWidth = screenWidth - 16
    If dialogHeight > screenHeight - 16 Then dialogHeight = screenHeight - 16
    If dialogWidth < 360 Then dialogWidth = 360
    If dialogHeight < 300 Then dialogHeight = 300

    root->name = "tiko_project_options_root"
    root->x = (screenWidth - dialogWidth) \ 2
    root->y = (screenHeight - dialogHeight) \ 2
    root->w = dialogWidth
    root->h = dialogHeight
    root->visible = -1
    root->enabled = -1
    root->data = dialogData
    root->destroy = @tiko_ProjectOptionsDestroy
    root->render = 0
    root->update = 0
    dialogData->result = 0
    dialogData->new_project = IIf(isNewProject <> 0, -1, 0)

    gui_AddWidget(root)

    dialogData->windowWidget = tiko_CreateDialogWindow( _
        "tiko_project_options_window", _
        tiko_TranslateUI("Project Options") & " - " & projectTitle, _
        0, 0, dialogWidth, dialogHeight _
    )
    If dialogData->windowWidget = 0 Then Goto create_failed
    subwindow_SetCloseHandler( _
        dialogData->windowWidget, @tiko_ProjectOptionsCancel _
    )
    gui_AddGeneratedWidget(dialogData->windowWidget)
    gui_SetParent(dialogData->windowWidget, root)

    childWidget = label_Create( _
        "tiko_project_options_path_label", tiko_TranslateUI("Project Path"), _
        26, 38, RGB(0, 0, 0) _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    dialogData->projectPathBox = textbox_Create( _
        "tiko_project_options_path", initialPath, _
        26, 59, dialogWidth - 94, 24, 0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    If dialogData->projectPathBox = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->projectPathBox, TIKO_MAX_PROJECT_OPTION_BYTES _
    )
    gui_AddGeneratedWidget(dialogData->projectPathBox)
    gui_SetParent(dialogData->projectPathBox, dialogData->windowWidget)
    childWidget = button_Create("tiko_project_options_browse", "...", _
        dialogWidth - 56, 59, 32, 24, @tiko_ProjectOptionsBrowsePath)
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    childWidget = label_Create( _
        "tiko_project_options_description", _
        tiko_TranslateUI("Specify compiler options in addition to the selected build configuration:"), _
        26, 119, RGB(0, 0, 0) _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    childWidget = label_Create( _
        "tiko_project_options_32_label", _
        "Other Options (32-bit compiler)", 26, 145, RGB(0, 0, 0) _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)
    dialogData->options32Box = textbox_Create( _
        "tiko_project_options_32", initialOptions32, _
        26, 164, dialogWidth - 50, 24, 0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    If dialogData->options32Box = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->options32Box, TIKO_MAX_PROJECT_OPTION_BYTES _
    )
    gui_AddGeneratedWidget(dialogData->options32Box)
    gui_SetParent(dialogData->options32Box, dialogData->windowWidget)

    childWidget = label_Create( _
        "tiko_project_options_64_label", _
        "Other Options (64-bit compiler)", 26, 195, RGB(0, 0, 0) _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)
    dialogData->options64Box = textbox_Create( _
        "tiko_project_options_64", initialOptions64, _
        26, 214, dialogWidth - 50, 24, 0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    If dialogData->options64Box = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->options64Box, TIKO_MAX_PROJECT_OPTION_BYTES _
    )
    gui_AddGeneratedWidget(dialogData->options64Box)
    gui_SetParent(dialogData->options64Box, dialogData->windowWidget)
    dialogData->createResourceCheck = checkbox_Create("tiko_project_options_resources", _
        tiko_TranslateUI("Create resource file and manifest"), 26, 249, resourceChecked)
    If dialogData->createResourceCheck = 0 Then Goto create_failed
    gui_AddGeneratedWidget(dialogData->createResourceCheck)
    gui_SetParent(dialogData->createResourceCheck, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_project_options_save", tiko_TranslateUI("OK"), _
        dialogWidth - 176, dialogHeight - 42, 72, 26, _
        @tiko_ProjectOptionsAccept _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_project_options_cancel", tiko_TranslateUI("Cancel"), _
        dialogWidth - 92, dialogHeight - 42, 72, 26, _
        @tiko_ProjectOptionsCancel _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    button_SetDefault(gui_FindWidget("tiko_project_options_save"), -1)
    gui_SetCancelAction(gui_FindWidget("tiko_project_options_cancel"), -1)
    gui_SetModalRoot(root)
    gui_BringToFront(root)
    Return root

create_failed:
    gui_RemoveWidget(root->name)
    Return 0

End Function


Sub tiko_OpenProjectOptions()

    If tiko_ProjectActive = 0 Then
        tiko_SetStatus("There is no active project")
        Return
    End If
    If tiko_ProjectPath = "" Then
        tiko_SetStatus("Save the project before editing its options")
        Return
    End If
    If tiko_ActiveDialog <> 0 Then Return

    tiko_ActiveDialog = tiko_ProjectOptionsCreate()
    If tiko_ActiveDialog = 0 Then
        tiko_SetStatus("Could not open Project Options")
        Return
    End If
    tiko_ActiveDialogKind = TIKO_DIALOG_PROJECT_OPTIONS
    gui_SetFocus( _
        Cast(TikoProjectOptionsData Ptr, tiko_ActiveDialog->data)->projectPathBox _
    )

End Sub

Sub tiko_OpenNewProjectOptions()

    If tiko_ActiveDialog <> 0 Then Return
    tiko_ActiveDialog = tiko_ProjectOptionsCreate(-1)
    If tiko_ActiveDialog = 0 Then
        tiko_SetStatus("Could not open New Project")
        Return
    End If
    tiko_ActiveDialogKind = TIKO_DIALOG_PROJECT_OPTIONS
    gui_SetFocus(Cast(TikoProjectOptionsData Ptr, tiko_ActiveDialog->data)->projectPathBox)

End Sub


Function tiko_ProjectOptionsGetResult( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return -1
    Dim As TikoProjectOptionsData Ptr dialogData = dialogRoot->data
    If tiko_DialogFinishBrowse(dialogRoot, dialogData->pathBrowseDialog, dialogData->projectPathBox) = 0 Then Return 0
    Return dialogData->result

End Function


Private Function tiko_ProjectOptionsFilename(ByVal requestedPath As String) As String

    Dim As Integer lastDot = InStrRev(requestedPath, ".")
    Dim As Integer lastSlash = InStrRev(requestedPath, "/")
    Dim As Integer lastBackslash = InStrRev(requestedPath, Chr(92))

    If lastBackslash > lastSlash Then lastSlash = lastBackslash
    If requestedPath = "" Then Return ""
    If lastDot <= lastSlash Then Return requestedPath & ".tiko"
    If lastDot = Len(requestedPath) Then Return requestedPath & "tiko"
    Return requestedPath

End Function


Function tiko_ProjectOptionsCommit( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    Dim As String newProjectPath
    Dim As String newOptions32
    Dim As String newOptions64
    Dim As String oldOptions32
    Dim As String oldOptions64
    Dim As Integer oldManifest, createResources
    Dim As TikoProjectOptionsData Ptr dialogData

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return 0
    dialogData = Cast(TikoProjectOptionsData Ptr, dialogRoot->data)
    If tiko_ProjectActive = 0 AndAlso dialogData->new_project = 0 Then
        tiko_SetStatus("The project closed before its options were saved")
        Return 0
    End If

    dialogData = Cast(TikoProjectOptionsData Ptr, dialogRoot->data)
    If dialogData->projectPathBox = 0 OrElse _
       dialogData->projectPathBox->data = 0 OrElse _
       dialogData->options32Box = 0 OrElse _
       dialogData->options32Box->data = 0 OrElse _
       dialogData->options64Box = 0 OrElse _
       dialogData->options64Box->data = 0 OrElse dialogData->createResourceCheck = 0 OrElse _
       dialogData->createResourceCheck->data = 0 Then Return 0

    newProjectPath = Trim(Cast(TextBoxData Ptr, dialogData->projectPathBox->data)->text)
    If dialogData->new_project = 0 Then newProjectPath = tiko_ProjectOptionsFilename(newProjectPath)
    newOptions32 = Cast(TextBoxData Ptr, dialogData->options32Box->data)->text
    newOptions64 = Cast(TextBoxData Ptr, dialogData->options64Box->data)->text

    If newProjectPath = "" Then
        tiko_SetStatus("Choose a project path before saving its options")
        Return 0
    End If
    If Len(newProjectPath) > TIKO_MAX_PROJECT_OPTION_BYTES OrElse _
       Len(newOptions32) > TIKO_MAX_PROJECT_OPTION_BYTES OrElse _
       Len(newOptions64) > TIKO_MAX_PROJECT_OPTION_BYTES Then
        tiko_SetStatus("Project path and options are limited to 4096 bytes")
        Return 0
    End If
    If InStr(newProjectPath, Chr(0)) <> 0 OrElse _
       InStr(newOptions32, Chr(0)) <> 0 OrElse InStr(newOptions64, Chr(0)) <> 0 OrElse _
       InStr(newProjectPath, Chr(10)) <> 0 OrElse _
       InStr(newProjectPath, Chr(13)) <> 0 OrElse _
       InStr(newOptions32, Chr(10)) <> 0 OrElse _
       InStr(newOptions32, Chr(13)) <> 0 OrElse _
       InStr(newOptions64, Chr(10)) <> 0 OrElse _
       InStr(newOptions64, Chr(13)) <> 0 Then
        tiko_SetStatus("Project path and options must each fit on one line")
        Return 0
    End If
    createResources = IIf(Cast(CheckBoxData Ptr, dialogData->createResourceCheck->data)->checked <> 0, -1, 0)
    If dialogData->new_project <> 0 Then _
        Return tiko_CreateNewProjectFiles(newProjectPath, Trim(newOptions32), Trim(newOptions64), createResources)
    If createResources <> 0 Then
        Dim As String resourcePath = tiko_ResolveProjectPath(newProjectPath, "resource.rc")
        If tiko_DocumentCount >= TIKO_MAX_DOCUMENTS AndAlso tiko_IsPathOpen(resourcePath, -1) = 0 Then
            tiko_SetStatus("The project file limit is 256")
            Return 0
        End If
        If tiko_EnsureProjectResources(newProjectPath) = 0 Then Return 0
    End If

    oldOptions32 = tiko_ProjectOther32
    oldOptions64 = tiko_ProjectOther64
    oldManifest = tiko_ProjectManifestEnabled
    tiko_ProjectOther32 = Trim(newOptions32)
    tiko_ProjectOther64 = Trim(newOptions64)
    tiko_ProjectManifestEnabled = createResources

    If tiko_SaveProjectFile(newProjectPath) = 0 Then
        tiko_ProjectOther32 = oldOptions32
        tiko_ProjectOther64 = oldOptions64
        tiko_ProjectManifestEnabled = oldManifest
        Return 0
    End If
    If createResources <> 0 Then
        Dim As String resourcePath = tiko_ResolveProjectPath(newProjectPath, "resource.rc")
        If tiko_IsPathOpen(resourcePath, -1) = 0 Then tiko_AddProjectFile(resourcePath)
    End If

    Return -1

End Function


Type TikoCommandLineData
    As Widget Ptr windowWidget
    As Widget Ptr argumentsBox
    As Integer result
End Type


' -------------------------------------------------------------------------
' Command Line dialog
' -------------------------------------------------------------------------


Private Function tiko_CommandLineRoot(ByVal w As Widget Ptr) As Widget Ptr

    Dim As Widget Ptr current = w

    While current <> 0
        If current->parent = 0 Then Return current
        current = current->parent
    Wend

    Return 0

End Function


Private Sub tiko_CommandLineDestroy(ByVal w As Widget Ptr)

    If w <> 0 AndAlso w->data <> 0 Then _
        Delete Cast(TikoCommandLineData Ptr, w->data)

End Sub


Private Sub tiko_CommandLineCancel(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_CommandLineRoot(w)

    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoCommandLineData Ptr, root->data)->result = -1

End Sub


Private Sub tiko_CommandLineAccept(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_CommandLineRoot(w)

    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoCommandLineData Ptr, root->data)->result = 1

End Sub


Private Function tiko_CommandLineCreate() As Widget Ptr

    Dim As Integer dialogHeight = 160
    Dim As Integer dialogWidth = 440
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As String initialArguments
    Dim As Widget Ptr childWidget
    Dim As Widget Ptr root = New Widget
    Dim As TikoCommandLineData Ptr dialogData = New TikoCommandLineData

    If root = 0 OrElse dialogData = 0 Then
        If root <> 0 Then Delete root
        If dialogData <> 0 Then Delete dialogData
        Return 0
    End If

    backend_GetSize screenWidth, screenHeight
    If dialogWidth > screenWidth - 16 Then dialogWidth = screenWidth - 16
    If dialogHeight > screenHeight - 16 Then dialogHeight = screenHeight - 16
    If dialogWidth < 320 Then dialogWidth = 320
    If dialogHeight < 140 Then dialogHeight = 140

    root->name = "tiko_command_line_root"
    root->x = (screenWidth - dialogWidth) \ 2
    root->y = (screenHeight - dialogHeight) \ 2
    root->w = dialogWidth
    root->h = dialogHeight
    root->visible = -1
    root->enabled = -1
    root->data = dialogData
    root->destroy = @tiko_CommandLineDestroy
    root->render = 0
    root->update = 0
    dialogData->result = 0

    If tiko_ProjectActive <> 0 Then
        initialArguments = tiko_ProjectCommandLine
    Else
        initialArguments = tiko_CommandLine
    End If

    gui_AddWidget(root)
    dialogData->windowWidget = tiko_CreateDialogWindow( _
        "tiko_command_line_window", tiko_TranslateUI("Command Line"), _
        0, 0, dialogWidth, dialogHeight _
    )
    If dialogData->windowWidget = 0 Then Goto create_failed
    subwindow_SetCloseHandler( _
        dialogData->windowWidget, @tiko_CommandLineCancel _
    )
    gui_AddGeneratedWidget(dialogData->windowWidget)
    gui_SetParent(dialogData->windowWidget, root)

    childWidget = label_Create( _
        "tiko_command_line_label", _
        tiko_TranslateUI("Enter command line arguments:"), _
        10, 33, RGB(0, 0, 0) _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    dialogData->argumentsBox = textbox_Create( _
        "tiko_command_line_arguments", initialArguments, _
        10, 55, dialogWidth - 20, 26, 0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    If dialogData->argumentsBox = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->argumentsBox, TIKO_MAX_PROJECT_OPTION_BYTES _
    )
    gui_AddGeneratedWidget(dialogData->argumentsBox)
    gui_SetParent(dialogData->argumentsBox, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_command_line_ok", tiko_TranslateUI("OK"), _
        dialogWidth - 190, 104, 78, 28, @tiko_CommandLineAccept _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_command_line_cancel", tiko_TranslateUI("Cancel"), _
        dialogWidth - 100, 104, 78, 28, @tiko_CommandLineCancel _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    gui_SetCancelAction(gui_FindWidget("tiko_command_line_cancel"), -1)
    gui_SetModalRoot(root)
    gui_BringToFront(root)
    Return root

create_failed:
    gui_RemoveWidget(root->name)
    Return 0

End Function


Sub tiko_OpenCommandLineDialog()

    If tiko_ActiveDialog <> 0 Then Return
    tiko_ActiveDialog = tiko_CommandLineCreate()
    If tiko_ActiveDialog = 0 Then
        tiko_SetStatus("Could not open Command Line")
        Return
    End If
    tiko_ActiveDialogKind = TIKO_DIALOG_COMMAND_LINE
    gui_SetFocus( _
        Cast(TikoCommandLineData Ptr, tiko_ActiveDialog->data)->argumentsBox _
    )

End Sub


Function tiko_CommandLineGetResult(ByVal dialogRoot As Widget Ptr) As Integer

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return -1
    Return Cast(TikoCommandLineData Ptr, dialogRoot->data)->result

End Function


Function tiko_CommandLineCommit(ByVal dialogRoot As Widget Ptr) As Integer

    Dim As String newArguments
    Dim As String previousArguments
    Dim As TikoCommandLineData Ptr dialogData

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return 0
    dialogData = Cast(TikoCommandLineData Ptr, dialogRoot->data)
    If dialogData->argumentsBox = 0 OrElse _
       dialogData->argumentsBox->data = 0 Then Return 0

    newArguments = Trim( _
        Cast(TextBoxData Ptr, dialogData->argumentsBox->data)->text _
    )
    If Len(newArguments) > TIKO_MAX_PROJECT_OPTION_BYTES Then
        tiko_SetStatus("Command line arguments are limited to 4096 bytes")
        Return 0
    End If
    If InStr(newArguments, Chr(10)) <> 0 OrElse _
       InStr(newArguments, Chr(13)) <> 0 Then
        tiko_SetStatus("Command line arguments must fit on one line")
        Return 0
    End If

    If tiko_ProjectActive <> 0 Then
        If tiko_ProjectPath = "" Then
            tiko_SetStatus("Save the project before changing its command line")
            Return 0
        End If
        previousArguments = tiko_ProjectCommandLine
        tiko_ProjectCommandLine = newArguments
        If tiko_SaveProjectFile(tiko_ProjectPath) = 0 Then
            tiko_ProjectCommandLine = previousArguments
            Return 0
        End If
    Else
        tiko_CommandLine = newArguments
        tiko_SetStatus("Updated command line arguments")
    End If

    Return -1

End Function

' end of tiko_native_project_options.bi
