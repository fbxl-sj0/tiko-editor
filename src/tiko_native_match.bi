/'
    Project: Tiko Editor Native Text Matching
    ------------------------------------------

    File: tiko_native_match.bi

    Purpose:

        Share bounded byte-oriented matching helpers between editor search
        and Find In Files.

    Responsibilities:

        - recognize word boundaries for whole-word searches
        - check whether a bounded text fragment fits in an output buffer

    This file intentionally does NOT contain:

        - search dialog state or rendering
        - editor selection movement
        - file enumeration or replacement policy
'/

#pragma once

Const TIKO_NON_ASCII_BYTE_START As Integer = 128

' -------------------------------------------------------------------------
' Whole-word matching
' -------------------------------------------------------------------------

Private Function tiko_FindIsWordByte(ByVal characterCode As Integer) As Integer

    ' UTF-8 bytes stay word data so an ASCII query cannot split a codepoint.
    If (characterCode >= Asc("A") AndAlso characterCode <= Asc("Z")) OrElse _
       (characterCode >= Asc("a") AndAlso characterCode <= Asc("z")) OrElse _
       (characterCode >= Asc("0") AndAlso characterCode <= Asc("9")) OrElse _
       characterCode = Asc("_") OrElse _
       characterCode >= TIKO_NON_ASCII_BYTE_START Then Return -1
    Return 0

End Function


Private Function tiko_FindWholeWordAt( _
    ByRef sourceText As Const String, _
    ByVal matchPosition As Integer, _
    ByVal matchLength As Integer _
) As Integer

    Dim As Integer leftCharacter
    Dim As Integer rightCharacter

    leftCharacter = 0
    rightCharacter = 0
    If matchPosition < 1 OrElse matchLength < 1 OrElse _
       matchPosition > Len(sourceText) OrElse _
       matchLength > Len(sourceText) - matchPosition + 1 Then Return 0

    If matchPosition > 1 Then _
        leftCharacter = Asc(Mid(sourceText, matchPosition - 1, 1))
    If matchPosition + matchLength <= Len(sourceText) Then _
        rightCharacter = Asc(Mid( _
            sourceText, matchPosition + matchLength, 1 _
        ))
    If tiko_FindIsWordByte(leftCharacter) <> 0 OrElse _
       tiko_FindIsWordByte(rightCharacter) <> 0 Then Return 0
    Return -1

End Function


' -------------------------------------------------------------------------
' Bounded output checks
' -------------------------------------------------------------------------

Private Function tiko_FindCanAppendText( _
    ByRef completedText As Const String, _
    ByRef pendingText As Const String, _
    ByRef nextText As Const String, _
    ByVal maximumBytes As Integer _
) As Integer

    Dim As Integer usedBytes = Len(completedText) + Len(pendingText)

    If maximumBytes < 0 OrElse usedBytes > maximumBytes Then Return 0
    If Len(nextText) > maximumBytes - usedBytes Then Return 0
    Return -1

End Function


' end of tiko_native_match.bi
