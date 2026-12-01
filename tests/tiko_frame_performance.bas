/'
    Project: Tiko Editor performance qualification
    File: tiko_frame_performance.bas
    Purpose: Measure production startup and editor work on a native drawable.
    Responsibilities: Exercise a large document, retained frames, navigation,
        insertion and scrolling with private settings and bounded workloads.
    This file does not open user documents or replace interactive GUI checks.
'/
#lang "fb"
#define OMAGUI_PROFILE_METRICS
#define TIKO_NO_MAIN
#define TIKO_TEST_SETTINGS
#include once "../src/tiko.bas"

Dim Shared As String framePerf_ReportPath
Dim Shared As Double framePerf_PhaseSeconds(0 To 5)

Private Function framePerf_Elapsed(ByVal started As Double) As Double
    Dim As Double elapsed = Timer - started
    ' TIMER wraps at midnight. Some DOS readings also move backward by a
    ' fraction of a tick; that must not become an artificial 24-hour phase.
    If elapsed < -43200 Then
        elapsed += 86400
    ElseIf elapsed < 0 Then
        elapsed = 0
    End If
    Return elapsed
End Function

Private Sub framePerf_Record(ByRef labelText As Const String, _
    ByVal started As Double, ByVal operations As Integer)
    Dim As Double elapsed = framePerf_Elapsed(started)
    Dim As Integer reportFile = FreeFile
    If Open(framePerf_ReportPath For Append As #reportFile) <> 0 Then End 90
    Print #reportFile, labelText; ";"; elapsed; ";"; operations
    Close #reportFile
End Sub

Private Sub framePerf_Update()
    ' Keep the editor-dependent portion of the production event loop. Worker
    ' completion and startup tools are outside this deterministic workload.
    tiko_ResizeWidgets
    Dim As Double phaseStarted = Timer
    gui_UpdateAll
    framePerf_PhaseSeconds(0) += framePerf_Elapsed(phaseStarted)
    phaseStarted = Timer
    tiko_SyncSplitEditors
    tiko_UpdateActiveEditor
    framePerf_PhaseSeconds(1) += framePerf_Elapsed(phaseStarted)
    phaseStarted = Timer
    tiko_CaptureActiveDocument
    framePerf_PhaseSeconds(2) += framePerf_Elapsed(phaseStarted)
    phaseStarted = Timer
    tiko_ProcessCompletionPointer
    tiko_UpdateAutocomplete
    framePerf_PhaseSeconds(3) += framePerf_Elapsed(phaseStarted)
    phaseStarted = Timer
    tiko_UpdateCallTip
    tiko_ProcessDocumentSelection
    tiko_UpdateWindowTitle
    framePerf_PhaseSeconds(4) += framePerf_Elapsed(phaseStarted)
    phaseStarted = Timer
    tiko_RenderFrame
    framePerf_PhaseSeconds(5) += framePerf_Elapsed(phaseStarted)
End Sub

Private Sub framePerf_ResetPhases()
    For phaseIndex As Integer = 0 To UBound(framePerf_PhaseSeconds)
        framePerf_PhaseSeconds(phaseIndex) = 0
    Next phaseIndex
End Sub

Private Sub framePerf_RecordPhases(ByRef prefixText As Const String, ByVal operations As Integer)
    Dim As String phaseNames(0 To 5) = {"GUI update", "editor indicators", _
        "document capture", "autocomplete", "calltip and title", "render"}
    For phaseIndex As Integer = 0 To UBound(framePerf_PhaseSeconds)
        framePerf_Record prefixText & " " & phaseNames(phaseIndex), _
            Timer - framePerf_PhaseSeconds(phaseIndex), operations
    Next phaseIndex
End Sub

framePerf_ReportPath = Command(1)
If framePerf_ReportPath = "" OrElse Environ("TIKO_TEST_CONFIG") = "" Then End 91
Dim As Integer initialReportFile = FreeFile
If Open(framePerf_ReportPath For Output As #initialReportFile) <> 0 Then End 90
Close #initialReportFile
Dim As Double started = Timer
backend_Init 1024, 768, 0, 0, BACKEND_COLOR_DEPTH_TRUE_COLOR
Dim As Integer initialWidth, initialHeight, initialDepth, initialBpp, initialPitch
Dim As String initialDriver
ScreenInfo initialWidth, initialHeight, initialDepth, initialBpp, initialPitch, , initialDriver
' SCREENINFO reports desktop geometry when SCREENRES failed. That is not a
' drawable workload and must not be reported as a successful native benchmark.
If initialWidth <> 1024 OrElse initialHeight <> 768 OrElse initialDepth <> 32 OrElse _
   initialBpp <> 4 OrElse initialPitch < 1024 * 4 OrElse Len(initialDriver) = 0 Then
    Print "FRAME_PERFORMANCE_NO_DRAWABLE"
    backend_Exit
    End 93
End If
WindowTitle "Tiko performance qualification"
tiko_InitIconGlyphs
backend_SetCustomFont(@tiko_IconGlyphs(32))
tiko_LoadNativeSettings
tiko_LocalizationInit
If backend_HasFontPack(BACKEND_FONT_UNICODE_FALLBACK) = 0 Then
    backend_Exit
    End 92
End If
gui_SetTextTransformHandler(@tiko_TranslateUI)
tiko_InitInterface
tiko_LoadConfiguredTheme
tiko_ApplyEditorPreferences
tiko_ResizeWidgets
tiko_CreateDocument
framePerf_Record "startup with all bundled fonts", started, 1
Dim As Integer diagnosticFile = FreeFile
If Open(framePerf_ReportPath For Append As #diagnosticFile) <> 0 Then End 90
Dim As Integer diagnosticWidth, diagnosticHeight, diagnosticDepth
ScreenInfo diagnosticWidth, diagnosticHeight, diagnosticDepth
Print #diagnosticFile, "drawable geometry;"; diagnosticWidth; ";"; diagnosticHeight; ";"; diagnosticDepth
Print #diagnosticFile, "font spans available;"; backend_FontSpanBegin(16, 16)
Close #diagnosticFile

Dim As Integer fixtureRows = 5000
If Command(2) <> "" Then fixtureRows = ValInt(Command(2))
If fixtureRows < 20 OrElse fixtureRows > 5000 Then End 94
Dim As String sourceText
For rowIndex As Integer = 0 To fixtureRows - 1
    sourceText &= "Dim As Integer value" & LTrim(Str(rowIndex)) & " = 12345 ' performance fixture" & Chr(13, 10)
Next rowIndex
Dim As TextBoxData Ptr d = Cast(TextBoxData Ptr, tiko_EditorPrimary->data)
textbox_SetText tiko_EditorPrimary, sourceText, -1
gui_SetFocus tiko_EditorPrimary
d->active = -1
d->caret_visible = 0
tiko_CaptureActiveDocument
started = Timer
framePerf_Update
framePerf_Record "first large document frame", started, 1
diagnosticFile = FreeFile
If Open(framePerf_ReportPath For Append As #diagnosticFile) <> 0 Then End 90
Print #diagnosticFile, "layout diagnostics;"; d->wordwrap; ";"; d->metrics_row_count; ";"; d->metrics_valid; ";"; d->metrics_row_source_length; ";"; textbox_FontPercent(d); ";"; tiko_KeywordCase
Close #diagnosticFile


started = Timer
For frameIndex As Integer = 1 To 30
    tiko_RenderFrame
Next frameIndex
framePerf_Record "idle render", started, 30
started = Timer
For frameIndex As Integer = 1 To 30
    framePerf_Update
Next frameIndex
framePerf_Record "idle editor update and render", started, 30

started = Timer
For frameIndex As Integer = 1 To 10
    gui_InvalidateAll
    tiko_RenderFrame
Next frameIndex
framePerf_Record "complete redraw", started, 10

Dim As Integer editPosition = Len(d->text) - 100
Dim As String editLocation = "near document end"
If Command(3) = "middle" Then
    editPosition = Len(d->text) \ 2
    editLocation = "inside viewport"
    textbox_SetSelectionRange tiko_EditorPrimary, editPosition, 0
    ' Keep rows below the caret visible. Automatic downward navigation puts
    ' the caret at the bottom, which cannot measure clipped-tail savings.
    d->v_scroll = textbox_VisualLineForPosition(d->text, editPosition, 0, _
        textbox_ContentWidth(tiko_EditorPrimary, d), d) - 10
    If d->v_scroll < 0 Then d->v_scroll = 0
    framePerf_Update
End If
textbox_SetSelectionRange tiko_EditorPrimary, editPosition, 0
Dim As Double selectionSeconds, updateSeconds, operationStarted
framePerf_ResetPhases
started = Timer
For frameIndex As Integer = 1 To 20
    operationStarted = Timer
    textbox_SetSelectionRange tiko_EditorPrimary, editPosition + frameIndex, 0
    selectionSeconds += framePerf_Elapsed(operationStarted)
    operationStarted = Timer
    framePerf_Update
    updateSeconds += framePerf_Elapsed(operationStarted)
Next frameIndex
framePerf_Record "caret navigation " & editLocation, started, 20
framePerf_Record "navigation selection work", Timer - selectionSeconds, 20
framePerf_Record "navigation update and render work", Timer - updateSeconds, 20
framePerf_RecordPhases "navigation", 20

diagnosticFile = FreeFile
If Open(framePerf_ReportPath For Append As #diagnosticFile) <> 0 Then End 90
Print #diagnosticFile, "layout key diagnostics;"; IIf(d->metrics_state_handler <> 0, -1, 0); ";"; d->metrics_maximum_width; ";"; d->metrics_horizontal_visible; ";"; textbox_ContentWidth(tiko_EditorPrimary, d)
Close #diagnosticFile
Dim As Integer beforeLength = Len(d->text)
selectionSeconds = 0
updateSeconds = 0
framePerf_ResetPhases
started = Timer
For frameIndex As Integer = 1 To 10
    operationStarted = Timer
    textbox_InsertAtSelection tiko_EditorPrimary, "x"
    selectionSeconds += framePerf_Elapsed(operationStarted)
    operationStarted = Timer
    framePerf_Update
    updateSeconds += framePerf_Elapsed(operationStarted)
Next frameIndex
framePerf_Record "insert and update " & editLocation, started, 10
framePerf_Record "insertion work", Timer - selectionSeconds, 10
framePerf_Record "insertion update and render work", Timer - updateSeconds, 10
framePerf_RecordPhases "insertion", 10
If Len(d->text) <> beforeLength + 10 Then
    gui_ResetForTest
    backend_Exit
    End 93
End If

started = Timer
For frameIndex As Integer = 1 To 20
    d->v_scroll = frameIndex * 100
    framePerf_Update
Next frameIndex
framePerf_Record "scroll and update", started, 20
diagnosticFile = FreeFile
If Open(framePerf_ReportPath For Append As #diagnosticFile) <> 0 Then End 90
Print #diagnosticFile, "layout measurement counts;"; textbox_ProfileMetricsFull; ";"; textbox_ProfileMetricsRow
Close #diagnosticFile
gui_ResetForTest
backend_Exit
framePerf_Record "FRAME_PERFORMANCE_PASS", Timer, 1
End 0
' end of tiko_frame_performance.bas
