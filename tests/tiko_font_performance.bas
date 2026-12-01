/'
    Project: Tiko Editor performance qualification
    File: tiko_font_performance.bas
    Purpose: Measure bundled font loading on native targets and DOSBox-X.
    Responsibilities: Load the production font packs, record elapsed times
        and sample their retained glyph bytes without changing source assets.
    This file does not dispatch input or benchmark application frames.
'/
#lang "fb"
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Private Sub fontPerf_Record(ByRef labelText As Const String, _
    ByVal seconds As Double, ByVal result As LongInt)
    Dim As Integer reportFile = FreeFile
    If Open("FONT.TXT" For Append As #reportFile) <> 0 Then End 90
    Print #reportFile, labelText; ";"; seconds; ";"; result
    Close #reportFile
End Sub

Dim As String fontDirectory = Command(1)
If fontDirectory = "" Then End 91
backend_Init 1024, 768, 0, 0, BACKEND_COLOR_DEPTH_TRUE_COLOR
Dim As Integer fontIds(0 To 4) = {BACKEND_FONT_DEFAULT, _
    BACKEND_FONT_ARIAL_12_BOLD, BACKEND_FONT_CASCADIA_MONO, _
    BACKEND_FONT_UNICODE_FALLBACK, BACKEND_FONT_TERMINAL}
Dim As String fontNames(0 To 4) = {"noto_sans_ui.ogf", _
    "noto_sans_ui_bold.ogf", "cascadia_mono.ogf", _
    "noto_sans_cjk_sc.ogf", "terminal_spleen_8x16.ogf"}
For packIndex As Integer = 0 To 4
    fontPerf_Record "start " & fontNames(packIndex), 0, 0
    Dim As Double started = Timer
    Dim As Integer loaded = backend_LoadFontPack(fontIds(packIndex), _
        fontDirectory & "/" & fontNames(packIndex))
    Dim As Double elapsed = Timer - started
    If elapsed < 0 Then elapsed += 86400
    fontPerf_Record fontNames(packIndex), elapsed, loaded
    If loaded = 0 Then
        backend_Exit
        End 92
    End If
    ' Check representative glyphs, including the last validated table entry.
    ' This samples bitmap ownership and copy order without adding another
    ' whole-font traversal to the emulator's timed workload.
    Dim As ULong checksum
    With backend_FontPacks(fontIds(packIndex))
        For sampleIndex As Integer = 0 To 31
            Dim As Integer glyphIndex = (CULngInt(sampleIndex) * (.glyph_count - 1)) \ 31
            Dim As UByte Ptr bitmap = .glyphs[glyphIndex].bitmap
            Dim As Integer bitmapBytes = CInt(bitmap[0]) * bitmap[1] + 2
            For byteIndex As Integer = 0 To bitmapBytes - 1
                checksum = (checksum Shl 5) Or (checksum Shr 27)
                checksum Xor= bitmap[byteIndex]
            Next byteIndex
        Next sampleIndex
        fontPerf_Record "sample " & fontNames(packIndex), .glyph_count, checksum
    End With
Next packIndex
backend_Exit
fontPerf_Record "FONT_PERFORMANCE_PASS", 0, -1
End 0
' end of tiko_font_performance.bas
