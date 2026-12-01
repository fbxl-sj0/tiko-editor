/'
    Project: Tiko Editor Native Compiler Diagnostics
    -------------------------------------------------

    File: tiko_native_diagnostics.bi

    Purpose:

        Show compiler messages in Tiko's Compiler Results and Compiler Log
        output pages, with navigation to source locations.

    Responsibilities:

        - parse FreeBASIC warning and error lines from the compiler log
        - retain bounded source locations for next/previous navigation
        - map Quick Run diagnostics back to the unsaved source document
        - preserve the complete bounded compiler command and log for review

    This file intentionally does NOT contain:

        - build invocation or output file selection
        - a general purpose compiler log parser for other compilers
        - platform-specific compiler process handling
'/ 

#pragma once

Const TIKO_MAX_COMPILER_DIAGNOSTICS As Integer = 1024
Const TIKO_MAX_OUTPUT_SOURCE_LOCATIONS As Integer = _
    TIKO_MAX_OUTPUT_BYTES \ 5
' gfxlib exposes mouse button state, so the editor detects a double-click here.
Const TIKO_OUTPUT_RESULT_DOUBLE_CLICK_SECONDS As Double = 0.5
' FreeBASIC Timer returns seconds within the current day and then wraps.
Const TIKO_SECONDS_PER_DAY As Double = 86400
' SOUND duration uses 60 Hz timer ticks; keep compile feedback brief.
Const TIKO_COMPILE_SUCCESS_TONE_FREQUENCY As UInteger = 880
Const TIKO_COMPILE_SUCCESS_TONE_TICKS As UInteger = 6
Const TIKO_COMPILE_FAILURE_TONE_FREQUENCY As UInteger = 440
Const TIKO_COMPILE_FAILURE_TONE_TICKS As UInteger = 12

Type TikoCompilerDiagnostic
    As String filename
    As String source_path
    As String message
    As Integer line_number
    As Integer document_index
    As Integer is_error
    As Integer result_line
End Type

Type TikoTodoResultLocation
    As String filename
    As String source_path
    As Integer document_index
    As Integer line_number
    As Integer result_line
End Type

Dim Shared As TikoCompilerDiagnostic tiko_CompilerDiagnostics( _
    0 To TIKO_MAX_COMPILER_DIAGNOSTICS - 1 _
)
Dim Shared As Integer tiko_CompilerDiagnosticCount
Dim Shared As Integer tiko_CompilerErrorCount
Dim Shared As Integer tiko_CompilerWarningCount
Dim Shared As Integer tiko_CurrentCompilerDiagnostic = -1
Dim Shared As Integer tiko_CompilerResultsVisible
Dim Shared As TikoTodoResultLocation tiko_TodoResultLocations( _
    0 To TIKO_MAX_OUTPUT_SOURCE_LOCATIONS - 1 _
)
Dim Shared As Integer tiko_TodoResultLocationCount
Dim Shared As Integer tiko_OutputResultPointerDown
Dim Shared As Integer tiko_LastOutputResultLine = -1
Dim Shared As Integer tiko_LastOutputResultPage = -1
Dim Shared As Double tiko_LastOutputResultClickTime


Private Sub tiko_RecordTodoLocation( _
    ByVal documentIndex As Integer, ByVal lineNumber As Integer, _
    ByVal resultLine As Integer _
)

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount OrElse _
       tiko_TodoResultLocationCount < 0 OrElse _
       tiko_TodoResultLocationCount >= TIKO_MAX_OUTPUT_SOURCE_LOCATIONS Then
        Return
    End If

    With tiko_TodoResultLocations(tiko_TodoResultLocationCount)
        .filename = tiko_Documents(documentIndex).path
        If .filename = "" Then _
            .filename = tiko_Documents(documentIndex).title
        .source_path = tiko_Documents(documentIndex).path
        .document_index = documentIndex
        .line_number = lineNumber
        .result_line = resultLine
    End With
    tiko_TodoResultLocationCount += 1

End Sub


Private Sub tiko_TodoSkipString( _
    ByRef lineText As Const String, ByRef characterPosition As Integer, _
    ByVal backslashEscape As Integer _
)

    If characterPosition < 1 OrElse characterPosition > Len(lineText) OrElse _
       lineText[characterPosition - 1] <> 34 Then Return

    characterPosition += 1
    While characterPosition <= Len(lineText)
        Dim As Integer characterCode = lineText[characterPosition - 1]
        If characterCode = 34 Then
            If characterPosition < Len(lineText) AndAlso _
               lineText[characterPosition] = 34 Then
                characterPosition += 2
            Else
                characterPosition += 1
                Return
            End If
        Elseif backslashEscape <> 0 AndAlso characterCode = 92 Then
            characterPosition += 1
            If characterPosition <= Len(lineText) Then _
                characterPosition += 1
        Else
            characterPosition += 1
        End If
    Wend

End Sub


Private Function tiko_TodoDirectiveText( _
    ByRef lineText As Const String, ByRef inBlockComment As Integer, _
    ByRef todoText As String _
) As Integer

    Dim As Integer characterPosition = 1
    Dim As Integer lineLength = Len(lineText)

    todoText = ""
    While characterPosition <= lineLength
        Dim As Integer characterCode = lineText[characterPosition - 1]

        If inBlockComment <> 0 Then
            If characterCode = 39 AndAlso characterPosition < lineLength AndAlso _
               lineText[characterPosition] = 47 Then
                inBlockComment = 0
                characterPosition += 2
            Else
                characterPosition += 1
            End If
            Continue While
        End If

        If characterCode = 47 AndAlso characterPosition < lineLength AndAlso _
           lineText[characterPosition] = 39 Then
            inBlockComment = -1
            characterPosition += 2
            Continue While
        End If

        If characterCode = 36 AndAlso characterPosition < lineLength AndAlso _
           lineText[characterPosition] = 34 Then
            characterPosition += 1
            tiko_TodoSkipString(lineText, characterPosition, -1)
            Continue While
        Elseif characterCode = 34 Then
            tiko_TodoSkipString(lineText, characterPosition, 0)
            Continue While
        End If

        If characterCode = 39 Then
            If characterPosition + 5 <= lineLength AndAlso _
               UCase(Mid(lineText, characterPosition, 6)) = "'TODO:" Then
                todoText = Mid(lineText, characterPosition + 6)
                Return -1
            End If
            Return 0
        End If

        If (characterCode >= 65 AndAlso characterCode <= 90) OrElse _
           (characterCode >= 97 AndAlso characterCode <= 122) OrElse _
           characterCode = 95 Then
            Dim As Integer tokenStart = characterPosition
            While characterPosition <= lineLength
                characterCode = lineText[characterPosition - 1]
                If (characterCode >= 65 AndAlso characterCode <= 90) OrElse _
                   (characterCode >= 97 AndAlso characterCode <= 122) OrElse _
                   (characterCode >= 48 AndAlso characterCode <= 57) OrElse _
                   characterCode = 95 OrElse characterCode = 46 Then
                    characterPosition += 1
                Else
                    Exit While
                End If
            Wend
            If UCase(Mid( _
                lineText, tokenStart, characterPosition - tokenStart _
            )) = "REM" Then Return 0
        Else
            characterPosition += 1
        End If
    Wend

    Return 0

End Function


Private Function tiko_ParseDiagnosticLineNumber( _
    ByVal lineText As String, ByRef lineNumber As Integer _
) As Integer

    Dim As Double parsedLine
    If lineText = "" OrElse Len(lineText) > 9 Then Return 0
    For charPosition As Integer = 1 To Len(lineText)
        If Mid(lineText, charPosition, 1) < "0" OrElse _
           Mid(lineText, charPosition, 1) > "9" Then Return 0
    Next charPosition

    parsedLine = Val(lineText)
    If parsedLine < 1 OrElse parsedLine > TIKO_MAX_SOURCE_BYTES Then Return 0
    lineNumber = CInt(parsedLine)
    Return -1

End Function


Private Function tiko_CompilerMessageDocument( _
    ByVal filename As String, ByVal sourceAlias As String, _
    ByVal sourceDocument As Integer _
) As Integer

    If sourceAlias <> "" AndAlso sourceDocument >= 0 AndAlso _
       sourceDocument < tiko_DocumentCount AndAlso _
       tiko_PathsEqual(filename, sourceAlias) <> 0 Then _
        Return sourceDocument

    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_PathsEqual( _
            tiko_Documents(documentIndex).path, filename _
        ) <> 0 Then Return documentIndex
    Next documentIndex

    Return -1

End Function


Private Function tiko_AppendCompilerResultLine( _
    ByRef resultText As String, ByRef resultLineCount As Integer, _
    ByVal lineText As String _
) As Integer

    Dim As String truncationText = "... compiler results truncated ..."

    If lineText = "" Then Return -1
    If Len(lineText) + Len(truncationText) + 1 > TIKO_MAX_OUTPUT_BYTES Then
        If resultText = "" Then
            resultText = Left( _
                lineText, TIKO_MAX_OUTPUT_BYTES - _
                    Len(truncationText) - 1 _
            ) & Chr(10) & truncationText
            resultLineCount += 2
        Elseif Len(resultText) + Len(truncationText) <= _
               TIKO_MAX_OUTPUT_BYTES Then
            resultText &= truncationText
            resultLineCount += 1
        End If
        Return 0
    End If
    If Len(resultText) + Len(lineText) + 1 > TIKO_MAX_OUTPUT_BYTES Then
        If Len(resultText) + Len(truncationText) <= TIKO_MAX_OUTPUT_BYTES Then
            resultText &= truncationText
            resultLineCount += 1
        End If
        Return 0
    End If
    resultText &= lineText & Chr(10)
    resultLineCount += 1
    Return -1

End Function


Private Sub tiko_ParseCompilerMessages( _
    ByRef rawLog As String, ByVal sourceAlias As String, _
    ByVal sourceDocument As Integer, ByRef resultText As String _
)

    Dim As Integer logLength = Len(rawLog)
    Dim As Integer lineStart = 1
    Dim As Integer lineEnd
    Dim As Integer markerPosition
    Dim As Integer warningPosition
    Dim As Integer openParenthesis
    Dim As Integer lineNumber
    Dim As Integer resultLineCount
    Dim As Integer wasError
    Dim As Integer readingCompileOutput
    Dim As String lineText
    Dim As String upperLine
    Dim As String filename
    Dim As String lineNumberText

    tiko_CompilerDiagnosticCount = 0
    tiko_CompilerErrorCount = 0
    tiko_CompilerWarningCount = 0
    tiko_CurrentCompilerDiagnostic = -1
    tiko_CompilerResultsVisible = 0
    tiko_LastOutputResultLine = -1
    tiko_LastOutputResultPage = -1
    tiko_LastOutputResultClickTime = 0
    resultText = ""

    While lineStart <= logLength
        lineEnd = Instr(lineStart, rawLog, Chr(10))
        If lineEnd = 0 Then
            lineText = Mid(rawLog, lineStart)
            lineStart = logLength + 1
        Else
            lineText = Mid(rawLog, lineStart, lineEnd - lineStart)
            lineStart = lineEnd + 1
        End If
        If Right(lineText, 1) = Chr(13) Then _
            lineText = Left(lineText, Len(lineText) - 1)
        lineText = Trim(lineText)
        If lineText = "" Then Continue While

        upperLine = UCase(lineText)
        If Left(upperLine, 11) = "COMPILING: " OrElse _
           Left(upperLine, 13) = "COMPILING C: " Then
            readingCompileOutput = -1
            Continue While
        Elseif Left(upperLine, 12) = "ASSEMBLING: " OrElse _
               Left(upperLine, 9) = "LINKING: " Then
            readingCompileOutput = 0
            Continue While
        End If

        markerPosition = Instr(upperLine, ") ERROR ")
        warningPosition = Instr(upperLine, ") WARNING ")
        wasError = IIf(markerPosition <> 0, -1, 0)
        If markerPosition = 0 Then markerPosition = warningPosition

        If markerPosition <> 0 Then
            openParenthesis = InstrRev(lineText, "(", markerPosition)
            If openParenthesis > 0 AndAlso _
               markerPosition > openParenthesis + 1 Then
                lineNumberText = Mid( _
                    lineText, openParenthesis + 1, _
                    markerPosition - openParenthesis - 1 _
                )
                filename = Trim(Left(lineText, openParenthesis - 1))
                If Len(filename) >= 2 AndAlso _
                   Left(filename, 1) = Chr(34) AndAlso _
                   Right(filename, 1) = Chr(34) Then _
                    filename = Mid(filename, 2, Len(filename) - 2)

                If tiko_ParseDiagnosticLineNumber( _
                    lineNumberText, lineNumber _
                ) <> 0 Then
                    If wasError <> 0 Then
                        tiko_CompilerErrorCount += 1
                    Else
                        tiko_CompilerWarningCount += 1
                    End If

                    Dim As Integer resultLine = resultLineCount
                    Dim As Integer addedToResults = _
                        tiko_AppendCompilerResultLine( _
                            resultText, resultLineCount, _
                            filename & ":" & LTrim(Str(lineNumber)) & _
                                ": " & Trim(lineText) _
                        )
                    If addedToResults <> 0 AndAlso filename <> "" AndAlso _
                       tiko_CompilerDiagnosticCount < _
                           TIKO_MAX_COMPILER_DIAGNOSTICS Then
                        With tiko_CompilerDiagnostics( _
                            tiko_CompilerDiagnosticCount _
                        )
                            .filename = filename
                            .message = Trim(lineText)
                            .line_number = lineNumber
                            .document_index = _
                                tiko_CompilerMessageDocument( _
                                    filename, sourceAlias, sourceDocument _
                                )
                            .source_path = ""
                            .result_line = resultLine
                            If .document_index >= 0 Then _
                                .source_path = tiko_Documents( _
                                    .document_index _
                                ).path
                            .is_error = wasError
                        End With
                        tiko_CompilerDiagnosticCount += 1
                    End If
                    Continue While
                End If
            End If

            tiko_AppendCompilerResultLine( _
                resultText, resultLineCount, Trim(lineText) _
            )
        Elseif Left(upperLine, 5) = "ERROR" OrElse _
               Instr(upperLine, "LINKING FAILED:") <> 0 OrElse _
               Instr(upperLine, "COMPILING C FAILED:") <> 0 OrElse _
               Instr(upperLine, "COMPILING RC FAILED:") <> 0 Then
            tiko_AppendCompilerResultLine( _
                resultText, resultLineCount, Trim(lineText) _
            )
        Elseif readingCompileOutput <> 0 Then
            tiko_AppendCompilerResultLine( _
                resultText, resultLineCount, Trim(lineText) _
            )
        End If

        If Len(resultText) >= TIKO_MAX_OUTPUT_BYTES - 64 Then
            tiko_AppendCompilerResultLine( _
                resultText, resultLineCount, _
                "... compiler results truncated ..." _
            )
            Exit While
        End If
    Wend

    If tiko_CompilerDiagnosticCount >= TIKO_MAX_COMPILER_DIAGNOSTICS AndAlso _
        Len(resultText) + 32 <= TIKO_MAX_OUTPUT_BYTES Then
        tiko_AppendCompilerResultLine( _
            resultText, resultLineCount, _
            "... source navigation list truncated ..." _
        )
    End If

End Sub


Sub tiko_RecordCompilerOutput( _
    ByRef rawLog As String, ByRef compilerCommand As String, _
    ByVal commandResult As Integer, ByVal sourceAlias As String, _
    ByVal sourceDocument As Integer _
)

    Dim As String commandLog = "Command Line:" & Chr(10) & _
        compilerCommand & Chr(10) & Chr(10) & rawLog
    Dim As String resultText
    Dim As String truncationText = Chr(10) & "... compiler log truncated ..."

#If __FB_VERSION__ >= "1.20.0"
    If commandResult = 0 Then
        If tiko_DisableCompileBeep = 0 Then
            Sound TIKO_COMPILE_SUCCESS_TONE_FREQUENCY, _
                TIKO_COMPILE_SUCCESS_TONE_TICKS
        End If
    Else
        Sound TIKO_COMPILE_FAILURE_TONE_FREQUENCY, _
            TIKO_COMPILE_FAILURE_TONE_TICKS
    End If
#Else
    /'
        SOUND frequency and duration support is newer than the stable 1.10
        compiler. BEEP preserves compile feedback on that compiler line.
    '/
    If commandResult = 0 Then
        If tiko_DisableCompileBeep = 0 Then Beep
    Else
        Beep
    End If
#EndIf

    If Len(commandLog) > TIKO_MAX_OUTPUT_BYTES Then _
        commandLog = Left( _
            commandLog, TIKO_MAX_OUTPUT_BYTES - Len(truncationText) _
        ) & truncationText
    tiko_CompilerLogOutput = commandLog
    tiko_ParseCompilerMessages( _
        rawLog, sourceAlias, sourceDocument, resultText _
    )

    If resultText = "" Then
        If commandResult = 0 Then
            resultText = "Build succeeded."
        Elseif rawLog <> "" Then
            resultText = rawLog
            If Len(resultText) > TIKO_MAX_OUTPUT_BYTES Then
                truncationText = Chr(10) & "... compiler output truncated ..."
                resultText = Left( _
                    resultText, TIKO_MAX_OUTPUT_BYTES - Len(truncationText) _
                ) & truncationText
            End If
        Else
            resultText = "Compiler command failed with exit code " & _
                LTrim(Str(commandResult))
        End If
    End If

    tiko_BuildOutput = resultText
    tiko_CompilerResultsVisible = -1
    tiko_ShowOutputPage(0)
    tiko_ShowOutput = -1
    If tiko_OutputHeading <> 0 Then tiko_OutputHeading->visible = -1
    tiko_ResizeWidgets

End Sub


Private Sub tiko_GotoSourceLocation( _
    ByVal filename As String, ByVal sourcePath As String, _
    ByVal documentIndex As Integer, ByVal lineNumber As Integer, _
    ByVal statusMessage As String _
)

    Dim As Integer targetPosition
    Dim As Integer targetLine = 1
    Dim As Integer sourceDocument = -1
    Dim As TextBoxData Ptr textData

    If documentIndex >= 0 AndAlso documentIndex < tiko_DocumentCount Then
        If sourcePath <> "" AndAlso tiko_PathsEqual( _
            tiko_Documents(documentIndex).path, sourcePath _
        ) <> 0 Then
            sourceDocument = documentIndex
        Elseif sourcePath = "" AndAlso _
               tiko_Documents(documentIndex).path = "" AndAlso _
               tiko_Documents(documentIndex).title = filename Then
            sourceDocument = documentIndex
        End If
    End If

    If sourceDocument < 0 Then
        For candidateIndex As Integer = 0 To tiko_DocumentCount - 1
            If sourcePath <> "" AndAlso tiko_PathsEqual( _
                tiko_Documents(candidateIndex).path, sourcePath _
            ) <> 0 Then
                sourceDocument = candidateIndex
                Exit For
            Elseif sourcePath = "" AndAlso filename <> "" AndAlso _
                   tiko_Documents(candidateIndex).path = "" AndAlso _
                   tiko_Documents(candidateIndex).title = filename Then
                sourceDocument = candidateIndex
                Exit For
            End If
        Next candidateIndex
    End If

    If sourceDocument >= 0 Then
        tiko_ActivateDocument(sourceDocument)
    Else
        If sourcePath = "" Then sourcePath = filename
        If tiko_NativeFileExists(sourcePath) = 0 Then
            tiko_SetStatus("Source file is no longer available: " & sourcePath)
            Return
        End If
        tiko_OpenDocument(sourcePath)
    End If
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return

    If sourcePath <> "" Then
        If tiko_PathsEqual( _
            tiko_Documents(tiko_ActiveDocument).path, sourcePath _
        ) = 0 Then Return
    Elseif tiko_Documents(tiko_ActiveDocument).path <> "" OrElse _
           tiko_Documents(tiko_ActiveDocument).title <> filename Then
        Return
    End If

    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    targetPosition = 0
    For lineIndex As Integer = 1 To lineNumber - 1
        Dim As Integer newlinePosition = _
            Instr(targetPosition + 1, textData->text, Chr(10))
        If newlinePosition = 0 Then
            targetPosition = Len(textData->text)
            Exit For
        End If
        targetPosition = newlinePosition
        targetLine += 1
    Next lineIndex

    textbox_ClearVirtualSpace(tiko_Editor)
    textData->cursor_pos = targetPosition
    textData->sel_start = targetPosition
    textData->sel_end = targetPosition
    textData->selection_anchor = targetPosition
    textData->v_scroll = targetLine - 1
    textData->viewport_dirty = -1
    textData->active = -1
    tiko_CaptureActiveDocument
    gui_SetFocus(tiko_Editor)
    tiko_SetStatus(statusMessage & ": line " & LTrim(Str(targetLine)))

End Sub


Sub tiko_MoveToCompilerMessage(ByVal direction As Integer)

    If tiko_CompilerDiagnosticCount <= 0 Then
        tiko_SetStatus("No source-linked compiler messages")
        Return
    End If

    If direction >= 0 Then
        tiko_CurrentCompilerDiagnostic += 1
        If tiko_CurrentCompilerDiagnostic >= tiko_CompilerDiagnosticCount Then _
            tiko_CurrentCompilerDiagnostic = 0
    Else
        tiko_CurrentCompilerDiagnostic -= 1
        If tiko_CurrentCompilerDiagnostic < 0 Then _
            tiko_CurrentCompilerDiagnostic = tiko_CompilerDiagnosticCount - 1
    End If

    With tiko_CompilerDiagnostics(tiko_CurrentCompilerDiagnostic)
        tiko_GotoSourceLocation( _
            .filename, .source_path, .document_index, .line_number, _
            "Compiler message " & _
                LTrim(Str(tiko_CurrentCompilerDiagnostic + 1)) & " of " & _
                LTrim(Str(tiko_CompilerDiagnosticCount)) _
        )
    End With

End Sub


Sub tiko_MoveToSearchResult(ByVal resultLine As Integer)

    For resultIndex As Integer = 0 To tiko_SearchResultLocationCount - 1
        If tiko_SearchResultLocations(resultIndex).result_line = resultLine Then
            With tiko_SearchResultLocations(resultIndex)
                tiko_GotoSourceLocation( _
                    .filename, .source_path, .document_index, .line_number, _
                    "Search result" _
                )
            End With
            Return
        End If
    Next resultIndex

    tiko_SetStatus("This search result has no source location")

End Sub


Sub tiko_MoveToTodoResult(ByVal resultLine As Integer)

    For resultIndex As Integer = 0 To tiko_TodoResultLocationCount - 1
        If tiko_TodoResultLocations(resultIndex).result_line = resultLine Then
            With tiko_TodoResultLocations(resultIndex)
                tiko_GotoSourceLocation( _
                    .filename, .source_path, .document_index, .line_number, _
                    "TODO result" _
                )
            End With
            Return
        End If
    Next resultIndex

    tiko_SetStatus("This TODO result has no source location")

End Sub

Sub tiko_ProcessOutputResultClick()

    Dim As Integer mouseButtons = input_MouseButtons()

    If (mouseButtons And 1) = 0 Then
        tiko_OutputResultPointerDown = 0
        Return
    End If
    If tiko_OutputResultPointerDown <> 0 Then Return
    tiko_OutputResultPointerDown = -1

    If tiko_ShowOutput = 0 OrElse tiko_Output = 0 OrElse _
       tiko_Output->data = 0 OrElse _
       (tiko_OutputPage = 0 AndAlso tiko_CompilerResultsVisible = 0) OrElse _
       (tiko_OutputPage = 2 AndAlso _
        tiko_SearchResultLocationCount = 0) OrElse _
       (tiko_OutputPage = TIKO_OUTPUT_PAGE_TODO AndAlso _
        tiko_TodoResultLocationCount = 0) OrElse _
       (tiko_OutputPage <> 0 AndAlso tiko_OutputPage <> 2 AndAlso _
        tiko_OutputPage <> TIKO_OUTPUT_PAGE_TODO) Then
        tiko_LastOutputResultLine = -1
        tiko_LastOutputResultPage = -1
        tiko_LastOutputResultClickTime = 0
        Return
    End If

    Dim As Integer mouseX = input_MouseX()
    Dim As Integer mouseY = input_MouseY()
    If mouseX < tiko_Output->ax OrElse _
       mouseX >= tiko_Output->ax + tiko_Output->w OrElse _
       mouseY < tiko_Output->ay OrElse _
       mouseY >= tiko_Output->ay + tiko_Output->h Then
        tiko_LastOutputResultLine = -1
        tiko_LastOutputResultPage = -1
        tiko_LastOutputResultClickTime = 0
        Return
    End If

    Dim As TextBoxData Ptr textData = Cast(TextBoxData Ptr, tiko_Output->data)
    Dim As Integer cursorPosition = textData->cursor_pos
    If cursorPosition < 0 Then cursorPosition = 0
    If cursorPosition > Len(textData->text) Then _
        cursorPosition = Len(textData->text)

    Dim As Integer clickedResultLine
    For textPosition As Integer = 1 To cursorPosition
        If Mid(textData->text, textPosition, 1) = Chr(10) Then _
            clickedResultLine += 1
    Next textPosition

    Dim As Double clickTime = Timer
    Dim As Double clickInterval = _
        clickTime - tiko_LastOutputResultClickTime
    If clickInterval < 0 Then clickInterval += TIKO_SECONDS_PER_DAY

    If clickedResultLine = tiko_LastOutputResultLine AndAlso _
       tiko_OutputPage = tiko_LastOutputResultPage AndAlso _
       clickInterval <= TIKO_OUTPUT_RESULT_DOUBLE_CLICK_SECONDS Then
        If tiko_OutputPage = 0 Then
            For diagnosticIndex As Integer = 0 To _
                tiko_CompilerDiagnosticCount - 1
                If tiko_CompilerDiagnostics(diagnosticIndex).result_line = _
                   clickedResultLine Then
                    tiko_CurrentCompilerDiagnostic = diagnosticIndex - 1
                    tiko_MoveToCompilerMessage(1)
                    Exit For
                End If
            Next diagnosticIndex
        Else
            If tiko_OutputPage = 2 Then
                tiko_MoveToSearchResult(clickedResultLine)
            Else
                tiko_MoveToTodoResult(clickedResultLine)
            End If
        End If
        tiko_LastOutputResultLine = -1
        tiko_LastOutputResultPage = -1
        tiko_LastOutputResultClickTime = 0
    Else
        tiko_LastOutputResultLine = clickedResultLine
        tiko_LastOutputResultPage = tiko_OutputPage
        tiko_LastOutputResultClickTime = clickTime
    End If

End Sub

/' end of tiko_native_diagnostics.bi '/
