/'
    Project: Tiko Editor Native Debugger
    -------------------------------------

    File: tiko_native_debugger.bi

    Purpose:

        Run a GDB/MI debugging session from Tiko's native FreeBASIC UI.

    Responsibilities:

        - start GDB through FreeBASIC's runtime pipe interface
        - send bounded MI commands and poll its redirected output log
        - show run, stop, step, and source navigation controls in omaGUI
        - map GDB stops and breakpoints back to open Tiko documents

    This file intentionally does NOT contain:

        - compiler or source-file persistence logic
        - platform-specific process or window APIs
        - expression evaluation or conditional breakpoint editing
'/

#include once "file.bi"

Const TIKO_DEBUGGER_WINDOW_WIDTH As Integer = 700
Const TIKO_DEBUGGER_WINDOW_HEIGHT As Integer = 440
Const TIKO_DEBUGGER_BUTTON_COUNT As Integer = 6
Const TIKO_DEBUGGER_MAX_MI_LINE As Integer = 65536
Const TIKO_DEBUGGER_LOCALS_HEIGHT As Integer = 220
Const TIKO_DEBUGGER_OUTPUT_TOP As Integer = 286

Private Function tiko_DebuggerMIQuote(ByVal textValue As String) As String

    Dim As String resultText = Chr(34)

    For charPosition As Integer = 1 To Len(textValue)
        Select Case Asc(Mid(textValue, charPosition, 1))
        Case 92
            resultText &= Chr(92) & Chr(92)
        Case 34
            resultText &= Chr(92) & Chr(34)
        Case 10
            resultText &= Chr(92) & "n"
        Case 13
            resultText &= Chr(92) & "r"
        Case 9
            resultText &= Chr(92) & "t"
        Case Else
            resultText &= Mid(textValue, charPosition, 1)
        End Select
    Next charPosition

    Return resultText & Chr(34)

End Function


Private Function tiko_DebuggerAppendArguments( _
    ByRef targetText As String, ByVal argumentText As String _
) As Integer

    Dim As Integer characterCode
    Dim As Integer insideQuotes
    Dim As Integer tokenStarted
    Dim As String currentArgument

    If Len(argumentText) > TIKO_MAX_PROJECT_OPTION_BYTES Then Return 0

    For charPosition As Integer = 1 To Len(argumentText)
        characterCode = Asc(Mid(argumentText, charPosition, 1))
        If characterCode = 34 Then
            insideQuotes = IIf(insideQuotes = 0, -1, 0)
            tokenStarted = -1
        Elseif characterCode = 32 OrElse characterCode = 9 Then
            If insideQuotes <> 0 Then
                currentArgument &= Chr(characterCode)
                tokenStarted = -1
            Elseif tokenStarted <> 0 Then
                targetText &= " " & tiko_DebuggerMIQuote(currentArgument)
                currentArgument = ""
                tokenStarted = 0
            End If
        Else
            If characterCode < 32 OrElse characterCode = 127 Then Return 0
            currentArgument &= Chr(characterCode)
            tokenStarted = -1
        End If
    Next charPosition

    If insideQuotes <> 0 Then Return 0
    If tokenStarted <> 0 Then _
        targetText &= " " & tiko_DebuggerMIQuote(currentArgument)

    If Len(targetText) > TIKO_MAX_SHELL_COMMAND_BYTES Then Return 0
    Return -1

End Function


Private Sub tiko_DebuggerUpdateOutputWidget()

    Dim As TextBoxData Ptr textData
    Dim As Integer lineCount = 1
    Dim As Integer visibleLines

    If tiko_DebuggerOutput = 0 OrElse tiko_DebuggerOutput->data = 0 Then Exit Sub
    If textbox_SetText( _
        tiko_DebuggerOutput, tiko_DebuggerOutputText, -1 _
    ) = 0 Then Exit Sub

    textData = Cast(TextBoxData Ptr, tiko_DebuggerOutput->data)
    For charPosition As Integer = 1 To Len(tiko_DebuggerOutputText)
        If Mid(tiko_DebuggerOutputText, charPosition, 1) = Chr(10) Then _
            lineCount += 1
    Next charPosition

    visibleLines = (tiko_DebuggerOutput->h - 12) \ 12
    If visibleLines < 1 Then visibleLines = 1
    textData->v_scroll = lineCount - visibleLines
    If textData->v_scroll < 0 Then textData->v_scroll = 0
    textData->viewport_dirty = -1

End Sub


Private Sub tiko_DebuggerSetLocalsText(ByVal localsText As String)

    Dim As TextBoxData Ptr textData

    If Len(localsText) > TIKO_DEBUGGER_OUTPUT_LIMIT Then _
        localsText = Left(localsText, TIKO_DEBUGGER_OUTPUT_LIMIT)
    tiko_DebuggerLocalsText = localsText
    If tiko_DebuggerLocals = 0 OrElse tiko_DebuggerLocals->data = 0 Then _
        Exit Sub
    If textbox_SetText(tiko_DebuggerLocals, localsText, -1) = 0 Then Exit Sub

    textData = Cast(TextBoxData Ptr, tiko_DebuggerLocals->data)
    textData->cursor_pos = 0
    textData->sel_start = 0
    textData->sel_end = 0
    textData->selection_anchor = 0
    textData->v_scroll = 0
    textData->viewport_dirty = -1

End Sub


Private Sub tiko_DebuggerAppendOutput(ByVal outputText As String)

    If outputText = "" Then Exit Sub

    If Len(outputText) > TIKO_DEBUGGER_OUTPUT_LIMIT Then _
        outputText = Right(outputText, TIKO_DEBUGGER_OUTPUT_LIMIT)
    If Len(tiko_DebuggerOutputText) + Len(outputText) > _
       TIKO_DEBUGGER_OUTPUT_LIMIT Then
        tiko_DebuggerOutputText = Right( _
            tiko_DebuggerOutputText, _
            TIKO_DEBUGGER_OUTPUT_LIMIT - Len(outputText) _
        )
    End If
    tiko_DebuggerOutputText &= outputText
    tiko_DebuggerUpdateOutputWidget

End Sub


Private Sub tiko_DebuggerDeleteWidget(ByRef w As Widget Ptr)

    If w = 0 Then Exit Sub
    If w->destroy <> 0 Then w->destroy(w)
    Delete w
    w = 0

End Sub


Private Sub tiko_DebuggerContinueButton(ByVal w As Widget Ptr)
    tiko_DebuggerContinue
End Sub


Private Sub tiko_DebuggerInterruptButton(ByVal w As Widget Ptr)
    tiko_DebuggerInterrupt
End Sub


Private Sub tiko_DebuggerStepIntoButton(ByVal w As Widget Ptr)
    tiko_DebuggerStepInto
End Sub


Private Sub tiko_DebuggerStepOverButton(ByVal w As Widget Ptr)
    tiko_DebuggerStepOver
End Sub


Private Sub tiko_DebuggerStepOutButton(ByVal w As Widget Ptr)
    tiko_DebuggerStepOut
End Sub


Private Sub tiko_DebuggerStopButton(ByVal w As Widget Ptr)
    tiko_DebuggerStop
End Sub


Private Sub tiko_DebuggerWindowClose(ByVal w As Widget Ptr)

    If w <> 0 Then
        w->visible = 0
        w->enabled = 0
    End If
    tiko_DebuggerStop

End Sub


Private Sub tiko_DebuggerOpenWindow()

    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer windowX
    Dim As Integer windowY
    Dim As Sub(ByVal As Widget Ptr) buttonHandlers(0 To 5) = _
        {@tiko_DebuggerContinueButton, @tiko_DebuggerInterruptButton, _
         @tiko_DebuggerStepIntoButton, @tiko_DebuggerStepOverButton, _
         @tiko_DebuggerStepOutButton, @tiko_DebuggerStopButton}
    Dim As String buttonNames(0 To 5) = _
        {"Continue", "Break", "Step Into", "Step Over", "Step Out", "Stop"}

    backend_GetSize screenWidth, screenHeight
    windowX = (screenWidth - TIKO_DEBUGGER_WINDOW_WIDTH) \ 2
    windowY = (screenHeight - TIKO_DEBUGGER_WINDOW_HEIGHT) \ 2
    If windowX < 0 Then windowX = 0
    If windowY < 0 Then windowY = 0

    If tiko_DebuggerWindow = 0 Then
        tiko_DebuggerWindow = subwindow_Create( _
            "tiko_debugger_window", tiko_TranslateUI("Tiko Debugger"), _
            windowX, windowY, _
            TIKO_DEBUGGER_WINDOW_WIDTH, TIKO_DEBUGGER_WINDOW_HEIGHT _
        )
        If tiko_DebuggerWindow = 0 Then Return

        tiko_DebuggerLocals = textbox_Create( _
            "tiko_debugger_locals", _
            "Locals" & Chr(10) & "Waiting for a paused frame..." & Chr(10), _
            10, 58, TIKO_DEBUGGER_WINDOW_WIDTH - 20, _
            TIKO_DEBUGGER_LOCALS_HEIGHT, -1, -1, TEXTBOX_SCROLLBAR_AUTO _
        )
        If tiko_DebuggerLocals = 0 Then Goto create_failed
        textbox_SetReadOnly(tiko_DebuggerLocals, -1)
        textbox_SetLineNumberGutter(tiko_DebuggerLocals, 0, 0, 0)
        textbox_SetMaxTextBytes( _
            tiko_DebuggerLocals, TIKO_DEBUGGER_OUTPUT_LIMIT _
        )

        tiko_DebuggerOutput = textbox_Create( _
            "tiko_debugger_output", "", 10, TIKO_DEBUGGER_OUTPUT_TOP, _
            TIKO_DEBUGGER_WINDOW_WIDTH - 20, _
            TIKO_DEBUGGER_WINDOW_HEIGHT - TIKO_DEBUGGER_OUTPUT_TOP - 10, -1, -1, _
            TEXTBOX_SCROLLBAR_AUTO _
        )
        If tiko_DebuggerOutput = 0 Then Goto create_failed
        textbox_SetReadOnly(tiko_DebuggerOutput, -1)
        textbox_SetLineNumberGutter(tiko_DebuggerOutput, 0, 0, 0)
        textbox_SetMaxTextBytes( _
            tiko_DebuggerOutput, TIKO_DEBUGGER_OUTPUT_LIMIT _
        )

        For buttonIndex As Integer = 0 To TIKO_DEBUGGER_BUTTON_COUNT - 1
            tiko_DebuggerButtons(buttonIndex) = button_Create( _
                "tiko_debugger_button_" & LTrim(Str(buttonIndex)), _
                buttonNames(buttonIndex), 10 + buttonIndex * 96, 25, _
                88, 26, buttonHandlers(buttonIndex) _
            )
            If tiko_DebuggerButtons(buttonIndex) = 0 Then Goto create_failed
        Next buttonIndex

        subwindow_SetCloseHandler( _
            tiko_DebuggerWindow, @tiko_DebuggerWindowClose _
        )
        gui_AddWidget(tiko_DebuggerWindow)
        gui_AddWidget(tiko_DebuggerLocals)
        gui_SetParent(tiko_DebuggerLocals, tiko_DebuggerWindow)
        gui_AddWidget(tiko_DebuggerOutput)
        gui_SetParent(tiko_DebuggerOutput, tiko_DebuggerWindow)
        For buttonIndex As Integer = 0 To TIKO_DEBUGGER_BUTTON_COUNT - 1
            gui_AddWidget(tiko_DebuggerButtons(buttonIndex))
            gui_SetParent( _
                tiko_DebuggerButtons(buttonIndex), tiko_DebuggerWindow _
            )
        Next buttonIndex
    Else
        tiko_DebuggerWindow->x = windowX
        tiko_DebuggerWindow->y = windowY
    End If

    If tiko_DebuggerWindow->visible = 0 Then
        subwindow_Reopen(tiko_DebuggerWindow)
    Else
        tiko_DebuggerWindow->enabled = -1
        gui_BringToFront(tiko_DebuggerWindow)
    End If
    tiko_DebuggerUpdateOutputWidget
    tiko_DebuggerSetLocalsText(tiko_DebuggerLocalsText)
    Return

create_failed:
    tiko_DebuggerDeleteWidget(tiko_DebuggerLocals)
    tiko_DebuggerDeleteWidget(tiko_DebuggerOutput)
    For buttonIndex As Integer = 0 To TIKO_DEBUGGER_BUTTON_COUNT - 1
        tiko_DebuggerDeleteWidget(tiko_DebuggerButtons(buttonIndex))
    Next buttonIndex
    tiko_DebuggerDeleteWidget(tiko_DebuggerWindow)
    tiko_SetStatus("Could not create the debugger window")

End Sub


Private Function tiko_DebuggerSend(ByVal commandText As String) As Integer

    If tiko_DebuggerPipeOpen = 0 OrElse tiko_DebuggerPipeNumber < 0 Then _
        Return 0
    If tiko_DebuggerCommandsSent = 0 Then Return 0
    If commandText = "" OrElse Len(commandText) > TIKO_DEBUGGER_MAX_MI_LINE OrElse _
       Instr(commandText, Chr(10)) <> 0 OrElse _
       Instr(commandText, Chr(13)) <> 0 Then Return 0

    Print #tiko_DebuggerPipeNumber, commandText
    /'
        Flush the runtime pipe buffer after each command so GDB receives the
        complete MI request before the debugger polls for a response.
    '/
    If FileFlush(tiko_DebuggerPipeNumber, 0) <> 0 Then Return 0
    Return -1

End Function


Private Function tiko_DebuggerAbsolutePath(ByVal filename As String) As String

    If filename = "" Then Return ""
#If Defined(__FB_WIN32__)
    If Len(filename) >= 3 AndAlso Mid(filename, 2, 1) = ":" Then _
        Return filename
    If Left(filename, 2) = Chr(92) & Chr(92) Then Return filename
    If Left(filename, 1) = "/" Then Return filename
    Return CurDir & Chr(92) & filename
#Else
    If Left(filename, 1) = "/" Then Return filename
    Return CurDir & "/" & filename
#EndIf

End Function


Private Function tiko_DebuggerExecutablePath() As String

    Dim As String configuredPath = Environ("TIKO_GDB")

    If configuredPath <> "" Then Return configuredPath

#If Defined(__FB_WIN32__)
    Dim As String executableDirectory = ExePath()
    Dim As String pathSeparator = Chr(92)
    Dim As String bundledPath

    If executableDirectory <> "" Then
        If Right(executableDirectory, 1) <> pathSeparator AndAlso _
           Right(executableDirectory, 1) <> "/" Then _
            executableDirectory &= pathSeparator

        ' Native builds place GDB beside the binary; legacy installs keep it
        ' under bin/gdb relative to the application directory.
        bundledPath = executableDirectory & "gdb" & pathSeparator & "gdb.exe"
        If tiko_NativeFileExists(bundledPath) <> 0 Then Return bundledPath

        bundledPath = executableDirectory & "bin" & pathSeparator & _
            "gdb" & pathSeparator & "gdb.exe"
        If tiko_NativeFileExists(bundledPath) <> 0 Then Return bundledPath
    End If
#EndIf

    Return "gdb"

End Function


Private Function tiko_DebuggerPathsEqual( _
    ByVal firstPath As String, ByVal secondPath As String _
) As Integer

    Dim As String normalizedFirst
    Dim As String normalizedSecond

    For charPosition As Integer = 1 To Len(firstPath)
        If Mid(firstPath, charPosition, 1) = Chr(92) Then
            normalizedFirst &= "/"
        Else
            normalizedFirst &= Mid(firstPath, charPosition, 1)
        End If
    Next charPosition
    For charPosition As Integer = 1 To Len(secondPath)
        If Mid(secondPath, charPosition, 1) = Chr(92) Then
            normalizedSecond &= "/"
        Else
            normalizedSecond &= Mid(secondPath, charPosition, 1)
        End If
    Next charPosition
#If Defined(__FB_WIN32__)
    Return IIf(LCase(normalizedFirst) = LCase(normalizedSecond), -1, 0)
#Else
    Return IIf(normalizedFirst = normalizedSecond, -1, 0)
#EndIf

End Function


Private Function tiko_DebuggerDocumentAtPath(ByVal filename As String) As Integer

    Dim As String wantedPath = tiko_DebuggerAbsolutePath(filename)

    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).path = "" Then Continue For
        If tiko_DebuggerPathsEqual( _
            tiko_DebuggerAbsolutePath(tiko_Documents(documentIndex).path), _
            wantedPath _
        ) <> 0 Then Return documentIndex
    Next documentIndex

    Return -1

End Function


Private Function tiko_DebuggerLineNumber( _
    ByRef textValue As Const String, ByVal position As Integer _
) As Integer

    Dim As Integer lineNumber = 1

    If position < 0 Then position = 0
    If position > Len(textValue) Then position = Len(textValue)
    For charPosition As Integer = 1 To position
        If Mid(textValue, charPosition, 1) = Chr(10) Then lineNumber += 1
    Next charPosition
    Return lineNumber

End Function


Private Function tiko_DebuggerReadCString( _
    ByRef sourceText As Const String, ByVal firstPosition As Integer _
) As String

    Dim As Integer charCode
    Dim As Integer digitValue
    Dim As Integer escapeValue
    Dim As Integer digitCount
    Dim As Integer position = firstPosition
    Dim As String resultText

    While position <= Len(sourceText)
        charCode = Asc(Mid(sourceText, position, 1))
        position += 1
        If charCode = 34 Then Exit While
        If charCode = 92 AndAlso position <= Len(sourceText) Then
            charCode = Asc(Mid(sourceText, position, 1))
            position += 1
            Select Case charCode
            Case 34, 92
                resultText &= Chr(charCode)
            Case 97
                resultText &= Chr(7)
            Case 98
                resultText &= Chr(8)
            Case 102
                resultText &= Chr(12)
            Case 110
                resultText &= Chr(10)
            Case 114
                resultText &= Chr(13)
            Case 116
                resultText &= Chr(9)
            Case 118
                resultText &= Chr(11)
            Case 48 To 55
                escapeValue = charCode - 48
                digitCount = 1
                While digitCount < 3 AndAlso position <= Len(sourceText)
                    digitValue = Asc(Mid(sourceText, position, 1))
                    If digitValue < 48 OrElse digitValue > 55 Then Exit While
                    escapeValue = escapeValue * 8 + digitValue - 48
                    position += 1
                    digitCount += 1
                Wend
                resultText &= Chr(escapeValue And 255)
            Case 120
                escapeValue = 0
                digitCount = 0
                While digitCount < 2 AndAlso position <= Len(sourceText)
                    digitValue = Asc(LCase(Mid(sourceText, position, 1)))
                    If digitValue >= 48 AndAlso digitValue <= 57 Then
                        digitValue -= 48
                    Elseif digitValue >= 97 AndAlso digitValue <= 102 Then
                        digitValue = digitValue - 97 + 10
                    Else
                        Exit While
                    End If
                    escapeValue = escapeValue * 16 + digitValue
                    position += 1
                    digitCount += 1
                Wend
                If digitCount = 0 Then
                    resultText &= "x"
                Else
                    resultText &= Chr(escapeValue)
                End If
            Case Else
                resultText &= Chr(charCode)
            End Select
        Else
            resultText &= Chr(charCode)
        End If
    Wend

    Return resultText

End Function


Private Function tiko_DebuggerField( _
    ByRef recordText As Const String, ByVal fieldName As String _
) As String

    Dim As String token = fieldName & "=" & Chr(34)
    Dim As Integer fieldPosition = Instr(recordText, token)

    If fieldPosition = 0 Then Return ""
    Return tiko_DebuggerReadCString( _
        recordText, fieldPosition + Len(token) _
    )

End Function


Private Function tiko_DebuggerMITupleEnd( _
    ByRef sourceText As Const String, ByVal tupleStart As Integer _
) As Integer

    Dim As Integer braceDepth
    Dim As Integer insideQuotes
    Dim As Integer escapedCharacter

    If tupleStart < 1 OrElse tupleStart > Len(sourceText) Then Return 0
    If Mid(sourceText, tupleStart, 1) <> "{" Then Return 0

    For scanPosition As Integer = tupleStart To Len(sourceText)
        Dim As Integer characterCode = Asc(Mid(sourceText, scanPosition, 1))
        If insideQuotes <> 0 Then
            If escapedCharacter <> 0 Then
                escapedCharacter = 0
            Elseif characterCode = 92 Then
                escapedCharacter = -1
            Elseif characterCode = 34 Then
                insideQuotes = 0
            End If
        Else
            Select Case characterCode
            Case 34
                insideQuotes = -1
            Case 123
                braceDepth += 1
            Case 125
                braceDepth -= 1
                If braceDepth = 0 Then Return scanPosition
                If braceDepth < 0 Then Return 0
            End Select
        End If
    Next scanPosition

    Return 0

End Function


Private Function tiko_DebuggerReplaceText( _
    ByVal sourceText As String, ByVal matchText As String, _
    ByVal replacementText As String _
) As String

    Dim As Integer matchPosition = 1
    Dim As Integer foundPosition
    Dim As String resultText

    If matchText = "" Then Return sourceText
    While (foundPosition = Instr(matchPosition, sourceText, matchText)) > 0
        resultText &= Mid(sourceText, matchPosition, foundPosition - matchPosition)
        resultText &= replacementText
        matchPosition = foundPosition + Len(matchText)
    Wend
    resultText &= Mid(sourceText, matchPosition)
    Return resultText

End Function


Private Function tiko_DebuggerFormatVariableValue( _
    ByVal valueText As String _
) As String

    Dim As Integer lengthPosition
    Dim As Integer quoteStart
    Dim As Integer quoteEnd
    Dim As String digits
    Dim As String formattedValue = valueText

    formattedValue = tiko_DebuggerReplaceText( _
        formattedValue, "'#13#10'", "(CRLF)" _
    )
    formattedValue = tiko_DebuggerReplaceText( _
        formattedValue, "'#10'", "(LF)" _
    )
    formattedValue = tiko_DebuggerReplaceText( _
        formattedValue, "'#13'", "(CR)" _
    )
    formattedValue = tiko_DebuggerReplaceText( _
        formattedValue, "'#9'", "(TAB)" _
    )

    If Left(formattedValue, 7) = "DATA = " Then
        quoteStart = Instr(formattedValue, "'")
        If quoteStart > 0 Then _
            quoteEnd = Instr(quoteStart + 1, formattedValue, "'")
        If quoteStart > 0 AndAlso quoteEnd > quoteStart Then
            lengthPosition = Instr(formattedValue, " len = ")
            If lengthPosition > 0 Then
                digits = LTrim(Str(Val(Mid( _
                    formattedValue, lengthPosition + 7 _
                ))))
            Else
                digits = LTrim(Str(quoteEnd - quoteStart - 1))
            End If
            Return Chr(34) & Mid( _
                formattedValue, quoteStart + 1, quoteEnd - quoteStart - 1 _
            ) & Chr(34) & "  (len = " & digits & ")"
        End If
    End If

    If Left(formattedValue, 2) = "0x" AndAlso Len(formattedValue) > 2 Then
        digits = Mid(formattedValue, 3)
        For charPosition As Integer = 1 To Len(digits)
            Dim As Integer characterCode = Asc(LCase(Mid(digits, charPosition, 1)))
            If (characterCode < 48 OrElse characterCode > 57) AndAlso _
               (characterCode < 97 OrElse characterCode > 102) Then _
                Return formattedValue
        Next charPosition
        Return "&H" & digits & "  (dec = " & _
            LTrim(Str(Val("&H" & digits))) & ")"
    End If

    Return formattedValue

End Function


Private Function tiko_DebuggerVariableDisplayName( _
    ByVal variableName As String _
) As String

    Dim As Integer suffixPosition = Instr(variableName, "$")
    Dim As Integer sourcePosition
    Dim As Integer documentIndex = tiko_DebuggerCurrentDocument
    Dim As String displayName

    If suffixPosition = 0 Then Return variableName
    displayName = Left(variableName, suffixPosition - 1)
    If displayName = "" OrElse documentIndex < 0 OrElse _
       documentIndex >= tiko_DocumentCount OrElse tiko_Editor = 0 OrElse _
       tiko_Editor->data = 0 Then Return displayName

    Dim As TextBoxData Ptr textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    For lineNumber As Integer = 0 To tiko_DebuggerCurrentLine - 1
        Dim As Integer newlinePosition = _
            Instr(sourcePosition + 1, textData->text, Chr(10))
        If newlinePosition = 0 Then Exit For
        sourcePosition = newlinePosition
    Next lineNumber

    Dim As Integer namePosition = Instr( _
        sourcePosition + 1, textData->text, displayName _
    )
    If namePosition > 0 Then _
        displayName = Mid(textData->text, namePosition, Len(displayName))

    Return displayName

End Function


Private Sub tiko_DebuggerParseVariables(ByVal recordText As String)

    /'
        GDB/MI returns stack locals as a variables list containing tuples.
        Values are quoted C strings, so tuple boundaries must be found while
        tracking both quote state and backslash escapes.
    '/

    Dim As Integer listPosition = Instr(recordText, "variables=[")
    Dim As Integer scanPosition
    Dim As Integer tupleEnd
    Dim As Integer variableCount
    Dim As Integer variablesOmitted
    Dim As String variableNames(0 To TIKO_DEBUGGER_VARIABLE_LIMIT - 1)
    Dim As String variableValues(0 To TIKO_DEBUGGER_VARIABLE_LIMIT - 1)
    Dim As String localsText = "Locals" & Chr(10)
    Dim As String swapText

    If listPosition = 0 Then Return
    scanPosition = listPosition + Len("variables=[")

    While scanPosition <= Len(recordText)
        Select Case Mid(recordText, scanPosition, 1)
        Case "]"
            Exit While
        Case ",", " ", Chr(9)
            scanPosition += 1
        Case "{"
            tupleEnd = tiko_DebuggerMITupleEnd(recordText, scanPosition)
            If tupleEnd = 0 Then Exit While
            If variableCount >= TIKO_DEBUGGER_VARIABLE_LIMIT Then
                variablesOmitted = -1
                Exit While
            End If

            Dim As String tupleText = Mid( _
                recordText, scanPosition, tupleEnd - scanPosition + 1 _
            )
            Dim As String variableName = tiko_DebuggerField(tupleText, "name")
            Dim As String variableValue = tiko_DebuggerField(tupleText, "value")

            If variableName <> "" AndAlso _
               Left(variableName, 3) <> "vr$" AndAlso _
               Left(variableName, 4) <> "TMP$" AndAlso _
               Instr(variableValue, "<optimized out>") = 0 Then
                variableNames(variableCount) = variableName
                variableValues(variableCount) = _
                    tiko_DebuggerFormatVariableValue(variableValue)
                variableCount += 1
            End If
            scanPosition = tupleEnd + 1
        Case Else
            scanPosition += 1
        End Select
    Wend

    ' The legacy debugger sorts locals by their GDB name before showing them.
    For firstIndex As Integer = 0 To variableCount - 2
        For secondIndex As Integer = firstIndex + 1 To variableCount - 1
            If variableNames(firstIndex) > variableNames(secondIndex) Then
                swapText = variableNames(firstIndex)
                variableNames(firstIndex) = variableNames(secondIndex)
                variableNames(secondIndex) = swapText
                swapText = variableValues(firstIndex)
                variableValues(firstIndex) = variableValues(secondIndex)
                variableValues(secondIndex) = swapText
            End If
        Next secondIndex
    Next firstIndex

    If variableCount = 0 Then
        localsText &= "(no local variables)" & Chr(10)
    Else
        For variableIndex As Integer = 0 To variableCount - 1
            Dim As String displayName = tiko_DebuggerVariableDisplayName( _
                variableNames(variableIndex) _
            )
            Dim As String rowText = variableNames(variableIndex)
            If displayName <> variableNames(variableIndex) Then _
                rowText &= " [" & displayName & "]"
            rowText &= " = " & variableValues(variableIndex) & Chr(10)
            If Len(localsText) + Len(rowText) > _
               TIKO_DEBUGGER_OUTPUT_LIMIT - 32 Then
                variablesOmitted = -1
                Exit For
            End If
            localsText &= rowText
        Next variableIndex
    End If
    If variablesOmitted <> 0 Then _
        localsText &= "... additional locals omitted" & Chr(10)

    tiko_DebuggerVariablesPending = 0
    tiko_DebuggerSetLocalsText(localsText)

End Sub


Private Sub tiko_DebuggerRequestVariables()

    If tiko_DebuggerActive = 0 OrElse tiko_DebuggerCommandsSent = 0 Then _
        Exit Sub
    ' The MI command returns name/value tuples for the currently selected frame.
    tiko_DebuggerSetLocalsText( _
        "Locals" & Chr(10) & "Loading current stack frame..." & Chr(10) _
    )
    If tiko_DebuggerSend("-stack-list-variables --all-values") = 0 Then
        tiko_DebuggerSetLocalsText( _
            "Locals" & Chr(10) & "Could not request frame variables." & Chr(10) _
        )
    Else
        tiko_DebuggerVariablesPending = -1
    End If

End Sub


Private Function tiko_DebuggerMIString(ByRef recordText As Const String) As String

    If Len(recordText) < 3 OrElse Mid(recordText, 2, 1) <> Chr(34) Then _
        Return ""
    Return tiko_DebuggerReadCString(recordText, 3)

End Function


Private Sub tiko_DebuggerNavigateTo( _
    ByVal filename As String, ByVal lineNumber As Integer _
)

    Dim As TextBoxData Ptr textData
    Dim As Integer documentIndex = tiko_DebuggerDocumentAtPath(filename)
    Dim As Integer lineStart
    Dim As Integer lineNumberAtPosition = 1

    If filename = "" OrElse lineNumber < 1 Then Return
    If documentIndex < 0 AndAlso tiko_NativeFileExists(filename) <> 0 Then
        tiko_OpenDocument(filename)
        documentIndex = tiko_DebuggerDocumentAtPath(filename)
    End If
    If documentIndex < 0 Then
        tiko_DebuggerAppendOutput( _
            "Stopped at " & filename & ":" & LTrim(Str(lineNumber)) & Chr(10) _
        )
        Return
    End If

    If documentIndex <> tiko_ActiveDocument Then tiko_ActivateDocument(documentIndex)
    tiko_UpdateActiveEditor
    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)

    While lineNumberAtPosition < lineNumber
        Dim As Integer newlinePosition = _
            Instr(lineStart + 1, textData->text, Chr(10))
        If newlinePosition = 0 Then Exit While
        lineStart = newlinePosition
        lineNumberAtPosition += 1
    Wend

    tiko_DebuggerCurrentDocument = documentIndex
    tiko_DebuggerCurrentLine = lineNumberAtPosition - 1
    textbox_ClearVirtualSpace(tiko_Editor)
    textData->cursor_pos = lineStart
    textData->sel_start = lineStart
    textData->sel_end = lineStart
    textData->selection_anchor = lineStart
    textData->v_scroll = tiko_DebuggerCurrentLine
    textData->viewport_dirty = -1
    textData->active = -1
    tiko_CaptureActiveDocument
    gui_SetFocus(tiko_Editor)
    tiko_SetStatus("Paused at " & tiko_Documents(documentIndex).title & ":" & _
        LTrim(Str(lineNumberAtPosition)))

End Sub


Private Sub tiko_DebuggerProcessRecord(ByVal recordText As String)

    Dim As String debugReason
    Dim As String messageText
    Dim As String sourceFile
    Dim As String lowerRecord
    Dim As Integer sourceLine

    If recordText = "" OrElse recordText = "(gdb)" Then Return

    If Left(recordText, 2) = "~" OrElse Left(recordText, 2) = "@" OrElse _
       Left(recordText, 2) = "&" Then
        messageText = tiko_DebuggerMIString(recordText)
        tiko_DebuggerAppendOutput(messageText)
        Return
    End If

    If Instr(recordText, "^done,variables=[") = 1 Then
        tiko_DebuggerParseVariables(recordText)
        Return
    End If

    If Left(recordText, 7) = "^error," Then
        messageText = tiko_DebuggerField(recordText, "msg")
        If messageText = "" Then messageText = "GDB reported an error"
        If tiko_DebuggerVariablesPending <> 0 Then
            tiko_DebuggerVariablesPending = 0
            tiko_DebuggerSetLocalsText( _
                "Locals" & Chr(10) & "Could not read frame variables: " & _
                messageText & Chr(10) _
            )
        End If
        tiko_DebuggerAppendOutput("Debugger error: " & messageText & Chr(10))
        tiko_SetStatus("Debugger: " & messageText)
        Return
    End If

    If Left(recordText, 1) <> "*" AndAlso _
       Left(recordText, 1) <> "=" AndAlso _
       Left(recordText, 1) <> "^" Then
        lowerRecord = LCase(recordText)
        If tiko_DebuggerSawPrompt = 0 AndAlso _
           (Instr(lowerRecord, "not found") <> 0 OrElse _
            Instr(lowerRecord, "not recognized") <> 0 OrElse _
            Instr(lowerRecord, "no such file") <> 0 OrElse _
            Instr(lowerRecord, "permission denied") <> 0 OrElse _
            Instr(lowerRecord, "cannot execute") <> 0) Then
            tiko_DebuggerLaunchFailed = -1
        End If
        If Left(recordText, 1) <> "~" AndAlso _
           Left(recordText, 1) <> "@" AndAlso _
           Left(recordText, 1) <> "&" Then
            tiko_DebuggerAppendOutput(recordText & Chr(10))
        End If
        Return
    End If

    If Left(recordText, 1) = "*" Then
        If InStr(recordText, "*running") = 1 Then
            tiko_DebuggerVariablesPending = 0
            tiko_DebuggerSetLocalsText( _
                "Locals" & Chr(10) & "Target is running." & Chr(10) _
            )
            tiko_SetStatus("Debug target running")
            Return
        End If
        If InStr(recordText, "*stopped,") <> 1 Then Return

        debugReason = tiko_DebuggerField(recordText, "reason")
        If debugReason = "exited-normally" OrElse _
           debugReason = "exited" OrElse _
           debugReason = "exited-signalled" Then
            tiko_DebuggerAppendOutput( _
                "Debug target exited: " & debugReason & Chr(10) _
            )
            tiko_DebuggerStop
            Return
        End If

        sourceFile = tiko_DebuggerField(recordText, "fullname")
        If sourceFile = "" Then sourceFile = tiko_DebuggerField(recordText, "file")
        sourceLine = Val(tiko_DebuggerField(recordText, "line"))
        If sourceLine > 0 Then tiko_DebuggerNavigateTo(sourceFile, sourceLine)
        If debugReason <> "" AndAlso sourceLine > 0 Then _
            tiko_DebuggerAppendOutput( _
                "Stopped: " & debugReason & " at " & sourceFile & ":" & _
                LTrim(Str(sourceLine)) & Chr(10) _
            )
        If sourceLine > 0 Then tiko_DebuggerRequestVariables
    End If

End Sub


Private Sub tiko_DebuggerRelease()

    If tiko_DebuggerPipeOpen <> 0 AndAlso tiko_DebuggerPipeNumber >= 0 Then _
        Close #tiko_DebuggerPipeNumber

    tiko_DebuggerPipeNumber = -1
    tiko_DebuggerPipeOpen = 0
    tiko_DebuggerActive = 0
    tiko_DebuggerStopRequested = 0
    tiko_DebuggerSawPrompt = 0
    tiko_DebuggerCommandsSent = 0
    tiko_DebuggerExitSent = 0
    tiko_DebuggerLaunchFailed = 0
    tiko_DebuggerVariablesPending = 0
    tiko_DebuggerStartFrames = 0
    tiko_DebuggerReadPosition = 0
    tiko_DebuggerPendingText = ""
    tiko_DebuggerCurrentDocument = -1
    tiko_DebuggerCurrentLine = -1
    tiko_DebuggerRootDocument = -1
    tiko_DebuggerExecutable = ""
    tiko_DebuggerMIArguments = ""
    tiko_DebuggerWorkingDirectory = ""
    tiko_DebuggerSetLocalsText( _
        "Locals" & Chr(10) & "Debugger is stopped." & Chr(10) _
    )
    If tiko_DebuggerWindow <> 0 Then
        tiko_DebuggerWindow->visible = 0
        tiko_DebuggerWindow->enabled = 0
    End If
    If tiko_DebuggerLogPath <> "" AndAlso _
       tiko_NativeFileExists(tiko_DebuggerLogPath) <> 0 Then _
        Kill tiko_DebuggerLogPath
    tiko_DebuggerLogPath = ""

End Sub


Private Sub tiko_DebuggerReadOutput()

    Dim As Integer fileNumber
    Dim As Integer readCount
    Dim As Integer newlinePosition
    Dim As Integer openError
    Dim As LongInt fileLength
    Dim As String chunkText

    If tiko_DebuggerLogPath = "" Then Exit Sub
    fileNumber = FreeFile
    ' GDB writes this log in another process while the editor reads it.
    openError = Open( _
        tiko_DebuggerLogPath For Binary Access Read Shared As #fileNumber _
    )
    If openError <> 0 Then Exit Sub

    fileLength = LOF(fileNumber)
    If fileLength > TIKO_DEBUGGER_LOG_LIMIT Then
        Close #fileNumber
        tiko_DebuggerAppendOutput( _
            "Debugger output exceeded 4 MiB; stopping the session." & Chr(10) _
        )
        tiko_DebuggerStop
        Exit Sub
    End If
    If fileLength <= tiko_DebuggerReadPosition Then
        Close #fileNumber
        Exit Sub
    End If

    readCount = fileLength - tiko_DebuggerReadPosition
    If readCount > TIKO_DEBUGGER_READ_CHUNK Then _
        readCount = TIKO_DEBUGGER_READ_CHUNK
    If readCount < 1 Then
        Close #fileNumber
        Exit Sub
    End If

    Seek #fileNumber, tiko_DebuggerReadPosition + 1
    chunkText = String(readCount, Chr(0))
    If Get(fileNumber, , chunkText) <> 0 Then
        Close #fileNumber
        tiko_SetStatus("Could not read the debugger output log")
        tiko_DebuggerStop
        Exit Sub
    End If
    Close #fileNumber

    tiko_DebuggerReadPosition += readCount
    If Len(tiko_DebuggerPendingText) + Len(chunkText) > _
       TIKO_DEBUGGER_MAX_MI_LINE Then
        tiko_DebuggerPendingText = Right( _
            tiko_DebuggerPendingText & chunkText, TIKO_DEBUGGER_MAX_MI_LINE _
        )
        tiko_DebuggerAppendOutput("[long debugger record truncated]" & Chr(10))
    Else
        tiko_DebuggerPendingText &= chunkText
    End If

    Do
        newlinePosition = Instr(tiko_DebuggerPendingText, Chr(10))
        If newlinePosition <= 0 Then Exit Do
        Dim As String recordText = _
            Left(tiko_DebuggerPendingText, newlinePosition - 1)
        tiko_DebuggerPendingText = Mid( _
            tiko_DebuggerPendingText, newlinePosition + 1 _
        )
        If Right(recordText, 1) = Chr(13) Then _
            recordText = Left(recordText, Len(recordText) - 1)
        ' GDB's MI prompt includes a trailing space on current releases.
        If RTrim(recordText) = "(gdb)" Then
            tiko_DebuggerSawPrompt = -1
        Elseif Left(recordText, 5) = "^exit" Then
            tiko_DebuggerProcessRecord(recordText)
            tiko_DebuggerRelease
            tiko_SetStatus("Debugger stopped")
            Exit Sub
        Else
            tiko_DebuggerProcessRecord(recordText)
        End If
    Loop

End Sub


Private Sub tiko_DebuggerLoadInitialBreakpoints( _
    ByVal includeAllOpenDocuments As Integer = 0 _
)

    Dim As Integer firstDocument = tiko_DebuggerRootDocument
    Dim As Integer lastDocument = tiko_DebuggerRootDocument

    If includeAllOpenDocuments <> 0 OrElse tiko_ProjectActive <> 0 Then
        firstDocument = 0
        lastDocument = tiko_DocumentCount - 1
    End If
    If firstDocument < 0 OrElse firstDocument >= tiko_DocumentCount Then Return

    For documentIndex As Integer = firstDocument To lastDocument
        If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then _
            Continue For
        If tiko_Documents(documentIndex).is_missing <> 0 OrElse _
           tiko_Documents(documentIndex).path = "" Then Continue For

        For breakpointIndex As Integer = 0 To _
            tiko_Documents(documentIndex).breakpoint_count - 1
            Dim As Integer sourceLine = tiko_DebuggerLineNumber( _
                tiko_Documents(documentIndex).text, _
                tiko_Documents(documentIndex).breakpoint_offsets(breakpointIndex) _
            )
            Dim As String locationText = _
                tiko_DebuggerAbsolutePath(tiko_Documents(documentIndex).path) & _
                ":" & LTrim(Str(sourceLine))
            tiko_DebuggerSend( _
                "-break-insert " & tiko_DebuggerMIQuote(locationText) _
            )
        Next breakpointIndex
    Next documentIndex

End Sub


Private Sub tiko_DebuggerInitializeSession()

    If tiko_DebuggerPipeOpen = 0 OrElse tiko_DebuggerCommandsSent <> 0 OrElse _
       tiko_DebuggerSawPrompt = 0 Then Exit Sub

    tiko_DebuggerCommandsSent = -1
    tiko_DebuggerSend("-gdb-set confirm off")
    tiko_DebuggerSend("-gdb-set pagination off")
    tiko_DebuggerSend("-gdb-set mi-async on")
    tiko_DebuggerSend("-gdb-set language pascal")
    tiko_DebuggerSend( _
        "-file-exec-and-symbols " & _
        tiko_DebuggerMIQuote(tiko_DebuggerExecutable) _
    )
    If tiko_DebuggerWorkingDirectory <> "" Then _
        tiko_DebuggerSend( _
            "-environment-cd " & _
            tiko_DebuggerMIQuote(tiko_DebuggerWorkingDirectory) _
        )
    If tiko_DebuggerMIArguments <> "" Then _
        tiko_DebuggerSend("-exec-arguments" & tiko_DebuggerMIArguments)

    tiko_CaptureActiveDocument
    tiko_DebuggerLoadInitialBreakpoints
    tiko_DebuggerSend("-exec-run")
    tiko_SetStatus("Starting debugger with GDB")

End Sub


Sub tiko_DebuggerStart( _
    ByVal executablePath As String, ByVal arguments As String _
)

    Dim As Integer pipeNumber
    Dim As String debuggerPath
    Dim As String quotedDebugger
    Dim As String quotedOutput
    Dim As String shellCommand
    Dim As String miArguments
    Dim As String runDirectory

    If tiko_DebuggerActive <> 0 Then
        tiko_DebuggerContinue
        Return
    End If
    If executablePath = "" OrElse _
       tiko_NativeFileExists(executablePath) = 0 Then
        tiko_SetStatus("The debug executable could not be found")
        Return
    End If
    If tiko_QuoteShellArgument(executablePath) = "" Then
        tiko_SetStatus("The executable path contains unsupported shell characters")
        Return
    End If
    If tiko_DebuggerAppendArguments(miArguments, arguments) = 0 Then
        tiko_SetStatus("The program arguments could not be parsed")
        Return
    End If

    debuggerPath = tiko_DebuggerExecutablePath()
    tiko_DebuggerLogPath = tiko_MakeTemporaryPath("debuglog")
    If tiko_DebuggerLogPath = "" Then
        tiko_SetStatus("Could not create a debugger output log")
        Return
    End If

    quotedDebugger = tiko_QuoteShellArgument(debuggerPath)
    quotedOutput = tiko_QuoteShellArgument(tiko_DebuggerLogPath)
    If quotedDebugger = "" OrElse quotedOutput = "" Then
        tiko_DebuggerLogPath = ""
        tiko_SetStatus("The GDB path contains unsupported shell characters")
        Return
    End If
    shellCommand = quotedDebugger & _
        " --quiet --interpreter=mi2 > " & quotedOutput & " 2>&1"
#If Defined(__FB_WIN32__)
    ' Open Pipe uses cmd.exe; keep the full command together when its paths
    ' are individually quoted, as required by cmd.exe's /c parsing rules.
    shellCommand = Chr(34) & shellCommand & Chr(34)
#EndIf
    If Len(shellCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        tiko_DebuggerLogPath = ""
        tiko_SetStatus("The GDB command exceeds the native command limit")
        Return
    End If

    pipeNumber = FreeFile
    If Open Pipe(shellCommand, For Output, As #pipeNumber) <> 0 Then
        tiko_DebuggerLogPath = ""
        tiko_SetStatus("FreeBASIC could not start GDB")
        Return
    End If

    tiko_DebuggerPipeNumber = pipeNumber
    tiko_DebuggerPipeOpen = -1
    tiko_DebuggerActive = -1
    tiko_DebuggerStopRequested = 0
    tiko_DebuggerStartFrames = 0
    tiko_DebuggerSawPrompt = 0
    tiko_DebuggerCommandsSent = 0
    tiko_DebuggerExitSent = 0
    tiko_DebuggerLaunchFailed = 0
    tiko_DebuggerVariablesPending = 0
    tiko_DebuggerReadPosition = 0
    tiko_DebuggerPendingText = ""
    tiko_DebuggerOutputText = ""
    tiko_DebuggerLocalsText = _
        "Locals" & Chr(10) & "Waiting for a paused frame..." & Chr(10)
    tiko_DebuggerCurrentDocument = -1
    tiko_DebuggerCurrentLine = -1
    tiko_DebuggerRootDocument = tiko_ActiveDocument
    tiko_DebuggerExecutable = tiko_DebuggerAbsolutePath(executablePath)
    tiko_DebuggerMIArguments = miArguments
    runDirectory = tiko_ProjectDirectory(executablePath)
    tiko_DebuggerWorkingDirectory = ""
    If runDirectory <> "" Then _
        tiko_DebuggerWorkingDirectory = tiko_DebuggerAbsolutePath(runDirectory)
    tiko_DebuggerOpenWindow
    tiko_DebuggerSetLocalsText(tiko_DebuggerLocalsText)
    tiko_DebuggerAppendOutput("Starting GDB on " & executablePath & Chr(10))
    tiko_SetStatus("Starting debugger with GDB")

End Sub


Sub tiko_DebuggerContinue()
    If tiko_DebuggerActive = 0 Then
        tiko_SetStatus("Start debugging a saved source file first")
        Return
    End If
    If tiko_DebuggerCommandsSent = 0 Then
        tiko_SetStatus("GDB is starting")
        Return
    End If
    If tiko_DebuggerSend("-exec-continue") <> 0 Then _
        tiko_SetStatus("Continuing debug target")
End Sub


Sub tiko_DebuggerInterrupt()
    If tiko_DebuggerActive = 0 OrElse tiko_DebuggerCommandsSent = 0 Then Return
    If tiko_DebuggerSend("-exec-interrupt") <> 0 Then _
        tiko_SetStatus("Interrupting debug target")
End Sub


Sub tiko_DebuggerStepInto()
    If tiko_DebuggerActive = 0 OrElse tiko_DebuggerCommandsSent = 0 Then Return
    If tiko_DebuggerSend("-exec-step") <> 0 Then _
        tiko_SetStatus("Stepping into next source line")
End Sub


Sub tiko_DebuggerStepOver()
    If tiko_DebuggerActive = 0 OrElse tiko_DebuggerCommandsSent = 0 Then Return
    If tiko_DebuggerSend("-exec-next") <> 0 Then _
        tiko_SetStatus("Stepping over current source line")
End Sub


Sub tiko_DebuggerStepOut()
    If tiko_DebuggerActive = 0 OrElse tiko_DebuggerCommandsSent = 0 Then Return
    If tiko_DebuggerSend("-exec-finish") <> 0 Then _
        tiko_SetStatus("Stepping out of current procedure")
End Sub


Sub tiko_DebuggerRunToCursor()

    Dim As TextBoxData Ptr textData
    Dim As Integer sourceLine
    Dim As String locationText

    If tiko_DebuggerActive = 0 Then
        tiko_SetStatus("Start debugging before using Run to Cursor")
        Return
    End If
    If tiko_DebuggerCommandsSent = 0 Then
        tiko_SetStatus("GDB is starting")
        Return
    End If
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Documents(tiko_ActiveDocument).path = "" OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then
        tiko_SetStatus("Run to Cursor needs a saved source file")
        Return
    End If

    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    sourceLine = tiko_DebuggerLineNumber(textData->text, textData->cursor_pos)
    locationText = tiko_DebuggerAbsolutePath( _
        tiko_Documents(tiko_ActiveDocument).path _
    ) & ":" & LTrim(Str(sourceLine))
    If tiko_DebuggerSend( _
        "-exec-until " & tiko_DebuggerMIQuote(locationText) _
    ) <> 0 Then tiko_SetStatus("Running to line " & LTrim(Str(sourceLine)))

End Sub


Sub tiko_DebuggerRemoveAllBreakpoints()
    If tiko_DebuggerCommandsSent <> 0 Then tiko_DebuggerSend("-break-delete")
End Sub


Sub tiko_DebuggerSetBreakpoint( _
    ByVal filename As String, ByVal lineNumber As Integer _
)
    If tiko_DebuggerActive = 0 OrElse filename = "" OrElse lineNumber < 1 Then _
        Exit Sub
    tiko_DebuggerSend( _
        "-break-insert " & tiko_DebuggerMIQuote( _
            tiko_DebuggerAbsolutePath(filename) & ":" & LTrim(Str(lineNumber)) _
        ) _
    )
End Sub


Sub tiko_DebuggerRemoveBreakpoint( _
    ByVal filename As String, ByVal lineNumber As Integer _
)
    If tiko_DebuggerActive = 0 OrElse filename = "" OrElse lineNumber < 1 Then _
        Exit Sub
    ' Tiko stores source breakpoints by line; clear and reapply the bounded list.
    tiko_DebuggerSend("-break-delete")
    tiko_DebuggerLoadInitialBreakpoints(-1)
End Sub


Function tiko_DebuggerGutterColor( _
    ByVal documentIndex As Integer, ByVal lineNumber As Integer _
) As ULong

    If tiko_DebuggerActive <> 0 AndAlso _
       documentIndex = tiko_DebuggerCurrentDocument AndAlso _
       lineNumber = tiko_DebuggerCurrentLine Then _
        Return tiko_ColorDebugLine
    Return 0

End Function


Sub tiko_DebuggerStop()

    If tiko_DebuggerPipeOpen = 0 Then
        If tiko_DebuggerWindow <> 0 Then
            tiko_DebuggerWindow->visible = 0
            tiko_DebuggerWindow->enabled = 0
        End If
        Return
    End If
    If tiko_DebuggerStopRequested <> 0 Then Return

    tiko_DebuggerStopRequested = -1
    If tiko_DebuggerCommandsSent <> 0 AndAlso tiko_DebuggerExitSent = 0 Then
        tiko_DebuggerSend("-gdb-exit")
        tiko_DebuggerExitSent = -1
    End If
    tiko_SetStatus("Stopping debugger")

End Sub


Sub tiko_DebuggerShutdown()

    If tiko_DebuggerPipeOpen <> 0 Then
        If tiko_DebuggerCommandsSent <> 0 Then _
            tiko_DebuggerSend("-gdb-exit")
        tiko_DebuggerRelease
    End If
    If tiko_DebuggerWindow <> 0 Then tiko_DebuggerWindow->visible = 0

End Sub


Sub tiko_DebuggerUpdate()

    If tiko_DebuggerPipeOpen = 0 Then Return
    tiko_DebuggerReadOutput
    If tiko_DebuggerPipeOpen = 0 Then Return

    If tiko_DebuggerLaunchFailed <> 0 Then
        tiko_DebuggerRelease
        tiko_SetStatus("Could not start GDB. Set TIKO_GDB to its executable path")
        Return
    End If

    If tiko_DebuggerSawPrompt <> 0 AndAlso tiko_DebuggerCommandsSent = 0 Then
        If tiko_DebuggerStopRequested <> 0 Then
            tiko_DebuggerCommandsSent = -1
            tiko_DebuggerSend("-gdb-exit")
            tiko_DebuggerExitSent = -1
        Else
            tiko_DebuggerInitializeSession
        End If
    End If

    tiko_DebuggerStartFrames += 1
    If tiko_DebuggerSawPrompt = 0 AndAlso _
       tiko_DebuggerStartFrames > TIKO_DEBUGGER_START_TIMEOUT_FRAMES Then
        tiko_DebuggerAppendOutput( _
            "No GDB/MI response. Set TIKO_GDB to a GDB executable." & Chr(10) _
        )
        tiko_DebuggerRelease
        tiko_SetStatus("GDB did not respond")
    End If

End Sub

' end of tiko_native_debugger.bi
