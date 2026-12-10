/'
    Project: Tiko Editor Native Language Page
    ------------------------------------------

    File: tiko_native_locale_page.bi

    Purpose:
        Reproduce the language selection and phrase-editing page with omaGUI.

    Responsibilities:
        - select or import a bounded catalog and create new user catalogs
        - edit phrases against the protected English source
        - save explicit edits or discard an unfinished working buffer
        - keep nested dialogs owned by Environment Options

    This file intentionally does NOT contain:
        - catalog decoding, serialization, or platform file APIs
        - global UI translation or font handling
'/

#pragma once

Type TikoLocalePageData
    As Widget Ptr owner, groupWidget, phraseGroup, phraseList, englishText, translatedText
    As Widget Ptr englishLabel, translatedLabel, statusLabel
    As Widget Ptr selectButton, newButton, editButton, deleteButton
    As Widget Ptr browseDialog, nameDialog, deleteDialog
    As String filename
    As String phrases(0 To TIKO_LOCALE_ENTRY_COUNT - 1)
    As Integer phraseKeys(0 To TIKO_LOCALE_ENTRY_COUNT - 1)
    As Integer phraseCount, currentPhrase = -1
    As Integer editing, newFile, dirty
End Type

Type TikoLocaleNameDialogData
    As Widget Ptr windowWidget, filenameText, statusLabel
    As Integer result
End Type

Declare Sub tiko_LocalePageUpdate(ByVal w As Widget Ptr)
Declare Function tiko_LocalePageSave(ByVal page As Widget Ptr) As Integer

Private Sub tiko_LocalePageDestroy(ByVal w As Widget Ptr)
    If w->data <> 0 Then Delete Cast(TikoLocalePageData Ptr, w->data)
End Sub

Private Function tiko_LocalePageRoot(ByVal w As Widget Ptr) As Widget Ptr
    Dim As Widget Ptr current = w
    While current <> 0
        If current->destroy = @tiko_LocalePageDestroy Then Return current
        current = current->parent
    Wend
    Return 0
End Function

Private Sub tiko_LocalePageStatus(ByVal d As TikoLocalePageData Ptr, ByVal message As String)
    Cast(LabelData Ptr, d->statusLabel->data)->text = tiko_TranslateUI(message)
End Sub

Private Sub tiko_LocalePageStorePhrase(ByVal d As TikoLocalePageData Ptr)
    If d->editing = 0 OrElse d->currentPhrase < 0 OrElse d->currentPhrase >= d->phraseCount Then Exit Sub
    Dim As Integer keyIndex = d->phraseKeys(d->currentPhrase)
    Dim As String editedText = Cast(TextBoxData Ptr, d->translatedText->data)->text
    If editedText <> d->phrases(keyIndex) Then
        d->phrases(keyIndex) = editedText
        d->dirty = -1
    End If
End Sub

Private Sub tiko_LocalePageSetEditing(ByVal d As TikoLocalePageData Ptr, ByVal editing As Integer)
    d->editing = IIf(editing <> 0 AndAlso tiko_LocaleIsEnglish(d->filename) = 0, -1, 0)
    d->phraseGroup->visible = d->editing
    d->phraseList->visible = d->editing
    d->englishText->visible = d->editing : d->translatedText->visible = d->editing
    d->englishLabel->visible = d->editing : d->translatedLabel->visible = d->editing
    d->selectButton->enabled = IIf(d->editing = 0, -1, 0)
    d->newButton->enabled = IIf(d->editing = 0, -1, 0)
    d->editButton->enabled = IIf(tiko_LocaleIsEnglish(d->filename) = 0, -1, 0)
    d->deleteButton->enabled = 0
    If d->editing = 0 Then
        Dim As String userPath = tiko_LocaleUserPath(d->filename)
        If userPath <> "" AndAlso tiko_NativeFileExists(userPath) <> 0 Then d->deleteButton->enabled = -1
    End If
    Cast(ButtonData Ptr, d->editButton->data)->text = tiko_TranslateUI(IIf(d->editing <> 0, "Save", "Edit"))
    Cast(TikoDialogGroupData Ptr, d->groupWidget->data)->caption = d->filename
    Cast(LabelData Ptr, d->translatedLabel->data)->text = Left(d->filename, Len(d->filename) - 5)
End Sub

Private Sub tiko_LocalePageLoadPhrase(ByVal d As TikoLocalePageData Ptr, ByVal selectedIndex As Integer)
    d->currentPhrase = selectedIndex
    If selectedIndex < 0 OrElse selectedIndex >= d->phraseCount Then
        textbox_SetText(d->englishText, "", -1)
        textbox_SetText(d->translatedText, "", -1)
        Exit Sub
    End If
    Dim As Integer keyIndex = d->phraseKeys(selectedIndex)
    textbox_SetText(d->englishText, tiko_EnglishLocale(keyIndex), -1)
    textbox_SetText(d->translatedText, d->phrases(keyIndex), -1)
End Sub

Private Sub tiko_LocalePageSelect(ByVal w As Widget Ptr)
    Dim As Widget Ptr page = tiko_LocalePageRoot(w)
    If page = 0 Then Exit Sub
    Dim As TikoLocalePageData Ptr d = page->data
    If d->editing <> 0 OrElse d->browseDialog <> 0 Then Exit Sub
    Dim As String initialDirectory = tiko_LocaleUserDirectory()
    If system_IsDirectory(initialDirectory) = 0 Then initialDirectory = tiko_LocaleCandidateDirectory(2)
    d->browseDialog = tiko_DialogBrowseFile(d->owner, initialDirectory)
End Sub

Private Function tiko_LocalePageAdd(ByVal child As Widget Ptr, ByVal parent As Widget Ptr) As Integer
    If child = 0 OrElse parent = 0 Then Return 0
    gui_AddGeneratedWidget(child)
    gui_SetParent(child, parent)
    Return -1
End Function


Private Sub tiko_LocaleNameDestroy(ByVal w As Widget Ptr)
    If w->data <> 0 Then Delete Cast(TikoLocaleNameDialogData Ptr, w->data)
End Sub

Private Function tiko_LocaleNameRoot(ByVal w As Widget Ptr) As Widget Ptr
    While w <> 0
        If w->destroy = @tiko_LocaleNameDestroy Then Return w
        w = w->parent
    Wend
    Return 0
End Function

Private Sub tiko_LocaleNameAccept(ByVal w As Widget Ptr)
    Dim As Widget Ptr root = tiko_LocaleNameRoot(w)
    If root <> 0 Then Cast(TikoLocaleNameDialogData Ptr, root->data)->result = 1
End Sub

Private Sub tiko_LocaleNameCancel(ByVal w As Widget Ptr)
    Dim As Widget Ptr root = tiko_LocaleNameRoot(w)
    If root <> 0 Then Cast(TikoLocaleNameDialogData Ptr, root->data)->result = -1
End Sub

Private Sub tiko_LocalePageNew(ByVal w As Widget Ptr)
    Dim As Widget Ptr page = tiko_LocalePageRoot(w)
    If page = 0 Then Exit Sub
    Dim As TikoLocalePageData Ptr d = page->data
    If d->editing <> 0 OrElse d->nameDialog <> 0 Then Exit Sub
    Dim As Integer screenWidth, screenHeight
    backend_GetSize screenWidth, screenHeight
    Dim As Widget Ptr root = New Widget
    Dim As TikoLocaleNameDialogData Ptr nameData = New TikoLocaleNameDialogData
    Dim As Widget Ptr child
    If root = 0 OrElse nameData = 0 Then
        If root <> 0 Then Delete root
        If nameData <> 0 Then Delete nameData
        Return
    End If
    root->name = "tiko_locale_new_root"
    root->x = (screenWidth - 420) \ 2 - d->owner->ax
    root->y = (screenHeight - 154) \ 2 - d->owner->ay
    root->w = 420 : root->h = 154
    root->visible = -1 : root->enabled = -1
    root->data = nameData : root->destroy = @tiko_LocaleNameDestroy
    d->nameDialog = root
    gui_AddWidget(root)
    gui_SetParent(root, d->owner)
    nameData->windowWidget = tiko_CreateDialogWindow("tiko_locale_new_window", tiko_TranslateUI("New Language File"), 0, 0, 420, 154)
    If nameData->windowWidget = 0 Then
        d->nameDialog = 0
        gui_RemoveWidget(root->name)
        Return
    End If
    If tiko_LocalePageAdd(nameData->windowWidget, root) = 0 Then _
        Goto create_failed
    subwindow_SetCloseHandler(nameData->windowWidget, @tiko_LocaleNameCancel)
    child = label_Create("tiko_locale_new_label", tiko_TranslateUI("Language filename (*.lang)"), 16, 38)
    If tiko_LocalePageAdd(child, nameData->windowWidget) = 0 Then Goto create_failed
    nameData->filenameText = textbox_Create("tiko_locale_new_filename", "new_language.lang", 16, 58, 388, 24, 0, 0, TEXTBOX_SCROLLBAR_NONE)
    If tiko_LocalePageAdd(nameData->filenameText, nameData->windowWidget) = 0 Then Goto create_failed
    textbox_SetMaxTextBytes(nameData->filenameText, TIKO_LOCALE_FILENAME_MAX_BYTES)
    nameData->statusLabel = label_Create("tiko_locale_new_status", "", 16, 86, RGB(140, 0, 0))
    If tiko_LocalePageAdd(nameData->statusLabel, nameData->windowWidget) = 0 Then Goto create_failed
    child = button_Create("tiko_locale_new_create", tiko_TranslateUI("Create"), 244, 108, 72, 26, @tiko_LocaleNameAccept)
    If tiko_LocalePageAdd(child, nameData->windowWidget) = 0 Then Goto create_failed
    button_SetDefault(child, -1)
    child = button_Create("tiko_locale_new_cancel", tiko_TranslateUI("Cancel"), 328, 108, 72, 26, @tiko_LocaleNameCancel)
    If tiko_LocalePageAdd(child, nameData->windowWidget) = 0 Then Goto create_failed
    gui_SetCancelAction(gui_FindWidget("tiko_locale_new_cancel"), -1)
    gui_SetModalRoot(root)
    gui_BringToFront(root)
    gui_SetFocus(nameData->filenameText)
    Return
create_failed:
    d->nameDialog = 0
    gui_RemoveWidget(root->name)
End Sub

Private Sub tiko_LocalePageEdit(ByVal w As Widget Ptr)
    Dim As Widget Ptr page = tiko_LocalePageRoot(w)
    If page = 0 Then Exit Sub
    Dim As TikoLocalePageData Ptr d = page->data
    If tiko_LocaleIsEnglish(d->filename) <> 0 Then Exit Sub
    If d->editing <> 0 Then
        If tiko_LocalePageSave(page) <> 0 Then
            tiko_LocalePageSetEditing(d, 0)
            tiko_LocalePageStatus(d, "Language file saved. Restart to apply")
        End If
        Exit Sub
    End If
    tiko_LocalePageSetEditing(d, -1)
    Cast(ListBoxData Ptr, d->phraseList->data)->selected_index = 0
    tiko_LocalePageLoadPhrase(d, 0)
    gui_SetFocus(d->translatedText)
End Sub

Private Sub tiko_LocalePageDelete(ByVal w As Widget Ptr)
    Dim As Widget Ptr page = tiko_LocalePageRoot(w)
    If page = 0 Then Exit Sub
    Dim As TikoLocalePageData Ptr d = page->data
    Dim As String userPath = tiko_LocaleUserPath(d->filename)
    If d->editing <> 0 OrElse userPath = "" OrElse tiko_NativeFileExists(userPath) = 0 Then Exit Sub
    Dim As Integer screenWidth, screenHeight
    backend_GetSize screenWidth, screenHeight
    d->deleteDialog = confirmdialog_Create("tiko_locale_delete", tiko_TranslateUI("Delete Language File"), _
        tiko_TranslateUI("Delete") & " " & d->filename & "?", _
        (screenWidth - 400) \ 2 - d->owner->ax, (screenHeight - 150) \ 2 - d->owner->ay, tiko_TranslateUI("Delete"))
    If d->deleteDialog = 0 Then Exit Sub
    confirmdialog_SetDialogStyle(d->deleteDialog)
    gui_AddWidget(d->deleteDialog)
    gui_SetParent(d->deleteDialog, d->owner)
    gui_BringToFront(d->deleteDialog)
End Sub

Private Function tiko_LocalePageCreate(ByVal parent As Widget Ptr, ByVal pageWidth As Integer, ByVal pageHeight As Integer) As Widget Ptr
    Dim As Widget Ptr page = New Widget
    Dim As TikoLocalePageData Ptr d = New TikoLocalePageData
    Dim As Widget Ptr child
    If page = 0 OrElse d = 0 Then
        If page <> 0 Then Delete page
        If d <> 0 Then Delete d
        Return 0
    End If
    page->name = "tiko_locale_page"
    page->x = 8 : page->y = 40 : page->w = pageWidth - 16 : page->h = pageHeight - 42
    page->visible = -1 : page->enabled = -1
    page->data = d : page->destroy = @tiko_LocalePageDestroy : page->update = @tiko_LocalePageUpdate
    gui_AddGeneratedWidget(page)
    gui_SetParent(page, parent)
    d->owner = parent
    While d->owner->parent <> 0
        d->owner = d->owner->parent
    Wend
    d->filename = tiko_LanguageFile
    If tiko_LocaleLoadCatalog(d->filename, d->phrases()) = 0 Then d->filename = "english.lang"
    d->groupWidget = tiko_CreateDialogGroup(page, "tiko_locale_file_group", d->filename, 0, 0, page->w, 58, RGB(0, 0, 128))
    d->phraseGroup = tiko_CreateDialogGroup(page, "tiko_locale_phrase_group", tiko_TranslateUI("Phrases"), 0, 58, page->w, 288)
    If d->groupWidget = 0 OrElse d->phraseGroup = 0 Then Goto create_failed
    d->selectButton = button_Create("tiko_locale_select", tiko_TranslateUI("Select"), 40, 22, 75, 26, @tiko_LocalePageSelect)
    If tiko_LocalePageAdd(d->selectButton, page) = 0 Then Goto create_failed
    d->newButton = button_Create("tiko_locale_new", tiko_TranslateUI("New File"), 117, 22, 75, 26, @tiko_LocalePageNew)
    If tiko_LocalePageAdd(d->newButton, page) = 0 Then Goto create_failed
    d->editButton = button_Create("tiko_locale_edit", tiko_TranslateUI("Edit"), 194, 22, 75, 26, @tiko_LocalePageEdit)
    If tiko_LocalePageAdd(d->editButton, page) = 0 Then Goto create_failed
    d->deleteButton = button_Create("tiko_locale_delete_button", tiko_TranslateUI("Delete"), 271, 22, 75, 26, @tiko_LocalePageDelete)
    If tiko_LocalePageAdd(d->deleteButton, page) = 0 Then Goto create_failed
    d->phraseList = listbox_Create("tiko_locale_phrases", 8, 78, page->w - 16, 160)
    If tiko_LocalePageAdd(d->phraseList, page) = 0 Then Goto create_failed
    listbox_SetColumn(d->phraseList, 0, tiko_TranslateUI("Index"), 52)
    listbox_SetColumn(d->phraseList, 1, tiko_TranslateUI("English Phrase"), page->w - 84)
    For keyIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
        If tiko_EnglishLocale(keyIndex) = "" Then Continue For
        d->phraseKeys(d->phraseCount) = keyIndex
        d->phraseCount += 1
        listbox_AddItem(d->phraseList, Right("00000" & LTrim(Str(keyIndex)), 5) & Chr(9) & tiko_EnglishLocale(keyIndex))
    Next keyIndex
    d->englishLabel = label_Create("tiko_locale_english_label", tiko_TranslateUI("English"), 8, 246)
    If tiko_LocalePageAdd(d->englishLabel, page) = 0 Then Goto create_failed
    d->translatedLabel = label_Create("tiko_locale_translated_label", "", 8, 292)
    If tiko_LocalePageAdd(d->translatedLabel, page) = 0 Then Goto create_failed
    d->englishText = textbox_Create("tiko_locale_english", "", 8, 264, page->w - 16, 24, 0, 0, TEXTBOX_SCROLLBAR_NONE)
    If tiko_LocalePageAdd(d->englishText, page) = 0 Then Goto create_failed
    d->translatedText = textbox_Create("tiko_locale_translation", "", 8, 310, page->w - 16, 24, 0, 0, TEXTBOX_SCROLLBAR_NONE)
    If tiko_LocalePageAdd(d->translatedText, page) = 0 Then Goto create_failed
    d->statusLabel = label_Create("tiko_locale_status", "", 8, 350, RGB(80, 80, 80))
    If tiko_LocalePageAdd(d->statusLabel, page) = 0 Then Goto create_failed
    textbox_SetReadOnly(d->englishText, -1)
    textbox_SetMaxTextBytes(d->translatedText, TIKO_LOCALE_PHRASE_MAX_BYTES)
    tiko_LocalePageSetEditing(d, 0)
    Return page
create_failed:
    gui_RemoveWidget(page->name)
    Return 0
End Function

Private Sub tiko_LocalePageRestoreOwner(ByVal d As TikoLocalePageData Ptr)
    gui_SetModalRoot(d->owner)
    gui_BringToFront(d->owner)
    gui_SetFocus(d->selectButton)
End Sub

Private Function tiko_LocalePageFinishDialogs(ByVal page As Widget Ptr) As Integer
    Dim As TikoLocalePageData Ptr d = page->data
    Dim As String errorText
    If d->browseDialog <> 0 Then
        Dim As Integer browseResult = filedialog_GetResultState(d->browseDialog)
        If browseResult = 0 Then Return 0
        Dim As String sourcePath = filedialog_GetSelectedFile(d->browseDialog)
        Dim As String browseName = d->browseDialog->name
        d->browseDialog = 0
        gui_RemoveWidget(browseName)
        tiko_LocalePageRestoreOwner(d)
        If browseResult > 0 Then
            Dim As Integer lastSeparator = InStrRev(sourcePath, "/")
            If InStrRev(sourcePath, Chr(92)) > lastSeparator Then lastSeparator = InStrRev(sourcePath, Chr(92))
            Dim As String filename = tiko_LocaleCanonicalFilename(Mid(sourcePath, lastSeparator + 1))
            Dim As String loadedPhrases(0 To TIKO_LOCALE_ENTRY_COUNT - 1)
            If tiko_LanguageFilenameIsValid(filename) = 0 OrElse tiko_LocaleReadCatalog(sourcePath, loadedPhrases()) = 0 Then
                tiko_LocalePageStatus(d, "Select a valid UTF-16 language catalog")
            Else
                For keyIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
                    d->phrases(keyIndex) = loadedPhrases(keyIndex)
                Next keyIndex
                d->filename = filename
                d->newFile = 0 : d->dirty = 0
                ' External selections become user-owned copies on OK. A
                ' shipped selection keeps its original read-only source path.
                Dim As String knownPath = tiko_LocaleCatalogPath(filename)
                If tiko_LocaleIsEnglish(filename) <> 0 Then
                    tiko_LocaleLoadCatalog(filename, d->phrases())
                ElseIf knownPath = "" OrElse tiko_CompilerPathSame(tiko_CompilerAbsolutePath(knownPath), sourcePath) = 0 Then
                    d->dirty = -1
                End If
                tiko_LocalePageSetEditing(d, 0)
                tiko_LocalePageStatus(d, "Restart to apply")
            End If
        End If
    End If
    If d->nameDialog <> 0 Then
        Dim As TikoLocaleNameDialogData Ptr nameData = d->nameDialog->data
        If nameData->result = 0 Then Return 0
        Dim As String filename = Trim(Cast(TextBoxData Ptr, nameData->filenameText->data)->text)
        If nameData->result > 0 Then
            If Right(LCase(filename), 5) <> ".lang" Then filename &= ".lang"
            filename = tiko_LocaleCanonicalFilename(filename)
            If tiko_LanguageFilenameIsValid(filename) = 0 OrElse tiko_LocaleIsEnglish(filename) <> 0 OrElse _
               tiko_LocaleCatalogPath(filename) <> "" Then
                nameData->result = 0
                Cast(LabelData Ptr, nameData->statusLabel->data)->text = tiko_TranslateUI("Choose a new language filename")
                tiko_LocalePageStatus(d, "Choose a new language filename")
                Return 0
            End If
        End If
        Dim As Integer accepted = nameData->result
        Dim As String dialogName = d->nameDialog->name
        d->nameDialog = 0
        gui_RemoveWidget(dialogName)
        tiko_LocalePageRestoreOwner(d)
        If accepted > 0 Then
            d->filename = filename : d->newFile = -1 : d->dirty = -1
            For keyIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
                d->phrases(keyIndex) = ""
            Next keyIndex
            tiko_LocalePageSetEditing(d, -1)
            Cast(ListBoxData Ptr, d->phraseList->data)->selected_index = 0
            tiko_LocalePageLoadPhrase(d, 0)
            gui_SetFocus(d->translatedText)
        End If
    End If
    If d->deleteDialog <> 0 Then
        Dim As Integer deleteResult = confirmdialog_GetResultState(d->deleteDialog)
        If deleteResult = 0 Then Return 0
        Dim As String dialogName = d->deleteDialog->name
        d->deleteDialog = 0
        gui_RemoveWidget(dialogName)
        tiko_LocalePageRestoreOwner(d)
        If deleteResult > 0 Then
            If tiko_LocaleDeleteCatalog(d->filename, errorText) = 0 Then
                tiko_LocalePageStatus(d, errorText)
            Else
                If LCase(tiko_LanguageFile) = LCase(d->filename) Then
                    tiko_LanguageFile = "english.lang"
                    tiko_SaveNativeSettings
                End If
                d->filename = "english.lang" : d->dirty = 0 : d->newFile = 0
                tiko_LocalePageSetEditing(d, 0)
                tiko_LocalePageStatus(d, "Language file deleted")
            End If
        End If
    End If
    Return -1
End Function

Sub tiko_LocalePageUpdate(ByVal w As Widget Ptr)
    If w = 0 OrElse w->data = 0 Then Exit Sub
    Dim As TikoLocalePageData Ptr d = w->data
    tiko_LocalePageStorePhrase(d)
    Dim As Integer selectedIndex = listbox_GetSelectedIndex(d->phraseList)
    If d->editing <> 0 AndAlso selectedIndex <> d->currentPhrase Then tiko_LocalePageLoadPhrase(d, selectedIndex)
End Sub

Function tiko_LocalePageSave(ByVal page As Widget Ptr) As Integer
    If page = 0 OrElse page->data = 0 Then Return 0
    Dim As TikoLocalePageData Ptr d = page->data
    tiko_LocalePageStorePhrase(d)
    If d->dirty = 0 Then Return -1
    Dim As String errorText
    If tiko_LocaleSaveCatalog(d->filename, d->phrases(), d->newFile, errorText) = 0 Then
        tiko_LocalePageStatus(d, errorText)
        tiko_SetStatus(errorText)
        Return 0
    End If
    d->dirty = 0 : d->newFile = 0
    Return -1
End Function

' end of tiko_native_locale_page.bi
