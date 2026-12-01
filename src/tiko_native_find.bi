/'
    Project: Tiko Editor Native Search
    -----------------------------------

    File: tiko_native_find.bi

    Purpose:

        Provide the native Find in Files dialog, search scopes, recursive
        directory traversal, and bounded Replace All behavior.

    Responsibilities:

        - retain the search settings used by the legacy Find in Files dialog
        - search current, open, project, or filesystem source text
        - preserve open-buffer edits and safely replace clean or external files

    This file intentionally does NOT contain:

        - generic dialog widgets or platform directory APIs
        - the in-editor single-document find and replace commands
        - compiler or debugger search behavior
'/ 

#pragma once

Const TIKO_FIND_DIALOG_RESULT_CANCEL As Integer = -1
Const TIKO_FIND_DIALOG_RESULT_FIND As Integer = 1
Const TIKO_FIND_DIALOG_RESULT_REPLACE As Integer = 2
Const TIKO_FIND_MAX_PATTERNS As Integer = 64
Const TIKO_FIND_MAX_DIRECTORIES As Integer = 4096
Const TIKO_FIND_MAX_FILES As Integer = 65536
Const TIKO_FIND_MAX_PATH_BYTES As Integer = 4096
Const TIKO_FIND_MAX_RESULT_LOCATIONS As Integer = _
    TIKO_MAX_OUTPUT_BYTES \ 5

Type TikoSearchResultLocation
    As String filename
    As String source_path
    As Integer document_index
    As Integer line_number
    As Integer result_line
End Type

Type TikoFindInFilesSettings
    As String find_text
    As String replace_text
    As String file_patterns
    As String folder_path
    As Integer match_case
    As Integer whole_words
    As Integer subfolders
    As Integer current_document
    As Integer all_open_documents
    As Integer current_project
    As Integer initialized
End Type

Type TikoFindInFilesDialogData
    As Widget Ptr windowWidget
    As Widget Ptr findBox
    As Widget Ptr replaceBox
    As Widget Ptr filePatternsBox
    As Widget Ptr folderBox
    As Widget Ptr matchCaseCheck
    As Widget Ptr wholeWordsCheck
    As Widget Ptr subfoldersCheck
    As Widget Ptr currentDocumentCheck
    As Widget Ptr allOpenDocumentsCheck
    As Widget Ptr currentProjectCheck
    As Integer result
End Type

Type TikoFindRunState
    As String current_directory
    As Integer replace_all
    As Integer max_replacement_bytes
    As Integer directory_count
    As Integer file_count
    As Integer searched_file_count
    As Integer match_count
    As Integer replaced_file_count
    As Integer output_truncated
    As Integer search_failed
    As Integer folder_invalid
End Type

Dim Shared As TikoFindInFilesSettings tiko_FindFilesSettings
Dim Shared As String tiko_FindFilesPatterns( _
    0 To TIKO_FIND_MAX_PATTERNS - 1 _
)
Dim Shared As String tiko_FindFilesDirectoryQueue( _
    0 To TIKO_FIND_MAX_DIRECTORIES - 1 _
)
Dim Shared As Integer tiko_FindFilesDirectoryHead
Dim Shared As Integer tiko_FindFilesDirectoryTail
Dim Shared As Integer tiko_FindActiveDocumentChanged
Dim Shared As Integer tiko_FindDocumentChanged
Dim Shared As TikoSearchResultLocation tiko_SearchResultLocations( _
    0 To TIKO_FIND_MAX_RESULT_LOCATIONS - 1 _
)
Dim Shared As Integer tiko_SearchResultLocationCount
Dim Shared As Integer tiko_SearchOutputLineCount
Dim Shared As Integer tiko_SearchNavigationTruncated


Private Sub tiko_RecordSearchResult( _
    ByVal filename As String, ByVal lineNumber As Integer, _
    ByVal resultLine As Integer _
)

    If tiko_SearchResultLocationCount < 0 OrElse _
       tiko_SearchResultLocationCount >= _
           TIKO_FIND_MAX_RESULT_LOCATIONS Then
        tiko_SearchNavigationTruncated = -1
        Return
    End If

    With tiko_SearchResultLocations(tiko_SearchResultLocationCount)
        .filename = filename
        .source_path = filename
        .document_index = -1
        .line_number = lineNumber
        .result_line = resultLine

        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).path <> "" AndAlso _
               tiko_PathsEqual( _
                   tiko_Documents(documentIndex).path, filename _
               ) <> 0 Then
                .document_index = documentIndex
                .source_path = tiko_Documents(documentIndex).path
                Exit For
            Elseif tiko_Documents(documentIndex).path = "" AndAlso _
                   tiko_Documents(documentIndex).title = filename Then
                .document_index = documentIndex
                .source_path = ""
                Exit For
            End If
        Next documentIndex
    End With
    tiko_SearchResultLocationCount += 1

End Sub


' -------------------------------------------------------------------------
' Find In Files dialog
' -------------------------------------------------------------------------

Private Function tiko_FindDialogRoot(ByVal w As Widget Ptr) As Widget Ptr

    Dim As Widget Ptr current = w

    While current <> 0
        If current->parent = 0 Then Return current
        current = current->parent
    Wend

    Return 0

End Function


Private Sub tiko_FindDialogDestroy(ByVal w As Widget Ptr)

    If w <> 0 AndAlso w->data <> 0 Then _
        Delete Cast(TikoFindInFilesDialogData Ptr, w->data)

End Sub


Private Sub tiko_FindDialogCancel(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_FindDialogRoot(w)

    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoFindInFilesDialogData Ptr, root->data)->result = _
            TIKO_FIND_DIALOG_RESULT_CANCEL

End Sub


Private Sub tiko_FindDialogSearch(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_FindDialogRoot(w)

    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoFindInFilesDialogData Ptr, root->data)->result = _
            TIKO_FIND_DIALOG_RESULT_FIND

End Sub


Private Sub tiko_FindDialogReplace(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_FindDialogRoot(w)

    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoFindInFilesDialogData Ptr, root->data)->result = _
            TIKO_FIND_DIALOG_RESULT_REPLACE

End Sub


Private Function tiko_FindDialogAddChild( _
    ByVal parentWidget As Widget Ptr, ByVal childWidget As Widget Ptr _
) As Integer

    If parentWidget = 0 OrElse childWidget = 0 Then Return 0
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, parentWidget)
    Return -1

End Function


Private Sub tiko_FindFilesInitializeSettings()

    If tiko_FindFilesSettings.initialized <> 0 Then Exit Sub

    tiko_FindFilesSettings.file_patterns = "*.bas *.bi *.inc"
    If tiko_ProjectActive <> 0 Then
        tiko_FindFilesSettings.current_project = -1
        tiko_FindFilesSettings.folder_path = _
            tiko_ProjectDirectory(tiko_ProjectPath)
    Else
        tiko_FindFilesSettings.all_open_documents = -1
        tiko_FindFilesSettings.folder_path = CurDir
    End If
    tiko_FindFilesSettings.initialized = -1

End Sub


Private Function tiko_FindInFilesDialogCreate() As Widget Ptr

    Dim As Integer dialogHeight = 372
    Dim As Integer dialogWidth = 700
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer fieldWidth
    Dim As Widget Ptr childWidget
    Dim As Widget Ptr root = New Widget
    Dim As TikoFindInFilesDialogData Ptr dialogData = _
        New TikoFindInFilesDialogData

    If root = 0 OrElse dialogData = 0 Then
        If root <> 0 Then Delete root
        If dialogData <> 0 Then Delete dialogData
        Return 0
    End If

    tiko_FindFilesInitializeSettings
    backend_GetSize screenWidth, screenHeight
    If dialogWidth > screenWidth - 16 Then dialogWidth = screenWidth - 16
    If dialogHeight > screenHeight - 16 Then dialogHeight = screenHeight - 16
    If dialogWidth < 520 Then dialogWidth = 520
    If dialogHeight < 340 Then dialogHeight = 340
    fieldWidth = dialogWidth - 134

    root->name = "tiko_find_in_files_root"
    root->x = (screenWidth - dialogWidth) \ 2
    root->y = (screenHeight - dialogHeight) \ 2
    root->w = dialogWidth
    root->h = dialogHeight
    root->visible = -1
    root->enabled = -1
    root->data = dialogData
    root->destroy = @tiko_FindDialogDestroy
    root->render = 0
    root->update = 0
    dialogData->result = 0

    gui_AddWidget(root)

    dialogData->windowWidget = tiko_CreateDialogWindow( _
        "tiko_find_in_files_window", tiko_TranslateUI("Find In Files"), _
        0, 0, dialogWidth, dialogHeight _
    )
    If dialogData->windowWidget = 0 Then Goto create_failed
    subwindow_SetCloseHandler( _
        dialogData->windowWidget, @tiko_FindDialogCancel _
    )
    If tiko_FindDialogAddChild(root, dialogData->windowWidget) = 0 Then _
        Goto create_failed

    childWidget = label_Create( _
        "tiko_find_in_files_find_label", _
        tiko_TranslateUI("Find") & ":", 18, 37, RGB(0, 0, 0) _
    )
    If tiko_FindDialogAddChild(dialogData->windowWidget, childWidget) = 0 Then _
        Goto create_failed
    dialogData->findBox = textbox_Create( _
        "tiko_find_in_files_find", tiko_FindFilesSettings.find_text, _
        112, 30, fieldWidth, 28, 0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    If dialogData->findBox = 0 Then Goto create_failed
    textbox_SetMaxTextBytes(dialogData->findBox, 1024)
    If tiko_FindDialogAddChild( _
        dialogData->windowWidget, dialogData->findBox _
    ) = 0 Then Goto create_failed

    childWidget = label_Create( _
        "tiko_find_in_files_replace_label", _
        tiko_TranslateUI("Replace") & ":", _
        18, 69, RGB(0, 0, 0) _
    )
    If tiko_FindDialogAddChild(dialogData->windowWidget, childWidget) = 0 Then _
        Goto create_failed
    dialogData->replaceBox = textbox_Create( _
        "tiko_find_in_files_replace", tiko_FindFilesSettings.replace_text, _
        112, 62, fieldWidth, 28, 0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    If dialogData->replaceBox = 0 Then Goto create_failed
    textbox_SetMaxTextBytes(dialogData->replaceBox, 1024)
    If tiko_FindDialogAddChild( _
        dialogData->windowWidget, dialogData->replaceBox _
    ) = 0 Then Goto create_failed

    childWidget = label_Create( _
        "tiko_find_in_files_files_label", _
        tiko_TranslateUI("In Files") & ":", _
        18, 101, RGB(0, 0, 0) _
    )
    If tiko_FindDialogAddChild(dialogData->windowWidget, childWidget) = 0 Then _
        Goto create_failed
    dialogData->filePatternsBox = textbox_Create( _
        "tiko_find_in_files_patterns", _
        tiko_FindFilesSettings.file_patterns, 112, 94, fieldWidth, 28, _
        0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    If dialogData->filePatternsBox = 0 Then Goto create_failed
    textbox_SetMaxTextBytes(dialogData->filePatternsBox, 2048)
    If tiko_FindDialogAddChild( _
        dialogData->windowWidget, dialogData->filePatternsBox _
    ) = 0 Then Goto create_failed

    childWidget = label_Create( _
        "tiko_find_in_files_folder_label", _
        tiko_TranslateUI("In Folder") & ":", _
        18, 133, RGB(0, 0, 0) _
    )
    If tiko_FindDialogAddChild(dialogData->windowWidget, childWidget) = 0 Then _
        Goto create_failed
    dialogData->folderBox = textbox_Create( _
        "tiko_find_in_files_folder", tiko_FindFilesSettings.folder_path, _
        112, 126, fieldWidth, 28, 0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    If dialogData->folderBox = 0 Then Goto create_failed
    textbox_SetMaxTextBytes(dialogData->folderBox, TIKO_FIND_MAX_PATH_BYTES)
    If tiko_FindDialogAddChild( _
        dialogData->windowWidget, dialogData->folderBox _
    ) = 0 Then Goto create_failed

    childWidget = label_Create( _
        "tiko_find_in_files_options_label", _
        tiko_TranslateUI("Options and search scope"), _
        18, 171, RGB(0, 0, 0) _
    )
    If tiko_FindDialogAddChild(dialogData->windowWidget, childWidget) = 0 Then _
        Goto create_failed

    dialogData->wholeWordsCheck = checkbox_Create( _
        "tiko_find_in_files_whole_words", _
        tiko_TranslateUI("Match Whole Words"), _
        22, 196, tiko_FindFilesSettings.whole_words _
    )
    If dialogData->wholeWordsCheck = 0 OrElse _
       tiko_FindDialogAddChild( _
           dialogData->windowWidget, dialogData->wholeWordsCheck _
       ) = 0 Then Goto create_failed

    dialogData->matchCaseCheck = checkbox_Create( _
        "tiko_find_in_files_match_case", tiko_TranslateUI("Match Case"), _
        22, 224, tiko_FindFilesSettings.match_case _
    )
    If dialogData->matchCaseCheck = 0 OrElse _
       tiko_FindDialogAddChild( _
           dialogData->windowWidget, dialogData->matchCaseCheck _
       ) = 0 Then Goto create_failed

    dialogData->subfoldersCheck = checkbox_Create( _
        "tiko_find_in_files_subfolders", _
        tiko_TranslateUI("Search Subfolders"), _
        22, 252, tiko_FindFilesSettings.subfolders _
    )
    If dialogData->subfoldersCheck = 0 OrElse _
       tiko_FindDialogAddChild( _
           dialogData->windowWidget, dialogData->subfoldersCheck _
       ) = 0 Then Goto create_failed

    dialogData->currentDocumentCheck = checkbox_Create( _
        "tiko_find_in_files_current_document", _
        tiko_TranslateUI("Current Document"), _
        dialogWidth \ 2, 196, tiko_FindFilesSettings.current_document _
    )
    If dialogData->currentDocumentCheck = 0 OrElse _
       tiko_FindDialogAddChild( _
           dialogData->windowWidget, dialogData->currentDocumentCheck _
       ) = 0 Then Goto create_failed

    dialogData->allOpenDocumentsCheck = checkbox_Create( _
        "tiko_find_in_files_open_documents", _
        tiko_TranslateUI("All Open Documents"), _
        dialogWidth \ 2, 224, _
        tiko_FindFilesSettings.all_open_documents _
    )
    If dialogData->allOpenDocumentsCheck = 0 OrElse _
       tiko_FindDialogAddChild( _
           dialogData->windowWidget, dialogData->allOpenDocumentsCheck _
       ) = 0 Then Goto create_failed

    dialogData->currentProjectCheck = checkbox_Create( _
        "tiko_find_in_files_current_project", _
        tiko_TranslateUI("Current Project"), _
        dialogWidth \ 2, 252, tiko_FindFilesSettings.current_project _
    )
    If dialogData->currentProjectCheck = 0 OrElse _
       tiko_FindDialogAddChild( _
           dialogData->windowWidget, dialogData->currentProjectCheck _
       ) = 0 Then Goto create_failed
    If tiko_ProjectActive = 0 Then dialogData->currentProjectCheck->enabled = 0

    childWidget = button_Create( _
        "tiko_find_in_files_find_button", tiko_TranslateUI("Find"), _
        dialogWidth - 282, dialogHeight - 48, 78, 28, _
        @tiko_FindDialogSearch _
    )
    If tiko_FindDialogAddChild(dialogData->windowWidget, childWidget) = 0 Then _
        Goto create_failed

    childWidget = button_Create( _
        "tiko_find_in_files_replace_button", _
        tiko_TranslateUI("Replace All"), _
        dialogWidth - 192, dialogHeight - 48, 92, 28, _
        @tiko_FindDialogReplace _
    )
    If tiko_FindDialogAddChild(dialogData->windowWidget, childWidget) = 0 Then _
        Goto create_failed

    childWidget = button_Create( _
        "tiko_find_in_files_close_button", tiko_TranslateUI("Close"), _
        dialogWidth - 90, dialogHeight - 48, 72, 28, _
        @tiko_FindDialogCancel _
    )
    If tiko_FindDialogAddChild(dialogData->windowWidget, childWidget) = 0 Then _
        Goto create_failed

    gui_SetModalRoot(root)
    gui_BringToFront(root)
    Return root

create_failed:
    gui_RemoveWidget(root->name)
    Return 0

End Function


Sub tiko_OpenFindInFilesDialog()

    Dim As TextBoxData Ptr activeText
    Dim As Integer selectionStart
    Dim As Integer selectionEnd
    Dim As String selectedText

    If tiko_ActiveDialog <> 0 Then Return

    If tiko_ShowFindBar <> 0 Then tiko_HideFindBar
    tiko_CaptureActiveDocument
    tiko_FindFilesInitializeSettings
    If tiko_FindFilesSettings.find_text = "" AndAlso _
       tiko_Editor <> 0 AndAlso tiko_Editor->data <> 0 Then
        activeText = Cast(TextBoxData Ptr, tiko_Editor->data)
        selectionStart = activeText->sel_start
        selectionEnd = activeText->sel_end
        If selectionEnd < selectionStart Then _
            Swap selectionStart, selectionEnd
        If selectionEnd > selectionStart AndAlso _
           selectionEnd <= Len(activeText->text) Then
            selectedText = Mid( _
                activeText->text, selectionStart + 1, _
                selectionEnd - selectionStart _
            )
            If InStr(selectedText, Chr(10)) = 0 AndAlso _
               InStr(selectedText, Chr(13)) = 0 AndAlso _
               Len(selectedText) <= 1024 Then _
                tiko_FindFilesSettings.find_text = selectedText
        End If
    End If

    If tiko_FindFilesSettings.folder_path = "" Then _
        tiko_FindFilesSettings.folder_path = CurDir
    If tiko_FindFilesSettings.file_patterns = "" Then _
        tiko_FindFilesSettings.file_patterns = "*.bas *.bi *.inc"

    tiko_ActiveDialog = tiko_FindInFilesDialogCreate()
    If tiko_ActiveDialog = 0 Then
        tiko_SetStatus("Could not open Find In Files")
        Return
    End If
    tiko_ActiveDialogKind = TIKO_DIALOG_FIND_IN_FILES
    gui_SetFocus( _
        Cast(TikoFindInFilesDialogData Ptr, tiko_ActiveDialog->data)->findBox _
    )

End Sub


Function tiko_FindInFilesDialogGetResult( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return -1
    Return Cast( _
        TikoFindInFilesDialogData Ptr, dialogRoot->data _
    )->result

End Function


Function tiko_FindInFilesDialogCommit( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    Dim As TikoFindInFilesDialogData Ptr dialogData
    Dim As TextBoxData Ptr textData
    Dim As CheckBoxData Ptr checkData
    Dim As String findText
    Dim As String replaceText
    Dim As String filePatterns
    Dim As String folderPath

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return 0
    dialogData = Cast(TikoFindInFilesDialogData Ptr, dialogRoot->data)
    If dialogData->findBox = 0 OrElse dialogData->replaceBox = 0 OrElse _
       dialogData->filePatternsBox = 0 OrElse dialogData->folderBox = 0 Then _
        Return 0

    textData = Cast(TextBoxData Ptr, dialogData->findBox->data)
    If textData = 0 Then Return 0
    findText = Trim(textData->text)
    textData = Cast(TextBoxData Ptr, dialogData->replaceBox->data)
    If textData = 0 Then Return 0
    replaceText = textData->text
    textData = Cast(TextBoxData Ptr, dialogData->filePatternsBox->data)
    If textData = 0 Then Return 0
    filePatterns = Trim(textData->text)
    textData = Cast(TextBoxData Ptr, dialogData->folderBox->data)
    If textData = 0 Then Return 0
    folderPath = Trim(textData->text)

    If findText = "" Then
        tiko_SetStatus("Enter text to find")
        Return 0
    End If
    If InStr(findText, Chr(0)) <> 0 OrElse _
       InStr(replaceText, Chr(0)) <> 0 OrElse _
       InStr(filePatterns, Chr(0)) <> 0 OrElse _
       InStr(folderPath, Chr(0)) <> 0 Then
        tiko_SetStatus("Find settings cannot contain a NUL character")
        Return 0
    End If
    If InStr(findText, Chr(10)) <> 0 OrElse _
       InStr(findText, Chr(13)) <> 0 OrElse _
       InStr(replaceText, Chr(10)) <> 0 OrElse _
       InStr(replaceText, Chr(13)) <> 0 Then
        tiko_SetStatus("Find and replace text must fit on one line")
        Return 0
    End If
    If Len(folderPath) > TIKO_FIND_MAX_PATH_BYTES Then
        tiko_SetStatus("Search folder path is too long")
        Return 0
    End If

    tiko_FindFilesSettings.find_text = findText
    tiko_FindFilesSettings.replace_text = replaceText
    tiko_FindFilesSettings.file_patterns = filePatterns
    tiko_FindFilesSettings.folder_path = folderPath

    checkData = Cast(CheckBoxData Ptr, dialogData->wholeWordsCheck->data)
    tiko_FindFilesSettings.whole_words = IIf(checkData->checked <> 0, -1, 0)
    checkData = Cast(CheckBoxData Ptr, dialogData->matchCaseCheck->data)
    tiko_FindFilesSettings.match_case = IIf(checkData->checked <> 0, -1, 0)
    checkData = Cast(CheckBoxData Ptr, dialogData->subfoldersCheck->data)
    tiko_FindFilesSettings.subfolders = IIf(checkData->checked <> 0, -1, 0)
    checkData = Cast( _
        CheckBoxData Ptr, dialogData->currentDocumentCheck->data _
    )
    tiko_FindFilesSettings.current_document = _
        IIf(checkData->checked <> 0, -1, 0)
    checkData = Cast( _
        CheckBoxData Ptr, dialogData->allOpenDocumentsCheck->data _
    )
    tiko_FindFilesSettings.all_open_documents = _
        IIf(checkData->checked <> 0, -1, 0)
    checkData = Cast(CheckBoxData Ptr, dialogData->currentProjectCheck->data)
    tiko_FindFilesSettings.current_project = _
        IIf(tiko_ProjectActive <> 0 AndAlso checkData->checked <> 0, -1, 0)

    Return -1

End Function


Sub tiko_FindInFilesConfirmReplaceAll()

    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer dialogHeight = 150
    Dim As Integer dialogWidth = 420

    If tiko_ActiveDialog <> 0 Then Return
    backend_GetSize screenWidth, screenHeight
    tiko_ConfirmAction = TIKO_CONFIRM_REPLACE_ALL_FILES
    tiko_ActiveDialog = confirmdialog_Create( _
        "tiko_find_replace_all_confirm", _
        tiko_TranslateUI("Confirm Replace All"), _
        tiko_TranslateUI( _
            "Replace every matching occurrence in the selected scope?" _
        ), _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, _
        tiko_TranslateUI("Replace All") _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_CONFIRM
        gui_AddWidget(tiko_ActiveDialog)
    Else
        tiko_ConfirmAction = TIKO_CONFIRM_NONE
        tiko_SetStatus("Could not open the Replace All confirmation")
    End If

End Sub


' -------------------------------------------------------------------------
' Find-in-files matching and replacement
' -------------------------------------------------------------------------

Private Function tiko_FindProcessText( _
    ByRef filename As Const String, _
    ByRef sourceText As Const String, _
    ByVal replaceAll As Integer, _
    ByRef changedText As String, _
    ByRef occurrences As Integer, _
    ByRef runState As TikoFindRunState _
) As Integer

    Dim As Integer lineNumber = 1
    Dim As Integer lineStart = 1
    Dim As Integer lineEnd
    Dim As Integer nextLineStart
    Dim As Integer searchStart
    Dim As Integer matchPosition
    Dim As Integer lineFound
    Dim As Integer leftCharacter
    Dim As String findNeedle = tiko_FindFilesSettings.find_text
    Dim As String searchLine
    Dim As String lineText
    Dim As String outputLine
    Dim As String transformedText
    Dim As String segmentText

    occurrences = 0
    changedText = ""
    If findNeedle = "" Then Return 0
    If tiko_FindFilesSettings.match_case = 0 Then _
        findNeedle = UCase(findNeedle)

    While lineStart <= Len(sourceText) + 1
        lineEnd = InStr(lineStart, sourceText, Chr(10))
        If lineEnd = 0 Then
            lineEnd = Len(sourceText) + 1
            nextLineStart = lineEnd + 1
        Else
            nextLineStart = lineEnd + 1
        End If

        lineText = Mid(sourceText, lineStart, lineEnd - lineStart)
        searchLine = lineText
        If tiko_FindFilesSettings.match_case = 0 Then _
            searchLine = UCase(searchLine)
        outputLine = ""
        searchStart = 1
        lineFound = 0

        Do
            matchPosition = InStr(searchStart, searchLine, findNeedle)
            If matchPosition = 0 Then
                If replaceAll <> 0 Then
                    segmentText = Mid(lineText, searchStart)
                    If tiko_FindCanAppendText( _
                        transformedText, outputLine, segmentText, _
                        runState.max_replacement_bytes _
                    ) = 0 Then
                        runState.search_failed += 1
                        occurrences = 0
                        Return 0
                    End If
                    outputLine &= segmentText
                End If
                Exit Do
            End If

            If tiko_FindFilesSettings.whole_words <> 0 AndAlso _
               tiko_FindWholeWordAt( _
                   lineText, matchPosition, Len(findNeedle) _
               ) = 0 Then
                If replaceAll <> 0 Then _
                    segmentText = Mid( _
                        lineText, searchStart, _
                        matchPosition + Len(findNeedle) - searchStart _
                    )
                If replaceAll <> 0 Then
                    If tiko_FindCanAppendText( _
                        transformedText, outputLine, segmentText, _
                        runState.max_replacement_bytes _
                    ) = 0 Then
                        runState.search_failed += 1
                        occurrences = 0
                        Return 0
                    End If
                    outputLine &= segmentText
                End If
                searchStart = matchPosition + Len(findNeedle)
                Continue Do
            End If

            lineFound = -1
            If replaceAll = 0 Then
                occurrences += 1
                Exit Do
            End If

            segmentText = Mid( _
                lineText, searchStart, matchPosition - searchStart _
            )
            If tiko_FindCanAppendText( _
                transformedText, outputLine, segmentText, _
                runState.max_replacement_bytes _
            ) = 0 Then
                runState.search_failed += 1
                occurrences = 0
                Return 0
            End If
            outputLine &= segmentText
            segmentText = tiko_FindFilesSettings.replace_text
            If tiko_FindCanAppendText( _
                transformedText, outputLine, segmentText, _
                runState.max_replacement_bytes _
            ) = 0 Then
                runState.search_failed += 1
                occurrences = 0
                Return 0
            End If
            outputLine &= segmentText
            searchStart = matchPosition + Len(findNeedle)
            occurrences += 1
        Loop

        If replaceAll <> 0 Then
            If tiko_FindCanAppendText( _
                transformedText, "", outputLine, _
                runState.max_replacement_bytes _
            ) = 0 Then
                runState.search_failed += 1
                occurrences = 0
                Return 0
            End If
            transformedText &= outputLine
            If lineEnd <= Len(sourceText) Then
                segmentText = Chr(10)
                If tiko_FindCanAppendText( _
                    transformedText, "", segmentText, _
                    runState.max_replacement_bytes _
                ) = 0 Then
                    runState.search_failed += 1
                    occurrences = 0
                    Return 0
                End If
                transformedText &= segmentText
            End If
        Elseif lineFound <> 0 AndAlso runState.output_truncated = 0 Then
            Dim As String resultLine = filename & ":" & _
                LTrim(Str(lineNumber)) & ":" & lineText & Chr(10)
            If Len(tiko_SearchOutput) + Len(resultLine) > _
               TIKO_MAX_OUTPUT_BYTES - 48 Then
                tiko_SearchOutput &= "... search output truncated ..." & Chr(10)
                tiko_SearchOutputLineCount += 1
                runState.output_truncated = -1
            Else
                Dim As Integer resultLineIndex = tiko_SearchOutputLineCount
                tiko_SearchOutput &= resultLine
                tiko_RecordSearchResult( _
                    filename, lineNumber, resultLineIndex _
                )
                tiko_SearchOutputLineCount += 1
            End If
        End If

        If lineEnd > Len(sourceText) Then Exit While
        lineStart = nextLineStart
        lineNumber += 1
    Wend

    If replaceAll <> 0 Then changedText = transformedText
    Return occurrences

End Function


' -------------------------------------------------------------------------
' Filesystem search support
' -------------------------------------------------------------------------

Private Function tiko_FindPatternMatches( _
    ByRef filename As Const String, ByRef filePattern As Const String _
) As Integer

    Dim As Integer filePosition = 1
    Dim As Integer patternPosition = 1
    Dim As Integer lastStar = 0
    Dim As Integer retryPosition = 0
    Dim As Integer fileLength = Len(filename)
    Dim As Integer patternLength = Len(filePattern)

    If filePattern = "*.*" Then Return -1

    While filePosition <= fileLength
        If patternPosition <= patternLength AndAlso _
           (Mid(filePattern, patternPosition, 1) = "?" OrElse _
            UCase(Mid(filePattern, patternPosition, 1)) = _
                UCase(Mid(filename, filePosition, 1))) Then
            filePosition += 1
            patternPosition += 1
        Elseif patternPosition <= patternLength AndAlso _
              Mid(filePattern, patternPosition, 1) = "*" Then
            lastStar = patternPosition
            patternPosition += 1
            retryPosition = filePosition
        Elseif lastStar <> 0 Then
            patternPosition = lastStar + 1
            retryPosition += 1
            filePosition = retryPosition
        Else
            Return 0
        End If
    Wend

    While patternPosition <= patternLength AndAlso _
          Mid(filePattern, patternPosition, 1) = "*"
        patternPosition += 1
    Wend

    Return IIf(patternPosition > patternLength, -1, 0)

End Function


Private Function tiko_FindPatternCount(ByRef patternText As Const String) As Integer

    Dim As Integer patternCount
    Dim As Integer inQuotes
    Dim As String tokenText

    Erase tiko_FindFilesPatterns
    For charPosition As Integer = 1 To Len(patternText)
        Dim As String currentCharacter = Mid(patternText, charPosition, 1)
        If currentCharacter = Chr(34) Then
            inQuotes = Not inQuotes
        Elseif currentCharacter = " " AndAlso inQuotes = 0 Then
            If tokenText <> "" Then
                If patternCount >= TIKO_FIND_MAX_PATTERNS Then Return -1
                tiko_FindFilesPatterns(patternCount) = tokenText
                patternCount += 1
                tokenText = ""
            End If
        Else
            tokenText &= currentCharacter
        End If
    Next charPosition

    If inQuotes <> 0 Then Return -1
    If tokenText <> "" Then
        If patternCount >= TIKO_FIND_MAX_PATTERNS Then Return -1
        tiko_FindFilesPatterns(patternCount) = tokenText
        patternCount += 1
    End If

    Return patternCount

End Function


Private Function tiko_FindFilePatternMatches(ByRef filename As Const String) As Integer

    For patternIndex As Integer = 0 To TIKO_FIND_MAX_PATTERNS - 1
        If tiko_FindFilesPatterns(patternIndex) = "" Then Exit For
        If InStr(tiko_FindFilesPatterns(patternIndex), "/") <> 0 OrElse _
           InStr(tiko_FindFilesPatterns(patternIndex), Chr(92)) <> 0 Then _
            Continue For
        If tiko_FindPatternMatches( _
            filename, tiko_FindFilesPatterns(patternIndex) _
        ) <> 0 Then Return -1
    Next patternIndex

    Return 0

End Function


Private Function tiko_FindIsBinaryFilename(ByRef filename As Const String) As Integer

    Dim As Integer dotPosition = InStrRev(filename, ".")
    Dim As String extensionText

    If dotPosition > 0 Then extensionText = UCase(Mid(filename, dotPosition + 1))
    Select Case extensionText
    Case "EXE", "DLL", "GIF", "PNG", "JPG", "JPEG", "BMP", "ICO", _
         "TIFF", "CHM", "CHW", "CUR", "XLS", "XLSX", "PDF", "ZIP", _
         "SVG", "RAR"
        Return -1
    End Select

    Return 0

End Function


Private Function tiko_FindPathSeparator() As String

#If Defined(__FB_WIN32__)
    Return Chr(92)
#Else
    Return "/"
#EndIf

End Function


Private Function tiko_FindPathIsAbsolute(ByRef pathText As Const String) As Integer

    If pathText = "" Then Return 0
    If Left(pathText, 1) = "/" OrElse _
       Left(pathText, 1) = Chr(92) Then Return -1
    If Len(pathText) >= 2 AndAlso Mid(pathText, 2, 1) = ":" Then _
        Return -1
    Return 0

End Function


Private Function tiko_FindJoinPath( _
    ByRef directoryPath As Const String, ByRef entryName As Const String _
) As String

    If directoryPath = "" Then Return entryName
    If Right(directoryPath, 1) = "/" OrElse _
       Right(directoryPath, 1) = Chr(92) Then _
        Return directoryPath & entryName
    Return directoryPath & tiko_FindPathSeparator() & entryName

End Function


Private Function tiko_FindFormatFileText( _
    ByRef sourceText As Const String, _
    ByVal lineEnding As Integer, _
    ByVal fileEncoding As Integer, ByRef errorText As String _
) As String

    Dim As Integer newlineCount
    Dim As Integer outputLength
    Dim As Integer outputPosition
    Dim As String formattedText
    Dim As String encodedText

    errorText = ""
    For charPosition As Integer = 0 To Len(sourceText) - 1
        If sourceText[charPosition] = 10 Then newlineCount += 1
    Next charPosition
    outputLength = Len(sourceText)
    If lineEnding = 1 Then outputLength += newlineCount
    formattedText = String(outputLength, Chr(0))

    For charPosition As Integer = 0 To Len(sourceText) - 1
        If sourceText[charPosition] = 10 Then
            Select Case lineEnding
            Case 1
                formattedText[outputPosition] = 13
                outputPosition += 1
                formattedText[outputPosition] = 10
                outputPosition += 1
            Case 2
                formattedText[outputPosition] = 13
                outputPosition += 1
            Case Else
                formattedText[outputPosition] = 10
                outputPosition += 1
            End Select
        Else
            formattedText[outputPosition] = sourceText[charPosition]
            outputPosition += 1
        End If
    Next charPosition
    formattedText = Left(formattedText, outputPosition)

    If tiko_EncodingEncodeFileBytes( _
        formattedText, fileEncoding, encodedText, errorText _
    ) = 0 Then Return ""
    Return encodedText

End Function


Private Function tiko_FindReadFile( _
    ByRef filename As Const String, _
    ByRef fileText As String, _
    ByRef lineEnding As Integer, _
    ByRef fileEncoding As Integer, ByRef errorText As String _
) As Integer

    Dim As Integer fileNumber = FreeFile
    Dim As LongInt fileLength
    Dim As String rawText
    Dim As String decodedText

    fileText = ""
    lineEnding = 0
    fileEncoding = TIKO_FILE_ENCODING_ANSI
    errorText = ""
    If Open(filename For Binary Access Read As #fileNumber) <> 0 Then _
        Return 0
    fileLength = LOF(fileNumber)
    If fileLength < 0 OrElse fileLength > TIKO_MAX_SOURCE_FILE_BYTES Then
        Close #fileNumber
        Return 0
    End If
    If fileLength > 0 Then
        rawText = String(CInt(fileLength), Chr(0))
        If Get(fileNumber, , rawText) <> 0 Then
            Close #fileNumber
            Return 0
        End If
    End If
    Close #fileNumber

    If tiko_EncodingDecodeFileBytes( _
        rawText, decodedText, fileEncoding, errorText _
    ) = 0 Then Return 0
    If InStr(decodedText, Chr(0)) <> 0 Then Return 0
    fileText = tiko_NormalizeLineEndings(decodedText, lineEnding)
    If Len(fileText) > TIKO_MAX_DECODED_SOURCE_FILE_BYTES Then Return 0
    Return -1

End Function


Private Function tiko_FindOpenDocumentIndex( _
    ByRef filename As Const String _
) As Integer

    If filename = "" Then Return -1
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).path <> "" AndAlso _
           tiko_PathsEqual( _
               tiko_Documents(documentIndex).path, filename _
           ) <> 0 Then Return documentIndex
    Next documentIndex
    Return -1

End Function


Private Function tiko_FindSaveDocumentText( _
    ByVal documentIndex As Integer, _
    ByRef originalText As Const String, _
    ByRef replacementText As Const String, _
    ByRef errorText As String _
) As Integer

    Dim As String formattedText

    tiko_Documents(documentIndex).text = replacementText
    formattedText = tiko_FormatDocumentForSave(documentIndex, errorText)
    If errorText <> "" Then
        tiko_Documents(documentIndex).text = originalText
        Return 0
    End If
    If tiko_SaveFile( _
        tiko_Documents(documentIndex).path, formattedText, errorText _
    ) = 0 Then
        tiko_Documents(documentIndex).text = originalText
        Return 0
    End If

    tiko_Documents(documentIndex).saved_text = replacementText
    tiko_Documents(documentIndex).saved_line_ending = _
        tiko_Documents(documentIndex).line_ending
    tiko_Documents(documentIndex).saved_file_encoding = _
        tiko_Documents(documentIndex).file_encoding
    tiko_Documents(documentIndex).dirty = 0
    Return -1

End Function


Private Function tiko_FindProcessDiskFile( _
    ByRef filename As Const String, _
    ByRef runState As TikoFindRunState _
) As Integer

    Dim As Integer documentIndex
    Dim As Integer fileEncoding
    Dim As Integer fileLineEnding
    Dim As Integer occurrences
    Dim As String errorText
    Dim As String fileText
    Dim As String changedText

    If filename = "" OrElse tiko_FindIsBinaryFilename(filename) <> 0 Then _
        Return 0
    runState.file_count += 1
    If runState.file_count > TIKO_FIND_MAX_FILES Then
        runState.output_truncated = -1
        Return 1
    End If

    documentIndex = tiko_FindOpenDocumentIndex(filename)
    If documentIndex >= 0 Then
        runState.max_replacement_bytes = TIKO_MAX_SOURCE_BYTES
        fileText = tiko_Documents(documentIndex).text
    Elseif tiko_FindReadFile( _
        filename, fileText, fileLineEnding, fileEncoding, errorText _
    ) = 0 Then
        runState.search_failed += 1
        Return 0
    Else
        runState.max_replacement_bytes = _
            TIKO_MAX_DECODED_SOURCE_FILE_BYTES
    End If

    runState.searched_file_count += 1
    occurrences = 0
    tiko_FindProcessText( _
        filename, fileText, runState.replace_all, changedText, occurrences, runState _
    )
    If occurrences <= 0 Then Return 0

    runState.match_count += occurrences
    If runState.replace_all <> 0 Then
        If documentIndex >= 0 Then
            Dim As String originalText = tiko_Documents(documentIndex).text
            If Len(changedText) > TIKO_MAX_SOURCE_BYTES Then
                runState.search_failed += 1
                Return 0
            End If

            If tiko_Documents(documentIndex).dirty = 0 AndAlso _
               tiko_Documents(documentIndex).path <> "" Then
                If tiko_FindSaveDocumentText( _
                    documentIndex, originalText, changedText, errorText _
                ) = 0 Then
                    runState.search_failed += 1
                    Return 0
                End If
            Else
                tiko_Documents(documentIndex).text = changedText
                tiko_Documents(documentIndex).dirty = IIf( _
                    changedText <> tiko_Documents(documentIndex).saved_text OrElse _
                    tiko_Documents(documentIndex).line_ending <> _
                        tiko_Documents(documentIndex).saved_line_ending OrElse _
                    tiko_Documents(documentIndex).file_encoding <> _
                        tiko_Documents(documentIndex).saved_file_encoding, _
                    -1, 0 _
                )
            End If

            tiko_AdjustBookmarks( _
                tiko_Documents(documentIndex), originalText, changedText _
            )
            tiko_Documents(documentIndex).cursor_pos = _
                tiko_ClampEditPosition( _
                    changedText, tiko_Documents(documentIndex).cursor_pos _
                )
            tiko_Documents(documentIndex).cursor_virtual_space = 0
            tiko_RebuildFoldPoints( _
                tiko_Documents(documentIndex), changedText _
            )
            tiko_FindDocumentChanged = -1
            If documentIndex = tiko_ActiveDocument Then _
                tiko_FindActiveDocumentChanged = -1
        Else
            Dim As String savedText = tiko_FindFormatFileText( _
                changedText, fileLineEnding, fileEncoding, errorText _
            )
            If errorText <> "" Then
                runState.search_failed += 1
                Return 0
            End If
            If Len(savedText) > TIKO_MAX_SOURCE_FILE_BYTES + 3 OrElse _
               tiko_SaveFile(filename, savedText, errorText) = 0 Then
                runState.search_failed += 1
                Return 0
            End If
        End If
        runState.replaced_file_count += 1
    End If

    Return occurrences

End Function


Private Function tiko_FindDirectoryEntry( _
    ByRef entryName As Const String, _
    ByVal attributes As UInteger, _
    ByVal context As Any Ptr _
) As Integer

    Dim As TikoFindRunState Ptr runState = Cast(TikoFindRunState Ptr, context)
    Dim As String entryPath

    If runState = 0 Then Return 1
    If (attributes And SYSTEM_FILE_ATTRIBUTE_DIRECTORY) <> 0 Then
        If tiko_FindFilesSettings.subfolders = 0 OrElse _
           (attributes And SYSTEM_FILE_ATTRIBUTE_REPARSE_POINT) <> 0 Then _
            Return 0
        If tiko_FindFilesDirectoryTail >= TIKO_FIND_MAX_DIRECTORIES Then
            runState->output_truncated = -1
            Return 1
        End If
        entryPath = tiko_FindJoinPath(runState->current_directory, entryName)
        If Len(entryPath) > TIKO_FIND_MAX_PATH_BYTES Then Return 0
        For queueIndex As Integer = 0 To tiko_FindFilesDirectoryTail - 1
            If LCase(tiko_FindFilesDirectoryQueue(queueIndex)) = _
               LCase(entryPath) Then Return 0
        Next queueIndex
        tiko_FindFilesDirectoryQueue(tiko_FindFilesDirectoryTail) = entryPath
        tiko_FindFilesDirectoryTail += 1
        Return 0
    End If

    If tiko_FindFilePatternMatches(entryName) = 0 Then Return 0
    entryPath = tiko_FindJoinPath(runState->current_directory, entryName)
    If Len(entryPath) > TIKO_FIND_MAX_PATH_BYTES Then Return 0
    tiko_FindProcessDiskFile(entryPath, runState[0])
    If runState->file_count >= TIKO_FIND_MAX_FILES Then Return 1
    Return 0

End Function


Private Function tiko_FindParseDirectFilePattern( _
    ByRef filePattern As Const String _
) As Integer

    If InStr(filePattern, "*") <> 0 OrElse InStr(filePattern, "?") <> 0 Then _
        Return -1
    If InStr(filePattern, "/") <> 0 OrElse _
       InStr(filePattern, Chr(92)) <> 0 OrElse _
       (Len(filePattern) >= 2 AndAlso Mid(filePattern, 2, 1) = ":") Then _
        Return -1
    Return 0

End Function


Private Sub tiko_FindInFolder(ByRef runState As TikoFindRunState)

    Dim As String directPath
    Dim As String searchFolder = Trim(tiko_FindFilesSettings.folder_path)

    If searchFolder = "" Then searchFolder = CurDir
    If system_IsDirectory(searchFolder) = 0 Then
        runState.folder_invalid = -1
        Return
    End If

    tiko_FindFilesDirectoryHead = 0
    tiko_FindFilesDirectoryTail = 0
    tiko_FindFilesDirectoryQueue(0) = searchFolder
    tiko_FindFilesDirectoryTail = 1

    For patternIndex As Integer = 0 To TIKO_FIND_MAX_PATTERNS - 1
        If tiko_FindFilesPatterns(patternIndex) = "" Then Exit For
        If tiko_FindParseDirectFilePattern( _
            tiko_FindFilesPatterns(patternIndex) _
        ) = 0 Then Continue For
        directPath = tiko_FindFilesPatterns(patternIndex)
        If tiko_FindPathIsAbsolute(directPath) = 0 Then _
            directPath = tiko_FindJoinPath(searchFolder, directPath)
        If tiko_FindOpenDocumentIndex(directPath) >= 0 OrElse _
           tiko_NativeFileExists(directPath) <> 0 Then _
            tiko_FindProcessDiskFile(directPath, runState)
    Next patternIndex

    While tiko_FindFilesDirectoryHead < tiko_FindFilesDirectoryTail
        If runState.file_count >= TIKO_FIND_MAX_FILES Then Exit While
        runState.current_directory = _
            tiko_FindFilesDirectoryQueue(tiko_FindFilesDirectoryHead)
        runState.directory_count += 1
        system_EnumerateDirectory( _
            runState.current_directory, SYSTEM_DIRECTORY_FILES, _
            @tiko_FindDirectoryEntry, @runState _
        )
        If tiko_FindFilesSettings.subfolders <> 0 Then
            system_EnumerateDirectory( _
                runState.current_directory, SYSTEM_DIRECTORY_FOLDERS, _
                @tiko_FindDirectoryEntry, @runState _
            )
        End If
        tiko_FindFilesDirectoryHead += 1
    Wend

    If tiko_FindFilesDirectoryTail >= TIKO_FIND_MAX_DIRECTORIES OrElse _
       runState.file_count >= TIKO_FIND_MAX_FILES Then _
        runState.output_truncated = -1

End Sub


Private Sub tiko_FindInSelectedDocuments( _
    ByRef runState As TikoFindRunState _
)

    Dim As Integer activeSelected
    Dim As Integer allOpenSelected
    Dim As Integer projectSelected

    activeSelected = tiko_FindFilesSettings.current_document
    allOpenSelected = tiko_FindFilesSettings.all_open_documents
    projectSelected = IIf( _
        tiko_ProjectActive <> 0 AndAlso _
        tiko_FindFilesSettings.current_project <> 0, -1, 0 _
    )

    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).is_missing <> 0 Then Continue For
        If activeSelected <> 0 AndAlso documentIndex = tiko_ActiveDocument Then
            ' The active document is in scope.
        Elseif allOpenSelected <> 0 AndAlso _
              tiko_Documents(documentIndex).tab_visible <> 0 Then
            ' This open tab is in scope.
        Elseif projectSelected <> 0 Then
            ' Every loaded project source is in scope, including hidden tabs.
        Else
            Continue For
        End If
        If tiko_Documents(documentIndex).path <> "" Then
            tiko_FindProcessDiskFile( _
                tiko_Documents(documentIndex).path, runState _
            )
        Else
            Dim As Integer occurrences
            Dim As String changedText
            runState.max_replacement_bytes = TIKO_MAX_SOURCE_BYTES
            runState.searched_file_count += 1
            tiko_FindProcessText( _
                tiko_Documents(documentIndex).title, _
                tiko_Documents(documentIndex).text, _
                runState.replace_all, changedText, occurrences, runState _
            )
            runState.match_count += occurrences
            If occurrences > 0 AndAlso runState.replace_all <> 0 Then
                Dim As String originalText = tiko_Documents(documentIndex).text
                If Len(changedText) <= TIKO_MAX_SOURCE_BYTES Then
                    tiko_Documents(documentIndex).text = changedText
                    tiko_Documents(documentIndex).dirty = IIf( _
                        changedText <> tiko_Documents(documentIndex).saved_text, _
                        -1, 0 _
                    )
                    tiko_AdjustBookmarks( _
                        tiko_Documents(documentIndex), originalText, changedText _
                    )
                    tiko_Documents(documentIndex).cursor_pos = _
                        tiko_ClampEditPosition( _
                            changedText, _
                            tiko_Documents(documentIndex).cursor_pos _
                        )
                    tiko_Documents(documentIndex).cursor_virtual_space = 0
                    tiko_RebuildFoldPoints( _
                        tiko_Documents(documentIndex), changedText _
                    )
                    tiko_FindDocumentChanged = -1
                    If documentIndex = tiko_ActiveDocument Then _
                        tiko_FindActiveDocumentChanged = -1
                    runState.replaced_file_count += 1
                Else
                    runState.search_failed += 1
                End If
            End If
        End If
    Next documentIndex

End Sub


Sub tiko_FindInFilesExecute(ByVal replaceAll As Integer)

    Dim As TikoFindRunState runState
    Dim As Integer docScopeSelected
    Dim As Integer patternCount

    tiko_CaptureActiveDocument
    runState.replace_all = replaceAll
    tiko_FindActiveDocumentChanged = 0
    tiko_FindDocumentChanged = 0
    For resultIndex As Integer = 0 To _
        tiko_SearchResultLocationCount - 1
        tiko_SearchResultLocations(resultIndex).filename = ""
        tiko_SearchResultLocations(resultIndex).source_path = ""
    Next resultIndex
    tiko_SearchResultLocationCount = 0
    tiko_SearchOutputLineCount = 0
    tiko_SearchNavigationTruncated = 0
    tiko_SearchOutput = ""
    runState.directory_count = 0
    runState.file_count = 0
    runState.searched_file_count = 0
    runState.match_count = 0
    runState.replaced_file_count = 0
    runState.output_truncated = 0
    runState.search_failed = 0
    runState.folder_invalid = 0
    runState.current_directory = ""
    docScopeSelected = IIf( _
        tiko_FindFilesSettings.current_document <> 0 OrElse _
        tiko_FindFilesSettings.all_open_documents <> 0 OrElse _
        (tiko_ProjectActive <> 0 AndAlso _
         tiko_FindFilesSettings.current_project <> 0), _
        -1, 0 _
    )

    If docScopeSelected <> 0 Then
        tiko_FindInSelectedDocuments(runState)
    Else
        patternCount = tiko_FindPatternCount( _
            tiko_FindFilesSettings.file_patterns _
        )
        If patternCount < 0 Then
            tiko_SetStatus("Use up to 64 file patterns without unmatched quotes")
            Return
        End If
        If patternCount = 0 Then
            tiko_SetStatus("Enter one or more file patterns")
            Return
        End If
        tiko_FindInFolder(runState)
    End If

    If runState.folder_invalid <> 0 Then
        tiko_SetStatus("Search folder does not exist: " & _
            tiko_FindFilesSettings.folder_path)
        Return
    End If

    If tiko_FindActiveDocumentChanged <> 0 AndAlso _
       tiko_ActiveDocument >= 0 AndAlso _
       tiko_ActiveDocument < tiko_DocumentCount Then
        tiko_DisplayDocument(tiko_ActiveDocument)
    End If
    If tiko_FindDocumentChanged <> 0 Then
        tiko_RefreshDocumentList
        tiko_UpdateWindowTitle
    End If

    If replaceAll = 0 Then
        If tiko_SearchOutput = "" Then
            tiko_SearchOutput = "No matches for " & _
                tiko_FindFilesSettings.find_text
        End If
        tiko_ShowOutputPage(2)
        tiko_ShowOutput = -1
        tiko_ResizeWidgets
        If runState.output_truncated <> 0 Then
            tiko_SetStatus("Search finished at the configured file or output limit")
        Elseif runState.searched_file_count = 0 Then
            tiko_SetStatus("No searchable files were found in the selected scope")
        Elseif runState.search_failed <> 0 Then
            tiko_SetStatus("Search complete, some files could not be read")
        Elseif tiko_SearchNavigationTruncated <> 0 Then
            tiko_SetStatus("Search complete, source navigation reached its limit")
        Else
            tiko_SetStatus("Search complete: " & _
                LTrim(Str(runState.match_count)) & " matching lines")
        End If
    Elseif runState.search_failed <> 0 Then
        tiko_SetStatus( _
            LTrim(Str(runState.match_count)) & " replacements found, " & _
            LTrim(Str(runState.search_failed)) & " files could not be replaced" _
        )
    Else
        tiko_SetStatus( _
            LTrim(Str(runState.match_count)) & " occurrences replaced in " & _
            LTrim(Str(runState.replaced_file_count)) & " files" _
        )
    End If

End Sub

' end of tiko_native_find.bi
