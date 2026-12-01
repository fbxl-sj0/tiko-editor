/'
    Project: omaGUI Tests
    File: font_latin1_smoke.bas
    Purpose: Check the small built-in Latin-1 glyph fallback.
    Responsibilities: Verify glyph lookup and caller-provided font precedence.
    This file does not load a host font or open a window.
'/
#lang "fb"
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Private Sub Require(ByVal condition As Integer, ByRef description As Const String)
    If condition Then Exit Sub
    Print "font_latin1_smoke: FAIL "; description
    End 1
End Sub

font_init_pointers()
#ifndef __FB_DOS__
Dim As UByte Ptr missingGlyph = backend_FontGlyph(BACKEND_FONT_DEFAULT, Asc("?"))
Dim As UByte Ptr graveGlyph = backend_FontGlyph(BACKEND_FONT_DEFAULT, &HE0)
Dim As UByte Ptr diaeresisGlyph = backend_FontGlyph(BACKEND_FONT_DEFAULT, &HE4)
Require(graveGlyph <> 0 AndAlso graveGlyph <> missingGlyph, "grave accent glyph")
Require(diaeresisGlyph <> 0 AndAlso diaeresisGlyph <> missingGlyph, "diaeresis glyph")
Require(graveGlyph <> diaeresisGlyph, "different letters retain different bitmaps")
Require(graveGlyph[0] > 0 AndAlso graveGlyph[1] > 0, "glyph dimensions")
Dim As Integer inkPixels = 0
For pixelIndex As Integer = 2 To 1 + graveGlyph[0] * graveGlyph[1]
    If graveGlyph[pixelIndex] <> 0 Then inkPixels += 1
Next pixelIndex
Require(inkPixels > 0, "the accented letter bitmap contains visible pixels")

Dim As UByte customGlyph(0 To 2) = {1, 1, 255}
Dim As UInteger customCodepoint(0 To 0) = {&HE4}
Dim As UByte Ptr customGlyphs(0 To 0)
customGlyphs(0) = @customGlyph(0)
Require(backend_SetUnicodeGlyphs(@customCodepoint(0), @customGlyphs(0), 1) <> 0, _
    "register a caller-provided glyph")
Require(backend_FontGlyph(BACKEND_FONT_DEFAULT, &HE4) = @customGlyph(0), _
    "caller-provided glyph takes precedence")
Require(backend_SetUnicodeGlyphs(0, 0, 0) <> 0, "clear caller-provided glyphs")
Require(backend_FontGlyph(BACKEND_FONT_DEFAULT, &HE4) = diaeresisGlyph, _
    "clearing caller-provided glyphs restores the embedded fallback")
#endif
Print "font_latin1_smoke: passed"
End 0

/' end of font_latin1_smoke.bas '/
