/'
    Project: Tiko Editor Native Branding
    -------------------------------------

    File: tiko_native_branding.bi

    Purpose:
        Create portable logo widgets from Tiko's original artwork.

    Responsibilities:
        - find the packaged or source-tree logo
        - scale its pixels with alpha-aware sampling
        - release the decoded image with its owning widget

    This file intentionally does NOT contain:
        - dialog layout or input handling
        - image decoders or platform window icons
'/

#pragma once

Private Sub tiko_LogoRender(ByVal w As Widget Ptr)
    Dim As RasterImage Ptr logoImage = w->data
    If logoImage <> 0 Then backend_DrawImage(w->ax, w->ay, logoImage->pixels, -1)
End Sub

Private Sub tiko_LogoDestroy(ByVal w As Widget Ptr)
    rasterimage_Destroy(Cast(RasterImage Ptr, w->data))
    w->data = 0
End Sub

Private Function tiko_CreateLogoWidget(ByVal widgetName As String, ByVal x As Integer, ByVal y As Integer, ByVal size As Integer) As Widget Ptr
    Dim As RasterImage Ptr logoImage
    Dim As String errorText
    ' gfxlib 1.10 cannot BLOAD PNG. The BMP copy retains the same alpha pixels.
    Dim As String logoPaths(0 To 5) = { _
        tiko_AssetDirectory() & "/app.png", tiko_AssetDirectory() & "/app.bmp", _
        ExePath & "/../src/Images/app.png", ExePath & "/../src/Images/app.bmp", _
        CurDir & "/src/Images/app.png", CurDir & "/src/Images/app.bmp" _
    }
    If size < 1 OrElse size > 256 Then Return 0
    For pathIndex As Integer = 0 To UBound(logoPaths)
        If rasterimage_LoadFile(logoPaths(pathIndex), logoImage, errorText) <> 0 Then Exit For
    Next pathIndex
    If logoImage = 0 Then Return 0
    If rasterimage_ScaleToFit(logoImage, size, size, errorText, -1, -1) = 0 Then
        rasterimage_Destroy(logoImage)
        Return 0
    End If
    Dim As Widget Ptr logoWidget = New Widget
    If logoWidget = 0 Then
        rasterimage_Destroy(logoImage)
        Return 0
    End If
    logoWidget->name = widgetName
    logoWidget->x = x : logoWidget->y = y
    logoWidget->w = logoImage->width : logoWidget->h = logoImage->height
    logoWidget->visible = -1 : logoWidget->enabled = -1
    logoWidget->data = logoImage
    logoWidget->render = @tiko_LogoRender
    logoWidget->destroy = @tiko_LogoDestroy
    Return logoWidget
End Function

' end of tiko_native_branding.bi
