/'
    Project: omaGUI qualification
    File: navigation_scaled_pixels.bas
    Targets: FreeBASIC fb with the optional navigation profile.
    Module API: Standalone drawable graphics qualification.
    Purpose: Check logical pixel coverage at a fractional display scale.
    Responsibilities: Check filled pixels, strokes and clipped text.
    This file intentionally does NOT contain:
        - a visible desktop window
        - physical input
'/
#lang "fb"
#define OMAGUI_NAVIGATION_EXTENSIONS
#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

backend_SetDisplayOptions 0, 150
backend_Init 100, 100, BACKEND_HEADLESS_DRAWABLE
Dim Shared As Integer screen_w, screen_h, depth, bytes_per_pixel, pitch
ScreenInfo screen_w, screen_h, depth, bytes_per_pixel, pitch
If screen_w <= 100 OrElse screen_h <= 100 OrElse depth <> 32 OrElse _
   bytes_per_pixel <> 4 OrElse ScreenPtr = 0 Then
    backend_Exit
    Print "NAVIGATION_SCALED_SCREEN_FAIL "; screen_w; " "; screen_h; " "; _
        depth; " "; bytes_per_pixel; " "; pitch
    End 1
End If

Sub check_pixels(ByVal logical_w As Integer, ByVal logical_h As Integer, _
    ByVal expected_minimum As Integer)
    omagui_nav_logical_w = logical_w: omagui_nav_logical_h = logical_h
    backend_NavigationClip 0, 0, logical_w - 1, logical_h - 1
    backend_Clear RGB(255, 255, 255)
    For y As Integer = 10 To 17
        For x As Integer = 10 To 17
            If y = 10 Then
                backend_NavigationPlotPixel x, y, RGB(0, 0, 0)
            Else
                backend_PSet x, y, RGB(0, 0, 0)
            End If
        Next
    Next
    Dim As Integer min_x = screen_w, min_y = screen_h, max_x = -1, max_y = -1
    Dim As Integer black_count = 0
    ScreenLock
    Dim pixels As UByte Ptr = ScreenPtr
    For y As Integer = 0 To screen_h - 1
        For x As Integer = 0 To screen_w - 1
            Dim pixel_value As ULong = *Cast(ULong Ptr, pixels + y * pitch + x * 4)
            If (pixel_value And &hFFFFFF) = 0 Then
                black_count += 1
                If x < min_x Then min_x = x
                If x > max_x Then max_x = x
                If y < min_y Then min_y = y
                If y > max_y Then max_y = y
            End If
        Next
    Next
    ScreenUnlock
    If black_count < expected_minimum OrElse _
       black_count <> (max_x - min_x + 1) * (max_y - min_y + 1) Then
        backend_Exit
        Print "NAVIGATION_SCALED_PIXELS_FAIL "; logical_w; " "; logical_h; " "; black_count
        End 1
    End If
End Sub

check_pixels 100, 100, 100
check_pixels 97, 115, 80
check_pixels 150, 150, 64
check_pixels 200, 200, 30

' Even logical indices have no filled area at exactly half scale.
' Horizontal, vertical and single-point strokes must keep a pixel.
omagui_nav_logical_w = screen_w * 2: omagui_nav_logical_h = screen_h * 2
backend_NavigationClip 0, 0, omagui_nav_logical_w - 1, omagui_nav_logical_h - 1
backend_Clear RGB(255, 255, 255)
backend_Line 10, 10, 90, 10, RGB(0, 0, 0)
backend_Line 10, 10, 10, 90, RGB(0, 0, 0)
backend_Line 50, 52, 50, 52, RGB(0, 0, 0)
For strokePixel As Integer = 5 To 45
    If (Point(strokePixel, 5) And &hFFFFFF) <> 0 OrElse _
       (Point(5, strokePixel) And &hFFFFFF) <> 0 Then
        backend_Exit
        Print "NAVIGATION_SCALED_STROKE_FAIL "; strokePixel
        End 1
    End If
Next strokePixel
If (Point(25, 26) And &hFFFFFF) <> 0 Then
    backend_Exit
    Print "NAVIGATION_SCALED_STROKE_POINT_FAIL"
    End 1
End If

omagui_nav_logical_w = 100: omagui_nav_logical_h = 100
backend_NavigationClip 0, 0, 99, 99
backend_Clear RGB(255, 255, 255)
backend_SetClip 10, 55, 80, 40
backend_Print 12, 58, RGB(0, 0, 0), "abc"
backend_ResetClip
Dim As Integer text_pixels = 0
Dim As Integer text_min_x = screen_w, text_min_y = screen_h
Dim As Integer text_max_x = -1, text_max_y = -1
ScreenLock
Dim text_buffer As UByte Ptr = ScreenPtr
For y As Integer = 0 To screen_h - 1
    For x As Integer = 0 To screen_w - 1
        Dim pixel_value As ULong = *Cast(ULong Ptr, text_buffer + y * pitch + x * 4)
        If (pixel_value And &hFFFFFF) <> &hFFFFFF Then
            text_pixels += 1
            If x < text_min_x Then text_min_x = x
            If x > text_max_x Then text_max_x = x
            If y < text_min_y Then text_min_y = y
            If y > text_max_y Then text_max_y = y
        End If
    Next
Next
ScreenUnlock
Dim As Integer clip_left = CInt(Int(10 * (screen_w - 1) / 99.0))
Dim As Integer clip_top = CInt(Int(55 * (screen_h - 1) / 99.0))
Dim As Integer clip_right = CInt(Int(89 * (screen_w - 1) / 99.0))
Dim As Integer clip_bottom = CInt(Int(94 * (screen_h - 1) / 99.0))
If text_pixels = 0 OrElse text_min_x < clip_left OrElse text_max_x > clip_right OrElse _
   text_min_y < clip_top OrElse text_max_y > clip_bottom Then
    backend_Exit
    Print "NAVIGATION_SCALED_TEXT_CLIP_FAIL"
    End 1
End If

' A clip must preserve the position of every glyph, including the first one.
Dim As ULong reference_pixels(0 To 89, 0 To 49)
omagui_nav_logical_w = CInt((screen_w - 1) / 1.063) + 1
omagui_nav_logical_h = CInt((screen_h - 1) / 1.063) + 1
backend_NavigationClip 0, 0, omagui_nav_logical_w - 1, omagui_nav_logical_h - 1
backend_Clear RGB(255, 255, 255)
backend_PrintFontPercent 13, 5, RGB(0, 0, 0), "abc", BACKEND_FONT_DEFAULT, 100
ScreenLock
text_buffer = ScreenPtr
For y As Integer = 0 To 49
    For x As Integer = 0 To 89
        reference_pixels(x, y) = *Cast(ULong Ptr, text_buffer + y * pitch + x * 4) And &hFFFFFF
    Next
Next
ScreenUnlock
backend_Clear RGB(255, 255, 255)
backend_SetClip 8, 0, 180, 44
backend_SetClip 10, 2, 176, 40
backend_PrintFontPercent 13, 5, RGB(0, 0, 0), "abc", BACKEND_FONT_DEFAULT, 100
backend_ResetClip
backend_ResetClip
Dim As Integer mismatched_pixels = 0
ScreenLock
text_buffer = ScreenPtr
For y As Integer = 0 To 49
    For x As Integer = 0 To 89
        Dim pixel_value As ULong = *Cast(ULong Ptr, text_buffer + y * pitch + x * 4) And &hFFFFFF
        If pixel_value <> reference_pixels(x, y) Then mismatched_pixels += 1
    Next
Next
ScreenUnlock
If mismatched_pixels <> 0 Then
    backend_Exit
    Print "NAVIGATION_SCALED_TEXT_POSITION_FAIL "; mismatched_pixels
    End 1
End If

' An application may already hold SCREENLOCK while omaGUI draws text. Both
' paths must blend and clip the same pixels on a nonuniform background.
Sub draw_navigation_text_cases()
    backend_PrintFontAlpha 13, 5, RGB(10, 180, 220), "abc", BACKEND_FONT_DEFAULT, 127
    backend_PrintScaledFontAlpha 13, 19, RGB(230, 40, 80), "A", BACKEND_FONT_DEFAULT, 2, 2, 191
    backend_PrintFontPercent 42, 21, RGB(30, 30, 30), "xy", BACKEND_FONT_DEFAULT, 125
End Sub

backend_Clear RGB(32, 64, 96)
backend_Rect 20, 0, 30, 50, RGB(190, 110, 45), -1
backend_SetClip 8, 0, 90, 44
draw_navigation_text_cases
backend_ResetClip
ScreenLock
text_buffer = ScreenPtr
For y As Integer = 0 To 49
    For x As Integer = 0 To 89
        reference_pixels(x, y) = *Cast(ULong Ptr, text_buffer + y * pitch + x * 4) And &hFFFFFF
    Next
Next
ScreenUnlock

backend_Clear RGB(32, 64, 96)
backend_Rect 20, 0, 30, 50, RGB(190, 110, 45), -1
backend_SetClip 8, 0, 90, 44
ScreenLock
draw_navigation_text_cases
ScreenUnlock
backend_ResetClip
mismatched_pixels = 0
ScreenLock
text_buffer = ScreenPtr
For y As Integer = 0 To 49
    For x As Integer = 0 To 89
        Dim pixel_value As ULong = *Cast(ULong Ptr, text_buffer + y * pitch + x * 4) And &hFFFFFF
        If pixel_value <> reference_pixels(x, y) Then mismatched_pixels += 1
    Next
Next
ScreenUnlock
If mismatched_pixels <> 0 Then
    backend_Exit
    Print "NAVIGATION_SCALED_TEXT_LOCK_FAIL "; mismatched_pixels
    End 1
End If
backend_Exit
Print "NAVIGATION_SCALED_PIXELS_PASS"
End 0
' end of navigation_scaled_pixels.bas
