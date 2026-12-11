/'
    Project: Tiko Editor Native Update Check
    ----------------------------------------

    File: tiko_native_update.bi

    Purpose:

        Check the public Tiko version file without blocking the editor.

    Responsibilities:

        - start an optional curl request in a FreeBASIC runtime thread
        - skip update requests quietly when curl is unavailable
        - bound downloaded data and validate its version components
        - publish the result to the UI thread through a runtime mutex
        - open the release page through the platform command interpreter

    This file intentionally does NOT contain:

        - WinHTTP or other native HTTP APIs
        - release installation or update logic
        - menu rendering or preference dialog layout
'/

#pragma once

Private Const TIKO_UPDATE_URL As String = _
    "https://www.planetsquires.com/tiko_version.txt"
Private Const TIKO_RELEASES_URL As String = _
    "https://github.com/PaulSquires/tiko/releases"
Private Const TIKO_UPDATE_MAX_FILE_BYTES As Integer = 4096
Private Const TIKO_UPDATE_MAX_VERSION_BYTES As Integer = 11
Private Const TIKO_UPDATE_FAILED As Integer = 0
Private Const TIKO_UPDATE_CURRENT As Integer = 1
Private Const TIKO_UPDATE_AVAILABLE As Integer = 2

Type TikoUpdateTask
    As String outputPath
End Type

Dim Shared As Any Ptr tiko_UpdateMutex
Dim Shared As Any Ptr tiko_UpdateThread
Dim Shared As Integer tiko_UpdateThreadFinished
Dim Shared As Integer tiko_UpdateWorkerResult
Dim Shared As String tiko_UpdateWorkerVersion
Dim Shared As Integer tiko_UpdateCheckInProgress
Dim Shared As Integer tiko_UpdateManualRequested
Dim Shared As Integer tiko_UpdateAvailable
Dim Shared As String tiko_UpdateAvailableVersion


Private Function tiko_UpdateParseComponent( _
    ByRef componentText As Const String, ByRef componentValue As Integer _
) As Integer

    If Len(componentText) < 1 OrElse Len(componentText) > 3 Then Return 0

    componentValue = 0
    For charPosition As Integer = 1 To Len(componentText)
        Dim As Integer characterCode = Asc(Mid(componentText, charPosition, 1))
        If characterCode < 48 OrElse characterCode > 57 Then Return 0
        componentValue = componentValue * 10 + characterCode - 48
    Next charPosition

    Return -1

End Function


Private Function tiko_UpdateParseVersion( _
    ByRef versionText As Const String, _
    ByRef majorVersion As Integer, _
    ByRef minorVersion As Integer, _
    ByRef patchVersion As Integer _
) As Integer

    Dim As Integer firstSeparator
    Dim As Integer secondSeparator
    Dim As String majorText
    Dim As String minorText
    Dim As String patchText

    If Len(versionText) < 5 OrElse _
       Len(versionText) > TIKO_UPDATE_MAX_VERSION_BYTES Then Return 0

    firstSeparator = InStr(versionText, ".")
    If firstSeparator <= 1 Then Return 0
    secondSeparator = InStr(firstSeparator + 1, versionText, ".")
    If secondSeparator <= firstSeparator + 1 OrElse _
       secondSeparator >= Len(versionText) Then Return 0
    If InStr(secondSeparator + 1, versionText, ".") <> 0 Then Return 0

    majorText = Left(versionText, firstSeparator - 1)
    minorText = Mid( _
        versionText, firstSeparator + 1, _
        secondSeparator - firstSeparator - 1 _
    )
    patchText = Mid(versionText, secondSeparator + 1)

    If tiko_UpdateParseComponent(majorText, majorVersion) = 0 OrElse _
       tiko_UpdateParseComponent(minorText, minorVersion) = 0 OrElse _
       tiko_UpdateParseComponent(patchText, patchVersion) = 0 Then Return 0

    Return -1

End Function


Private Function tiko_UpdateIsNewer( _
    ByVal latestMajor As Integer, ByVal latestMinor As Integer, _
    ByVal latestPatch As Integer _
) As Integer

    Dim As Integer installedMajor
    Dim As Integer installedMinor
    Dim As Integer installedPatch

    If tiko_UpdateParseVersion( _
        TIKO_NATIVE_VERSION, installedMajor, installedMinor, installedPatch _
    ) = 0 Then Return 0

    If latestMajor <> installedMajor Then _
        Return IIf(latestMajor > installedMajor, -1, 0)
    If latestMinor <> installedMinor Then _
        Return IIf(latestMinor > installedMinor, -1, 0)
    Return IIf(latestPatch > installedPatch, -1, 0)

End Function


Private Function tiko_UpdateReadLatestVersion( _
    ByRef filename As Const String, ByRef latestVersion As String _
) As Integer

    Dim As Integer fileNumber
    Dim As Integer lineStart
    Dim As Integer lineEnd
    Dim As LongInt fileLength
    Dim As String fileText
    Dim As String lineText
    Dim As String candidateVersion
    Dim As Integer majorVersion
    Dim As Integer minorVersion
    Dim As Integer patchVersion

    latestVersion = ""
    If filename = "" Then Return 0
    fileNumber = FreeFile
    If Open(filename For Binary Access Read As #fileNumber) <> 0 Then _
        Return 0

    fileLength = LOF(fileNumber)
    If fileLength <= 0 OrElse _
       fileLength > TIKO_UPDATE_MAX_FILE_BYTES Then
        Close #fileNumber
        Return 0
    End If

    fileText = String(CInt(fileLength), Chr(0))
    If Get(fileNumber, , fileText) <> 0 Then
        Close #fileNumber
        Return 0
    End If
    Close #fileNumber

    If Left(fileText, 3) = Chr(&HEF) & Chr(&HBB) & Chr(&HBF) Then _
        fileText = Mid(fileText, 4)

    lineStart = 1
    While lineStart <= Len(fileText)
        lineEnd = InStr(lineStart, fileText, Chr(10))
        If lineEnd = 0 Then
            lineText = Mid(fileText, lineStart)
            lineStart = Len(fileText) + 1
        Else
            lineText = Mid(fileText, lineStart, lineEnd - lineStart)
            lineStart = lineEnd + 1
        End If
        If Right(lineText, 1) = Chr(13) Then _
            lineText = Left(lineText, Len(lineText) - 1)
        If Left(lineText, 15) <> "latest_version=" Then Continue While

        candidateVersion = Trim(Mid(lineText, 16))
        If tiko_UpdateParseVersion( _
            candidateVersion, majorVersion, minorVersion, patchVersion _
        ) = 0 Then Return 0
        latestVersion = candidateVersion
        Return -1
    Wend

    Return 0

End Function


Private Sub tiko_UpdateWorker(ByVal userData As Any Ptr)

    Dim As TikoUpdateTask Ptr task = Cast(TikoUpdateTask Ptr, userData)
    Dim As Integer workerResult = TIKO_UPDATE_FAILED
    Dim As Integer majorVersion
    Dim As Integer minorVersion
    Dim As Integer patchVersion
    Dim As Integer shellResult
    Dim As String workerVersion
    Dim As String quotedOutputPath
    Dim As String quotedUpdateUrl
    Dim As String shellCommand

    If task = 0 OrElse tiko_UpdateMutex = 0 Then Exit Sub

    quotedOutputPath = tiko_QuoteShellArgument(task->outputPath)
    quotedUpdateUrl = tiko_QuoteShellArgument(TIKO_UPDATE_URL)
    If quotedOutputPath <> "" AndAlso quotedUpdateUrl <> "" Then
        /'
            curl is optional because the runtime has no portable HTTP client.
            Check it inside the shell so a missing command does not leak a
            command-not-found message into the console window.
        '/
#If Defined(__FB_WIN32__)
        shellCommand = "curl --version >NUL 2>&1 && "
#Else
        shellCommand = "curl --version >/dev/null 2>&1 && "
#EndIf
        shellCommand &= _
            "curl --silent --fail --location --connect-timeout 3 " & _
            "--max-time 5 --max-redirs 3 --proto =https " & _
            "--proto-redir =https --max-filesize " & _
            LTrim(Str(TIKO_UPDATE_MAX_FILE_BYTES)) & " --output " & _
            quotedOutputPath & " " & quotedUpdateUrl
        If Len(shellCommand) <= TIKO_MAX_SHELL_COMMAND_BYTES Then
            shellResult = Shell(shellCommand)
            If shellResult = 0 AndAlso _
               tiko_UpdateReadLatestVersion( _
                   task->outputPath, workerVersion _
               ) <> 0 Then
                If tiko_UpdateParseVersion( _
                    workerVersion, majorVersion, minorVersion, patchVersion _
                ) <> 0 Then
                    If tiko_UpdateIsNewer( _
                        majorVersion, minorVersion, patchVersion _
                    ) <> 0 Then
                        workerResult = TIKO_UPDATE_AVAILABLE
                    Else
                        workerResult = TIKO_UPDATE_CURRENT
                    End If
                End If
            End If
        End If
    End If

    If Dir(task->outputPath) <> "" Then Kill task->outputPath

    MutexLock(tiko_UpdateMutex)
    tiko_UpdateWorkerResult = workerResult
    tiko_UpdateWorkerVersion = workerVersion
    tiko_UpdateThreadFinished = -1
    MutexUnlock(tiko_UpdateMutex)

    Delete task

End Sub


Sub tiko_UpdateInitialize()

    If tiko_UpdateMutex = 0 Then tiko_UpdateMutex = MutexCreate()

End Sub


Sub tiko_CheckForUpdates(ByVal manualRequest As Integer)

#If Defined(__FB_DOS__)
    If manualRequest <> 0 Then _
        tiko_SetStatus("Update checks are unavailable in the DOS package")
    Return
#Else
    Dim As TikoUpdateTask Ptr task
    Dim As String outputPath

    If tiko_UpdateThread <> 0 OrElse tiko_UpdateCheckInProgress <> 0 Then
        If manualRequest <> 0 Then
            tiko_UpdateManualRequested = -1
            tiko_SetStatus("Checking for Updates...")
        End If
        Return
    End If
    If tiko_UpdateMutex = 0 Then
        If manualRequest <> 0 Then _
            tiko_SetStatus("Could not check for updates")
        Return
    End If

    outputPath = tiko_MakeTemporaryPath("version")
    If outputPath = "" Then
        If manualRequest <> 0 Then _
            tiko_SetStatus("Could not check for updates")
        Return
    End If

    task = New TikoUpdateTask
    If task = 0 Then
        If manualRequest <> 0 Then _
            tiko_SetStatus("Could not check for updates")
        Return
    End If
    task->outputPath = outputPath

    MutexLock(tiko_UpdateMutex)
    tiko_UpdateThreadFinished = 0
    tiko_UpdateWorkerResult = TIKO_UPDATE_FAILED
    tiko_UpdateWorkerVersion = ""
    MutexUnlock(tiko_UpdateMutex)

    tiko_UpdateManualRequested = IIf(manualRequest <> 0, -1, 0)
    tiko_UpdateCheckInProgress = -1
    tiko_UpdateThread = ThreadCreate(@tiko_UpdateWorker, task)
    If tiko_UpdateThread = 0 Then
        tiko_UpdateCheckInProgress = 0
        Delete task
        If Dir(outputPath) <> "" Then Kill outputPath
        If manualRequest <> 0 Then _
            tiko_SetStatus("Could not check for updates")
        Return
    End If

    If manualRequest <> 0 Then tiko_SetStatus("Checking for Updates...")
#EndIf

End Sub


Sub tiko_ProcessUpdateCompletion()

    Dim As Integer threadFinished
    Dim As Integer workerResult
    Dim As Integer manualRequest
    Dim As Any Ptr threadHandle
    Dim As String latestVersion

    If tiko_UpdateThread = 0 OrElse tiko_UpdateMutex = 0 Then Exit Sub

    MutexLock(tiko_UpdateMutex)
    threadFinished = tiko_UpdateThreadFinished
    MutexUnlock(tiko_UpdateMutex)
    If threadFinished = 0 Then Return

    threadHandle = tiko_UpdateThread
    tiko_UpdateThread = 0
    ThreadWait(threadHandle)

    MutexLock(tiko_UpdateMutex)
    workerResult = tiko_UpdateWorkerResult
    latestVersion = tiko_UpdateWorkerVersion
    tiko_UpdateThreadFinished = 0
    MutexUnlock(tiko_UpdateMutex)

    tiko_UpdateCheckInProgress = 0
    manualRequest = tiko_UpdateManualRequested
    tiko_UpdateManualRequested = 0

    Select Case workerResult
    Case TIKO_UPDATE_AVAILABLE
        tiko_UpdateAvailable = -1
        tiko_UpdateAvailableVersion = latestVersion
        tiko_SetStatus( _
            tiko_TranslateUI("Update Available") & ": " & latestVersion _
        )
    Case TIKO_UPDATE_CURRENT
        tiko_UpdateAvailable = 0
        tiko_UpdateAvailableVersion = ""
        If manualRequest <> 0 Then _
            tiko_SetStatus("You have the latest version")
    Case Else
        If manualRequest <> 0 Then _
            tiko_SetStatus("Could not check for updates")
    End Select

End Sub


Sub tiko_OpenReleasePage()

    Dim As String quotedUrl = tiko_QuoteShellArgument(TIKO_RELEASES_URL)
    Dim As String shellCommand

    If quotedUrl = "" Then Return
#If Defined(__FB_WIN32__)
    shellCommand = "start " & Chr(34) & Chr(34) & " " & quotedUrl
#Else
    shellCommand = _
        "(if command -v xdg-open >/dev/null 2>&1; then xdg-open " & _
        quotedUrl & "; elif command -v open >/dev/null 2>&1; then open " & _
        quotedUrl & "; fi) >/dev/null 2>&1 &"
#EndIf
    If Len(shellCommand) <= TIKO_MAX_SHELL_COMMAND_BYTES Then _
        Shell(shellCommand)

End Sub


Sub tiko_ShutdownUpdateWorker()

    If tiko_UpdateThread <> 0 Then
        ThreadWait(tiko_UpdateThread)
        tiko_UpdateThread = 0
    End If
    If tiko_UpdateMutex <> 0 Then
        MutexDestroy(tiko_UpdateMutex)
        tiko_UpdateMutex = 0
    End If

End Sub

/' end of tiko_native_update.bi '/
