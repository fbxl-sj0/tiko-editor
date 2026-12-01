/'
    Project: omaGUI
    File: backend_text_style.bi

    Targets: FreeBASIC fb dialect; the including application selects the native backend.
    Module API: omaGUI declarations and implementation for backend_text_style.
    Purpose: Render optional styles using the embedded bitmap glyph coverage.
    Responsibilities:
        - synthesize bold and italic without platform font dependencies
        - draw underline and strikeout within the existing line height
        - preserve advance widths, clipping, and the ordinary rendering path

    This file intentionally does NOT contain:

        - widget state or text layout
    Private implementation include for backend_gfxlib.bas. Drawing stays on the
    GUI thread and borrows immutable glyph tables from backend_FontGlyph.
'/
#ifndef __BACKEND_TEXT_STYLE_BI__
#define __BACKEND_TEXT_STYLE_BI__

Sub backend_PrintStyled( _
    ByVal x As Integer, ByVal y As Integer, ByVal clr As ULong, _
    ByVal text As String, ByVal text_style As Integer, _
    ByVal font_id As Integer _
)
    ' Drawable tests own a real framebuffer; only screenless mode omits text.
    ' state is declared by the including backend module.
    If backend_HeadlessActive = BACKEND_HEADLESS Then Exit Sub
    If (text_style And Not BACKEND_TEXT_STYLE_ALL) <> 0 Then Exit Sub
    If text_style = BACKEND_TEXT_STYLE_NORMAL Then
        backend_PrintFont x, y, clr, text, font_id
        Exit Sub
    End If
    ' Match the bounded coordinates used by the ordinary renderer.
    If x < -1000000 OrElse x > 1000000 OrElse y < -1000000 OrElse y > 1000000 Then Exit Sub
    Dim As Integer clip_x, clip_y, clip_width, clip_height
    backend_GetClip clip_x, clip_y, clip_width, clip_height
    If clip_width <= 0 OrElse clip_height <= 0 Then Exit Sub
    Dim As Integer current_x = x
    Dim As Integer previous_cell_x = x, previous_cell_advance
    Dim As Integer font_height = backend_GetTextHeightFont(font_id)
    Dim As Integer bold_extra = IIf(text_style And BACKEND_TEXT_STYLE_BOLD, 1, 0)
    Dim As Integer byte_index = 0
    While byte_index < Len(text)
        Dim As Integer character_code = backend_ReadUTF8Codepoint(text, byte_index)
        Dim As UByte Ptr glyph = backend_FontGlyph(font_id, character_code)
        If glyph = 0 Then Continue While
        ' The embedded generator owns each block: byte width, byte height,
        ' then exactly width * height row-major coverage bytes. Bold's extra
        ' column reads only the preceding source pixel, never beyond the block.
        Dim As Integer glyph_width = glyph[0]
        Dim As Integer glyph_height = glyph[1]
        Dim As Integer glyph_advance = backend_FontGlyphAdvance(font_id, character_code, glyph)
        Dim As Integer bearing_x, bearing_y
        backend_FontGlyphBearing font_id, character_code, glyph, bearing_x, bearing_y
        ' Keep the ordinary pen and combining-mark position. Synthetic styles
        ' change coverage only, so layout and the renderer agree on advances.
        Dim As Integer glyph_x = backend_ZeroAdvanceGlyphPenX(current_x, previous_cell_x, _
            previous_cell_advance, glyph_advance, glyph_width, bearing_x, 1, 1) + bearing_x
        Dim As Integer glyph_y = y + bearing_y
        If current_x >= clip_x + clip_width AndAlso glyph_x >= clip_x + clip_width AndAlso glyph_advance > 0 Then Exit While
        ' Italic rows move right by one pixel for each four rows above the
        ' baseline. Overhang is ink only; caret and selection advances stay put.
        Dim As Integer overhang = bold_extra
        If text_style And BACKEND_TEXT_STYLE_ITALIC Then overhang += font_height \ 4
        If glyph_x + glyph_width + overhang > clip_x AndAlso glyph_y + glyph_height > clip_y AndAlso glyph_y < clip_y + clip_height Then
            For pixel_y As Integer = 0 To glyph_height - 1
                If glyph_y + pixel_y < clip_y OrElse glyph_y + pixel_y >= clip_y + clip_height Then Continue For
                Dim As Integer row_shift = 0
                Dim As Integer line_row = bearing_y + pixel_y
                If line_row < 0 Then line_row = 0
                If (text_style And BACKEND_TEXT_STYLE_ITALIC) AndAlso line_row < font_height Then row_shift = (font_height - 1 - line_row) \ 4
                For pixel_x As Integer = 0 To glyph_width - 1 + bold_extra
                    Dim As Integer alpha = 0
                    If pixel_x < glyph_width Then alpha = glyph[2 + pixel_y * glyph_width + pixel_x]
                    If bold_extra AndAlso pixel_x > 0 Then
                        Dim As Integer left_alpha = glyph[2 + pixel_y * glyph_width + pixel_x - 1]
                        ' Union coverage once, rather than darkening overlapping
                        ' antialiased pixels by painting the same glyph twice.
                        If left_alpha > alpha Then alpha = left_alpha
                    End If
                    If alpha > 0 Then backend_PSetAlpha glyph_x + pixel_x + row_shift, glyph_y + pixel_y, clr, alpha
                Next pixel_x
            Next pixel_y
        End If
        ' Decorations use the line and the pen advance, including spaces.
        ' A zero-advance mark already belongs to the decorated base cell.
        If glyph_advance > 0 Then
            If font_height > 1 Then
                If text_style And BACKEND_TEXT_STYLE_UNDERLINE Then _
                    backend_Line current_x, y + font_height - 2, current_x + glyph_advance - 1, y + font_height - 2, clr
                If text_style And BACKEND_TEXT_STYLE_STRIKEOUT Then _
                    backend_Line current_x, y + font_height \ 2, current_x + glyph_advance - 1, y + font_height \ 2, clr
            End If
            previous_cell_x = current_x
            previous_cell_advance = glyph_advance
        End If
        current_x += glyph_advance
    Wend
End Sub

#endif
/' end of backend_text_style.bi '/
