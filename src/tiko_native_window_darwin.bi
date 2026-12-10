/'
    Project: Tiko Editor Native Window Support
    ------------------------------------------

    File: tiko_native_window_darwin.bi

    Purpose:

        Apply the editor's minimum layout size to its AppKit window.

    Responsibilities:

        - look up the native window through the gfxlib3 window handle
        - set the minimum size in points, excluding the title bar

    This file intentionally does NOT contain:

        - widget layout, Metal drawing, or platform event handling
'/

#pragma once

Private Type TikoMacContentSize
    As Double width, height
End Type

Extern "C"
    Declare Function tiko_MacSelector Alias "sel_registerName"( _
        ByVal selectorName As Const ZString Ptr _
    ) As Any Ptr
    Declare Sub tiko_MacSetContentSize Alias "objc_msgSend"( _
        ByVal windowHandle As Any Ptr, ByVal selector As Any Ptr, _
        ByVal contentSize As TikoMacContentSize _
    )
End Extern


Private Sub tiko_SetMacWindowMinimum(ByVal minimumWidth As Integer, ByVal minimumHeight As Integer)

    Dim As Integer windowHandle
    ScreenControl FB.GET_WINDOW_HANDLE, windowHandle
    If windowHandle = 0 Then Exit Sub

    ' gfxlib3 publishes the NSWindow pointer. Startup runs on AppKit's main
    ' thread, so the selector can update the content minimum directly.
    Dim As TikoMacContentSize size = (CDbl(minimumWidth), CDbl(minimumHeight))
    tiko_MacSetContentSize(CPtr(Any Ptr, windowHandle), _
        tiko_MacSelector("setContentMinSize:"), size)

End Sub

' end of tiko_native_window_darwin.bi
