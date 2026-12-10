' Project: FreeBASIC Tiko Editor
' -------------------------------
'
' File: tiko_native_terminal_haiku.bi
'
' Purpose:
'
'     Run console build profiles in Haiku's native Terminal application.
'
' Responsibilities:
'
'     * create a temporary shell wrapper for the compiled program
'     * launch Terminal with the wrapper as its shell
'     * remove temporary and Quick Run files after the session closes
'
' This file intentionally does NOT contain:
'
'     * graphics window creation
'     * compiler invocation
'     * build profile selection
'
' -------------------------------------------------------------------------
' Haiku native console launch
' -------------------------------------------------------------------------

Private Function tiko_LaunchExecutableInHaikuTerminal( _
    ByVal executablePath As String, ByVal runArguments As String, _
    ByVal cleanupExecutable As String, ByVal cleanupSource As String _
) As Integer

    Dim As String errorText
    Dim As String runDirectory
    Dim As String quotedDirectory
    Dim As String quotedExecutable
    Dim As String quotedCleanupExecutable
    Dim As String quotedCleanupSource
    Dim As String temporaryHome
    Dim As String quotedTemporaryHome
    Dim As String shellScriptPath
    Dim As String quotedShellScriptPath
    Dim As String quotedTitle
    Dim As String shellScript
    Dim As String shellCommand
    Dim As Integer commandResult

    executablePath = tiko_RunAbsolutePath(executablePath)
    If executablePath = "" OrElse _
       tiko_NativeFileExists("/boot/system/apps/Terminal") = 0 Then Return 0

    runDirectory = tiko_ProjectDirectory(executablePath)
    quotedDirectory = tiko_QuoteShellArgument(runDirectory)
    quotedExecutable = tiko_QuoteShellArgument(executablePath)
    If quotedDirectory = "" OrElse quotedExecutable = "" Then Return 0

    If cleanupExecutable <> "" Then
        cleanupExecutable = tiko_RunAbsolutePath(cleanupExecutable)
        quotedCleanupExecutable = tiko_QuoteShellArgument(cleanupExecutable)
        If cleanupExecutable = "" OrElse _
           quotedCleanupExecutable = "" Then Return 0
    End If

    If cleanupSource <> "" Then
        cleanupSource = tiko_RunAbsolutePath(cleanupSource)
        quotedCleanupSource = tiko_QuoteShellArgument(cleanupSource)
        If cleanupSource = "" OrElse quotedCleanupSource = "" Then Return 0
    End If

    temporaryHome = tiko_MakeTemporaryPath("terminal-home")
    If temporaryHome = "" Then Return 0

    If MkDir(temporaryHome) <> 0 Then Return 0
    quotedTemporaryHome = tiko_QuoteShellArgument(temporaryHome)
    If quotedTemporaryHome = "" Then
        RmDir temporaryHome
        Return 0
    End If
    shellScriptPath = temporaryHome & "/run-console.sh"
    quotedShellScriptPath = tiko_QuoteShellArgument(shellScriptPath)
    If quotedShellScriptPath = "" Then
        RmDir temporaryHome
        Return 0
    End If

    ' Terminal resolves its profile under the system home directory. Passing a
    ' private shell script avoids changing the user's Terminal settings.
    shellScript = "#!/bin/bash" & Chr(10) & _
        "cd " & quotedDirectory & " || exit" & Chr(10) & _
        quotedExecutable & runArguments & Chr(10) & _
        "run_status=$?" & Chr(10) & _
        "printf '\nProgram exited with status %s\n' ""$run_status""" & Chr(10) & _
        "printf 'Press Enter to close this terminal...'" & Chr(10) & _
        "IFS= read -r close_line" & Chr(10)

    If quotedCleanupExecutable <> "" Then _
        shellScript &= "rm -f -- " & quotedCleanupExecutable & Chr(10)
    If quotedCleanupSource <> "" Then _
        shellScript &= "rm -f -- " & quotedCleanupSource & Chr(10)
    shellScript &= "rm -f -- " & quotedShellScriptPath & Chr(10) & _
        "rmdir " & quotedTemporaryHome & _
        " 2>/dev/null || true" & Chr(10) & _
        "exec /bin/bash -i" & Chr(10)

    If tiko_SaveFile(shellScriptPath, shellScript, errorText) = 0 Then
        If tiko_NativeFileExists(shellScriptPath) <> 0 Then Kill shellScriptPath
        RmDir temporaryHome
        Return 0
    End If

    quotedTitle = tiko_QuoteShellArgument("Tiko F5 Console: %i: %t")
    If quotedTitle = "" Then
        Kill shellScriptPath
        RmDir temporaryHome
        Return 0
    End If

    commandResult = Shell("chmod 700 " & quotedShellScriptPath)
    If commandResult <> 0 Then
        Kill shellScriptPath
        RmDir temporaryHome
        Return 0
    End If

    shellCommand = "/boot/system/apps/Terminal -t " & quotedTitle & _
        " -w " & quotedDirectory & " " & quotedShellScriptPath & _
        " >/dev/null 2>&1 &"
    If Len(shellCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        Kill shellScriptPath
        RmDir temporaryHome
        Return 0
    End If

    commandResult = Shell(shellCommand)
    If commandResult <> 0 Then
        Kill shellScriptPath
        RmDir temporaryHome
        Return 0
    End If

    Return -1

End Function

' end of tiko_native_terminal_haiku.bi
