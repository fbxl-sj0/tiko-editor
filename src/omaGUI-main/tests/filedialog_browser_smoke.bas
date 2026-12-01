/'
    Project: omaGUI
    File: filedialog_browser_smoke.bas
    Purpose: Exercise the portable browser's interaction and cache contracts.
    Responsibilities: Navigation, typed paths, sorting, search, resize, safe
        save confirmation and folder creation in a caller-owned test directory.
    This file intentionally does NOT contain: Application document editing or binary installation.

    Targets: FreeBASIC fb dialect; use the owning project's selected build profile.
    Module API: Standalone qualification executable; no application or library entry point.
'/
#lang "fb"
#ifdef FILEDIALOG_TEST_PORTABLE
#define OMAGUI_PORTABLE_ONLY
#endif
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Dim Shared As Integer browser_checks

Sub browser_Require(ByVal condition As Integer, ByVal message_text As String)
    browser_checks += 1
    If condition Then Exit Sub
    Print "FAIL: "; message_text
    backend_Exit
    End 1
End Sub

Sub browser_Click(ByVal w As Widget Ptr)
    gui_UpdateAll
    input_MockMouse w->ax + 4, w->ay + 4, 1
    gui_UpdateAll
    input_MockMouse w->ax + 4, w->ay + 4, 0
    gui_UpdateAll
End Sub

Sub browser_Key(ByVal key_code As Integer, ByVal modifiers As Integer = 0)
    input_MockKeyEvent INPUT_KEY_EVENT_PRESS, key_code, 0, modifiers
    gui_UpdateAll
    input_MockKeyEvent INPUT_KEY_EVENT_RELEASE, key_code, 0, modifiers
    gui_UpdateAll
End Sub

Function browser_Row(ByVal d As FileDialogData Ptr, ByVal filename As String) As Integer
    For row_index As Integer = 1 To listbox_GetItemCount(d->lst) - 1
        Dim As LongInt entry_id
        If listbox_GetItemData(d->lst, row_index, entry_id) Then
            If entry_id >= 1 AndAlso entry_id <= d->entry_count Then
                If d->entries(CInt(entry_id) - 1).entry_name = filename Then Return row_index
            End If
        End If
    Next row_index
    Return -1
End Function

Dim As String fixture_path = Command(1)
browser_Require fixture_path <> "" AndAlso system_IsDirectory(fixture_path), "supply an isolated fixture directory"
Dim As String original_directory = CurDir
Dim As Integer retained_page_result
backend_Init 800, 600, BACKEND_HEADLESS_DRAWABLE
ScreenLock
retained_page_result = backend_UseRetainedPage()
ScreenUnlock
browser_Require retained_page_result <> 0, "retained drawable framebuffer"
backend_Clear RGB(0, 0, 0)
gui_Init
input_ResetForTest
Dim As Widget Ptr root = filedialog_CreateAtPath("browser", 40, 30, fixture_path)
browser_Require root <> 0, "factory"
Dim As FileDialogData Ptr d = Cast(FileDialogData Ptr, root->data)
gui_UpdateAll
browser_Require d->win->w = 720 AndAlso d->win->h = 480, "desktop geometry"
Dim As Integer border_style
browser_Require subwindow_GetBorderStyle(d->win, border_style) AndAlso border_style = SUBWINDOW_BORDER_SIZABLE_SINGLE, "resizable border"
browser_Require textbox_GetText(d->pathBox) = d->current_path, "visible location"
browser_Require browser_Row(d, ".hidden.txt") = -1, "hidden defaults"
browser_Require browser_Row(d, "[literal].bas") > 0, "bracket file retained"
Dim As ULongInt original_scans = d->directory_scan_count
For frame_index As Integer = 1 To 40
    gui_UpdateAll
Next frame_index
browser_Require d->directory_scan_count = original_scans, "idle does not scan"
browser_Require filedialog_SetFilter(root, "*.bas;*.txt"), "visible filter API"
browser_Require textbox_GetText(d->filterBox) = "*.bas;*.txt", "filter field follows caller"
textbox_SetText d->searchBox, "literal", -1
gui_UpdateAll
browser_Require d->visible_count = 1 AndAlso browser_Row(d, "[literal].bas") = 1, "live cached search"
browser_Require d->directory_scan_count = original_scans, "filter and search do not scan"
textbox_SetText d->searchBox, "", -1
gui_UpdateAll
browser_Key FB.SC_H, INPUT_MODIFIER_CONTROL
browser_Require browser_Row(d, ".hidden.txt") > 0, "hidden keyboard toggle"
browser_Key FB.SC_L, INPUT_MODIFIER_CONTROL
browser_Require gui_GetFocus() = d->pathBox AndAlso textbox_HasSelection(d->pathBox), "location shortcut"
browser_Key FB.SC_F, INPUT_MODIFIER_CONTROL
browser_Require gui_GetFocus() = d->searchBox, "search shortcut"
textbox_SetText d->pathBox, fixture_path & "/alpha/../alpha", -1
gui_SetFocus d->pathBox
browser_Key FB.SC_ENTER
browser_Require Right(d->current_path, 5) = "alpha" AndAlso d->history_count = 2, "typed location normalization"
browser_Key FB.SC_LEFT, INPUT_MODIFIER_ALT
browser_Require d->current_path = filedialog_ResolvePath(fixture_path, original_directory), "back shortcut"
browser_Key FB.SC_RIGHT, INPUT_MODIFIER_ALT
browser_Require Right(d->current_path, 5) = "alpha", "forward shortcut"
browser_Key FB.SC_UP, INPUT_MODIFIER_ALT
browser_Require d->current_path = filedialog_ResolvePath(fixture_path, original_directory), "up shortcut"
Dim As String before_invalid = d->current_path
textbox_SetText d->pathBox, fixture_path & "/missing-folder", -1
browser_Click d->btn_go
browser_Require d->current_path = before_invalid AndAlso InStr(label_GetText(d->statusLabel), "not found"), "bad path is actionable"
For history_index As Integer = 1 To 40
    browser_Require filedialog_Navigate(root, fixture_path & IIf(history_index Mod 2, "/alpha", "/beta")), "history step"
Next history_index
browser_Require d->history_count = FILEDIALOG_HISTORY_CAPACITY AndAlso d->history_index = FILEDIALOG_HISTORY_CAPACITY - 1, "bounded history"
filedialog_Navigate root, fixture_path
Dim As Integer selected_row = browser_Row(d, "[literal].bas")
listbox_SetSelectedIndex d->lst, selected_row
gui_UpdateAll
browser_Require textbox_GetText(d->filenameBox) = "[literal].bas", "single selection populates name"
browser_Require filedialog_SetSort(root, FILEDIALOG_SORT_NAME, -1), "descending sort"
browser_Require filedialog_SelectedEntry(d) >= 0 AndAlso textbox_GetText(d->filenameBox) = "[literal].bas", "sort retains identity"
browser_Require filedialog_SetSort(root, FILEDIALOG_SORT_MODIFIED, 0), "modified sort"
browser_Require filedialog_SetSort(root, FILEDIALOG_SORT_TYPE, 0), "type sort"
browser_Require filedialog_SetSort(root, FILEDIALOG_SORT_SIZE, 0), "size sort"
browser_Require filedialog_SetSort(root, 4, 0) = 0, "invalid sort"
filedialog_SetSort root, FILEDIALOG_SORT_NAME, 0
gui_SetBounds d->win, 0, 0, 440, 320
gui_UpdateAll
browser_Require d->places->visible = 0 AndAlso Cast(ListBoxData Ptr, d->lst->data)->table_column_count = 1, "compact layout"
browser_Require d->btn_cancel->y + d->btn_cancel->h <= d->win->h AndAlso d->lst->h > 0, "compact actions remain inside"
gui_RenderDesktop
gui_RenderWindows
browser_Require Point(d->lst->ax + 2, d->lst->ay + 2) <> RGB(0, 0, 0), "compact browser paints"
If Command(2) <> "" Then backend_SaveSnapshot Command(2) & "-compact.bmp"
gui_SetBounds d->win, 0, 0, 720, 480
For frame_index As Integer = 1 To 3
    gui_UpdateAll
Next frame_index
browser_Require d->places->visible AndAlso Cast(ListBoxData Ptr, d->lst->data)->table_column_count = 4, "expanded layout"
gui_RenderDesktop
gui_RenderWindows
browser_Require Point(d->lst->ax + 2, d->lst->ay + 2) <> RGB(0, 0, 0), "desktop browser paints"
If Command(2) <> "" Then backend_SaveSnapshot Command(2) & ".bmp"
textbox_SetText d->filenameBox, "missing.bas", -1
browser_Click d->btn_ok
browser_Require filedialog_GetResultState(root) = 0 AndAlso InStr(label_GetText(d->statusLabel), "not found"), "missing file remains pending"
textbox_SetText d->filenameBox, "[literal].bas", -1
browser_Click d->btn_ok
browser_Require filedialog_GetResultState(root) = 1 AndAlso Right(filedialog_GetSelectedFile(root), 13) = "[literal].bas", "typed bracket file accepted"
gui_RemoveWidgetPtr root

root = filedialog_CreateAtPath("double", 40, 30, fixture_path)
d = Cast(FileDialogData Ptr, root->data)
listbox_SetSelectedIndex d->lst, browser_Row(d, "alpha")
listbox_DoubleActivateSelected d->lst
gui_UpdateAll
browser_Require Right(d->current_path, 5) = "alpha" AndAlso d->finished = 0, "double-click folder navigates"
filedialog_Navigate root, fixture_path
listbox_SetSelectedIndex d->lst, browser_Row(d, "[literal].bas")
listbox_DoubleActivateSelected d->lst
gui_SetFocus d->lst
gui_UpdateAll
browser_Require d->finished = 1 AndAlso Right(d->selected_file, 13) = "[literal].bas", "double-click file accepts"
gui_RemoveWidgetPtr root

root = filedialog_CreateSaveAtPath("save", 40, 30, fixture_path, "existing.txt")
d = Cast(FileDialogData Ptr, root->data)
browser_Click d->btn_ok
browser_Require d->finished = 0 AndAlso d->pending_replace <> "" AndAlso button_GetText(d->btn_ok) = "Replace", "explicit replace confirmation"
textbox_SetText d->filenameBox, "new-document", -1
gui_UpdateAll
browser_Require d->pending_replace = "" AndAlso button_GetText(d->btn_ok) = "Save", "editing cancels replacement"
browser_Require filedialog_SetDefaultExtension(root, ".bas"), "default extension"
browser_Require filedialog_SetDefaultExtension(root, "../bas") = 0, "extension validation"
browser_Click d->btn_ok
browser_Require d->finished = 1 AndAlso Right(d->selected_file, 16) = "new-document.bas", "typed save name and extension"
browser_Require system_PathExists(d->selected_file) = 0, "dialog never saves document contents"
gui_RemoveWidgetPtr root

root = filedialog_CreateSaveAtPath("replace", 40, 30, fixture_path, "existing.txt")
d = Cast(FileDialogData Ptr, root->data)
browser_Click d->btn_ok
browser_Click d->btn_ok
browser_Require d->finished = 1 AndAlso Right(d->selected_file, 12) = "existing.txt", "second explicit replace accepts"
gui_RemoveWidgetPtr root

Dim As String extension_folder = fixture_path & "/extension.bas"
browser_Require MkDir(extension_folder) = 0, "create private extension collision fixture"
root = filedialog_CreateSaveAtPath("extension-folder", 40, 30, fixture_path, "extension")
d = Cast(FileDialogData Ptr, root->data)
filedialog_SetDefaultExtension root, ".bas"
browser_Click d->btn_ok
browser_Require d->finished = 0 AndAlso d->pending_replace = "" AndAlso Right(d->current_path, 13) = "extension.bas", "extension collision navigates without replacing a folder"
gui_RemoveWidgetPtr root
browser_Require RmDir(extension_folder) = 0, "remove private extension fixture"

root = filedialog_CreateFolderAtPath("folder", 40, 30, fixture_path)
d = Cast(FileDialogData Ptr, root->data)
browser_Click d->btn_new
browser_Require d->creating_folder AndAlso textbox_GetReadOnly(d->filenameBox) = 0, "new folder name entry"
textbox_SetText d->filenameBox, "../invalid", -1
browser_Click d->btn_ok
browser_Require d->creating_folder AndAlso d->finished = 0, "folder traversal rejected"
textbox_SetText d->filenameBox, "created-by-dialog", -1
browser_Click d->btn_ok
browser_Require d->creating_folder = 0 AndAlso Right(d->current_path, 17) = "created-by-dialog", "folder creation navigates"
browser_Click d->btn_new
browser_Key FB.SC_ESCAPE
browser_Require d->creating_folder = 0 AndAlso d->finished = 0, "escape aborts folder creation"
browser_Click d->btn_ok
browser_Require d->finished = 1 AndAlso d->selected_file = d->current_path, "select current folder"
gui_RemoveWidgetPtr root
browser_Require CurDir = original_directory AndAlso gui_IsModalOpen() = 0, "directory and modal cleanup"

root = filedialog_CreateAtPath("bounded", 40, 30, fixture_path & "/alpha")
d = Cast(FileDialogData Ptr, root->data)
browser_Require d->entry_count = 0, "empty fixture for bounded listing"
For entry_index As Integer = 0 To FILEDIALOG_MAX_ENTRIES - 1
    Dim As String synthetic_name = "synthetic-" & LTrim(Str(entry_index)) & ".txt"
    If filedialog_AddEntry(synthetic_name, 0, d) Then browser_Require 0, "premature entry cap"
Next entry_index
Dim As String overflow_name = "overflow.txt"
browser_Require filedialog_AddEntry(overflow_name, 0, d) <> 0 AndAlso d->truncated, "entry count cap"
filedialog_RebuildView root
browser_Require listbox_GetItemCount(d->lst) = LISTBOX_MAX_ITEMS AndAlso InStr(label_GetText(d->statusLabel), "limit"), "bounded list and visible truncation"
d->entry_count = 0 : d->name_bytes = FILEDIALOG_MAX_NAME_BYTES : d->truncated = 0
browser_Require filedialog_AddEntry(overflow_name, 0, d) <> 0 AndAlso d->truncated, "name storage cap"
gui_RemoveWidgetPtr root
browser_Require system_PathExists(fixture_path & "/existing.txt"), "safe existence query"
browser_Require system_PathExists(fixture_path & "/does-not-exist") = 0, "missing existence query"
browser_Require filedialog_GetParentPath(filedialog_ResolvePath(fixture_path & "/alpha/", original_directory)) = filedialog_ResolvePath(fixture_path, original_directory), "trailing slash parent"
#If Defined(__FB_WIN32__)
browser_Require filedialog_GetParentPath("C:\") = "C:\", "drive root"
browser_Require filedialog_GetParentPath("\\server\share\") = "\\server\share", "UNC root"
browser_Require filedialog_IsSafeFilename("CON.txt") = 0, "reserved Windows device"
#Else
browser_Require filedialog_GetParentPath("/") = "/", "Unix root"
#EndIf
backend_Exit
Print "FILEDIALOG_BROWSER_PASS checks="; browser_checks
End 0
/' end of filedialog_browser_smoke.bas '/
