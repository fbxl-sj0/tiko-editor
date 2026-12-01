/'
    Project: Tiko Editor Native File Encoding
    ------------------------------------------

    File: tiko_native_encoding.bi

    Purpose:

        Convert source-file encodings to and from the editor's UTF-8 buffer.

    Responsibilities:

        - detect UTF-8 and UTF-16 little-endian BOMs
        - validate BOM-less UTF-8 before classifying legacy ANSI files
        - encode and decode ANSI, UTF-8, UTF-8 BOM, and UTF-16 BOM data
        - keep conversions bounded by the source-file limits

    This file intentionally does NOT contain:

        - source-file I/O or line-ending normalization
        - document dirty-state and status-bar behavior
        - locale or operating-system code-page APIs
'/

#pragma once

' -------------------------------------------------------------------------
' UTF-8 codepoint helpers
' -------------------------------------------------------------------------

Private Function tiko_EncodingAppendUtf8( _
    ByRef outputText As String, ByRef outputPosition As Integer, _
    ByVal codePoint As ULong _
) As Integer

    Dim As Integer outputCapacity = Len(outputText)
    Dim As Integer bytesNeeded

    If codePoint <= &H7F Then
        bytesNeeded = 1
    Elseif codePoint <= &H7FF Then
        bytesNeeded = 2
    Elseif codePoint <= &HFFFF Then
        If codePoint >= &HD800 AndAlso codePoint <= &HDFFF Then _
            codePoint = &HFFFD
        bytesNeeded = 3
    Elseif codePoint <= &H10FFFF Then
        bytesNeeded = 4
    Else
        codePoint = &HFFFD
        bytesNeeded = 3
    End If

    If outputPosition < 0 OrElse _
       bytesNeeded > outputCapacity - outputPosition Then Return 0

    Select Case bytesNeeded
    Case 1
        outputText[outputPosition] = CInt(codePoint)
    Case 2
        outputText[outputPosition] = CInt(&HC0 Or (codePoint Shr 6))
        outputText[outputPosition + 1] = CInt( _
            &H80 Or (codePoint And &H3F) _
        )
    Case 3
        outputText[outputPosition] = CInt(&HE0 Or (codePoint Shr 12))
        outputText[outputPosition + 1] = CInt( _
            &H80 Or ((codePoint Shr 6) And &H3F) _
        )
        outputText[outputPosition + 2] = CInt( _
            &H80 Or (codePoint And &H3F) _
        )
    Case 4
        outputText[outputPosition] = CInt(&HF0 Or (codePoint Shr 18))
        outputText[outputPosition + 1] = CInt( _
            &H80 Or ((codePoint Shr 12) And &H3F) _
        )
        outputText[outputPosition + 2] = CInt( _
            &H80 Or ((codePoint Shr 6) And &H3F) _
        )
        outputText[outputPosition + 3] = CInt( _
            &H80 Or (codePoint And &H3F) _
        )
    End Select

    outputPosition += bytesNeeded
    Return -1

End Function


Private Function tiko_EncodingDecodeUtf8At( _
    ByRef sourceText As Const String, ByRef bytePosition As Integer, _
    ByRef codePoint As ULong _
) As Integer

    Dim As Integer byteCount
    Dim As ULong firstByte
    Dim As ULong secondByte
    Dim As ULong thirdByte
    Dim As ULong fourthByte

    If bytePosition < 0 OrElse bytePosition >= Len(sourceText) Then Return 0
    firstByte = sourceText[bytePosition]

    If firstByte < &H80 Then
        codePoint = firstByte
        bytePosition += 1
        Return -1
    Elseif firstByte >= &HC2 AndAlso firstByte <= &HDF Then
        byteCount = 2
        codePoint = firstByte And &H1F
    Elseif firstByte >= &HE0 AndAlso firstByte <= &HEF Then
        byteCount = 3
        codePoint = firstByte And &HF
    Elseif firstByte >= &HF0 AndAlso firstByte <= &HF4 Then
        byteCount = 4
        codePoint = firstByte And &H7
    Else
        Return 0
    End If

    If bytePosition + byteCount > Len(sourceText) Then Return 0
    secondByte = sourceText[bytePosition + 1]
    If (secondByte And &HC0) <> &H80 Then Return 0
    If byteCount >= 3 Then
        thirdByte = sourceText[bytePosition + 2]
        If (thirdByte And &HC0) <> &H80 Then Return 0
    End If
    If byteCount = 4 Then
        fourthByte = sourceText[bytePosition + 3]
        If (fourthByte And &HC0) <> &H80 Then Return 0
    End If

    If (firstByte = &HE0 AndAlso secondByte < &HA0) OrElse _
       (firstByte = &HED AndAlso secondByte >= &HA0) OrElse _
       (firstByte = &HF0 AndAlso secondByte < &H90) OrElse _
       (firstByte = &HF4 AndAlso secondByte > &H8F) Then Return 0

    codePoint = (codePoint Shl 6) Or (secondByte And &H3F)
    If byteCount >= 3 Then _
        codePoint = (codePoint Shl 6) Or (thirdByte And &H3F)
    If byteCount = 4 Then _
        codePoint = (codePoint Shl 6) Or (fourthByte And &H3F)

    bytePosition += byteCount
    Return -1

End Function


Private Function tiko_EncodingIsValidUtf8( _
    ByRef sourceText As Const String _
) As Integer

    Dim As Integer bytePosition
    Dim As ULong codePoint

    While bytePosition < Len(sourceText)
        If tiko_EncodingDecodeUtf8At( _
            sourceText, bytePosition, codePoint _
        ) = 0 Then Return 0
    Wend

    Return -1

End Function


' -------------------------------------------------------------------------
' Windows-1252 compatibility for legacy ANSI source files
' -------------------------------------------------------------------------

Private Function tiko_EncodingDecodeAnsiByte(ByVal byteValue As Integer) As ULong

    Static As ULong windows1252Extension(0 To 31) = _
        {&H20AC, &H0081, &H201A, &H0192, &H201E, &H2026, &H2020, &H2021, _
         &H02C6, &H2030, &H0160, &H2039, &H0152, &H008D, &H017D, &H008F, _
         &H0090, &H2018, &H2019, &H201C, &H201D, &H2022, &H2013, &H2014, _
         &H02DC, &H2122, &H0161, &H203A, &H0153, &H009D, &H017E, &H0178}

    If byteValue >= &H80 AndAlso byteValue <= &H9F Then _
        Return windows1252Extension(byteValue - &H80)
    Return byteValue

End Function


Private Function tiko_EncodingEncodeAnsiCodePoint( _
    ByVal codePoint As ULong _
) As Integer

    Static As ULong windows1252Extension(0 To 31) = _
        {&H20AC, &H0081, &H201A, &H0192, &H201E, &H2026, &H2020, &H2021, _
         &H02C6, &H2030, &H0160, &H2039, &H0152, &H008D, &H017D, &H008F, _
         &H0090, &H2018, &H2019, &H201C, &H201D, &H2022, &H2013, &H2014, _
         &H02DC, &H2122, &H0161, &H203A, &H0153, &H009D, &H017E, &H0178}

    If codePoint <= &H7F OrElse _
       (codePoint >= &HA0 AndAlso codePoint <= &HFF) Then _
        Return CInt(codePoint)
    If codePoint >= &H80 AndAlso codePoint <= &H9F Then _
        Return CInt(codePoint)

    For byteOffset As Integer = 0 To 31
        If windows1252Extension(byteOffset) = codePoint Then _
            Return &H80 + byteOffset
    Next byteOffset

    ' Windows' default ANSI conversion also substitutes an unrepresentable
    ' Unicode character with a question mark.
    Return Asc("?")

End Function


' -------------------------------------------------------------------------
' File byte conversion
' -------------------------------------------------------------------------

Private Function tiko_EncodingDecodeFileBytes( _
    ByRef rawText As Const String, ByRef sourceText As String, _
    ByRef fileEncoding As Integer, ByRef errorText As String _
) As Integer

    Dim As Integer sourceStart
    Dim As Integer outputPosition
    Dim As Integer highSurrogate
    Dim As Integer hasHighSurrogate
    Dim As Integer codeUnit
    Dim As Integer nextCodeUnit
    Dim As ULong codePoint

    sourceText = ""
    errorText = ""
    sourceStart = 0

    If Len(rawText) >= 3 AndAlso rawText[0] = &HEF AndAlso _
       rawText[1] = &HBB AndAlso rawText[2] = &HBF Then
        fileEncoding = TIKO_FILE_ENCODING_UTF8_BOM
        sourceStart = 3
        sourceText = Mid(rawText, sourceStart + 1)
        If tiko_EncodingIsValidUtf8(sourceText) = 0 Then
            sourceText = ""
            errorText = "UTF-8 BOM file contains invalid UTF-8 text"
            Return 0
        End If
        Return -1
    End If

    If Len(rawText) >= 2 AndAlso rawText[0] = &HFF AndAlso _
       rawText[1] = &HFE Then
        fileEncoding = TIKO_FILE_ENCODING_UTF16_BOM
        sourceStart = 2
        If (Len(rawText) - sourceStart) Mod 2 <> 0 Then
            errorText = "UTF-16 BOM file ends with an incomplete code unit"
            Return 0
        End If
        If Len(rawText) - sourceStart > (2147483647 - 4) \ 2 Then
            errorText = "UTF-16 BOM file exceeds the conversion limit"
            Return 0
        End If
        sourceText = String((Len(rawText) - sourceStart) * 2 + 4, Chr(0))

        While sourceStart < Len(rawText)
            codeUnit = rawText[sourceStart] Or _
                (rawText[sourceStart + 1] Shl 8)
            sourceStart += 2

            If hasHighSurrogate <> 0 Then
                If codeUnit >= &HDC00 AndAlso codeUnit <= &HDFFF Then
                    codePoint = &H10000 + _
                        ((highSurrogate - &HD800) Shl 10) + _
                        (codeUnit - &HDC00)
                    hasHighSurrogate = 0
                    If tiko_EncodingAppendUtf8( _
                        sourceText, outputPosition, codePoint _
                    ) = 0 Then Goto decode_failed
                    Continue While
                End If
                If tiko_EncodingAppendUtf8( _
                    sourceText, outputPosition, &HFFFD _
                ) = 0 Then Goto decode_failed
                hasHighSurrogate = 0
            End If

            If codeUnit >= &HD800 AndAlso codeUnit <= &HDBFF Then
                highSurrogate = codeUnit
                hasHighSurrogate = -1
            Elseif codeUnit >= &HDC00 AndAlso codeUnit <= &HDFFF Then
                If tiko_EncodingAppendUtf8( _
                    sourceText, outputPosition, &HFFFD _
                ) = 0 Then Goto decode_failed
            Else
                If tiko_EncodingAppendUtf8( _
                    sourceText, outputPosition, codeUnit _
                ) = 0 Then Goto decode_failed
            End If
        Wend

        If hasHighSurrogate <> 0 Then
            If tiko_EncodingAppendUtf8( _
                sourceText, outputPosition, &HFFFD _
            ) = 0 Then Goto decode_failed
        End If

        sourceText = Left(sourceText, outputPosition)
        Return -1
    End If

    If Len(rawText) > 0 AndAlso tiko_EncodingIsValidUtf8(rawText) <> 0 Then
        fileEncoding = TIKO_FILE_ENCODING_UTF8
        sourceText = rawText
        Return -1
    End If

    fileEncoding = TIKO_FILE_ENCODING_ANSI
    If Len(rawText) > (2147483647 - 4) \ 3 Then
        errorText = "ANSI source file exceeds the conversion limit"
        Return 0
    End If
    sourceText = String(Len(rawText) * 3 + 4, Chr(0))
    For bytePosition As Integer = 0 To Len(rawText) - 1
        If tiko_EncodingAppendUtf8( _
            sourceText, outputPosition, _
            tiko_EncodingDecodeAnsiByte(rawText[bytePosition]) _
        ) = 0 Then Goto decode_failed
    Next bytePosition
    sourceText = Left(sourceText, outputPosition)
    Return -1

decode_failed:
    sourceText = ""
    errorText = "Could not convert the source file encoding"
    Return 0

End Function


Private Function tiko_EncodingAppendUtf16Le( _
    ByRef outputText As String, ByRef outputPosition As Integer, _
    ByVal codeUnit As ULong _
) As Integer

    If outputPosition < 0 OrElse _
       2 > Len(outputText) - outputPosition Then Return 0
    outputText[outputPosition] = CInt(codeUnit And &HFF)
    outputText[outputPosition + 1] = CInt((codeUnit Shr 8) And &HFF)
    outputPosition += 2
    Return -1

End Function


Private Function tiko_EncodingEncodeFileBytes( _
    ByRef sourceText As Const String, ByVal fileEncoding As Integer, _
    ByRef outputText As String, ByRef errorText As String _
) As Integer

    Dim As Integer bytePosition
    Dim As Integer outputPosition
    Dim As Integer codePointPosition
    Dim As ULong codePoint
    Dim As ULong codeUnit
    Dim As ULong highSurrogate
    Dim As ULong lowSurrogate

    outputText = ""
    errorText = ""

    Select Case fileEncoding
    Case TIKO_FILE_ENCODING_ANSI
        outputText = String(Len(sourceText), Chr(0))
        While bytePosition < Len(sourceText)
            codePointPosition = bytePosition
            If tiko_EncodingDecodeUtf8At( _
                sourceText, codePointPosition, codePoint _
            ) = 0 Then
                codePoint = &HFFFD
                codePointPosition = bytePosition + 1
            End If
            outputText[outputPosition] = _
                tiko_EncodingEncodeAnsiCodePoint(codePoint)
            outputPosition += 1
            bytePosition = codePointPosition
        Wend
        outputText = Left(outputText, outputPosition)
        Return -1

    Case TIKO_FILE_ENCODING_UTF8
        outputText = sourceText
        Return -1

    Case TIKO_FILE_ENCODING_UTF8_BOM
        outputText = Chr(&HEF) & Chr(&HBB) & Chr(&HBF) & sourceText
        Return -1

    Case TIKO_FILE_ENCODING_UTF16_BOM
        If Len(sourceText) > (2147483647 - 2) \ 2 Then
            errorText = "UTF-16 output exceeds the conversion limit"
            Return 0
        End If
        outputText = String(Len(sourceText) * 2 + 2, Chr(0))
        outputText[0] = &HFF
        outputText[1] = &HFE
        outputPosition = 2

        While bytePosition < Len(sourceText)
            codePointPosition = bytePosition
            If tiko_EncodingDecodeUtf8At( _
                sourceText, codePointPosition, codePoint _
            ) = 0 Then
                codePoint = &HFFFD
                codePointPosition = bytePosition + 1
            End If

            If codePoint <= &HFFFF Then
                codeUnit = codePoint
                If tiko_EncodingAppendUtf16Le( _
                    outputText, outputPosition, codeUnit _
                ) = 0 Then Goto encode_failed
            Else
                codePoint -= &H10000
                highSurrogate = &HD800 Or ((codePoint Shr 10) And &H3FF)
                lowSurrogate = &HDC00 Or (codePoint And &H3FF)
                If tiko_EncodingAppendUtf16Le( _
                    outputText, outputPosition, highSurrogate _
                ) = 0 Then Goto encode_failed
                If tiko_EncodingAppendUtf16Le( _
                    outputText, outputPosition, lowSurrogate _
                ) = 0 Then Goto encode_failed
            End If
            bytePosition = codePointPosition
        Wend

        outputText = Left(outputText, outputPosition)
        Return -1
    End Select

    errorText = "Unknown source file encoding"
    Return 0

encode_failed:
    outputText = ""
    errorText = "Could not encode the source file"
    Return 0

End Function


Function tiko_EncodingName(ByVal fileEncoding As Integer) As String

    Select Case fileEncoding
    Case TIKO_FILE_ENCODING_ANSI: Return "ANSI"
    Case TIKO_FILE_ENCODING_UTF8: Return "UTF-8"
    Case TIKO_FILE_ENCODING_UTF8_BOM: Return "UTF-8 (BOM)"
    Case TIKO_FILE_ENCODING_UTF16_BOM: Return "UTF-16 (BOM)"
    End Select

    Return "UTF-8"

End Function

' end of tiko_native_encoding.bi
