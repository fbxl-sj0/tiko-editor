/'
    Project: Tiko Editor Native Keyword Options
    --------------------------------------------

    File: tiko_native_keywords.bi

    Purpose:

        Load, edit, and apply Tiko's three user-maintained syntax keyword lists.

    Responsibilities:

        - load the shipped keyword defaults through the FreeBASIC runtime
        - build bounded case-insensitive lookup state that retains each
          keyword's legacy color group
        - edit FreeBASIC, Windows API, and extra keyword lists in omaGUI
        - keep dialog edits separate until the user accepts them

    This file intentionally does NOT contain:

        - FreeBASIC source tokenization or syntax colors
        - Windows controls or native platform text editors
        - compiler keyword discovery or compiler parsing
'/ 

#pragma once

' At most 150,000 one-character terms fit in three legacy-sized lists.
Const TIKO_KEYWORD_HASH_CAPACITY As Integer = 262144

Type TikoKeywordHashEntry
    As String keywordText
    As Integer listIndex
End Type

Type TikoKeywordOptionsData
    As Widget Ptr windowWidget
    As Widget Ptr categoryList
    As Widget Ptr keywordEditor
    As String workingLists(0 To TIKO_KEYWORD_LIST_COUNT - 1)
    As Integer activeList
    As Integer result
End Type

Dim Shared As TikoKeywordHashEntry _
    tiko_KeywordHash(0 To TIKO_KEYWORD_HASH_CAPACITY - 1)
Dim Shared As Integer tiko_KeywordHashUsedCount
Dim Shared As Integer tiko_KeywordHashUsed(0 To TIKO_KEYWORD_HASH_CAPACITY - 1)


Private Function tiko_KeywordPathSeparator() As String

#If Defined(__FB_WIN32__)
    Return Chr(92)
#Else
    Return "/"
#EndIf

End Function


Private Function tiko_KeywordJoinPath( _
    ByVal directoryName As String, ByVal childName As String _
) As String

    If directoryName = "" Then Return childName
    If childName = "" Then Return directoryName
    If Right(directoryName, 1) = "/" OrElse _
       Right(directoryName, 1) = Chr(92) Then _
        Return directoryName & childName
    Return directoryName & tiko_KeywordPathSeparator() & childName

End Function


Private Function tiko_KeywordBundledPath( _
    ByVal candidateIndex As Integer, ByVal filename As String _
) As String

    Dim As String baseDirectory

    Select Case candidateIndex
    Case 0
        baseDirectory = tiko_KeywordJoinPath(ExePath(), "..")
    Case 1
        baseDirectory = ExePath()
    Case Else
        baseDirectory = CurDir
    End Select

    baseDirectory = tiko_KeywordJoinPath(baseDirectory, "settings")
    baseDirectory = tiko_KeywordJoinPath(baseDirectory, "keywords")
    Return tiko_KeywordJoinPath(baseDirectory, filename)

End Function


Function tiko_NormalizeKeywordList(ByVal sourceText As String) As String

    Dim As Integer characterCode
    Dim As Integer outputPosition
    Dim As Integer pendingSpace
    Dim As String normalizedText

    If Len(sourceText) > TIKO_KEYWORD_LIST_MAX_BYTES Then Return ""
    normalizedText = Space(Len(sourceText))

    For charPosition As Integer = 1 To Len(sourceText)
        characterCode = Asc(Mid(sourceText, charPosition, 1))
        If characterCode <= 32 OrElse characterCode = 44 OrElse _
           characterCode = 127 Then
            If outputPosition > 0 Then pendingSpace = -1
            Continue For
        End If

        If pendingSpace <> 0 Then
            outputPosition += 1
            normalizedText[outputPosition - 1] = 32
            pendingSpace = 0
        End If
        outputPosition += 1
        normalizedText[outputPosition - 1] = characterCode
    Next charPosition

    Return Left(normalizedText, outputPosition)

End Function


Function tiko_KeywordListIsValid(ByVal keywordText As String) As Integer

    Dim As Integer termLength

    If Len(keywordText) > TIKO_KEYWORD_LIST_MAX_BYTES Then Return 0
    For charPosition As Integer = 1 To Len(keywordText) + 1
        If charPosition <= Len(keywordText) AndAlso _
           Mid(keywordText, charPosition, 1) <> " " Then
            termLength += 1
            If termLength > TIKO_KEYWORD_TERM_MAX_BYTES Then Return 0
        Else
            termLength = 0
        End If
    Next charPosition
    Return -1

End Function


Sub tiko_KeywordLoadDefaults()

    Dim As Integer fileEncoding
    Dim As Integer fileLineEnding
    Dim As String errorText
    Dim As String filename
    Dim As String keywordText

    For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
        Select Case listIndex
        Case 0: filename = "freebasic_keywords.txt"
        Case 1: filename = "winapi_keywords.txt"
        Case Else: filename = "extra_keywords.txt"
        End Select
        tiko_KeywordLists(listIndex) = ""

        For candidateIndex As Integer = 0 To 2
            If tiko_ReadFile( _
                tiko_KeywordBundledPath(candidateIndex, filename), _
                keywordText, errorText, fileEncoding, fileLineEnding _
            ) = 0 Then Continue For
            If Len(keywordText) > TIKO_KEYWORD_LIST_MAX_BYTES Then Continue For
            keywordText = tiko_NormalizeKeywordList(keywordText)
            If tiko_KeywordListIsValid(keywordText) <> 0 Then
                tiko_KeywordLists(listIndex) = keywordText
                Exit For
            End If
        Next candidateIndex
    Next listIndex

End Sub


Private Function tiko_KeywordHashValue(ByVal wordText As String) As ULong

    Dim As ULong hashValue = 2166136261UL

    wordText = LCase(wordText)
    For charPosition As Integer = 1 To Len(wordText)
        hashValue = hashValue Xor CULng(Asc(Mid(wordText, charPosition, 1)))
        hashValue *= 16777619UL
    Next charPosition
    Return hashValue

End Function


Private Sub tiko_KeywordInsert( _
    ByVal wordText As String, ByVal listIndex As Integer _
)

    Dim As ULong hashValue
    Dim As Integer hashIndex

    If listIndex < 0 OrElse listIndex >= TIKO_KEYWORD_LIST_COUNT Then Exit Sub
    If Len(wordText) = 0 OrElse _
       Len(wordText) > TIKO_KEYWORD_TERM_MAX_BYTES Then Exit Sub
    wordText = LCase(wordText)
    hashValue = tiko_KeywordHashValue(wordText)
    hashIndex = CInt(hashValue And (TIKO_KEYWORD_HASH_CAPACITY - 1))

    For probeIndex As Integer = 0 To TIKO_KEYWORD_HASH_CAPACITY - 1
        If tiko_KeywordHash(hashIndex).keywordText = "" Then
            tiko_KeywordHash(hashIndex).keywordText = wordText
            tiko_KeywordHash(hashIndex).listIndex = listIndex
            If tiko_KeywordHashUsedCount < TIKO_KEYWORD_HASH_CAPACITY Then
                tiko_KeywordHashUsed(tiko_KeywordHashUsedCount) = hashIndex
                tiko_KeywordHashUsedCount += 1
            End If
            Return
        End If
        ' The lists are inserted in order, so overlaps retain one stable group.
        If tiko_KeywordHash(hashIndex).keywordText = wordText Then Return
        hashIndex = (hashIndex + 1) And _
            (TIKO_KEYWORD_HASH_CAPACITY - 1)
    Next probeIndex

End Sub


Sub tiko_RebuildKeywordLookup()

    Dim As Integer characterCode
    Dim As Integer hashIndex
    Dim As Integer termStart
    Dim As String keywordText

    For usedIndex As Integer = 0 To tiko_KeywordHashUsedCount - 1
        hashIndex = tiko_KeywordHashUsed(usedIndex)
        tiko_KeywordHash(hashIndex).keywordText = ""
        tiko_KeywordHash(hashIndex).listIndex = -1
    Next usedIndex
    tiko_KeywordHashUsedCount = 0

    For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
        keywordText = tiko_NormalizeKeywordList(tiko_KeywordLists(listIndex))
        If tiko_KeywordListIsValid(keywordText) = 0 Then Continue For
        tiko_KeywordLists(listIndex) = keywordText
        termStart = 0
        For charPosition As Integer = 0 To Len(keywordText)
            If charPosition < Len(keywordText) Then
                characterCode = keywordText[charPosition]
            Else
                characterCode = 32
            End If
            If characterCode = 32 Then
                If charPosition > termStart Then
                    tiko_KeywordInsert(Mid( _
                        keywordText, termStart + 1, charPosition - termStart _
                    ), listIndex)
                End If
                termStart = charPosition + 1
            End If
        Next charPosition
    Next listIndex

End Sub


' Returns -1 for no match and the configured keyword-list index for a match.
Function tiko_KeywordCategory(ByVal wordText As String) As Integer

    Dim As Integer hashIndex
    Dim As String candidateText

    If Len(wordText) = 0 OrElse _
       Len(wordText) > TIKO_KEYWORD_TERM_MAX_BYTES Then Return -1
    candidateText = LCase(wordText)

    For suffixAttempt As Integer = 0 To 1
        If suffixAttempt <> 0 AndAlso Right(candidateText, 1) <> "$" Then _
            candidateText &= "$"
        hashIndex = CInt( _
            tiko_KeywordHashValue(candidateText) And _
            (TIKO_KEYWORD_HASH_CAPACITY - 1) _
        )
        For probeIndex As Integer = 0 To TIKO_KEYWORD_HASH_CAPACITY - 1
            If tiko_KeywordHash(hashIndex).keywordText = "" Then Exit For
            If tiko_KeywordHash(hashIndex).keywordText = candidateText Then _
                Return tiko_KeywordHash(hashIndex).listIndex
            hashIndex = (hashIndex + 1) And _
                (TIKO_KEYWORD_HASH_CAPACITY - 1)
        Next probeIndex
    Next suffixAttempt
    Return -1

End Function


' -------------------------------------------------------------------------
' Keyword list editor dialog
' -------------------------------------------------------------------------

Private Function tiko_KeywordOptionsRoot( _
    ByVal w As Widget Ptr _
) As Widget Ptr

    Dim As Widget Ptr current = w
    While current <> 0
        If current->parent = 0 Then Return current
        current = current->parent
    Wend
    Return 0

End Function


Private Sub tiko_KeywordOptionsDestroy(ByVal w As Widget Ptr)

    If w <> 0 AndAlso w->data <> 0 Then _
        Delete Cast(TikoKeywordOptionsData Ptr, w->data)

End Sub


Private Sub tiko_KeywordOptionsCancel(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_KeywordOptionsRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoKeywordOptionsData Ptr, root->data)->result = -1

End Sub


Private Sub tiko_KeywordOptionsAccept(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_KeywordOptionsRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoKeywordOptionsData Ptr, root->data)->result = 1

End Sub


Private Function tiko_KeywordOptionsCreate( _
    ByVal initialList As Integer _
) As Widget Ptr

    Dim As Integer dialogHeight = 520
    Dim As Integer dialogWidth = 700
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Widget Ptr childWidget
    Dim As Widget Ptr root = New Widget
    Dim As TikoKeywordOptionsData Ptr dialogData = _
        New TikoKeywordOptionsData

    If root = 0 OrElse dialogData = 0 Then
        If root <> 0 Then Delete root
        If dialogData <> 0 Then Delete dialogData
        Return 0
    End If

    backend_GetSize screenWidth, screenHeight
    If dialogWidth > screenWidth - 16 Then dialogWidth = screenWidth - 16
    If dialogHeight > screenHeight - 16 Then dialogHeight = screenHeight - 16
    If dialogWidth < 420 Then dialogWidth = 420
    If dialogHeight < 300 Then dialogHeight = 300

    root->name = "tiko_keyword_options_root"
    root->x = (screenWidth - dialogWidth) \ 2
    root->y = (screenHeight - dialogHeight) \ 2
    root->w = dialogWidth
    root->h = dialogHeight
    root->visible = -1
    root->enabled = -1
    root->data = dialogData
    root->destroy = @tiko_KeywordOptionsDestroy
    root->render = 0
    root->update = 0
    dialogData->result = 0
    If initialList < 0 OrElse initialList >= TIKO_KEYWORD_LIST_COUNT Then _
        initialList = 0
    dialogData->activeList = initialList

    For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
        dialogData->workingLists(listIndex) = tiko_KeywordLists(listIndex)
    Next listIndex

    gui_AddWidget(root)
    dialogData->windowWidget = tiko_CreateDialogWindow( _
        "tiko_keyword_options_window", _
        tiko_TranslateUI("Syntax Keyword Lists"), _
        0, 0, dialogWidth, dialogHeight _
    )
    If dialogData->windowWidget = 0 Then Goto create_failed
    subwindow_SetCloseHandler( _
        dialogData->windowWidget, @tiko_KeywordOptionsCancel _
    )
    gui_AddGeneratedWidget(dialogData->windowWidget)
    gui_SetParent(dialogData->windowWidget, root)

    childWidget = label_Create( _
        "tiko_keyword_options_description", _
        "Separate words with spaces, commas, or line breaks.", _
        16, 32, RGB(0, 0, 0) _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    dialogData->categoryList = listbox_Create( _
        "tiko_keyword_options_categories", 16, 60, 190, dialogHeight - 124 _
    )
    If dialogData->categoryList = 0 Then Goto create_failed
    gui_AddGeneratedWidget(dialogData->categoryList)
    gui_SetParent(dialogData->categoryList, dialogData->windowWidget)
    listbox_AddItem( _
        dialogData->categoryList, tiko_TranslateUI("FreeBASIC Keywords") _
    )
    listbox_AddItem( _
        dialogData->categoryList, tiko_TranslateUI("Windows API Keywords") _
    )
    listbox_AddItem( _
        dialogData->categoryList, tiko_TranslateUI("Extra Keywords") _
    )
    Cast(ListBoxData Ptr, dialogData->categoryList->data)->selected_index = _
        dialogData->activeList

    dialogData->keywordEditor = textbox_Create( _
        "tiko_keyword_options_editor", _
        dialogData->workingLists(dialogData->activeList), _
        214, 60, dialogWidth - 230, dialogHeight - 124, _
        -1, -1, TEXTBOX_SCROLLBAR_AUTO _
    )
    If dialogData->keywordEditor = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->keywordEditor, TIKO_KEYWORD_LIST_MAX_BYTES _
    )
    gui_AddGeneratedWidget(dialogData->keywordEditor)
    gui_SetParent(dialogData->keywordEditor, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_keyword_options_save", tiko_TranslateUI("OK"), _
        dialogWidth - 190, dialogHeight - 48, 78, 28, _
        @tiko_KeywordOptionsAccept _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_keyword_options_cancel", tiko_TranslateUI("Cancel"), _
        dialogWidth - 100, dialogHeight - 48, 78, 28, _
        @tiko_KeywordOptionsCancel _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    gui_SetCancelAction(gui_FindWidget("tiko_keyword_options_cancel"), -1)
    gui_SetModalRoot(root)
    gui_BringToFront(root)
    Return root

create_failed:
    gui_RemoveWidget(root->name)
    Return 0

End Function


Sub tiko_KeywordOptionsUpdate(ByVal dialogRoot As Widget Ptr)

    Dim As TikoKeywordOptionsData Ptr dialogData
    Dim As Integer selectedList
    Dim As TextBoxData Ptr textData

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Exit Sub
    dialogData = Cast(TikoKeywordOptionsData Ptr, dialogRoot->data)
    selectedList = listbox_GetSelectedIndex(dialogData->categoryList)
    If selectedList < 0 OrElse selectedList >= TIKO_KEYWORD_LIST_COUNT OrElse _
       selectedList = dialogData->activeList Then Exit Sub

    If dialogData->keywordEditor = 0 OrElse _
       dialogData->keywordEditor->data = 0 Then Exit Sub
    textData = Cast(TextBoxData Ptr, dialogData->keywordEditor->data)
    dialogData->workingLists(dialogData->activeList) = _
        tiko_NormalizeKeywordList(textData->text)
    If textbox_SetText( _
        dialogData->keywordEditor, dialogData->workingLists(selectedList), -1 _
    ) = 0 Then
        tiko_SetStatus("Could not switch keyword lists")
        Exit Sub
    End If
    dialogData->activeList = selectedList

End Sub


Sub tiko_OpenKeywordOptions(ByVal initialList As Integer)

    If tiko_ActiveDialog <> 0 Then Return
    tiko_ActiveDialog = tiko_KeywordOptionsCreate(initialList)
    If tiko_ActiveDialog = 0 Then
        tiko_SetStatus("Could not open Syntax Keyword Lists")
        Return
    End If
    tiko_ActiveDialogKind = TIKO_DIALOG_KEYWORD_LISTS

End Sub


Function tiko_KeywordOptionsGetResult( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return -1
    Return Cast(TikoKeywordOptionsData Ptr, dialogRoot->data)->result

End Function


Function tiko_KeywordOptionsCommit( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    Dim As TikoKeywordOptionsData Ptr dialogData
    Dim As TextBoxData Ptr textData
    Dim As String committedLists(0 To TIKO_KEYWORD_LIST_COUNT - 1)

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return 0
    dialogData = Cast(TikoKeywordOptionsData Ptr, dialogRoot->data)
    If dialogData->keywordEditor = 0 OrElse _
       dialogData->keywordEditor->data = 0 Then Return 0
    textData = Cast(TextBoxData Ptr, dialogData->keywordEditor->data)
    dialogData->workingLists(dialogData->activeList) = _
        tiko_NormalizeKeywordList(textData->text)

    For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
        committedLists(listIndex) = _
            tiko_NormalizeKeywordList(dialogData->workingLists(listIndex))
        If tiko_KeywordListIsValid(committedLists(listIndex)) = 0 Then
            tiko_SetStatus( _
                "Keyword terms must be 256 bytes or less; each list is limited to 100 KiB" _
            )
            Return 0
        End If
    Next listIndex

    For listIndex As Integer = 0 To TIKO_KEYWORD_LIST_COUNT - 1
        tiko_KeywordLists(listIndex) = committedLists(listIndex)
    Next listIndex
    tiko_RebuildKeywordLookup
    tiko_SaveNativeSettings
    tiko_SetStatus("Syntax keyword lists saved")
    Return -1

End Function

/' end of tiko_native_keywords.bi '/
