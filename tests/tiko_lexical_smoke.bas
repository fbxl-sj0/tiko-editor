/'
    Project: Tiko Editor lexical tests
    File: tiko_lexical_smoke.bas
    Purpose: Protect comment, string and call-tip behavior during hot-path changes.
    Responsibilities: Check source boundaries, escaped quotes, mixed-case REM,
        Unicode bytes and nested call expressions without creating a GUI.
    This file does not open user documents or measure rendering speed.
'/
#lang "fb"
#define TIKO_NO_MAIN
#include once "../src/tiko.bas"

Dim Shared As Integer lexicalTest_Failures
Private Sub lexicalTest_Require(ByVal condition As Integer, ByRef labelText As Const String)
    If condition <> 0 Then Exit Sub
    Print "FAIL: "; labelText
    lexicalTest_Failures += 1
End Sub

Dim As String quoteText = Chr(34)
Dim As String sourceText
lexicalTest_Require tiko_CursorIsInComment("", 0) = 0, "empty source is code"
lexicalTest_Require tiko_CompletionCursorIsInString("", 0) = 0, "empty source is not a string"
lexicalTest_Require tiko_IsRemCommentWord("RE", 0) = 0, "truncated REM does not read beyond the string"
lexicalTest_Require tiko_IsRemCommentWord("REM", -1) = 0, "negative keyword offset is rejected"
lexicalTest_Require tiko_IsRemCommentWord("REM", 1) = 0, "keyword offset past the last valid start is rejected"
sourceText = "rEm ignored " & quoteText
lexicalTest_Require tiko_CursorIsInComment(sourceText, Len(sourceText) + 10) <> 0, "REM at end clamps the cursor"
lexicalTest_Require tiko_CompletionCursorIsInString(sourceText, Len(sourceText)) = 0, "quotes inside REM are ignored"
sourceText = "REMember(" & quoteText & "value"
lexicalTest_Require tiko_CursorIsInComment(sourceText, Len(sourceText)) = 0, "REM prefix in an identifier is code"
lexicalTest_Require tiko_CompletionCursorIsInString(sourceText, Len(sourceText)) <> 0, "identifier prefix does not hide a string"
sourceText = "x: rEm ignored " & quoteText
lexicalTest_Require tiko_CursorIsInComment(sourceText, Len(sourceText)) <> 0, "REM after a colon is a comment"
sourceText = quoteText & "a'" & quoteText & quoteText & "b"
lexicalTest_Require tiko_CursorIsInComment(sourceText, Len(sourceText)) = 0, "apostrophe inside a string is not a comment"
lexicalTest_Require tiko_CompletionCursorIsInString(sourceText, Len(sourceText)) <> 0, "escaped quote retains string state"
sourceText &= quoteText
lexicalTest_Require tiko_CompletionCursorIsInString(sourceText, Len(sourceText)) = 0, "closing quote ends string state"
sourceText = "/' comment " & quoteText & Chr(13, 10) & "still comment"
lexicalTest_Require tiko_CursorIsInComment(sourceText, Len(sourceText)) <> 0, "block comment crosses a line boundary"
lexicalTest_Require tiko_CompletionCursorIsInString(sourceText, Len(sourceText)) = 0, "block-comment quote is ignored"
sourceText &= " '/ Dim value As Integer"
lexicalTest_Require tiko_CursorIsInComment(sourceText, Len(sourceText)) = 0, "block-comment terminator returns to code"
sourceText = "' ignored " & quoteText & Chr(13, 10) & "Dim value As Integer"
lexicalTest_Require tiko_CursorIsInComment(sourceText, Len(sourceText)) = 0, "line comment ends at LF"
sourceText = Chr(&HE4, &HB8, &HAD) & " ' comment"
lexicalTest_Require tiko_CursorIsInComment(sourceText, Len(sourceText)) <> 0, "UTF-8 bytes preserve ASCII comment boundaries"
sourceText = Chr(0) & "REM ignored"
lexicalTest_Require tiko_CursorIsInComment(sourceText, Len(sourceText)) <> 0, "embedded NUL does not truncate the source"

Dim As Integer openPosition, argumentIndex
Dim As String shortName, receiverName
sourceText = "obj.Method(1, Nested(2, 3), " & quoteText & "x,y" & quoteText
lexicalTest_Require tiko_CallTipContext(sourceText, Len(sourceText), openPosition, _
    shortName, receiverName, argumentIndex) <> 0, "nested call has a context"
lexicalTest_Require shortName = "Method" AndAlso receiverName = "obj", "member call name and receiver are preserved"
lexicalTest_Require argumentIndex = 2 AndAlso openPosition = 10, "nested commas and string commas do not advance the outer argument"
sourceText = "Foo(1, ' ignored"
lexicalTest_Require tiko_CallTipContext(sourceText, Len(sourceText), openPosition, _
    shortName, receiverName, argumentIndex) = 0, "call-tip is hidden inside a comment"
sourceText = "Foo(" & quoteText & "unfinished"
lexicalTest_Require tiko_CallTipContext(sourceText, Len(sourceText), openPosition, _
    shortName, receiverName, argumentIndex) = 0, "call-tip is hidden inside a string"
lexicalTest_Require tiko_CallTipContext(sourceText, -1, openPosition, _
    shortName, receiverName, argumentIndex) = 0, "negative context position is rejected"

' These sources cross several checkpoint boundaries. Compare the complete
' query transcript with a build that disables caching, including cursor jumps,
' same-length direct writes and insertions which shift earlier source offsets.
Dim As String largePrefix
For lineIndex As Integer = 1 To 260
    largePrefix &= "Dim padding As Integer ' " & Chr(&HE4, &HB8, &HAD) & Chr(13, 10)
Next lineIndex
sourceText = largePrefix & "Foo(1," & Chr(13, 10) & " Nested(2,3), " & quoteText & "x,y" & quoteText & ", final"
lexicalTest_Require tiko_CallTipContext(sourceText, Len(sourceText), openPosition, _
    shortName, receiverName, argumentIndex) <> 0 AndAlso shortName = "Foo" AndAlso _
    argumentIndex = 3, "multiline call retains the enclosing stack"
lexicalTest_Require tiko_CursorIsInComment(sourceText, Len(sourceText)) = 0, "large code prefix is not a comment"
Mid(sourceText, 1, 2) = "/'"
lexicalTest_Require tiko_CursorIsInComment(sourceText, Len(sourceText)) <> 0, "direct write invalidates a cached comment prefix"
lexicalTest_Require tiko_CallTipContext(sourceText, Len(sourceText), openPosition, _
    shortName, receiverName, argumentIndex) = 0, "direct write invalidates a cached call stack"
Mid(sourceText, 1, 2) = "Di"
lexicalTest_Require tiko_CallTipContext(sourceText, Len(sourceText), openPosition, _
    shortName, receiverName, argumentIndex) <> 0, "restored prefix rebuilds call context"
sourceText &= quoteText
lexicalTest_Require tiko_CompletionCursorIsInString(sourceText, Len(sourceText)) <> 0, "current-row append preserves prefix and updates string state"
sourceText = Left(sourceText, Len(sourceText) - 1)
lexicalTest_Require tiko_CompletionCursorIsInString(sourceText, Len(sourceText)) = 0, "current-row deletion restores code state"

Dim As ULong queryChecksum
For revisionIndex As Integer = 0 To 3
    Select Case revisionIndex
    Case 1: sourceText = "'" & sourceText
    Case 2: Mid(sourceText, 1, 2) = "/'"
    Case 3: sourceText = largePrefix & quoteText & "across" & Chr(13, 10) & _
        "two" & quoteText & quoteText & " lines" & quoteText & " : Foo(1, Nested(2,3), 4"
    End Select
    For directionIndex As Integer = 0 To 1
        For queryIndex As Integer = 0 To Len(sourceText) Step 37
            Dim As Integer queryPosition = queryIndex
            If directionIndex <> 0 Then queryPosition = Len(sourceText) - queryIndex
            Dim As Integer inComment = tiko_CursorIsInComment(sourceText, queryPosition)
            Dim As Integer inString = tiko_CompletionCursorIsInString(sourceText, queryPosition)
            Dim As Integer hasContext = tiko_CallTipContext(sourceText, queryPosition, _
                openPosition, shortName, receiverName, argumentIndex)
            Dim As String resultBytes = MKLongInt(inComment) & MKLongInt(inString) & MKLongInt(hasContext) & _
                MKLongInt(openPosition) & MKLongInt(argumentIndex) & shortName & Chr(0) & receiverName
            For byteIndex As Integer = 0 To Len(resultBytes) - 1
                queryChecksum = (queryChecksum Shl 5) Or (queryChecksum Shr 27)
                queryChecksum Xor= resultBytes[byteIndex]
            Next byteIndex
        Next queryIndex
    Next directionIndex
Next revisionIndex
' Compare status coordinates with the established LF/byte/tab walk. Direct
' writes, insertions and backward queries exercise checkpoint invalidation.
sourceText = largePrefix & "tail" & Chr(9, 0, 13, 10) & Chr(&HE4, &HB8, &HAD) & Chr(9) & "end"
For revisionIndex As Integer = 0 To 2
    If revisionIndex = 1 Then Mid(sourceText, 16, 1) = Chr(10)
    If revisionIndex = 2 Then sourceText = "prefix" & Chr(9) & sourceText
    For queryPosition As Integer = Len(sourceText) To 0 Step -73
        For tabWidth As Integer = 1 To 16 Step 3
            Dim As Integer expectedLine = 1, expectedColumn = 1, actualLine, actualColumn
            For position As Integer = 0 To queryPosition - 1
                Select Case sourceText[position]
                Case 10: expectedLine += 1: expectedColumn = 1
                Case 9: expectedColumn = ((expectedColumn - 1) \ tabWidth + 1) * tabWidth + 1
                Case Else: expectedColumn += 1
                End Select
            Next position
            tiko_StatusBarPosition sourceText, queryPosition, tabWidth, actualLine, actualColumn
            lexicalTest_Require actualLine = expectedLine AndAlso actualColumn = expectedColumn, _
                "cached status coordinates retain LF, byte and tab semantics"
        Next tabWidth
    Next queryPosition
Next revisionIndex
Print "lexical query checksum: "; queryChecksum
If lexicalTest_Failures <> 0 Then End 1
Print "tiko_lexical_smoke: PASS"
End 0
' end of tiko_lexical_smoke.bas
