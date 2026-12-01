/'
    Project: Tiko Editor Native Explorer Categories
    ------------------------------------------------

    File: tiko_native_categories.bi

    Purpose:

        Load, edit, and apply the file type categories used by Tiko's Explorer.

    Responsibilities:

        - preserve legacy file type identifiers and category ordering
        - persist bounded category definitions in native editor settings
        - edit category identifiers and descriptions with omaGUI widgets

    This file intentionally does NOT contain:

        - project file parsing or compilation rules
        - generic Explorer drawing and pointer handling
        - operating system configuration APIs
'/ 

#pragma once

Const TIKO_EXPLORER_CATEGORY_ID_LIMIT As Integer = 64
Const TIKO_EXPLORER_CATEGORY_NAME_LIMIT As Integer = 128
Const TIKO_EXPLORER_CATEGORY_TEXT_LIMIT As Integer = 8192

Type TikoExplorerCategory
    As String fileTypeId
    As String description
End Type

Type TikoExplorerCategoriesDialogData
    As Widget Ptr windowWidget
    As Widget Ptr definitionsBox
    As Integer result
End Type

Dim Shared As TikoExplorerCategory tiko_ExplorerCategories( _
    0 To TIKO_MAX_EXPLORER_CATEGORIES - 1 _
)
Dim Shared As Integer tiko_ExplorerCategoryCount
Dim Shared As Integer tiko_ExplorerCategoryConfigSeen
Dim Shared As Integer tiko_ExplorerCategoryConfigInvalid
Dim Shared As Integer tiko_ExplorerCategoryExpectedCount
Dim Shared As Integer tiko_ExplorerCategoryRowsSeen( _
    0 To TIKO_MAX_EXPLORER_CATEGORIES - 1 _
)


Sub tiko_ResetExplorerCategories()

    For categoryIndex As Integer = 0 To TIKO_MAX_EXPLORER_CATEGORIES - 1
        tiko_ExplorerCategories(categoryIndex).fileTypeId = ""
        tiko_ExplorerCategories(categoryIndex).description = ""
    Next categoryIndex

    tiko_ExplorerCategories(0).fileTypeId = "0"
    tiko_ExplorerCategories(0).description = "Files"
    tiko_ExplorerCategories(1).fileTypeId = "1"
    tiko_ExplorerCategories(1).description = "Main"
    tiko_ExplorerCategories(2).fileTypeId = "4"
    tiko_ExplorerCategories(2).description = "Resource"
    tiko_ExplorerCategories(3).fileTypeId = "5"
    tiko_ExplorerCategories(3).description = "Header"
    tiko_ExplorerCategories(4).fileTypeId = "2"
    tiko_ExplorerCategories(4).description = "Module"
    tiko_ExplorerCategories(5).fileTypeId = "3"
    tiko_ExplorerCategories(5).description = "Normal"
    tiko_ExplorerCategoryCount = 6

End Sub


Function tiko_ExplorerCategoryFind(ByRef fileTypeId As Const String) As Integer

    If fileTypeId = "" Then Return -1
    For categoryIndex As Integer = 0 To tiko_ExplorerCategoryCount - 1
        If LCase(tiko_ExplorerCategories(categoryIndex).fileTypeId) = _
           LCase(fileTypeId) Then Return categoryIndex
    Next categoryIndex
    Return -1

End Function


Function tiko_ExplorerCategoryIdValid( _
    ByRef fileTypeId As Const String _
) As Integer

    Dim As Integer characterCode

    If Len(fileTypeId) < 1 OrElse _
       Len(fileTypeId) > TIKO_EXPLORER_CATEGORY_ID_LIMIT OrElse _
       Trim(fileTypeId) <> fileTypeId Then Return 0
    For charPosition As Integer = 1 To Len(fileTypeId)
        characterCode = Asc(Mid(fileTypeId, charPosition, 1))
        If characterCode < 33 OrElse characterCode = 127 OrElse _
           characterCode = Asc("|") Then Return 0
    Next charPosition
    Return -1

End Function


Function tiko_ExplorerCategoryNameValid( _
    ByRef description As Const String _
) As Integer

    Dim As Integer characterCode

    If Len(description) < 1 OrElse _
       Len(description) > TIKO_EXPLORER_CATEGORY_NAME_LIMIT OrElse _
       Trim(description) <> description Then Return 0
    For charPosition As Integer = 1 To Len(description)
        characterCode = Asc(Mid(description, charPosition, 1))
        If characterCode < 32 OrElse characterCode = 127 OrElse _
           characterCode = Asc("|") Then Return 0
    Next charPosition
    Return -1

End Function


Function tiko_ExplorerCategoriesValid( _
    categories() As TikoExplorerCategory, _
    ByVal categoryCount As Integer _
) As Integer

    If categoryCount < 1 OrElse _
       categoryCount > TIKO_MAX_EXPLORER_CATEGORIES Then Return 0
    If categories(0).fileTypeId <> "0" Then Return 0

    For categoryIndex As Integer = 0 To categoryCount - 1
        If tiko_ExplorerCategoryIdValid( _
            categories(categoryIndex).fileTypeId _
        ) = 0 OrElse tiko_ExplorerCategoryNameValid( _
            categories(categoryIndex).description _
        ) = 0 Then Return 0
        For previousIndex As Integer = 0 To categoryIndex - 1
            If LCase(categories(previousIndex).fileTypeId) = _
               LCase(categories(categoryIndex).fileTypeId) Then Return 0
        Next previousIndex
    Next categoryIndex
    Return -1

End Function


Function tiko_DocumentFileTypeId(ByVal documentIndex As Integer) As String

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then _
        Return "0"
    If tiko_Documents(documentIndex).file_type_id <> "" Then _
        Return tiko_Documents(documentIndex).file_type_id
    Return LTrim(Str(tiko_Documents(documentIndex).file_type))

End Function


Sub tiko_ResetExplorerCategoryExpansion(ByVal projectMode As Integer)

    For categoryIndex As Integer = 0 To TIKO_MAX_EXPLORER_CATEGORIES - 1
        tiko_CategoryExpanded(categoryIndex) = 0
    Next categoryIndex

    If projectMode = 0 Then
        tiko_CategoryExpanded(0) = -1
        Return
    End If

    For categoryIndex As Integer = 1 To tiko_ExplorerCategoryCount - 1
        Select Case tiko_ExplorerCategories(categoryIndex).fileTypeId
        Case "2", "5"
            tiko_CategoryExpanded(categoryIndex) = 0
        Case Else
            tiko_CategoryExpanded(categoryIndex) = -1
        End Select
    Next categoryIndex

End Sub


Private Function tiko_ExplorerCategoryHexEncode( _
    ByRef sourceText As Const String _
) As String

    Dim As String encodedText
    Dim As String byteHex

    For charPosition As Integer = 1 To Len(sourceText)
        byteHex = Hex(Asc(Mid(sourceText, charPosition, 1)))
        If Len(byteHex) < 2 Then byteHex = "0" & byteHex
        encodedText &= byteHex
    Next charPosition
    Return encodedText

End Function


Private Function tiko_ExplorerCategoryHexDecode( _
    ByRef encodedText As Const String, ByVal maximumBytes As Integer, _
    ByRef isValid As Integer _
) As String

    Const HEX_DIGITS As String = "0123456789ABCDEF"
    Dim As Integer highNibble
    Dim As Integer lowNibble
    Dim As Integer highIndex
    Dim As Integer lowIndex
    Dim As String decodedText

    isValid = 0
    If Len(encodedText) Mod 2 <> 0 OrElse _
       Len(encodedText) > maximumBytes * 2 Then Return ""
    For charPosition As Integer = 1 To Len(encodedText) Step 2
        highIndex = InStr(HEX_DIGITS, UCase(Mid(encodedText, charPosition, 1)))
        lowIndex = InStr( _
            HEX_DIGITS, UCase(Mid(encodedText, charPosition + 1, 1)) _
        )
        If highIndex = 0 OrElse lowIndex = 0 Then Return ""
        highNibble = highIndex - 1
        lowNibble = lowIndex - 1
        decodedText &= Chr(highNibble * 16 + lowNibble)
    Next charPosition
    isValid = -1
    Return decodedText

End Function


Function tiko_AppendNativeExplorerCategorySettings( _
    ByRef settingsText As String _
) As Integer

    If tiko_ExplorerCategoriesValid( _
        tiko_ExplorerCategories(), tiko_ExplorerCategoryCount _
    ) = 0 Then Return 0
    settingsText &= "ExplorerCategoryCount=" & _
        LTrim(Str(tiko_ExplorerCategoryCount)) & Chr(10)
    For categoryIndex As Integer = 0 To tiko_ExplorerCategoryCount - 1
        settingsText &= "ExplorerCategory_" & _
            Right("0" & LTrim(Str(categoryIndex)), 2) & "=" & _
            tiko_ExplorerCategoryHexEncode( _
                tiko_ExplorerCategories(categoryIndex).fileTypeId _
            ) & "|" & tiko_ExplorerCategoryHexEncode( _
                tiko_ExplorerCategories(categoryIndex).description _
            ) & Chr(10)
    Next categoryIndex
    Return -1

End Function


Private Function tiko_ExplorerCategoryParseCount( _
    ByRef valueText As Const String, ByRef categoryCount As Integer _
) As Integer

    Dim As Integer digitValue
    categoryCount = 0
    If Len(valueText) < 1 OrElse Len(valueText) > 2 Then Return 0
    For charPosition As Integer = 1 To Len(valueText)
        digitValue = Asc(Mid(valueText, charPosition, 1)) - Asc("0")
        If digitValue < 0 OrElse digitValue > 9 Then Return 0
        categoryCount = categoryCount * 10 + digitValue
    Next charPosition
    If categoryCount < 1 OrElse _
       categoryCount > TIKO_MAX_EXPLORER_CATEGORIES Then Return 0
    Return -1

End Function


Function tiko_ParseNativeExplorerCategorySetting( _
    ByRef keyText As Const String, ByRef valueText As Const String _
) As Integer

    Const CATEGORY_ROW_PREFIX As String = "ExplorerCategory_"
    Dim As Integer categoryIndex
    Dim As Integer firstSeparator
    Dim As Integer idValid
    Dim As Integer nameValid
    Dim As Integer parsedCount
    Dim As String encodedId
    Dim As String encodedName
    Dim As String fileTypeId
    Dim As String description

    If keyText = "ExplorerCategoryCount" Then
        tiko_ExplorerCategoryConfigSeen = -1
        If tiko_ExplorerCategoryExpectedCount >= 0 Then _
            tiko_ExplorerCategoryConfigInvalid = -1
        If tiko_ExplorerCategoryParseCount(valueText, parsedCount) = 0 Then
            tiko_ExplorerCategoryConfigInvalid = -1
            Return -1
        End If
        tiko_ExplorerCategoryExpectedCount = parsedCount
        tiko_ExplorerCategoryCount = 0
        For rowIndex As Integer = 0 To TIKO_MAX_EXPLORER_CATEGORIES - 1
            tiko_ExplorerCategoryRowsSeen(rowIndex) = 0
            tiko_ExplorerCategories(rowIndex).fileTypeId = ""
            tiko_ExplorerCategories(rowIndex).description = ""
        Next rowIndex
        Return -1
    End If
    If Left(keyText, Len(CATEGORY_ROW_PREFIX)) <> _
       CATEGORY_ROW_PREFIX Then Return 0
    tiko_ExplorerCategoryConfigSeen = -1
    If Len(keyText) <> Len(CATEGORY_ROW_PREFIX) + 2 Then
        tiko_ExplorerCategoryConfigInvalid = -1
        Return -1
    End If

    For digitIndex As Integer = Len(CATEGORY_ROW_PREFIX) + 1 To Len(keyText)
        If Asc(Mid(keyText, digitIndex, 1)) < Asc("0") OrElse _
           Asc(Mid(keyText, digitIndex, 1)) > Asc("9") Then
            tiko_ExplorerCategoryConfigInvalid = -1
            Return -1
        End If
    Next digitIndex
    categoryIndex = Val(Mid(keyText, Len(CATEGORY_ROW_PREFIX) + 1, 2))
    If categoryIndex < 0 OrElse _
       categoryIndex >= tiko_ExplorerCategoryExpectedCount Then
        tiko_ExplorerCategoryConfigInvalid = -1
        Return -1
    End If
    firstSeparator = InStr(valueText, "|")
    If firstSeparator = 0 OrElse _
       InStr(firstSeparator + 1, valueText, "|") <> 0 Then
        tiko_ExplorerCategoryConfigInvalid = -1
        Return -1
    End If
    encodedId = Left(valueText, firstSeparator - 1)
    encodedName = Mid(valueText, firstSeparator + 1)
    fileTypeId = tiko_ExplorerCategoryHexDecode( _
        encodedId, TIKO_EXPLORER_CATEGORY_ID_LIMIT, idValid _
    )
    description = tiko_ExplorerCategoryHexDecode( _
        encodedName, TIKO_EXPLORER_CATEGORY_NAME_LIMIT, nameValid _
    )
    If idValid = 0 OrElse nameValid = 0 OrElse _
       tiko_ExplorerCategoryIdValid(fileTypeId) = 0 OrElse _
       tiko_ExplorerCategoryNameValid(description) = 0 Then
        tiko_ExplorerCategoryConfigInvalid = -1
        Return -1
    End If

    If tiko_ExplorerCategoryRowsSeen(categoryIndex) <> 0 Then _
        tiko_ExplorerCategoryConfigInvalid = -1
    tiko_ExplorerCategoryRowsSeen(categoryIndex) = -1
    tiko_ExplorerCategories(categoryIndex).fileTypeId = fileTypeId
    tiko_ExplorerCategories(categoryIndex).description = description
    If categoryIndex >= tiko_ExplorerCategoryCount Then _
        tiko_ExplorerCategoryCount = categoryIndex + 1
    Return -1

End Function


Sub tiko_ExplorerCategoriesBeginLoad()

    tiko_ExplorerCategoryConfigSeen = 0
    tiko_ExplorerCategoryConfigInvalid = 0
    tiko_ExplorerCategoryExpectedCount = -1
    For categoryIndex As Integer = 0 To TIKO_MAX_EXPLORER_CATEGORIES - 1
        tiko_ExplorerCategoryRowsSeen(categoryIndex) = 0
    Next categoryIndex

End Sub


Sub tiko_ExplorerCategoriesFinishLoad()

    If tiko_ExplorerCategoryConfigSeen = 0 Then Return
    If tiko_ExplorerCategoryConfigInvalid = 0 AndAlso _
       tiko_ExplorerCategoryCount = tiko_ExplorerCategoryExpectedCount AndAlso _
       tiko_ExplorerCategoriesValid( _
           tiko_ExplorerCategories(), tiko_ExplorerCategoryCount _
       ) <> 0 Then Return

    tiko_ResetExplorerCategories

End Sub


Private Function tiko_ExplorerCategoriesToText() As String

    Dim As String definitionsText

    For categoryIndex As Integer = 0 To tiko_ExplorerCategoryCount - 1
        If categoryIndex > 0 Then definitionsText &= Chr(10)
        definitionsText &= tiko_ExplorerCategories(categoryIndex).fileTypeId & _
            "|" & tiko_ExplorerCategories(categoryIndex).description
    Next categoryIndex
    Return definitionsText

End Function


Private Function tiko_ExplorerCategoriesFromText( _
    ByRef definitionsText As Const String, _
    categories() As TikoExplorerCategory, _
    ByRef categoryCount As Integer _
) As Integer

    Dim As Integer lineEnd
    Dim As Integer lineStart = 1
    Dim As Integer separatorPosition
    Dim As String description
    Dim As String fileTypeId
    Dim As String lineText

    categoryCount = 0
    If Len(definitionsText) > TIKO_EXPLORER_CATEGORY_TEXT_LIMIT Then Return 0
    While lineStart <= Len(definitionsText) + 1
        lineEnd = InStr(lineStart, definitionsText, Chr(10))
        If lineEnd = 0 Then
            lineText = Mid(definitionsText, lineStart)
            lineStart = Len(definitionsText) + 2
        Else
            lineText = Mid(definitionsText, lineStart, lineEnd - lineStart)
            lineStart = lineEnd + 1
        End If
        If Right(lineText, 1) = Chr(13) Then _
            lineText = Left(lineText, Len(lineText) - 1)
        lineText = Trim(lineText)
        If lineText = "" Then Continue While
        If categoryCount >= TIKO_MAX_EXPLORER_CATEGORIES Then Return 0
        separatorPosition = InStr(lineText, "|")
        If separatorPosition <= 1 OrElse _
           InStr(separatorPosition + 1, lineText, "|") <> 0 Then Return 0
        fileTypeId = Trim(Left(lineText, separatorPosition - 1))
        description = Trim(Mid(lineText, separatorPosition + 1))
        If tiko_ExplorerCategoryIdValid(fileTypeId) = 0 OrElse _
           tiko_ExplorerCategoryNameValid(description) = 0 Then Return 0
        categories(categoryCount).fileTypeId = fileTypeId
        categories(categoryCount).description = description
        categoryCount += 1
    Wend

    Return tiko_ExplorerCategoriesValid(categories(), categoryCount)

End Function


Private Sub tiko_ExplorerCategoriesDialogDestroy(ByVal w As Widget Ptr)

    If w <> 0 AndAlso w->data <> 0 Then _
        Delete Cast(TikoExplorerCategoriesDialogData Ptr, w->data)

End Sub


Private Sub tiko_ExplorerCategoriesDialogClose(ByVal w As Widget Ptr)

    Dim As Widget Ptr current = w
    While current <> 0
        If current->parent = 0 Then Exit While
        current = current->parent
    Wend
    If current <> 0 AndAlso current->data <> 0 Then _
        Cast(TikoExplorerCategoriesDialogData Ptr, current->data)->result = -1

End Sub


Private Sub tiko_ExplorerCategoriesDialogAccept(ByVal w As Widget Ptr)

    Dim As Widget Ptr current = w
    While current <> 0
        If current->parent = 0 Then Exit While
        current = current->parent
    Wend
    If current <> 0 AndAlso current->data <> 0 Then _
        Cast(TikoExplorerCategoriesDialogData Ptr, current->data)->result = 1

End Sub


Private Function tiko_ExplorerCategoriesDialogAddChild( _
    ByVal childWidget As Widget Ptr, ByVal parentWidget As Widget Ptr _
) As Integer

    If childWidget = 0 OrElse parentWidget = 0 Then Return 0
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, parentWidget)
    Return -1

End Function


Private Function tiko_ExplorerCategoriesDialogCreate() As Widget Ptr

    Dim As Integer dialogHeight = 500
    Dim As Integer dialogWidth = 650
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Widget Ptr childWidget
    Dim As Widget Ptr root = New Widget
    Dim As TikoExplorerCategoriesDialogData Ptr dialogData = _
        New TikoExplorerCategoriesDialogData

    If root = 0 OrElse dialogData = 0 Then
        If root <> 0 Then Delete root
        If dialogData <> 0 Then Delete dialogData
        Return 0
    End If
    backend_GetSize screenWidth, screenHeight
    If dialogWidth > screenWidth - 16 Then dialogWidth = screenWidth - 16
    If dialogHeight > screenHeight - 16 Then dialogHeight = screenHeight - 16
    If dialogWidth < 400 Then dialogWidth = 400
    If dialogHeight < 280 Then dialogHeight = 280

    root->name = "tiko_explorer_categories_root"
    root->x = (screenWidth - dialogWidth) \ 2
    root->y = (screenHeight - dialogHeight) \ 2
    root->w = dialogWidth
    root->h = dialogHeight
    root->visible = -1
    root->enabled = -1
    root->data = dialogData
    root->destroy = @tiko_ExplorerCategoriesDialogDestroy
    root->render = 0
    root->update = 0
    dialogData->result = 0
    gui_AddWidget(root)

    dialogData->windowWidget = tiko_CreateDialogWindow( _
        "tiko_explorer_categories_window", _
        tiko_TranslateUI("Explorer Categories"), _
        0, 0, dialogWidth, dialogHeight _
    )
    If dialogData->windowWidget = 0 Then Goto create_failed
    subwindow_SetCloseHandler( _
        dialogData->windowWidget, @tiko_ExplorerCategoriesDialogClose _
    )
    If tiko_ExplorerCategoriesDialogAddChild( _
        dialogData->windowWidget, root _
    ) = 0 Then Goto create_failed

    childWidget = label_Create( _
        "tiko_explorer_categories_instructions", _
        tiko_TranslateUI( _
            "One category per line as ID|Description. Keep 0|Files first, followed by the project categories in this list." _
        ), _
        18, 34, RGB(0, 0, 0) _
    )
    If tiko_ExplorerCategoriesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->definitionsBox = textbox_Create( _
        "tiko_explorer_categories_definitions", _
        tiko_ExplorerCategoriesToText(), 18, 58, dialogWidth - 36, _
        dialogHeight - 126, -1, -1, TEXTBOX_SCROLLBAR_AUTO _
    )
    If dialogData->definitionsBox = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->definitionsBox, TIKO_EXPLORER_CATEGORY_TEXT_LIMIT _
    )
    If tiko_ExplorerCategoriesDialogAddChild( _
        dialogData->definitionsBox, dialogData->windowWidget _
    ) = 0 Then Goto create_failed

    childWidget = button_Create( _
        "tiko_explorer_categories_ok", tiko_TranslateUI("OK"), _
        dialogWidth - 190, _
        dialogHeight - 50, 78, 28, @tiko_ExplorerCategoriesDialogAccept _
    )
    If tiko_ExplorerCategoriesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    childWidget = button_Create( _
        "tiko_explorer_categories_cancel", tiko_TranslateUI("Cancel"), _
        dialogWidth - 100, _
        dialogHeight - 50, 78, 28, @tiko_ExplorerCategoriesDialogClose _
    )
    If tiko_ExplorerCategoriesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed

    gui_SetCancelAction(gui_FindWidget("tiko_explorer_categories_cancel"), -1)
    gui_SetModalRoot(root)
    gui_BringToFront(root)
    Return root

create_failed:
    gui_RemoveWidget(root->name)
    Return 0

End Function


Sub tiko_OpenExplorerCategoriesDialog()

    If tiko_ActiveDialog <> 0 Then Return
    tiko_ActiveDialog = tiko_ExplorerCategoriesDialogCreate()
    If tiko_ActiveDialog = 0 Then
        tiko_SetStatus("Could not open Explorer Categories")
        Return
    End If
    tiko_ActiveDialogKind = TIKO_DIALOG_EXPLORER_CATEGORIES

End Sub


Function tiko_ExplorerCategoriesDialogGetResult( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return -1
    Return Cast( _
        TikoExplorerCategoriesDialogData Ptr, dialogRoot->data _
    )->result

End Function


Function tiko_ExplorerCategoriesDialogCommit( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    Dim As Integer categoryCount
    Dim As String definitionsText
    Dim As TikoExplorerCategory categories( _
        0 To TIKO_MAX_EXPLORER_CATEGORIES - 1 _
    )
    Dim As TikoExplorerCategoriesDialogData Ptr dialogData

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return 0
    dialogData = Cast( _
        TikoExplorerCategoriesDialogData Ptr, dialogRoot->data _
    )
    If dialogData->definitionsBox = 0 OrElse _
       dialogData->definitionsBox->data = 0 Then Return 0
    definitionsText = Cast( _
        TextBoxData Ptr, dialogData->definitionsBox->data _
    )->text
    If tiko_ExplorerCategoriesFromText( _
        definitionsText, categories(), categoryCount _
    ) = 0 Then
        tiko_SetStatus( _
            "Categories need unique IDs, descriptions, and a leading 0|Files row" _
        )
        Return 0
    End If

    For categoryIndex As Integer = 0 To TIKO_MAX_EXPLORER_CATEGORIES - 1
        tiko_ExplorerCategories(categoryIndex) = categories(categoryIndex)
    Next categoryIndex
    tiko_ExplorerCategoryCount = categoryCount
    tiko_ResetExplorerCategoryExpansion(tiko_ProjectActive)
    tiko_ExplorerScroll = 0
    tiko_SaveNativeSettings
    tiko_SetStatus("Explorer categories saved")
    Return -1

End Function

' end of tiko_native_categories.bi
