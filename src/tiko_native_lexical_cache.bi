/'
    Project: Tiko Editor Native Lexical Queries
    File: tiko_native_lexical_cache.bi
    Purpose: Reuse proven source prefixes for caret-dependent lexical scans.
    Responsibilities: Bound checkpoint storage and reject changed prefixes.
    This file contains no lexical grammar, rendering or document persistence.

    The GUI thread owns these caches and the queried source. Each scanner has
    its own cache because the historical REM boundary rules differ. Checkpoints
    are taken after line breaks, where paired delimiters cannot straddle them.
    Exact source comparisons include embedded NUL bytes and supported direct
    writes which do not update a textbox's change serial.
'/
#pragma once
#include once "crt/string.bi"

' A checkpoint about every 2 KiB bounds the table to 1025 entries at the normal
' 2 MiB source limit. Each scanner retains one source snapshot, never a history.
Private Const TIKO_LEXICAL_CHECKPOINT_BYTES As Integer = 2048
Private Const TIKO_LEXICAL_CACHE_MIN_BYTES As Integer = 4096
Private Const TIKO_LEXICAL_MAX_CHECKPOINTS As Integer = _
    TIKO_MAX_SOURCE_BYTES \ TIKO_LEXICAL_CHECKPOINT_BYTES + 1

Type TikoLexicalScanCache
    As Integer count
    As Integer positions(0 To TIKO_LEXICAL_MAX_CHECKPOINTS - 1)
    As Integer states(0 To TIKO_LEXICAL_MAX_CHECKPOINTS - 1)
End Type

Private Sub tiko_LexicalCacheRestore(ByRef cache As TikoLexicalScanCache, _
    ByRef cachedSource As String, _
    ByRef sourceText As Const String, ByVal cursorPosition As Integer, _
    ByRef scanPosition As Integer, ByRef lexicalState As Integer)
    scanPosition = 0
    lexicalState = 0
#Ifdef TIKO_DISABLE_LEXICAL_CACHE
    Exit Sub
#Else
    Dim As Integer sourceLength = Len(sourceText)
    If sourceLength < TIKO_LEXICAL_CACHE_MIN_BYTES OrElse _
       sourceLength > TIKO_MAX_SOURCE_BYTES OrElse cursorPosition < 0 OrElse _
       cursorPosition > sourceLength Then
        cachedSource = ""
        cache.count = 0
        Exit Sub
    End If
    If cache.count < 0 OrElse cache.count > TIKO_LEXICAL_MAX_CHECKPOINTS Then cache.count = 0
    Dim As Integer checkpointIndex
    For index As Integer = 1 To cache.count - 1
        If cache.positions(index) > cursorPosition Then Exit For
        checkpointIndex = index
    Next index
    If sourceText <> cachedSource Then
        Dim As Integer prefixLength
        If cache.count > 0 Then prefixLength = cache.positions(checkpointIndex)
        If prefixLength <= 0 OrElse prefixLength > sourceLength OrElse _
           prefixLength > Len(cachedSource) Then
            cache.count = 0
        ElseIf oma_BytesEqual(StrPtr(sourceText), StrPtr(cachedSource), prefixLength) = 0 Then
            cache.count = 0
        Else
            ' Later checkpoints may depend on edited bytes. Retain only the
            ' prefix whose state has been proved before replacing the snapshot.
            cache.count = checkpointIndex + 1
        End If
        cachedSource = sourceText
    End If
    If cache.count = 0 Then
        cache.positions(0) = 0
        cache.states(0) = 0
        cache.count = 1
        checkpointIndex = 0
    End If
    scanPosition = cache.positions(checkpointIndex)
    lexicalState = cache.states(checkpointIndex)
#EndIf
End Sub

Private Sub tiko_LexicalCacheStore(ByRef cache As TikoLexicalScanCache, _
    ByRef cachedSource As Const String, _
    ByVal scanPosition As Integer, ByVal lexicalState As Integer)
    If cache.count <= 0 OrElse cache.count >= TIKO_LEXICAL_MAX_CHECKPOINTS Then Exit Sub
    If scanPosition > Len(cachedSource) OrElse _
       scanPosition - cache.positions(cache.count - 1) < TIKO_LEXICAL_CHECKPOINT_BYTES Then Exit Sub
    cache.positions(cache.count) = scanPosition
    cache.states(cache.count) = lexicalState
    cache.count += 1
End Sub

' end of tiko_native_lexical_cache.bi
