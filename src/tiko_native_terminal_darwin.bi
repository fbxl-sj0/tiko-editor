/'
    Project: Tiko Editor Native Terminal Support
    --------------------------------------------

    File: tiko_native_terminal_darwin.bi

    Purpose:

        Start an interactive console program in macOS Terminal.

    Responsibilities:

        - prepare a private .command file for Terminal to execute
        - preserve the program working directory and graphics environment
        - remove the wrapper and any Quick Run files when the session ends

    This file intentionally does NOT contain:

        - compiler selection or executable build profile rules
'/

#pragma once

#include once "crt/sys/stat.bi"

Extern "C"
    Declare Function tiko_MakeTerminalDirectory Alias "mkdtemp"( _
        ByVal pathTemplate As ZString Ptr _
    ) As ZString Ptr
End Extern


Private Function tiko_LaunchInTerminalDarwin( _
    ByRef quotedDirectory As Const String, ByRef programCommand As Const String, _
    ByRef cleanupExecutable As Const String, ByRef cleanupSource As Const String _
) As Integer

    Dim As String tempDirectory = tiko_GetTemporaryDirectory() & "tiko-terminal-XXXXXX"
    Dim As String quotedTempDirectory, quotedScript, scriptPath
    Dim As String graphicsVariable(0 To 1) = {"FBGFX", "FBGFX_VULKAN_LIBRARY"}
    Dim As String exports, quotedValue, valueText

    ' Terminal starts a login shell with its own environment. Carry over the
    ' graphics settings so console programs can still open a FreeBASIC screen.
    For variableIndex As Integer = 0 To UBound(graphicsVariable)
        valueText = Environ(graphicsVariable(variableIndex))
        If valueText = "" Then Continue For
        quotedValue = tiko_QuoteShellArgument(valueText)
        If quotedValue = "" Then Return 0
        exports &= "export " & graphicsVariable(variableIndex) & "=" & quotedValue & Chr(10)
    Next variableIndex

    If Len(programCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then Return 0
    If tiko_MakeTerminalDirectory(StrPtr(tempDirectory)) = 0 Then Return 0
    scriptPath = tempDirectory & "/Tiko Run.command"
    quotedTempDirectory = tiko_QuoteShellArgument(tempDirectory)
    quotedScript = tiko_QuoteShellArgument(scriptPath)

    Dim As String newlineText = Chr(10)
    Dim As String script = "#!/bin/sh" & newlineText & "cleanup() {" & newlineText
    If cleanupExecutable <> "" Then script &= "    /bin/rm -f -- " & cleanupExecutable & newlineText
    If cleanupSource <> "" Then script &= "    /bin/rm -f -- " & cleanupSource & newlineText
    script &= "    /bin/rm -f -- " & quotedScript & newlineText & _
        "    /bin/rmdir " & quotedTempDirectory & newlineText & _
        "}" & newlineText & _
        "trap cleanup EXIT" & newlineText & _
        "trap 'exit 129' HUP" & newlineText & _
        "trap 'exit 143' TERM" & newlineText & _
        exports & _
        "cd " & quotedDirectory & " || exit 1" & newlineText & _
        programCommand & newlineText & _
        "run_status=$?" & newlineText & _
        "printf '\nProgram exited with status %s\n' " & Chr(34) & "$run_status" & Chr(34) & newlineText & _
        "printf 'Press Enter to finish...'" & newlineText & _
        "IFS= read -r close_line" & newlineText & _
        "exit " & Chr(34) & "$run_status" & Chr(34) & newlineText

    ' LaunchServices opens executable .command files in Terminal. This gives
    ' the child a real tty without AppleScript or Automation authorization.
    Dim As Integer fileNumber = FreeFile
    If quotedScript <> "" AndAlso quotedTempDirectory <> "" AndAlso _
       Open(scriptPath For Output As #fileNumber) = 0 Then
        Print #fileNumber, script;
        Close #fileNumber
        If chmod(StrPtr(scriptPath), S_IRWXU) = 0 AndAlso _
           Shell("/usr/bin/open -b com.apple.Terminal " & quotedScript) = 0 Then Return -1
        Kill scriptPath
    End If
    RmDir tempDirectory
    Return 0

End Function

' end of tiko_native_terminal_darwin.bi
