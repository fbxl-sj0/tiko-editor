/'
    Project: Tiko Editor Native Instances
    --------------------------------------

    File: tiko_native_instances.bi

    Purpose:

        Route startup file paths to the primary native Tiko instance when
        multiple instances are disabled.

    Responsibilities:

        - hold a FreeBASIC runtime file lock for the primary instance
        - queue bounded startup requests through atomic directory-local files
        - open queued source, project, and session paths in the running editor

    This file intentionally does NOT contain:

        - platform window-handle discovery or activation
        - native document and project loading implementations
        - system-specific IPC APIs
'/ 

#pragma once

Private Const TIKO_INSTANCE_LOCK_FILENAME As String = "tiko-instance.lock"
Private Const TIKO_INSTANCE_REQUEST_PREFIX As String = _
    "tiko-instance-request-"
Private Const TIKO_INSTANCE_REQUEST_MAGIC As String = "TIKOIPC1"
Private Const TIKO_INSTANCE_MAX_REQUEST_BYTES As Integer = 2100000
Private Const TIKO_INSTANCE_POLL_INTERVAL As Integer = 10

Dim Shared As Integer tiko_InstanceLockHandle
Dim Shared As Integer tiko_InstancePollFrameCount
Dim Shared As Integer tiko_InstanceRequestCounter


Private Function tiko_InstancePathSeparator() As String

#If Defined(__FB_WIN32__)
    Return Chr(92)
#Else
    Return "/"
#EndIf

End Function


Private Function tiko_InstancePathJoin( _
    ByRef directoryPath As Const String, ByRef filename As Const String _
) As String

    Dim As String separatorText = tiko_InstancePathSeparator()
    If directoryPath = "" Then Return filename
    If Right(directoryPath, 1) = "/" OrElse _
       Right(directoryPath, 1) = Chr(92) Then _
        Return directoryPath & filename
    Return directoryPath & separatorText & filename

End Function


Private Function tiko_InstanceLockPath() As String

    Return tiko_InstancePathJoin( _
        tiko_SettingsDirectory(), TIKO_INSTANCE_LOCK_FILENAME _
    )

End Function


Private Function tiko_InstanceTryAcquirePrimary() As Integer

    Dim As Integer fileNumber

    If tiko_InstanceLockHandle <> 0 Then Return -1
    fileNumber = FreeFile

    /'
        Output mode creates the lock file when needed. The runtime's Lock
        clause keeps other processes from opening it until this handle closes.
        The operating system releases that lock if Tiko exits unexpectedly.
    '/
    If Open( _
        tiko_InstanceLockPath() For Output Lock Read Write As #fileNumber _
    ) <> 0 Then Return 0

    tiko_InstanceLockHandle = fileNumber
    Return -1

End Function


Private Function tiko_StartupArgumentPath( _
    ByVal argumentText As String _
) As String

    Dim As Integer hasDirectorySeparator
    Dim As Integer isAbsolutePath
    Dim As Integer volumeSeparatorPosition
    Dim As Integer pathSeparatorPosition
    Dim As String baseDirectory
    Dim As String separatorText = tiko_InstancePathSeparator()

    If argumentText = "" Then Return ""

    ' DOS uses drive-letter paths too. Prefixing CurDir would turn D:/file.bas
    ' into C:/D:/file.bas and silently prevent the startup file from opening.
#If Defined(__FB_WIN32__) Or Defined(__FB_DOS__)
    If Len(argumentText) >= 2 AndAlso _
       Mid(argumentText, 2, 1) = ":" Then isAbsolutePath = -1
    If Len(argumentText) >= 2 AndAlso _
       (Left(argumentText, 2) = "\\" OrElse _
        Left(argumentText, 2) = "//") Then isAbsolutePath = -1
#Else
    If Left(argumentText, 1) = "/" Then isAbsolutePath = -1
#If Defined(__FB_AMIGA__) Or Defined(__FB_AROS__) Or Defined(__FB_RISCOS__)
    ' AmigaDOS and RISC OS volume paths are already rooted.
    volumeSeparatorPosition = InStr(argumentText, ":")
    pathSeparatorPosition = InStr(argumentText, "/")
    If volumeSeparatorPosition > 1 AndAlso _
       (pathSeparatorPosition = 0 OrElse _
        volumeSeparatorPosition < pathSeparatorPosition) Then _
        isAbsolutePath = -1
#EndIf
#EndIf

    For charPosition As Integer = 1 To Len(argumentText)
        If Mid(argumentText, charPosition, 1) = "/" OrElse _
           Mid(argumentText, charPosition, 1) = Chr(92) Then
            hasDirectorySeparator = -1
            Exit For
        End If
    Next charPosition

    If isAbsolutePath <> 0 Then Return argumentText

    If hasDirectorySeparator <> 0 Then
        baseDirectory = CurDir
    Else
        /'
            The legacy Tiko shell resolves a bare startup filename beside
            the editor executable. Explicit relative paths use the caller's
            working directory.
        '/
        baseDirectory = ExePath()
    End If

    If baseDirectory = "" Then baseDirectory = CurDir
    Return tiko_InstancePathJoin(baseDirectory, argumentText)

End Function


Private Sub tiko_ProcessStartupPath( _
    ByVal argumentText As String, ByRef processedCount As Integer _
)

    Dim As String filename

    If Len(argumentText) > TIKO_MAX_STARTUP_ARGUMENT_BYTES Then
        tiko_SetStatus("A startup path exceeds the 4096-byte limit")
        Return
    End If

    filename = tiko_StartupArgumentPath(argumentText)
    If tiko_NativeFileExists(filename) = 0 Then Return
    processedCount += 1

    Select Case LCase(Right(filename, 8))
    Case ".session"
        tiko_LoadSession(filename)
    Case Else
        If LCase(Right(filename, 5)) = ".tiko" Then
            tiko_LoadProject(filename)
        Else
            tiko_OpenDocument(filename)
        End If
    End Select

End Sub


Private Function tiko_InstanceNewRequestDirectory() As String

    Dim As String requestDirectory
    Dim As String settingsDirectory = tiko_SettingsDirectory()

    For attempt As Integer = 1 To TIKO_TEMP_PATH_ATTEMPTS
        tiko_InstanceRequestCounter += 1
        requestDirectory = tiko_InstancePathJoin( _
            settingsDirectory, TIKO_INSTANCE_REQUEST_PREFIX & _
            LTrim(Str(CLngInt(Timer * 1000))) & "-" & _
            LTrim(Str(tiko_InstanceRequestCounter)) _
        )
        If MkDir(requestDirectory) = 0 Then Return requestDirectory
    Next attempt

    Return ""

End Function


Private Function tiko_InstanceEncodePath( _
    ByRef pathText As Const String _
) As String

    Const HEX_DIGITS As String = "0123456789ABCDEF"
    Dim As String encodedText

    For byteIndex As Integer = 0 To Len(pathText) - 1
        Dim As Integer byteValue = pathText[byteIndex]
        encodedText &= Mid(HEX_DIGITS, (byteValue \ 16) + 1, 1)
        encodedText &= Mid(HEX_DIGITS, (byteValue Mod 16) + 1, 1)
    Next byteIndex

    Return encodedText

End Function


Private Function tiko_InstanceBuildRequest( _
    argumentPaths() As String, ByVal argumentCount As Integer _
) As String

    Dim As String requestText = _
        TIKO_INSTANCE_REQUEST_MAGIC & Chr(10) & _
        LTrim(Str(argumentCount)) & Chr(10)

    For argumentIndex As Integer = 0 To argumentCount - 1
        requestText &= LTrim(Str(Len(argumentPaths(argumentIndex)))) & Chr(10)
        requestText &= tiko_InstanceEncodePath(argumentPaths(argumentIndex))
        requestText &= Chr(10)
    Next argumentIndex

    If Len(requestText) > TIKO_INSTANCE_MAX_REQUEST_BYTES Then Return ""
    Return requestText

End Function


Private Function tiko_InstanceWriteRequest( _
    argumentPaths() As String, ByVal argumentCount As Integer _
) As Integer

    Dim As Integer fileNumber
    Dim As Integer writeError
    Dim As String requestDirectory
    Dim As String temporaryPath
    Dim As String requestPath
    Dim As String requestText

    If argumentCount < 0 OrElse argumentCount > TIKO_MAX_DOCUMENTS Then _
        Return 0
    requestText = tiko_InstanceBuildRequest(argumentPaths(), argumentCount)
    If requestText = "" Then Return 0

    requestDirectory = tiko_InstanceNewRequestDirectory()
    If requestDirectory = "" Then Return 0
    temporaryPath = tiko_InstancePathJoin(requestDirectory, "request.tmp")
    requestPath = tiko_InstancePathJoin(requestDirectory, "request.req")

    fileNumber = FreeFile
    If Open(temporaryPath For Binary Access Write As #fileNumber) <> 0 Then
        RmDir requestDirectory
        Return 0
    End If
    writeError = Put(fileNumber, , requestText)
    Close #fileNumber

    If writeError <> 0 Then
        Kill temporaryPath
        RmDir requestDirectory
        Return 0
    End If

    /'
        The receiver watches for request.req only. Renaming within the same
        directory publishes a complete request instead of exposing partial
        text to the frame loop.
    '/
    If Name(temporaryPath, requestPath) <> 0 Then
        Kill temporaryPath
        RmDir requestDirectory
        Return 0
    End If

    Return -1

End Function


Private Function tiko_InstanceQueueCommandLine() As Integer

    Dim As Integer argumentCount
    Dim As String argumentText
    Dim As String arguments(0 To TIKO_MAX_DOCUMENTS - 1)

    For argumentIndex As Integer = 1 To TIKO_MAX_DOCUMENTS
        argumentText = Command(argumentIndex)
        If argumentText = "" Then Exit For
        argumentText = tiko_StartupArgumentPath(argumentText)
        If Len(argumentText) > TIKO_MAX_STARTUP_ARGUMENT_BYTES Then _
            Continue For
        arguments(argumentCount) = argumentText
        argumentCount += 1
    Next argumentIndex

    Return tiko_InstanceWriteRequest(arguments(), argumentCount)

End Function


Private Function tiko_InstanceHexNibble(ByVal characterCode As Integer) As Integer

    If characterCode >= 48 AndAlso characterCode <= 57 Then _
        Return characterCode - 48
    If characterCode >= 65 AndAlso characterCode <= 70 Then _
        Return characterCode - 55
    If characterCode >= 97 AndAlso characterCode <= 102 Then _
        Return characterCode - 87
    Return -1

End Function


Private Function tiko_InstanceParseDecimal( _
    ByRef valueText As Const String, ByVal maximumValue As Integer, _
    ByRef parsedValue As Integer _
) As Integer

    Dim As Integer digitValue

    If valueText = "" OrElse Len(valueText) > 10 Then Return 0
    parsedValue = 0
    For charIndex As Integer = 1 To Len(valueText)
        digitValue = Asc(Mid(valueText, charIndex, 1)) - 48
        If digitValue < 0 OrElse digitValue > 9 Then Return 0
        If parsedValue > (maximumValue - digitValue) \ 10 Then Return 0
        parsedValue = parsedValue * 10 + digitValue
    Next charIndex

    Return -1

End Function


Private Function tiko_InstanceReadLine( _
    ByRef sourceText As Const String, ByRef nextOffset As Integer, _
    ByRef lineText As String _
) As Integer

    Dim As Integer lineEnd

    If nextOffset < 1 OrElse nextOffset > Len(sourceText) Then Return 0
    lineEnd = InStr(nextOffset, sourceText, Chr(10))
    If lineEnd = 0 Then Return 0
    lineText = Mid(sourceText, nextOffset, lineEnd - nextOffset)
    If Right(lineText, 1) = Chr(13) Then _
        lineText = Left(lineText, Len(lineText) - 1)
    nextOffset = lineEnd + 1
    Return -1

End Function


Private Function tiko_InstanceDecodePath( _
    ByRef encodedText As Const String, ByVal byteLength As Integer, _
    ByRef pathText As String _
) As Integer

    Dim As Integer highNibble
    Dim As Integer lowNibble

    If byteLength < 0 OrElse _
       byteLength > TIKO_MAX_STARTUP_ARGUMENT_BYTES Then Return 0
    If Len(encodedText) <> byteLength * 2 Then Return 0

    pathText = ""
    For byteIndex As Integer = 0 To byteLength - 1
        highNibble = tiko_InstanceHexNibble( _
            Asc(Mid(encodedText, byteIndex * 2 + 1, 1)) _
        )
        lowNibble = tiko_InstanceHexNibble( _
            Asc(Mid(encodedText, byteIndex * 2 + 2, 1)) _
        )
        If highNibble < 0 OrElse lowNibble < 0 Then Return 0
        If highNibble = 0 AndAlso lowNibble = 0 Then Return 0
        pathText &= Chr(highNibble * 16 + lowNibble)
    Next byteIndex

    Return -1

End Function


Private Function tiko_InstanceReadRequest( _
    ByRef requestPath As Const String, argumentPaths() As String, _
    ByRef argumentCount As Integer _
) As Integer

    Dim As Integer fileNumber
    Dim As Integer nextOffset = 1
    Dim As Integer fileLength
    Dim As Integer parsedCount
    Dim As Integer pathLength
    Dim As LongInt fileLengthWide
    Dim As String requestText
    Dim As String lineText
    Dim As String encodedPath

    fileNumber = FreeFile
    If Open(requestPath For Binary Access Read As #fileNumber) <> 0 Then _
        Return 0
    fileLengthWide = LOF(fileNumber)
    If fileLengthWide <= 0 OrElse _
       fileLengthWide > TIKO_INSTANCE_MAX_REQUEST_BYTES Then
        Close #fileNumber
        Return 0
    End If
    fileLength = CInt(fileLengthWide)
    requestText = String(fileLength, Chr(0))
    If Get(fileNumber, , requestText) <> 0 Then
        Close #fileNumber
        Return 0
    End If
    Close #fileNumber

    If tiko_InstanceReadLine(requestText, nextOffset, lineText) = 0 OrElse _
       lineText <> TIKO_INSTANCE_REQUEST_MAGIC Then Return 0
    If tiko_InstanceReadLine(requestText, nextOffset, lineText) = 0 OrElse _
       tiko_InstanceParseDecimal( _
           lineText, TIKO_MAX_DOCUMENTS, parsedCount _
       ) = 0 Then Return 0

    argumentCount = parsedCount
    For argumentIndex As Integer = 0 To parsedCount - 1
        If tiko_InstanceReadLine( _
            requestText, nextOffset, lineText _
        ) = 0 Then Return 0
        If tiko_InstanceParseDecimal( _
            lineText, TIKO_MAX_STARTUP_ARGUMENT_BYTES, pathLength _
        ) = 0 Then Return 0
        If tiko_InstanceReadLine( _
            requestText, nextOffset, encodedPath _
        ) = 0 Then Return 0
        If tiko_InstanceDecodePath( _
            encodedPath, pathLength, argumentPaths(argumentIndex) _
        ) = 0 Then Return 0
    Next argumentIndex

    If nextOffset <> Len(requestText) + 1 Then Return 0
    Return -1

End Function


Private Sub tiko_InstanceProcessRequest( _
    ByRef requestDirectory As Const String _
)

    Dim As Integer argumentCount
    Dim As Integer processedCount
    Dim As Integer readResult
    Dim As String requestPath = tiko_InstancePathJoin( _
        requestDirectory, "request.req" _
    )
    Dim As String arguments(0 To TIKO_MAX_DOCUMENTS - 1)

    readResult = tiko_InstanceReadRequest( _
        requestPath, arguments(), argumentCount _
    )
    If readResult <> 0 Then
        backend_RaiseWindow
        If argumentCount = 0 Then
            tiko_SetStatus("Tiko is already running")
        Else
            tiko_ProcessStartupPath(arguments(0), processedCount)
            If argumentCount > 1 Then
                For argumentIndex As Integer = 1 To argumentCount - 1
                    arguments(argumentIndex - 1) = arguments(argumentIndex)
                Next argumentIndex
                arguments(argumentCount - 1) = ""
                If tiko_InstanceWriteRequest( _
                    arguments(), argumentCount - 1 _
                ) = 0 Then _
                    tiko_SetStatus("Could not queue all forwarded startup paths")
            End If
        End If
    Else
        tiko_SetStatus("Could not read a forwarded Tiko startup request")
    End If

    Kill requestPath
    RmDir requestDirectory

End Sub


Function tiko_InstanceStart() As Integer

    If tiko_InstanceTryAcquirePrimary() <> 0 Then Return 0
    If tiko_MultipleInstancesEnabled <> 0 Then Return 0

    If tiko_InstanceQueueCommandLine() <> 0 Then Return -1

    tiko_SetStatus( _
        "Could not forward startup paths; opening another Tiko instance" _
    )
    Return 0

End Function


Sub tiko_ProcessStartupArguments()

    Dim As Integer argumentIndex = 1
    Dim As Integer processedCount
    Dim As String argumentText

    Do
        argumentText = Command(argumentIndex)
        If argumentText = "" Then Exit Do
        argumentIndex += 1
        If argumentIndex > TIKO_MAX_DOCUMENTS + 1 Then
            tiko_SetStatus( _
                "Only the first 256 startup paths can be opened" _
            )
            Exit Do
        End If
        tiko_ProcessStartupPath(argumentText, processedCount)
    Loop

    If processedCount = 0 Then tiko_RestoreWorkspace

End Sub


Sub tiko_InstancePollPending()

    Dim As Integer attributes
    Dim As Integer processedCount
    Dim As String directoryName
    Dim As String settingsDirectory
    Dim As String requestDirectory

    tiko_InstancePollFrameCount += 1
    If tiko_InstancePollFrameCount < TIKO_INSTANCE_POLL_INTERVAL Then Exit Sub
    tiko_InstancePollFrameCount = 0

    If tiko_InstanceLockHandle = 0 Then
        tiko_InstanceTryAcquirePrimary
        If tiko_InstanceLockHandle = 0 Then Exit Sub
    End If

    If tiko_ActiveDialog <> 0 Then Exit Sub
    settingsDirectory = tiko_SettingsDirectory()
    directoryName = Dir( _
        tiko_InstancePathJoin( _
            settingsDirectory, TIKO_INSTANCE_REQUEST_PREFIX & "*" _
        ), _
        fbDirectory, attributes _
    )

    While directoryName <> ""
        If (attributes And fbDirectory) <> 0 Then
            requestDirectory = tiko_InstancePathJoin( _
                settingsDirectory, directoryName _
            )
            If tiko_NativeFileExists( _
                tiko_InstancePathJoin(requestDirectory, "request.req") _
            ) <> 0 Then
                tiko_InstanceProcessRequest(requestDirectory)
                Exit Sub
            End If
        End If
        directoryName = Dir()
    Wend

End Sub


Sub tiko_InstanceShutdown()

    If tiko_InstanceLockHandle = 0 Then Exit Sub
    Close #tiko_InstanceLockHandle
    tiko_InstanceLockHandle = 0

End Sub

' end of tiko_native_instances.bi
