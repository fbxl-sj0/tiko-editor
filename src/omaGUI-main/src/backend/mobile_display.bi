/'
    Project: omaGUI
    File: mobile_display.bi
    Targets: FreeBASIC gfxlib backends.
    Module API: Display and software keyboard declarations for GUI clients.
    Purpose: Declare responsive display and software-keyboard backend operations.
    Responsibilities: Keep platform controls behind the GUI backend boundary.
    This file intentionally does NOT contain:
        Widgets or application layout policy.
'/
#ifndef __OMAGUI_MOBILE_DISPLAY_BI__
#define __OMAGUI_MOBILE_DISPLAY_BI__
' Numeric ScreenControl IDs keep these extensions available with older fbgfx headers.
Const BACKEND_DEVICE_CLASS_UNKNOWN As Integer = 0
Const BACKEND_DEVICE_CLASS_DESKTOP As Integer = 1
Const BACKEND_DEVICE_CLASS_HANDHELD As Integer = 2
Declare Function backend_DeviceClass() As Integer
Declare Sub backend_SetResponsiveDisplay(ByVal enabled As Integer)
' Games with authored full-screen layouts can opt into a minimum logical
' canvas. Zero restores density-only sizing. Native pixels remain unchanged.
Declare Sub backend_SetResponsiveMinimumSize(ByVal widthValue As Integer, ByVal heightValue As Integer)
#ifdef __FB_ANDROID__
' NativeActivity hosts can provide their current decor geometry before
' polling. Pass zero dimensions to use the gfx runtime sample.
Declare Sub backend_SetAndroidSurfaceSize( _
    ByVal widthValue As Integer, ByVal heightValue As Integer, ByVal dpiValue As Integer)
#endif
Declare Function backend_PollResponsiveDisplay() As Integer
Declare Function backend_DeviceIsHandheld() As Integer
Type BackendSoftKeyboardRequest As Sub(ByVal visible As Integer)
Declare Sub backend_SetSoftKeyboardRequestHandler(ByVal handler As BackendSoftKeyboardRequest)
Declare Sub backend_SetSoftKeyboard(ByVal visible As Integer)
' Pending expresses an unacknowledged show request, not observed visibility.
Declare Function backend_SoftKeyboardPending() As Integer
Declare Function backend_SoftKeyboardActive() As Integer
Declare Function backend_SoftKeyboardMayOverlap() As Integer
Declare Function backend_SoftKeyboardOcclusionTop() As Integer
Declare Sub backend_ClearTextInputRegions()
Declare Sub backend_TextInputRegion(ByVal x As Integer, ByVal y As Integer, ByVal w As Integer, ByVal h As Integer)
Declare Function backend_MaximizeWindow() As Integer
Declare Sub backend_ClearSoftKeyboardRegions()
Declare Sub backend_SetSoftKeyboardRegion(ByVal x As Integer, ByVal y As Integer, ByVal widthValue As Integer, ByVal heightValue As Integer)
#ifdef OMAGUI_ANDROID_NATIVE_BRIDGE
Extern "C"
    Declare Function omagui_android_metrics(ByRef w As Long,ByRef h As Long,ByRef dpi As Long,ByRef x As Long,ByRef y As Long,ByRef usableW As Long,ByRef usableH As Long) As Long
    Declare Function omagui_android_pointer(ByRef x As Long,ByRef y As Long,ByRef buttons As Long) As Long
    Declare Function omagui_android_touch_count() As Long
    Declare Function omagui_android_take_touch_cancel() As Long
    Declare Function omagui_android_touch(ByVal index As Long,ByRef x As Long,ByRef y As Long,ByRef id As Long) As Long
    Declare Sub omagui_android_present()
    Declare Sub omagui_android_poll_keys()
    Declare Sub omagui_android_keyboard(ByVal visible As Long)
    Declare Function omagui_android_keyboard_active() As Long
End Extern
#endif
#endif
' end of mobile_display.bi
