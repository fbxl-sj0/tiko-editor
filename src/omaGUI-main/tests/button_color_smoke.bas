/'
    Project: omaGUI Tests
    ---------------------

    File: button_color_smoke.bas

    Purpose:

        Verify the optional retained push-button face color.

    Responsibilities:

        - construct and render a button in the headless backend
        - distinguish a literal black override from theme-driven rendering
        - clear the override through the checked public API
        - verify readable classic text on light, medium, and dark faces

    This file intentionally does NOT contain:

        - pointer or keyboard activation checks
        - screenshot comparisons

    Targets: FreeBASIC fb dialect; use the owning project's selected build profile.
    Module API: Standalone qualification executable; no application or library entry point.
'/

#lang "fb"

#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"

Private Const BUTTON_COLOR_MINIMUM_GLYPH_DELTA As Integer = 64
Private Const BUTTON_COLOR_DISABLED_DELTA As Integer = 24

Private Function buttonColor_Brightness(ByVal color_value As ULong) As Integer
    ' Integer luma is sufficient for framebuffer observation. A quarter of the
    ' 0..255 range separates a glyph from its face without assuming full alpha.
    Return ( _
        ((color_value Shr 16) And &HFFUL) * 299UL + _
        ((color_value Shr 8) And &HFFUL) * 587UL + _
        (color_value And &HFFUL) * 114UL _
    ) \ 1000UL
End Function


Private Sub buttonColor_GetBrightnessRange( _
    ByVal button_widget As Widget Ptr, _
    ByRef darkest_value As Integer, ByRef brightest_value As Integer _
)
    darkest_value = 255
    brightest_value = 0
    If button_widget = 0 Then Exit Sub
    For pixel_y As Integer = button_widget->ay + 4 To _
            button_widget->ay + button_widget->h - 5
        For pixel_x As Integer = button_widget->ax + 4 To _
                button_widget->ax + button_widget->w - 5
            Dim As ULong pixel_value = CULng(Point(pixel_x, pixel_y))
            Dim As Integer brightness_value = _
                buttonColor_Brightness(pixel_value)
            If brightness_value < darkest_value Then _
                darkest_value = brightness_value
            If brightness_value > brightest_value Then _
                brightest_value = brightness_value
        Next pixel_x
    Next pixel_y
End Sub


Dim As Integer failure_count
Dim As ULong retained_color
Dim As Widget Ptr test_button
Dim As Widget Ptr medium_button
Dim As Widget Ptr dark_button
Dim As Integer darkest_value
Dim As Integer brightest_value
Dim As Integer enabled_light_darkest
Dim As ULong light_face
Dim As ULong medium_face = RGB(67, 149, 177)
Dim As ULong dark_face = RGB(41, 78, 101)

backend_Init 360, 130, BACKEND_HEADLESS_DRAWABLE
gui_Init
test_button = button_Create("button_color", "Run", 10, 10, 100, 28)
If test_button = 0 Then
    Print "button_color_smoke: constructor failed"
    backend_Exit
    End 1
End If
gui_AddWidget test_button

If button_SetBackgroundColor(test_button, RGB(0, 0, 0)) = 0 OrElse _
   button_GetBackgroundColor(test_button, retained_color) = 0 OrElse _
   retained_color <> RGB(0, 0, 0) Then
    Print "FAIL literal black button face"
    failure_count += 1
End If
backend_Clear RGB(200, 200, 200)
gui_RenderAll
backend_Flip
If button_ClearBackgroundColor(test_button) = 0 OrElse _
   button_GetBackgroundColor(test_button, retained_color) <> 0 OrElse _
   button_SetBackgroundColor(0, RGB(1, 2, 3)) <> 0 Then
    Print "FAIL button color clear or null guard"
    failure_count += 1
End If

medium_button = button_Create("button_medium", "Medium", 120, 10, 100, 28)
dark_button = button_Create("button_dark", "Dark", 230, 10, 100, 28)
If medium_button = 0 OrElse dark_button = 0 Then
    Print "button_color_smoke: contrast fixture construction failed"
    gui_ResetForTest
    backend_Exit
    End 1
End If
gui_AddWidget medium_button
gui_AddWidget dark_button
button_SetBackgroundColor medium_button, medium_face
button_SetBackgroundColor dark_button, dark_face

' Reproduce the mixed FS4 palette: white semantic text is unsuitable for the
' normal gray face and medium teal, but remains correct on the dark-blue face.
theme_SetClassicEffects 0, 0
theme_SetClassicColor GUI_CLASSIC_COLOR_COMMAND_TEXT, RGB(255, 255, 255)
theme_SetClassicColor GUI_CLASSIC_COLOR_DISABLED_TEXT, RGB(220, 220, 220)
light_face = current_theme.bg_face
backend_Clear RGB(200, 200, 200)
gui_RenderAll
buttonColor_GetBrightnessRange test_button, darkest_value, brightest_value
enabled_light_darkest = darkest_value
If buttonColor_Brightness(light_face) - darkest_value < _
   BUTTON_COLOR_MINIMUM_GLYPH_DELTA Then
    Print "FAIL light button text brightness"; darkest_value; "to"; brightest_value
    failure_count += 1
End If
buttonColor_GetBrightnessRange medium_button, darkest_value, brightest_value
If buttonColor_Brightness(medium_face) - darkest_value < _
   BUTTON_COLOR_MINIMUM_GLYPH_DELTA Then
    Print "FAIL medium button text brightness"; darkest_value; "to"; brightest_value
    failure_count += 1
End If
buttonColor_GetBrightnessRange dark_button, darkest_value, brightest_value
If brightest_value - buttonColor_Brightness(dark_face) < _
   BUTTON_COLOR_MINIMUM_GLYPH_DELTA Then
    Print "FAIL dark button text brightness"; darkest_value; "to"; brightest_value
    failure_count += 1
End If

test_button->enabled = 0
backend_Clear RGB(200, 200, 200)
gui_RenderAll
buttonColor_GetBrightnessRange test_button, darkest_value, brightest_value
If buttonColor_Brightness(light_face) - darkest_value < _
   BUTTON_COLOR_MINIMUM_GLYPH_DELTA OrElse _
   darkest_value - enabled_light_darkest < BUTTON_COLOR_DISABLED_DELTA Then
    Print "FAIL disabled light button text brightness"; darkest_value; "to"; brightest_value
    failure_count += 1
End If

gui_ResetForTest
backend_Exit
If failure_count <> 0 Then
    Print "button_color_smoke: "; failure_count; " failure(s)"
    End 1
End If
Print "button_color_smoke: PASS"
End 0

/' end of button_color_smoke.bas '/
