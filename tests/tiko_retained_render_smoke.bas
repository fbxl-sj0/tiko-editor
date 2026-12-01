/'
    Project: Tiko Editor Native UI Tests
    File: tiko_retained_render_smoke.bas
    Purpose: Compare retained scene updates with a complete repaint.
    Responsibilities: Exercise unchanged editors, edits, selection, scrolling,
        overlays, geometry, palette changes, exact observation matching and
        document-dependent decorations.
    This file contains no input injection, file writes or user document access.
'/
#lang "fb"
#define TIKO_NO_MAIN
#define TIKO_TEST_SETTINGS
#include once "../src/tiko.bas"
#include once "../src/omaGUI-main/tests/test_harness.bi"
#include once "crt/string.bi"

Dim Shared As Integer retainedTest_Result(0 To 127), retainedTest_ResultCount
Dim Shared As String retainedTest_Label(0 To 127)
Private Sub retainedTest_Record(ByVal condition As Integer, ByVal labelText As String)
    If retainedTest_ResultCount > UBound(retainedTest_Result) Then End 4
    retainedTest_Result(retainedTest_ResultCount) = condition
    retainedTest_Label(retainedTest_ResultCount) = labelText
    retainedTest_ResultCount += 1
End Sub

Dim Shared As Integer retainedTest_ClipWidth, retainedTest_ClipHeight
Dim Shared As Integer retainedTest_MaxClipHeight
Dim Shared As Integer retainedTest_EditorDraws
Dim Shared As Integer retainedTest_StyleCalls
Private Function retainedTest_CountStyle(ByRef lineText As Const String, _
    ByVal characterIndex As Integer, ByRef state As Integer, _
    ByRef characterStyle As TextBoxCharacterStyle) As Integer
    retainedTest_StyleCalls += 1
    Return tiko_TextCharacterStyle(lineText, characterIndex, state, characterStyle)
End Function

Private Sub retainedTest_DrawEditor(ByVal w As Widget Ptr)
    retainedTest_EditorDraws += 1
    Dim As Integer clipX, clipY
    backend_GetClip clipX, clipY, retainedTest_ClipWidth, retainedTest_ClipHeight
    If retainedTest_ClipHeight > retainedTest_MaxClipHeight Then retainedTest_MaxClipHeight = retainedTest_ClipHeight
    textbox_Render(w)
End Sub

' These counters observe GUI-thread callbacks only; no worker accesses them.
Private Dim Shared As Integer retainedTest_MatchCalls, retainedTest_ObservationCalls
Private Function retainedTest_CountObservation(ByVal w As Widget Ptr) As String
    retainedTest_ObservationCalls += 1
    Return tiko_EditorRenderObservation(w)
End Function
Private Function retainedTest_CountMatch(ByVal w As Widget Ptr, _
    ByRef previousKey As Const String, ByVal observationOffset As Integer) As Integer
    retainedTest_MatchCalls += 1
    Return tiko_EditorRenderMatches(w, previousKey, observationOffset)
End Function
Private Function retainedTest_ReplacedObservation(ByVal w As Widget Ptr) As String
    Return "replacement observer"
End Function

Private Function retainedTest_DamageArea() As LongInt
    Dim As Integer count = gui_PrepareRetainedFrame()
    If count < 0 OrElse count > 64 Then End 4
    Dim As Integer xs(0 To 63), ys(0 To 63), widths(0 To 63), heights(0 To 63)
    Dim As LongInt area
    For index As Integer = 0 To count - 1
        gui_GetDamageRect index, xs(index), ys(index), widths(index), heights(index)
        area += CLngInt(widths(index)) * heights(index)
    Next index
    ' Consume the list for inspection, then restore it for the real renderer.
    For index As Integer = 0 To count - 1
        gui_InvalidateRect xs(index), ys(index), widths(index), heights(index)
    Next index
    Return area
End Function
Private Sub retainedTest_MenuReplacement(ByVal w As Widget Ptr)
    menu_Render w
End Sub
Private Function retainedTest_MalformedBounds(ByVal w As Widget Ptr, _
    ByRef x As Integer, ByRef y As Integer, ByRef widthValue As Integer, _
    ByRef heightValue As Integer) As Integer
    x = -1: y = 0: widthValue = 10: heightValue = 10
    Return -1
End Function

If Environ("TIKO_TEST_CONFIG") = "" Then End 2
backend_Init 800, 600, BACKEND_HEADLESS_DRAWABLE
tiko_InitIconGlyphs
backend_SetCustomFont(@tiko_IconGlyphs(32))
tiko_LoadNativeSettings
tiko_LocalizationInit
tiko_InitInterface
tiko_LoadConfiguredTheme
tiko_ApplyEditorPreferences
tiko_ResizeWidgets
tiko_CreateDocument
tiko_ResizeWidgets
retainedTest_Record(tiko_EditorPrimary->visible <> 0, "retained tests show an open editor document")
Dim As TextBoxData Ptr d = Cast(TextBoxData Ptr, tiko_EditorPrimary->data)
d->caret_visible = 0
Dim As String sourceText
For rowIndex As Integer = 0 To 99
    sourceText &= "Dim As Integer value" & LTrim(Str(rowIndex)) & " = 1" & Chr(13, 10)
Next rowIndex
textbox_SetText tiko_EditorPrimary, sourceText, -1

' A layout observation must retain cursor-dependent fold exposure while
' allowing ordinary movement within an unchanged set of visible rows.
Dim As String outsideFoldKey, insideFoldKey
Dim As Integer outsideFoldLines
With tiko_Documents(tiko_ActiveDocument)
    .fold_count = 1
    .fold_offsets(0) = 0
    .fold_end_offsets(0) = 300
End With
d->cursor_pos = 0
d->viewport_dirty = -1
textbox_UpdateScrollMetrics tiko_EditorPrimary, d
outsideFoldKey = d->metrics_key
outsideFoldLines = d->total_visual_lines
d->cursor_pos = 150
textbox_UpdateScrollMetrics tiko_EditorPrimary, d
insideFoldKey = d->metrics_key
retainedTest_Record(insideFoldKey <> outsideFoldKey AndAlso _
    d->total_visual_lines > outsideFoldLines, "entering a fold exposes its rows")
d->cursor_pos = 200
textbox_UpdateScrollMetrics tiko_EditorPrimary, d
retainedTest_Record(d->metrics_key = insideFoldKey, "caret motion inside an exposed fold reuses layout")
d->cursor_pos = 300
textbox_UpdateScrollMetrics tiko_EditorPrimary, d
retainedTest_Record(d->metrics_key = outsideFoldKey AndAlso _
    d->total_visual_lines = outsideFoldLines, "leaving a fold restores hidden rows")
tiko_Documents(tiko_ActiveDocument).fold_count = 0
d->cursor_pos = 0
d->viewport_dirty = -1

d->v_scroll = 20
tiko_EditorPrimary->render = @retainedTest_DrawEditor
Dim As Any Ptr partialImage = ImageCreate(800, 600, 0, 32)
Dim As Any Ptr fullImage = ImageCreate(800, 600, 0, 32)
If partialImage = 0 OrElse fullImage = 0 Then
    If partialImage <> 0 Then ImageDestroy partialImage
    If fullImage <> 0 Then ImageDestroy fullImage
    backend_Exit
    End 3
End If
Dim As Integer imageWidth, imageHeight, imageBpp, imagePitch
Dim As Any Ptr partialPixels, fullPixels
ImageInfo partialImage, imageWidth, imageHeight, imageBpp, imagePitch, partialPixels
ImageInfo fullImage, imageWidth, imageHeight, imageBpp, imagePitch, fullPixels

tiko_RenderFrame
tiko_RenderFrame
retainedTest_Record(retainedTest_EditorDraws > 0, "retained tests execute the editor renderer")
Dim As Integer beforeDraws = retainedTest_EditorDraws
For frameIndex As Integer = 1 To 10
    tiko_RenderFrame
Next frameIndex
retainedTest_Record(retainedTest_EditorDraws = beforeDraws, "idle frames do not draw the editor")
retainedTest_Record(gui_PrepareRetainedFrame() = 0, "idle Explorer view has no repaint regions")

gui_SetFocus tiko_EditorPrimary
d->active = -1
d->caret_visible = -1
d->cursor_pos = 800
d->v_scroll = 20
tiko_RenderFrame
' Wait for a change from the observed frame, rather than the clock after its
' draw. A slow DOS redraw can cross a blink boundary before returning.
' No PRINT may touch the framebuffer while graphics is active.
For blinkIndex As Integer = 0 To 1
    If Len(tiko_EditorPrimary->retained_key) < 1 Then End 4
    Dim As Integer oldPhase = Asc(Right(tiko_EditorPrimary->retained_key, 1))
    Dim As Double blinkStart = Timer
    Do While IIf(gui_CaretBlinkVisible(Timer) <> 0, 1, 0) = oldPhase
        Sleep 5, 1
        If Timer - blinkStart > 1.0 Then Exit Do
    Loop
    Dim As Integer beforeBlinkDraws = retainedTest_EditorDraws
    Dim As String blinkState = " active=" & Str(d->active) & " focus=" & Str(tiko_EditorPrimary->has_focus) & _
        " old=" & Str(oldPhase) & " now=" & Str(IIf(gui_CaretBlinkVisible(Timer) <> 0, 1, 0)) & _
        " caret=" & Str(d->rendered_caret_w) & "," & Str(d->rendered_caret_h)
    retainedTest_ClipWidth = 0
    retainedTest_ClipHeight = 0
    tiko_RenderFrame
    Dim As Integer damageWidth = retainedTest_ClipWidth
    Dim As Integer damageHeight = retainedTest_ClipHeight
    ScreenLock
    Get (0, 0)-(799, 599), partialImage
    ScreenUnlock
    gui_InvalidateAll
    tiko_RenderFrame
    ScreenLock
    Get (0, 0)-(799, 599), fullImage
    ScreenUnlock
    retainedTest_Record(retainedTest_EditorDraws > beforeBlinkDraws AndAlso _
        damageWidth > 0 AndAlso damageWidth < 80 AndAlso damageHeight > 0 AndAlso damageHeight < 80, _
        "caret transition damages only a small rectangle (" & Str(damageWidth) & "," & Str(damageHeight) & ")" & blinkState)
    retainedTest_Record(memcmp(partialPixels, fullPixels, imagePitch * imageHeight) = 0, _
        "caret transition matches complete repaint")
Next blinkIndex
d->caret_visible = 0
textbox_SetSelectionRange tiko_EditorPrimary, 802, 0
tiko_RenderFrame

' A collapsed selection moving within one row must replay only that row, while
' preserving the exact pixels produced by the ordinary scene renderer.
d->text_style_handler = @retainedTest_CountStyle
tiko_RenderFrame
For movementIndex As Integer = 1 To 2
    textbox_SetSelectionRange tiko_EditorPrimary, 802 + movementIndex, 0
    retainedTest_StyleCalls = 0
    tiko_RenderFrame
    Dim As Integer partialStyleCalls = retainedTest_StyleCalls
    Dim As Integer movementHeight = retainedTest_ClipHeight
    ScreenLock
    Get (0, 0)-(799, 599), partialImage
    ScreenUnlock
    gui_InvalidateAll
    retainedTest_StyleCalls = 0
    tiko_RenderFrame
    Dim As Integer fullStyleCalls = retainedTest_StyleCalls
    ScreenLock
    Get (0, 0)-(799, 599), fullImage
    ScreenUnlock
    retainedTest_Record(movementHeight < 80, "caret movement damages only its row")
    retainedTest_Record(memcmp(partialPixels, fullPixels, imagePitch * imageHeight) = 0, _
        "caret movement matches complete repaint")
    ' Count real lexer callbacks as well as comparing pixels. A narrow damage
    ' rectangle must not silently classify the rest of the visible document.
    retainedTest_Record(partialStyleCalls > 0 AndAlso partialStyleCalls * 2 < fullStyleCalls, _
        "caret movement avoids syntax work below the damaged rows")
Next movementIndex
d->text_style_handler = @tiko_TextCharacterStyle

' Edits on a collapsed caret row need local replay unless their lexer state
' changes the following rows. Compare both paths against the complete scene.
For editCase As Integer = 0 To 3
    textbox_SetText tiko_EditorPrimary, sourceText, -1
    textbox_SetSelectionRange tiko_EditorPrimary, 805, 0
    tiko_RenderFrame
    Select Case editCase
    Case 0: textbox_InsertAtSelection tiko_EditorPrimary, "x"
    Case 1: textbox_InsertAtSelection tiko_EditorPrimary, "'"
    Case 2: textbox_InsertAtSelection tiko_EditorPrimary, "/'"
    Case 3: textbox_InsertAtSelection tiko_EditorPrimary, Chr(10)
    End Select
    retainedTest_MaxClipHeight = 0
    tiko_RenderFrame
    Dim As Integer editHeight = retainedTest_MaxClipHeight
    ScreenLock
    Get (0, 0)-(799, 599), partialImage
    ScreenUnlock
    gui_InvalidateAll
    tiko_RenderFrame
    ScreenLock
    Get (0, 0)-(799, 599), fullImage
    ScreenUnlock
    retainedTest_Record((editHeight < 80) = (editCase < 2), "row edit chooses local damage or syntax/newline fallback")
    retainedTest_Record(memcmp(partialPixels, fullPixels, imagePitch * imageHeight) = 0, _
        "row edit matches complete repaint, case " & Str(editCase))
Next editCase

For caseIndex As Integer = 0 To 14
    Select Case caseIndex
    Case 0: d->cursor_pos = 800
    Case 1: d->sel_start = 810: d->sel_end = 840
    Case 2: d->v_scroll = 35
    Case 3: d->scroll_offset = 25
    Case 4: Mid(d->text, 1, 2) = "/'" ' Same-length legacy write, without a serial update.
    Case 5: tiko_SyntaxHighlightingEnabled = 0
    Case 6: tiko_SyntaxHighlightingEnabled = -1
    Case 7
        menu_ClearItems tiko_PopupMenu
        menu_AddCommand tiko_PopupMenu, "Overlay one", 1
        menu_AddCommand tiko_PopupMenu, "Overlay two", 2
        tiko_PopupMenu->x = tiko_EditorPrimary->x + 80
        tiko_PopupMenu->y = tiko_EditorPrimary->y + 30
        tiko_PopupMenu->visible = -1
    Case 8: tiko_PopupMenu->x += 40: tiko_PopupMenu->y += 20
    Case 9: tiko_PopupMenu->visible = 0
    Case 10
        tiko_EditorPrimary->x += 12
        tiko_EditorPrimary->w -= 24
    Case 11: tiko_ColorWindow = RGB(61, 39, 21)
    Case 12
        tiko_Documents(tiko_ActiveDocument).bookmark_count = 1
        tiko_Documents(tiko_ActiveDocument).bookmark_offsets(0) = 0
    Case 13
        tiko_KeywordCase = TIKO_KEYWORD_CASE_UPPER
        tiko_ApplyEditorDisplayHandler(tiko_EditorPrimary)
    Case 14
        tiko_EditorPrimary->visible = 0
    End Select
    tiko_RenderFrame
    ScreenLock
    Get (0, 0)-(799, 599), partialImage
    ScreenUnlock
    gui_InvalidateAll
    tiko_RenderFrame
    ScreenLock
    Get (0, 0)-(799, 599), fullImage
    ScreenUnlock
    retainedTest_Record(memcmp(partialPixels, fullPixels, imagePitch * imageHeight) = 0, _
        "retained pixels match full repaint, case " & LTrim(Str(caseIndex)))
Next caseIndex
Dim As String observedText = "key:" & textbox_GetRenderObservation(tiko_EditorPrimary)
retainedTest_Record(textbox_RenderObservationMatches(tiko_EditorPrimary, observedText, 4) <> 0, _
    "textbox matcher accepts its exact borrowed observation")
retainedTest_Record(textbox_RenderObservationMatches(tiko_EditorPrimary, observedText, -1) = 0, _
    "textbox matcher rejects a negative offset")
retainedTest_Record(textbox_RenderObservationMatches(tiko_EditorPrimary, observedText, Len(observedText) + 1) = 0, _
    "textbox matcher rejects an offset beyond the retained key")
Dim As String changedObservation = observedText & Chr(0)
retainedTest_Record(textbox_RenderObservationMatches(tiko_EditorPrimary, changedObservation, 4) = 0, _
    "textbox matcher rejects an extra trailing byte")
changedObservation = Left(observedText, Len(observedText) - 1)
retainedTest_Record(textbox_RenderObservationMatches(tiko_EditorPrimary, changedObservation, 4) = 0, _
    "textbox matcher rejects a truncated observation")
retainedTest_Record(textbox_RenderObservationMatches(0, observedText, 4) = 0, _
    "textbox matcher rejects an absent widget")
Dim As Integer oldCursor = d->cursor_pos
d->cursor_pos = IIf(oldCursor = 0, 1, 0)
retainedTest_Record(textbox_RenderObservationMatches(tiko_EditorPrimary, observedText, 4) = 0, _
    "textbox matcher notices caret movement")
d->cursor_pos = oldCursor
If Len(d->text) < 1 Then End 4
Dim As Integer oldByte = d->text[0]
d->text[0] = IIf(oldByte = 88, 89, 88)
retainedTest_Record(textbox_RenderObservationMatches(tiko_EditorPrimary, observedText, 4) = 0, _
    "textbox matcher notices same-length direct source mutation")
d->text[0] = oldByte
Dim As Integer oldStyle = d->text_style
d->text_style Xor= 1
retainedTest_Record(textbox_RenderObservationMatches(tiko_EditorPrimary, observedText, 4) = 0, _
    "textbox matcher notices a visual field change")
d->text_style = oldStyle
Dim As String editorObservation = "key:" & tiko_EditorRenderObservation(tiko_EditorPrimary)
retainedTest_Record(tiko_EditorRenderMatches(tiko_EditorPrimary, editorObservation, 4) <> 0, _
    "editor matcher accepts its complete application observation")
Dim As String oldKeywords = tiko_KeywordLists(0)
tiko_KeywordLists(0) &= "x"
retainedTest_Record(tiko_EditorRenderMatches(tiko_EditorPrimary, editorObservation, 4) = 0, _
    "editor matcher notices callback-owned keyword changes")
tiko_KeywordLists(0) = oldKeywords
tiko_EditorPrimary->visible = -1
tiko_EditorPrimary->render_observation = @retainedTest_CountObservation
gui_SetRenderObservationMatcher tiko_EditorPrimary, @retainedTest_CountMatch
gui_UpdateAll
tiko_RenderFrame
retainedTest_MatchCalls = 0
retainedTest_ObservationCalls = 0
gui_PrepareRetainedFrame
retainedTest_Record(retainedTest_MatchCalls > 0 AndAlso retainedTest_ObservationCalls = 0, _
    "idle matching skips construction of the complete editor key")
tiko_EditorPrimary->render_observation = @retainedTest_ReplacedObservation
retainedTest_MatchCalls = 0
gui_PrepareRetainedFrame
retainedTest_Record(retainedTest_MatchCalls = 0, "replacing an observer disables its old matcher")
tiko_EditorPrimary->render_observation = @tiko_EditorRenderObservation
gui_SetRenderObservationMatcher tiko_EditorPrimary, @tiko_EditorRenderMatches

menu_ClearItems tiko_PopupMenu
menu_AddCommand tiko_PopupMenu, "&First", 1
menu_AddCommand tiko_PopupMenu, "Second", 2
Dim As MenuData Ptr popupData = tiko_PopupMenu->data
popupData->details_style = -1
Dim As Widget Ptr childPopup = menu_Create("retained_child_popup", 0, 0)
If childPopup = 0 Then End 4
menu_AddCommand childPopup, "Child one", 3
menu_AddCommand childPopup, "Child two", 4
If menu_SetSubmenu(tiko_PopupMenu, 1, childPopup) = 0 Then End 4
menu_SetItemHeight tiko_PopupMenu, 20
tiko_PopupMenu->x = 120: tiko_PopupMenu->y = 110
tiko_PopupMenu->visible = 0
gui_SetFocus tiko_EditorPrimary
d->active = -1: d->caret_visible = 0
d->text_style_handler = @tiko_TextCharacterStyle
textbox_SetSelectionRange tiko_EditorPrimary, 802, 0
tiko_RenderFrame
gui_InvalidateRect 100, 100, 200, 10
gui_InvalidateRect 100, 100, 10, 200
retainedTest_Record(retainedTest_DamageArea() = 4000, "crossing narrow strips keep their bounded painted area")
tiko_RenderFrame
ScreenLock
Get (0, 0)-(799, 599), partialImage
ScreenUnlock
gui_InvalidateAll
tiko_RenderFrame
ScreenLock
Get (0, 0)-(799, 599), fullImage
ScreenUnlock
retainedTest_Record(memcmp(partialPixels, fullPixels, imagePitch * imageHeight) = 0, _
    "separate overlapping damage regions match complete repaint")
gui_InvalidateRect 100, 100, 100, 10
gui_InvalidateRect 150, 100, 100, 10
retainedTest_Record(retainedTest_DamageArea() = 1500, "overlapping strips merge when the bounding area is cheaper")
tiko_RenderFrame
For popupCase As Integer = 0 To 9
    Select Case popupCase
    Case 0: menu_ShowAt tiko_PopupMenu, 120, 110
    Case 1: popupData->selected = 0
    Case 2: popupData->item_checked(0) = -1
    Case 3: Mid(popupData->items(0), 2, 1) = "B"
    Case 4
        If menu_OpenSubmenu(tiko_PopupMenu, 1) = 0 Then End 4
    Case 5: Cast(MenuData Ptr, childPopup->data)->selected = 1
    Case 6: childPopup->x += 30: childPopup->y += 25
    Case 7
        childPopup->visible = 0
        popupData->open_submenu = -1
    Case 8: tiko_PopupMenu->x += 40: tiko_PopupMenu->y += 20
    Case 9: menu_CloseTree tiko_PopupMenu
    End Select
    Dim As LongInt popupArea = retainedTest_DamageArea()
    retainedTest_Record(popupArea > 0 AndAlso popupArea < 800 * 600, _
        "popup change uses bounded scene damage, case " & LTrim(Str(popupCase)))
    tiko_RenderFrame
    ScreenLock
    Get (0, 0)-(799, 599), partialImage
    ScreenUnlock
    gui_InvalidateAll
    tiko_RenderFrame
    ScreenLock
    Get (0, 0)-(799, 599), fullImage
    ScreenUnlock
    retainedTest_Record(memcmp(partialPixels, fullPixels, imagePitch * imageHeight) = 0, _
        "popup damage matches complete repaint, case " & LTrim(Str(popupCase)))
Next popupCase
menu_ShowAt tiko_PopupMenu, 120, 110
tiko_RenderFrame
tiko_RenderFrame ' Normalize the textbox's GUI-thread active state after blur.
gui_BringToFront tiko_PopupMenu
retainedTest_Record(retainedTest_DamageArea() = 0, "already foremost popup does not invalidate the scene")
gui_UpdateInProgress = -1
gui_BringToFront tiko_EditorPrimary
gui_BringToFront tiko_PopupMenu
retainedTest_Record(widget_pending_front = tiko_PopupMenu, "latest deferred foreground request keeps the foremost popup")
gui_UpdateInProgress = 0
widget_pending_front = 0
tiko_PopupMenu->render = @retainedTest_MenuReplacement
retainedTest_Record(retainedTest_DamageArea() = 800 * 600, "replacement painter disables its old bounds contract")
tiko_RenderFrame
tiko_PopupMenu->render = @menu_Render
gui_SetRenderBoundsHandler tiko_PopupMenu, @retainedTest_MalformedBounds
retainedTest_Record(retainedTest_DamageArea() = 800 * 600, "malformed paint bounds keep conservative scene repaint")
tiko_RenderFrame
gui_SetRenderBoundsHandler tiko_PopupMenu, @menu_GetRenderBounds
menu_CloseTree tiko_PopupMenu
tiko_RenderFrame
For focusCase As Integer = 0 To 3
    tiko_KeywordCase = IIf(focusCase < 2, TIKO_KEYWORD_CASE_ORIGINAL, TIKO_KEYWORD_CASE_UPPER)
    tiko_ApplyEditorDisplayHandler tiko_EditorPrimary
    d->caret_visible = 0
    textbox_SetSelectionRange tiko_EditorPrimary, 802, 0
    If focusCase Mod 2 = 0 Then
        menu_CloseTree tiko_PopupMenu
        gui_SetFocus tiko_EditorPrimary
        d->active = -1
    Else
        menu_ShowAt tiko_PopupMenu, 120, 110
        d->active = 0
    End If
    tiko_RenderFrame
    retainedTest_MaxClipHeight = 0
    If focusCase Mod 2 = 0 Then
        menu_ShowAt tiko_PopupMenu, 120, 110
    Else
        menu_CloseTree tiko_PopupMenu
        gui_SetFocus tiko_EditorPrimary
        d->active = -1
    End If
    tiko_RenderFrame
    retainedTest_Record(retainedTest_MaxClipHeight > 0 AndAlso retainedTest_MaxClipHeight < 120, _
        "popup focus transition replays a bounded editor row, case " & LTrim(Str(focusCase)))
    ScreenLock
    Get (0, 0)-(799, 599), partialImage
    ScreenUnlock
    gui_InvalidateAll
    tiko_RenderFrame
    ScreenLock
    Get (0, 0)-(799, 599), fullImage
    ScreenUnlock
    retainedTest_Record(memcmp(partialPixels, fullPixels, imagePitch * imageHeight) = 0, _
        "popup focus transition matches complete repaint, case " & LTrim(Str(focusCase)))
Next focusCase
For fallbackCase As Integer = 0 To 1
    menu_CloseTree tiko_PopupMenu
    gui_SetFocus tiko_EditorPrimary
    d->active = -1
    If fallbackCase = 0 Then
        textbox_SetSelectionRange tiko_EditorPrimary, 802, 40
    Else
        textbox_SetText tiko_EditorPrimary, "", 0
    End If
    tiko_RenderFrame
    retainedTest_MaxClipHeight = 0
    menu_ShowAt tiko_PopupMenu, 120, 110
    tiko_RenderFrame
    retainedTest_Record(retainedTest_MaxClipHeight >= 120, _
        "selection or empty-editor blur keeps conservative damage, case " & LTrim(Str(fallbackCase)))
    ScreenLock
    Get (0, 0)-(799, 599), partialImage
    ScreenUnlock
    gui_InvalidateAll
    tiko_RenderFrame
    ScreenLock
    Get (0, 0)-(799, 599), fullImage
    ScreenUnlock
    retainedTest_Record(memcmp(partialPixels, fullPixels, imagePitch * imageHeight) = 0, _
        "conservative focus damage matches complete repaint, case " & LTrim(Str(fallbackCase)))
Next fallbackCase
Dim As Widget Ptr batchMenu = menu_Create("batch_metrics", 0, 0)
Dim As Widget Ptr immediateMenu = menu_Create("immediate_metrics", 0, 0)
If batchMenu = 0 OrElse immediateMenu = 0 Then End 4
retainedTest_Record(menu_BeginUpdate(0) = 0 AndAlso menu_EndUpdate(0) = 0, _
    "menu update scopes reject an absent widget")
retainedTest_Record(menu_EndUpdate(batchMenu) = 0, "unmatched menu update end is rejected")
retainedTest_Record(menu_BeginUpdate(batchMenu) <> 0 AndAlso menu_BeginUpdate(batchMenu) <> 0, _
    "menu sizing accepts nested update scopes")
For metricPass As Integer = 0 To 1
    Dim As Widget Ptr metricMenu = IIf(metricPass = 0, batchMenu, immediateMenu)
    menu_SetItemHeight metricMenu, 24
    menu_SetInsets metricMenu, 10, 32, 32, 14
    menu_AddCommand metricMenu, "&Open a longer document", 1
    menu_SetItemDetails metricMenu, 0, "Ctrl+O"
    menu_AddSeparator metricMenu
    menu_AddCommand metricMenu, "Save", 2
    menu_SetItemDetails metricMenu, 2, "Ctrl+Shift+S"
    menu_SetItemVisible metricMenu, 2, 0
Next metricPass
retainedTest_Record(batchMenu->w = 100 AndAlso batchMenu->h = 0, _
    "batched menu defers repeated caption and row measurements")
retainedTest_Record(menu_EndUpdate(batchMenu) <> 0 AndAlso batchMenu->w = 100 AndAlso batchMenu->h = 0, _
    "inner menu update end leaves metrics deferred")
retainedTest_Record(menu_EndUpdate(batchMenu) <> 0 AndAlso _
    batchMenu->w = immediateMenu->w AndAlso batchMenu->h = immediateMenu->h, _
    "outer menu update publishes the same final geometry as ordinary setters")
retainedTest_Record(menu_GetRenderObservation(batchMenu) = menu_GetRenderObservation(immediateMenu), _
    "batched and immediate menu contents have identical paint observations")
menu_SetItemVisible batchMenu, 2, -1
menu_SetItemVisible immediateMenu, 2, -1
retainedTest_Record(batchMenu->h = immediateMenu->h AndAlso batchMenu->h = 92, _
    "ordinary setters still publish menu geometry immediately")
menu_BeginUpdate batchMenu
menu_AddCommand batchMenu, "discarded before publication", 3
menu_ClearItems batchMenu
retainedTest_Record(menu_EndUpdate(batchMenu) <> 0 AndAlso batchMenu->w = 100 AndAlso batchMenu->h = 0, _
    "clearing during a menu update preserves the empty geometry")
Dim As Integer acceptedScopes
For scopeIndex As Integer = 0 To 31
    If menu_BeginUpdate(batchMenu) <> 0 Then acceptedScopes += 1
Next scopeIndex
retainedTest_Record(acceptedScopes = 32 AndAlso menu_BeginUpdate(batchMenu) = 0, _
    "menu update nesting has a finite depth limit")
acceptedScopes = 0
For scopeIndex As Integer = 0 To 31
    If menu_EndUpdate(batchMenu) <> 0 Then acceptedScopes += 1
Next scopeIndex
retainedTest_Record(acceptedScopes = 32 AndAlso menu_EndUpdate(batchMenu) = 0, _
    "all accepted menu update scopes can be balanced")
batchMenu->render = @retainedTest_MenuReplacement
retainedTest_Record(menu_BeginUpdate(batchMenu) = 0 AndAlso menu_EndUpdate(batchMenu) = 0, _
    "menu update scopes reject a replacement painter")
batchMenu->render = @menu_Render
menu_Destroy batchMenu
Delete batchMenu
menu_Destroy immediateMenu
Delete immediateMenu
' -------------------------------------------------------------------------
' Clock range regression
' -------------------------------------------------------------------------
retainedTest_Record(gui_CaretBlinkVisible(0) <> 0, "caret is visible at the start of a second")
retainedTest_Record(gui_CaretBlinkVisible(0.499) <> 0, "caret remains visible before half a second")
retainedTest_Record(gui_CaretBlinkVisible(0.5) = 0, "caret hides at half a second")
retainedTest_Record(gui_CaretBlinkVisible(0.999) = 0, "caret remains hidden before the next second")
retainedTest_Record(gui_CaretBlinkVisible(1791340000.25) <> 0, "epoch clock retains the visible fractional phase")
retainedTest_Record(gui_CaretBlinkVisible(1791340000.75) = 0, "epoch clock retains the hidden fractional phase")
retainedTest_Record(gui_CaretBlinkVisible(2147483647.75) = 0, "large clock phases do not narrow to 32-bit Integer")
retainedTest_Record(gui_CaretBlinkVisible(-1) = 0, "negative clock values are declined")
retainedTest_Record(gui_CaretBlinkVisible(4503599627370496.0) = 0, "clocks beyond half-second precision are declined")
ImageDestroy partialImage
ImageDestroy fullImage
gui_ResetForTest
backend_Exit
Screen 0
' PRINT while graphics is active would itself damage the retained framebuffer.
For resultIndex As Integer = 0 To retainedTest_ResultCount - 1
    AssertTrue(retainedTest_Result(resultIndex), retainedTest_Label(resultIndex))
Next resultIndex
test_Summary
' end of tiko_retained_render_smoke.bas
