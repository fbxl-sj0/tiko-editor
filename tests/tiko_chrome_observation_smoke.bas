/'
    Project: Tiko tests. File: tiko_chrome_observation_smoke.bas.
    Purpose: Verify exact chrome observations without rebuilding idle keys.
    Responsibilities: Cover fields, hover, captions, bytes and malformed keys.
    This file does not draw, dispatch input or access user documents.
    Widgets and test state belong to this single GUI-thread fixture.
'/
#lang "fb"
#define TIKO_NO_MAIN
#define TIKO_TEST_SETTINGS
#include once "../src/tiko.bas"
Private Function referenceChrome(ByVal w As Widget Ptr) As String
    Dim As String result
    ' These renderers only inspect the pointer while it is inside their own
    ' rectangle. Movement over source text does not repaint the menu or tabs.
    If input_MouseX() >= w->ax AndAlso input_MouseX() < w->ax + w->w AndAlso _
       input_MouseY() >= w->ay AndAlso input_MouseY() < w->ay + w->h Then
        result = MKLongInt(input_MouseX()) & MKLongInt(input_MouseY())
    Else
        result = MKLongInt(-1) & MKLongInt(-1)
    End If
    If w = tiko_MenuBar Then
        result &= MKLongInt(tiko_ActiveMenuIndex)
        For itemIndex As Integer = 0 To TIKO_MENU_COUNT - 1
            Dim As String caption = tiko_MenuCaption(itemIndex)
            result &= MKLongInt(Len(caption)) & caption
        Next itemIndex
    ElseIf w = tiko_Panel Then
        ' Only the Explorer page opts into observation. Function-list and
        ' bookmark pages retain conservative repainting of their panel.
        result &= MKLongInt(tiko_SidePanelPage) & MKLongInt(tiko_ExplorerScroll) & _
            MKLongInt(tiko_ProjectActive) & MKLongInt(tiko_ActiveDocument) & _
            MKLongInt(tiko_DocumentCount) & MKLongInt(tiko_ExplorerRowHeight())
        Dim As Integer firstCategory = IIf(tiko_ProjectActive <> 0, 1, 0)
        Dim As Integer categoryCount = IIf(tiko_ProjectActive <> 0, tiko_ExplorerCategoryCount, 1)
        For categoryIndex As Integer = firstCategory To categoryCount - 1
            With tiko_ExplorerCategories(categoryIndex)
                result &= MKLongInt(Len(.description)) & .description
            End With
            result &= MKLongInt(tiko_CategoryHasDocuments(categoryIndex)) & _
                MKLongInt(tiko_CategoryExpanded(categoryIndex))
        Next categoryIndex
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            With tiko_Documents(documentIndex)
                result &= MKLongInt(Len(.title)) & .title & MKLongInt(.dirty) & _
                    MKLongInt(.is_missing) & MKLongInt(tiko_DocumentCategory(documentIndex))
            End With
        Next documentIndex
        For captionIndex As Integer = 0 To 2
            Dim As String caption
            Select Case captionIndex
            Case 0: caption = tiko_TranslateUI("EXPLORER")
            Case 1: caption = tiko_TranslateUI("Function List")
            Case 2: caption = tiko_TranslateUI("Bookmarks")
            End Select
            result &= MKLongInt(Len(caption)) & caption
        Next captionIndex
    ElseIf w = tiko_TabStrip Then
        result &= MKLongInt(tiko_TabFirstVisible) & MKLongInt(tiko_ActiveDocument) & _
            MKLongInt(tiko_DocumentCount)
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            With tiko_Documents(documentIndex)
                result &= MKLongInt(Len(.title)) & .title & MKLongInt(.dirty) & MKLongInt(.tab_visible) & MKLongInt(.is_missing)
            End With
        Next documentIndex
    ElseIf w = tiko_StatusBar Then
        result &= MKLongInt(Len(tiko_StatusText)) & tiko_StatusText & _
            MKLongInt(tiko_StatusNotFound) & MKLongInt(tiko_BuildResultState) & _
            MKLongInt(tiko_DocumentCount)
        If tiko_Editor <> 0 AndAlso tiko_Editor->data <> 0 Then
            Dim As TextBoxData Ptr d = Cast(TextBoxData Ptr, tiko_Editor->data)
            result &= MKLongInt(d->cursor_pos) & MKLongInt(d->sel_start) & _
                MKLongInt(d->sel_end) & MKLongInt(d->indent_width) & _
                MKLongInt(Len(d->text)) & d->text
        End If
        For fieldIndex As Integer = 0 To 6
            Dim As String caption = tiko_StatusBarFieldText(fieldIndex)
            result &= MKLongInt(Len(caption)) & caption
        Next fieldIndex
    End If
    Return result
End Function
Private Dim Shared As Integer checks
Private Dim Shared As Widget fixtures(0 To 4)
Private Dim Shared As TextBoxData editorData
Private Dim Shared As String prefixText
Private Sub require(ByVal condition As Integer, ByVal lineValue As Integer)
    checks += 1
    If condition = 0 Then
        Print "CHROME_FAIL "; lineValue
        End 1
    End If
End Sub
Private Function referenceKey(ByVal w As Widget Ptr) As String
    Return prefixText & referenceChrome(w)
End Function
Private Sub compare(ByVal w As Widget Ptr, ByRef oldKey As Const String)
    Dim As String current = referenceKey(w)
    require tiko_ChromeRenderObservation(w) = referenceChrome(w), __LINE__
    require tiko_ChromeRenderMatches(w, oldKey, Len(prefixText)) = _
        IIf(oldKey = current, -1, 0), __LINE__
    require tiko_ChromeRenderMatches(w, current, Len(prefixText)), __LINE__
End Sub
Private Sub exact(ByVal w As Widget Ptr)
    Dim As String key = referenceKey(w)
    compare w, key
End Sub
prefixText = "q" & Chr(0) & "abc"
tiko_MenuBar = @fixtures(0)
tiko_Panel = @fixtures(1)
tiko_TabStrip = @fixtures(2)
tiko_StatusBar = @fixtures(3)
tiko_Editor = @fixtures(4)
fixtures(4).data = @editorData
For index As Integer = 0 To 4
    fixtures(index).ax = 10
    fixtures(index).ay = 20
    fixtures(index).w = 120
    fixtures(index).h = 60
Next
pointerDispatchEnabled = -1
mX = 11: mY = 21
tiko_DocumentCount = 2
tiko_ActiveDocument = 0
tiko_ResetExplorerCategories
For index As Integer = 0 To 1
    With tiko_Documents(index)
        .title = "doc" & Chr(65 + index) & Chr(0) & ".bas"
        .file_type_id = Str(index + 1)
        .tab_visible = -1
    End With
Next
editorData.text = "line" & Chr(0) & Chr(10) & "next"
editorData.indent_width = 4
tiko_StatusText = "Ready" & Chr(0)
' Compare every byte corruption and truncation at an unaligned prefix offset.
For index As Integer = 0 To 3
    Dim As Widget Ptr w = @fixtures(index)
    Dim As String key = referenceKey(w)
    exact w
    For byteIndex As Integer = Len(prefixText) To Len(key) - 1
        Dim As String changed = key
        changed[byteIndex] Xor= 1
        require tiko_ChromeRenderMatches(w, changed, Len(prefixText)) = 0, __LINE__
    Next
    For byteCount As Integer = 0 To Len(key) - 1
        Dim As String shorter = Left(key, byteCount)
        require tiko_ChromeRenderMatches(w, shorter, Len(prefixText)) = 0, __LINE__
    Next
    Dim As String extra = key & Chr(0)
    require tiko_ChromeRenderMatches(w, extra, Len(prefixText)) = 0, __LINE__
    require tiko_ChromeRenderMatches(w, key, -1) = 0, __LINE__
    require tiko_ChromeRenderMatches(w, key, Len(key) + 1) = 0, __LINE__
    require tiko_ChromeRenderMatches(w, key, &h7fffffff) = 0, __LINE__
    ' Hover keys retain exact inside coordinates and normalize outside points.
    mX = 12: compare w, key
    mY = 22: compare w, key
    mX = 9: compare w, key
    mX = 130: compare w, key
    mX = 11: mY = 80: compare w, key
    pointerDispatchEnabled = 0: compare w, key
    pointerDispatchEnabled = -1
    mY = 21
Next
Scope
    Dim As Widget Ptr w = @fixtures(0)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = tiko_ActiveMenuIndex
    tiko_ActiveMenuIndex = saved + 1
    compare w, key
    tiko_ActiveMenuIndex = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(1)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = tiko_SidePanelPage
    tiko_SidePanelPage = saved + 1
    compare w, key
    tiko_SidePanelPage = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(1)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = tiko_ExplorerScroll
    tiko_ExplorerScroll = saved + 1
    compare w, key
    tiko_ExplorerScroll = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(1)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = tiko_ProjectActive
    tiko_ProjectActive = saved + 1
    compare w, key
    tiko_ProjectActive = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(1)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = tiko_ActiveDocument
    tiko_ActiveDocument = saved + 1
    compare w, key
    tiko_ActiveDocument = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(1)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = tiko_CategoryExpanded(0)
    tiko_CategoryExpanded(0) = saved + 1
    compare w, key
    tiko_CategoryExpanded(0) = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(2)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = tiko_TabFirstVisible
    tiko_TabFirstVisible = saved + 1
    compare w, key
    tiko_TabFirstVisible = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(2)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = tiko_ActiveDocument
    tiko_ActiveDocument = saved + 1
    compare w, key
    tiko_ActiveDocument = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(3)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = tiko_StatusNotFound
    tiko_StatusNotFound = saved + 1
    compare w, key
    tiko_StatusNotFound = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(3)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = tiko_BuildResultState
    tiko_BuildResultState = saved + 1
    compare w, key
    tiko_BuildResultState = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(3)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = tiko_ActiveDocument
    tiko_ActiveDocument = saved + 1
    compare w, key
    tiko_ActiveDocument = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(3)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = tiko_IndentWidth
    tiko_IndentWidth = saved + 1
    compare w, key
    tiko_IndentWidth = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(3)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = tiko_TabIndentSpacesEnabled
    tiko_TabIndentSpacesEnabled = saved + 1
    compare w, key
    tiko_TabIndentSpacesEnabled = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(3)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = editorData.cursor_pos
    editorData.cursor_pos = saved + 1
    compare w, key
    editorData.cursor_pos = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(3)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = editorData.sel_start
    editorData.sel_start = saved + 1
    compare w, key
    editorData.sel_start = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(3)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = editorData.sel_end
    editorData.sel_end = saved + 1
    compare w, key
    editorData.sel_end = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(3)
    Dim As String key = referenceKey(w)
    Dim As Integer saved = editorData.indent_width
    editorData.indent_width = saved + 1
    compare w, key
    editorData.indent_width = saved
    exact w
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(1)
    Dim As String key = referenceKey(w)
    Dim As String saved = tiko_ExplorerCategories(0).description
    tiko_ExplorerCategories(0).description = String(Len(saved), "z")
    compare w, key
    tiko_ExplorerCategories(0).description &= Chr(0)
    compare w, key
    tiko_ExplorerCategories(0).description = saved
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(1)
    Dim As String key = referenceKey(w)
    Dim As String saved = tiko_Documents(0).title
    tiko_Documents(0).title = String(Len(saved), "z")
    compare w, key
    tiko_Documents(0).title &= Chr(0)
    compare w, key
    tiko_Documents(0).title = saved
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(2)
    Dim As String key = referenceKey(w)
    Dim As String saved = tiko_Documents(0).title
    tiko_Documents(0).title = String(Len(saved), "z")
    compare w, key
    tiko_Documents(0).title &= Chr(0)
    compare w, key
    tiko_Documents(0).title = saved
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(3)
    Dim As String key = referenceKey(w)
    Dim As String saved = tiko_StatusText
    tiko_StatusText = String(Len(saved), "z")
    compare w, key
    tiko_StatusText &= Chr(0)
    compare w, key
    tiko_StatusText = saved
End Scope
Scope
    Dim As Widget Ptr w = @fixtures(3)
    Dim As String key = referenceKey(w)
    Dim As String saved = editorData.text
    editorData.text = String(Len(saved), "z")
    compare w, key
    editorData.text &= Chr(0)
    compare w, key
    editorData.text = saved
End Scope
Scope
    Dim As String key = referenceKey(tiko_MenuBar)
    Dim As String saved = tiko_MenuNames(0)
    tiko_MenuNames(0) = "Changed"
    compare tiko_MenuBar, key
    tiko_MenuNames(0) = saved
End Scope
Scope
    tiko_BuildProfileCount = 1
    tiko_BuildProfiles(0).description = "Default"
    Dim As String key = referenceKey(tiko_StatusBar)
    tiko_BuildProfiles(0).description = "Changed"
    compare tiko_StatusBar, key
    tiko_BuildProfiles(0).description &= Chr(0)
    compare tiko_StatusBar, key
    tiko_BuildProfileCount = 0
End Scope
For documentIndex As Integer = 0 To 1
    For index As Integer = 1 To 3
        Dim As Widget Ptr w = @fixtures(index)
        Dim As String key = referenceKey(w)
        With tiko_Documents(documentIndex)
            .dirty = -1: compare w, key
            .is_missing = -1: compare w, key
            .tab_visible = 0: compare w, key
            .file_encoding = 1: compare w, key
            .line_ending = 1: compare w, key
            .line_ending = 2: compare w, key
            .dirty = 0: .is_missing = 0: .tab_visible = -1
            .file_encoding = 0: .line_ending = 0
        End With
    Next
Next
tiko_ProjectActive = -1
For index As Integer = 0 To TIKO_MAX_EXPLORER_CATEGORIES - 1
    tiko_CategoryExpanded(index) = -1
Next
For countValue As Integer = 0 To TIKO_MAX_EXPLORER_CATEGORIES
    tiko_ExplorerCategoryCount = countValue
    exact tiko_Panel
Next
tiko_ResetExplorerCategories
tiko_ProjectActive = 0
For countValue As Integer = 0 To TIKO_MAX_DOCUMENTS
    tiko_DocumentCount = countValue
    For index As Integer = 0 To 3
        exact @fixtures(index)
    Next
Next
tiko_DocumentCount = 2
Scope
    Dim As String key = referenceKey(tiko_StatusBar)
    fixtures(4).data = 0: compare tiko_StatusBar, key
    tiko_Editor = 0: compare tiko_StatusBar, key
    tiko_Editor = @fixtures(4): fixtures(4).data = @editorData
    require tiko_ChromeRenderMatches(0, key, Len(prefixText)) = 0, __LINE__
    For invalidCount As Integer = -1 To TIKO_MAX_DOCUMENTS + 1 Step TIKO_MAX_DOCUMENTS + 2
        tiko_DocumentCount = invalidCount
        For index As Integer = 0 To 3
            require tiko_ChromeRenderMatches(@fixtures(index), key, Len(prefixText)) = 0, __LINE__
            require tiko_ChromeRenderObservation(@fixtures(index)) = "", __LINE__
        Next
    Next
    tiko_DocumentCount = 2
    tiko_ExplorerCategoryCount = -1
    require tiko_ChromeRenderMatches(tiko_Panel, key, Len(prefixText)) = 0, __LINE__
    require tiko_ChromeRenderObservation(tiko_Panel) = "", __LINE__
    tiko_ExplorerCategoryCount = TIKO_MAX_EXPLORER_CATEGORIES + 1
    require tiko_ChromeRenderMatches(tiko_Panel, key, Len(prefixText)) = 0, __LINE__
    require tiko_ChromeRenderObservation(tiko_Panel) = "", __LINE__
End Scope
tiko_ResetExplorerCategories
' Time the complete chrome set with a representative source span.
editorData.text = String(8192, "a")
Dim As String timingKeys(0 To 3)
For index As Integer = 0 To 3
    timingKeys(index) = referenceKey(@fixtures(index))
Next
Dim As Long total
For phase As Integer = 0 To 2
    Dim As Double started = Timer
    For iteration As Integer = 0 To 999
        For index As Integer = 0 To 3
            If phase = 1 Then
                total += IIf(tiko_ChromeRenderMatches(@fixtures(index), timingKeys(index), Len(prefixText)) <> 0, 1, 0)
            Else
                total += IIf(referenceKey(@fixtures(index)) = timingKeys(index), 1, 0)
            End If
        Next
    Next
    Dim As Double elapsed = Timer - started
    If elapsed < 0 Then elapsed += 86400
    Print "CHROME_ALGORITHM_SECONDS "; phase; ";"; elapsed
Next
require total = 12000, __LINE__
Print "tiko_chrome_observation_smoke: PASS "; checks
End 0
' end of tiko_chrome_observation_smoke.bas
