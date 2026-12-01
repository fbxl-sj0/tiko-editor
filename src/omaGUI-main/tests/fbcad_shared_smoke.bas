/'
    Project: omaGUI qualification
    File: fbcad_shared_smoke.bas
    Purpose: Preserve the portable contracts imported from fbCAD.
    Responsibilities: Image ownership, external fonts, table events, RTF source
        formatting, optional file-dialog controls and the input-route callback.
    This file does not use a desktop clipboard or modify application documents.
    The fixture owns all widgets and images on one GUI thread.
'/
#lang "fb"
#define OMAGUI_IMPLEMENTATION
#define OMAGUI_PORTABLE_ONLY
#define OMAGUI_DISABLE_HOST_CLIPBOARD
#include once "omaGUI.bi"

Dim Shared As Integer checks, routeCalls
Private Sub require(ByVal condition As Integer, ByRef description As Const String)
    checks += 1
    If condition Then Exit Sub
    gui_ResetForTest
    backend_Exit
    Print "FBCAD_SHARED_FAIL: "; description
    End 1
End Sub
Private Sub routeInput(ByVal context As Any Ptr)
    routeCalls += 1
End Sub

backend_Init 640, 480, BACKEND_HEADLESS_DRAWABLE
gui_Init
input_ResetForTest
clipboard_SetHostClipboardEnabled 0
clipboard_SetText "local CAD clipboard"
require clipboard_GetText() = "local CAD clipboard", "clipboard policy alias retains local text"

backend_Clear RGB(12, 34, 56)
Dim As Any Ptr capturedImage = backend_CreateImage(4, 4, 0, 32)
require capturedImage <> 0, "allocate capture image"
require backend_CaptureImage(2, 3, 4, 4, capturedImage), "capture checked drawable rectangle"
require (Point(0, 0, capturedImage) And &hFFFFFF) = (RGB(12, 34, 56) And &hFFFFFF), "captured pixels match the work page"
require backend_CaptureImage(-1, 0, 4, 4, capturedImage) = 0, "reject negative capture origin"
require backend_CaptureImage(639, 479, 4, 4, capturedImage) = 0, "reject capture outside the drawable"
backend_DestroyImage capturedImage
backend_DestroyImage 0

require backend_LoadFontPack(BACKEND_FONT_LAST, "assets/fonts/cascadia_mono.ogf"), "load last external font slot"
Dim As Integer advance, bearingX, bearingY
require backend_GetFontGlyph(BACKEND_FONT_LAST, Asc("A"), advance, bearingX, bearingY) <> 0, "borrow external glyph"
require advance > 0 AndAlso backend_HasFontGlyph(BACKEND_FONT_LAST, Asc("A")), "external glyph metrics and coverage"
require backend_GetFontGlyph(-1, Asc("A"), advance, bearingX, bearingY) = 0, "reject invalid font slot"

Dim As Widget Ptr table = listbox_Create("cad_table", 10, 10, 400, 140)
require table <> 0, "allocate table"
gui_AddWidget table
Dim As ListBoxData Ptr tableData = table->data
tableData->table_column_count = LISTBOX_MAX_TABLE_COLUMNS
For columnIndex As Integer = 0 To LISTBOX_MAX_TABLE_COLUMNS - 1
    tableData->table_column_widths(columnIndex) = 60
    tableData->table_column_titles(columnIndex) = "Column"
Next columnIndex
listbox_AddItem table, "one"
gui_SynchronizeLayout
input_MockMouse 135, 14, 1
gui_UpdateAll
input_MockMouse 135, 14, 0
gui_UpdateAll
Dim As ULongInt clickCount
Dim As Integer clickedColumn
require listbox_GetTableHeaderClick(table, clickCount, clickedColumn), "table header publishes released click"
require clickCount = 1 AndAlso clickedColumn = 2, "six-column table retains exact header identity"
Dim As Integer clickedRow
input_MockMouse 135, 10 + listbox_RowHeight(tableData) + 5, 1
gui_UpdateAll
input_MockMouse 135, 10 + listbox_RowHeight(tableData) + 5, 0
gui_UpdateAll
require listbox_GetTableCellClick(table, clickCount, clickedRow, clickedColumn), "table cell publishes released click"
require clickCount = 1 AndAlso clickedRow = 0 AndAlso clickedColumn = 2, "table cell retains row and column identity"
require listbox_GetKeyboardActivationCount(table) = 0, "pointer cell click preserves keyboard activation count"
require listbox_ActivateSelected(table), "keyboard-style activation accepts selected table row"
require listbox_GetKeyboardActivationCount(table) = 1, "keyboard-style activation retains separate count"
input_MockMouse 135, 10 + listbox_RowHeight(tableData) + 5, 1
gui_UpdateAll
input_MockMouse 195, 10 + listbox_RowHeight(tableData) + 5, 0
gui_UpdateAll
require listbox_GetTableCellClick(table, clickCount, clickedRow, clickedColumn), "previous cell event remains queryable"
require clickCount = 1, "release in another cell does not publish an event"
input_MockMouse 20, 10 + listbox_RowHeight(tableData) + 5, 2
gui_UpdateAll
Dim As Integer contextX, contextY
require listbox_GetContextClickCount(table) = 1, "right press publishes one context event"
require listbox_GetLastContextClick(table, contextX, contextY) AndAlso contextX = 20, "context coordinates remain available after dispatch"
gui_UpdateAll
require listbox_GetContextClickCount(table) = 1, "held right button does not repeat context event"
input_MockMouse 20, 40, 0
gui_UpdateAll

Dim As Widget Ptr rich = rtfview_Create("cad_rtf", 20, 180, 400, 100)
require rich <> 0, "allocate RTF importer view"
gui_AddWidget rich
require rtfview_SetRtf(rich, "{\rtf1\ansi\deff0{\fonttbl{\f0 Arial;}{\f1 Arial;}}\f0\fs24 A\f1 B}"), "parse equivalent display faces with distinct source IDs"
Dim As RtfViewData Ptr richData = rich->data
require richData->run_count = 2, "RTF source-font boundary prevents run coalescing"
require richData->runs(0).source_font_number = 0 AndAlso richData->runs(1).source_font_number = 1, "RTF retains original font numbers"
require richData->runs(0).source_font_halfpoints = 24, "RTF retains original point size"

Dim As Widget Ptr picker = filedialog_CreateAtPath("cad_picker", 0, 0, CurDir)
require picker <> 0, "allocate portable picker"
Dim As FileDialogData Ptr pickerData = picker->data
require filedialog_SetReadOnlyOption(picker, -1), "expose optional read-only checkbox"
require filedialog_SetInitialViewOption(picker, -1), "expose optional initial-view checkbox"
require filedialog_SetSaveOption(picker, "Keep metadata", -1, -1) = 0, "reject save controls in an open dialog"
require filedialog_AddSupportPath(picker, CurDir), "register portable support path"
require filedialog_SetOptionsButton(picker, -1), "expose optional application action"
button_Activate pickerData->btn_options
require filedialog_OptionsRequested(picker), "application action is published"
require filedialog_OptionsRequested(picker) = 0, "application action is consumed once"
Dim As Widget Ptr preview = label_Create("cad_preview", "Preview", 0, 0)
require preview <> 0 AndAlso filedialog_SetPreviewWidget(picker, preview), "attach caller-owned preview widget"
gui_RemoveWidgetPtr picker
require gui_IsWidgetRegistered(preview) = 0, "dialog removal reclaims its preview subtree"
picker = filedialog_CreateSaveAtPath("cad_save", 0, 0, CurDir, "drawing.dxf")
require picker <> 0, "allocate save picker"
require filedialog_SetSaveOption(picker, "Keep metadata", -1, -1), "expose checked application save option"
require filedialog_GetSaveOption(picker), "save option state round trips"
gui_RemoveWidgetPtr picker
gui_SetInputRouteHandler @routeInput
gui_UpdateAll
require routeCalls = 1, "application input route runs once per GUI update"
gui_SetInputRouteHandler 0
gui_ResetForTest
backend_Exit
Print "FBCAD_SHARED_PASS checks="; checks
End 0
' end of fbcad_shared_smoke.bas
