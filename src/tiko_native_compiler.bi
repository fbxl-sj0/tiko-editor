/'
    Project: Tiko Editor Native Compiler Discovery
    -----------------------------------------------

    File: tiko_native_compiler.bi

    Purpose:

        Discover FreeBASIC compilers in the application's toolchain folders
        and PATH, and let users choose the compiler used by native builds.

    Responsibilities:

        - scan bounded, platform-appropriate locations for native and
          32-bit or 64-bit compiler binaries
        - persist an optional compiler path in native editor settings
        - select a compiler matching an explicit build-profile target
        - provide a native compiler selection dialog

    This file intentionally does NOT contain:

        - compiler process execution or argument construction
        - architecture-specific project build options
        - Windows registry or installer discovery
'/ 

#pragma once

Const TIKO_MAX_COMPILER_CANDIDATES As Integer = 64
Const TIKO_MAX_TOOLCHAIN_DIRECTORIES As Integer = 128
Const TIKO_COMPILER_PATH_LIMIT As Integer = 1024
Const TIKO_COMPILER_SEARCH_PATH_LIMIT As Integer = 8192
Const TIKO_COMPILER_PATH_DIRECTORY_LIMIT As Integer = 256

Type TikoCompilerDirectoryScanData
    As String directoryNames(0 To TIKO_MAX_TOOLCHAIN_DIRECTORIES - 1)
    As Integer directoryCount
End Type

Type TikoCompilerOptionsData
    As Widget Ptr windowWidget
    As Widget Ptr compilerList
    As Widget Ptr compilerPathBox
    As Integer lastSelectedIndex
    As Integer result
End Type

Dim Shared As String tiko_ConfiguredCompilerPath
Dim Shared As String tiko_CompilerCandidates(0 To TIKO_MAX_COMPILER_CANDIDATES - 1)
Dim Shared As Integer tiko_CompilerCandidateCount
Dim Shared As Integer tiko_CompilerCatalogReady


Private Function tiko_CompilerPathSeparator() As String

#If Defined(__FB_WIN32__)
    Return Chr(92)
#Else
    Return "/"
#EndIf

End Function


Private Function tiko_CompilerJoinPath( _
    ByRef directoryPath As Const String, ByRef childName As Const String _
) As String

    If directoryPath = "" Then Return childName
    If childName = "" Then Return directoryPath
    If Right(directoryPath, 1) = "/" OrElse _
       Right(directoryPath, 1) = Chr(92) Then _
        Return directoryPath & childName
    Return directoryPath & tiko_CompilerPathSeparator() & childName

End Function


Private Function tiko_CompilerAbsolutePath( _
    ByRef candidatePath As Const String _
) As String

    Dim As Integer isAbsolute
    Dim As Integer volumeSeparatorPosition
    Dim As Integer pathSeparatorPosition

    If candidatePath = "" Then Return ""
#If Defined(__FB_WIN32__)
    If Left(candidatePath, 1) = "/" OrElse _
       Left(candidatePath, 2) = Chr(92) & Chr(92) Then isAbsolute = -1
    If Len(candidatePath) >= 3 AndAlso _
       Mid(candidatePath, 2, 1) = ":" AndAlso _
       (Mid(candidatePath, 3, 1) = "/" OrElse _
        Mid(candidatePath, 3, 1) = Chr(92)) Then isAbsolute = -1
#ElseIf Defined(__FB_AROS__) Or Defined(__FB_AMIGA__) Or _
    Defined(__FB_RISCOS__)
    ' Native volume paths are rooted even though they do not start with /.
    volumeSeparatorPosition = InStr(candidatePath, ":")
    pathSeparatorPosition = InStr(candidatePath, "/")
    If volumeSeparatorPosition > 1 AndAlso _
       (pathSeparatorPosition = 0 OrElse _
        volumeSeparatorPosition < pathSeparatorPosition) Then _
        isAbsolute = -1
#Else
    If Left(candidatePath, 1) = "/" Then isAbsolute = -1
#EndIf
    If isAbsolute <> 0 Then Return candidatePath
    Return tiko_CompilerJoinPath(CurDir, candidatePath)

End Function


Private Function tiko_CompilerFileExists( _
    ByRef filename As Const String _
) As Integer

    Dim As Integer attributes
    Dim As String foundName

    If filename = "" Then Return 0
    foundName = Dir( _
        filename, _
        fbNormal Or fbReadOnly Or fbHidden Or fbSystem Or fbArchive, _
        attributes _
    )
    If foundName = "" OrElse (attributes And fbDirectory) <> 0 Then Return 0
    Return -1

End Function


Private Function tiko_CompilerPathSame( _
    ByRef leftPath As Const String, ByRef rightPath As Const String _
) As Integer

#If Defined(__FB_WIN32__)
    Return IIf(LCase(leftPath) = LCase(rightPath), -1, 0)
#Else
    Return IIf(leftPath = rightPath, -1, 0)
#EndIf

End Function


Private Sub tiko_CompilerAddCandidate(ByVal candidatePath As String)

    candidatePath = tiko_CompilerAbsolutePath(candidatePath)
    If Len(candidatePath) = 0 OrElse _
       Len(candidatePath) > TIKO_COMPILER_PATH_LIMIT Then Exit Sub
    If tiko_CompilerFileExists(candidatePath) = 0 Then Exit Sub

    For candidateIndex As Integer = 0 To tiko_CompilerCandidateCount - 1
        If tiko_CompilerPathSame( _
            tiko_CompilerCandidates(candidateIndex), candidatePath _
        ) <> 0 Then Exit Sub
    Next candidateIndex
    If tiko_CompilerCandidateCount >= TIKO_MAX_COMPILER_CANDIDATES Then _
        Exit Sub

    tiko_CompilerCandidates(tiko_CompilerCandidateCount) = candidatePath
    tiko_CompilerCandidateCount += 1

End Sub


Private Function tiko_CompilerCollectDirectory( _
    ByRef entryName As Const String, ByVal attributes As UInteger, _
    ByVal context As Any Ptr _
) As Integer

    Dim As TikoCompilerDirectoryScanData Ptr scanData = _
        Cast(TikoCompilerDirectoryScanData Ptr, context)

    If scanData = 0 OrElse _
       (attributes And SYSTEM_FILE_ATTRIBUTE_DIRECTORY) = 0 Then Return 0
    If scanData->directoryCount >= TIKO_MAX_TOOLCHAIN_DIRECTORIES Then _
        Return -1
    scanData->directoryNames(scanData->directoryCount) = entryName
    scanData->directoryCount += 1
    Return 0

End Function


Private Sub tiko_CompilerTryDirectory(ByRef directoryPath As Const String)

    Dim As String executableNames(0 To 3)
    Dim As String compilerDirectory = tiko_CompilerAbsolutePath(directoryPath)
    Dim As Integer executableCount

    If compilerDirectory = "" OrElse system_IsDirectory(compilerDirectory) = 0 Then Exit Sub
#If Defined(__FB_WIN32__)
    ' Prefer the matching native compiler when a bundle contains both builds.
#If Defined(__FB_64BIT__)
    executableNames(0) = "fbc64.exe"
    executableNames(2) = "fbc32.exe"
#Else
    executableNames(0) = "fbc32.exe"
    executableNames(2) = "fbc64.exe"
#EndIf
    executableNames(1) = "fbc.exe"
    executableNames(3) = "fbc"
    executableCount = 4
#Else
    executableNames(0) = "fbc"
    executableNames(1) = "fbc32"
    executableNames(2) = "fbc64"
    executableCount = 3
#EndIf

    For nameIndex As Integer = 0 To executableCount - 1
        tiko_CompilerAddCandidate( _
            tiko_CompilerJoinPath(compilerDirectory, executableNames(nameIndex)) _
        )
    Next nameIndex

End Sub


Private Sub tiko_CompilerScanToolchainRoot(ByRef directoryPath As Const String)

    Dim As TikoCompilerDirectoryScanData Ptr scanData
    Dim As String absoluteRoot = tiko_CompilerAbsolutePath(directoryPath)

    If absoluteRoot = "" OrElse system_IsDirectory(absoluteRoot) = 0 Then _
        Exit Sub

    ' Some portable packages place fbc directly in toolchains/bin.
    tiko_CompilerTryDirectory(absoluteRoot)
    scanData = New TikoCompilerDirectoryScanData
    If scanData = 0 Then Exit Sub
    system_EnumerateDirectory( _
        absoluteRoot, SYSTEM_DIRECTORY_FOLDERS, _
        @tiko_CompilerCollectDirectory, scanData _
    )

    For directoryIndex As Integer = 0 To scanData->directoryCount - 1
        Dim As String toolchainRoot = tiko_CompilerJoinPath( _
            absoluteRoot, scanData->directoryNames(directoryIndex) _
        )
        tiko_CompilerTryDirectory(toolchainRoot)
        tiko_CompilerTryDirectory( _
            tiko_CompilerJoinPath(toolchainRoot, "bin") _
        )
    Next directoryIndex
    Delete scanData

End Sub


Private Sub tiko_CompilerScanSearchPath()

    Dim As Integer pathStart = 1
    Dim As Integer separatorPosition
    Dim As String pathList = Environ("PATH")
    Dim As String pathSeparator
    Dim As String directoryPath

    If Len(pathList) > TIKO_COMPILER_SEARCH_PATH_LIMIT Then _
        pathList = Left(pathList, TIKO_COMPILER_SEARCH_PATH_LIMIT)
#If Defined(__FB_WIN32__)
    pathSeparator = ";"
#Else
    pathSeparator = ":"
#EndIf

    For directoryIndex As Integer = 0 To _
        TIKO_COMPILER_PATH_DIRECTORY_LIMIT - 1
        If pathStart > Len(pathList) Then Exit For
        separatorPosition = InStr(pathStart, pathList, pathSeparator)
        If separatorPosition = 0 Then
            directoryPath = Mid(pathList, pathStart)
            pathStart = Len(pathList) + 1
        Else
            directoryPath = Mid( _
                pathList, pathStart, separatorPosition - pathStart _
            )
            pathStart = separatorPosition + 1
        End If
        directoryPath = Trim(directoryPath)
        If Len(directoryPath) >= 2 AndAlso _
           Left(directoryPath, 1) = Chr(34) AndAlso _
           Right(directoryPath, 1) = Chr(34) Then _
            directoryPath = Mid(directoryPath, 2, Len(directoryPath) - 2)
        If directoryPath <> "" Then tiko_CompilerTryDirectory(directoryPath)
    Next directoryIndex

End Sub


Sub tiko_CompilerCatalogRefresh()

    Dim As String applicationDirectory
    Dim As String executablePath = Command(0)
    Dim As Integer finalSeparator

    tiko_CompilerCandidateCount = 0
    For candidateIndex As Integer = 0 To TIKO_MAX_COMPILER_CANDIDATES - 1
        tiko_CompilerCandidates(candidateIndex) = ""
    Next candidateIndex

    finalSeparator = InStrRev(executablePath, "/")
    If InStrRev(executablePath, Chr(92)) > finalSeparator Then _
        finalSeparator = InStrRev(executablePath, Chr(92))
    If finalSeparator > 0 Then
        applicationDirectory = Left(executablePath, finalSeparator - 1)
    Else
        applicationDirectory = ExePath()
        If applicationDirectory = "" Then applicationDirectory = CurDir
    End If

    tiko_CompilerScanToolchainRoot( _
        tiko_CompilerJoinPath(applicationDirectory, "toolchains") _
    )
    tiko_CompilerScanToolchainRoot( _
        tiko_CompilerJoinPath( _
            tiko_CompilerJoinPath(applicationDirectory, ".."), "toolchains" _
        ) _
    )
    tiko_CompilerScanToolchainRoot( _
        tiko_CompilerJoinPath(CurDir, "toolchains") _
    )
    tiko_CompilerScanSearchPath
    tiko_CompilerCatalogReady = -1

End Sub


#If Defined(__FB_WINCE__)
Private Function tiko_WinCEHostBridgeRoot() As String

    Dim As String executablePath = Command(0)
    Dim As String applicationDirectory
    Dim As Integer lastSeparator = InStrRev(executablePath, "/")

    If InStrRev(executablePath, Chr(92)) > lastSeparator Then _
        lastSeparator = InStrRev(executablePath, Chr(92))
    If lastSeparator > 0 Then
        applicationDirectory = Left(executablePath, lastSeparator - 1)
    Else
        applicationDirectory = ExePath()
    End If
    Return applicationDirectory

End Function


Private Function tiko_WinCEHostBridgePath() As String

    Dim As String applicationDirectory = tiko_WinCEHostBridgeRoot()

    If applicationDirectory = "" Then Return ""
    If Right(applicationDirectory, 1) <> Chr(92) Then _
        applicationDirectory &= Chr(92)

    Return applicationDirectory & "tools" & Chr(92) & "tiko-fbc-bridge.exe"

End Function
#EndIf


Private Function tiko_CompilerConfiguredValue() As String

    Dim As String environmentPath = Trim(Environ("TIKO_FBC"))

    If environmentPath <> "" Then Return environmentPath
    If tiko_ConfiguredCompilerPath <> "" Then _
        Return tiko_ConfiguredCompilerPath
    Return ""

End Function


Function tiko_CompilerEffectivePath( _
    ByVal profileCompilerPath As String = "" _
) As String

    Dim As String environmentPath = Trim(Environ("TIKO_FBC"))
    Dim As String configuredPath

    If environmentPath <> "" Then Return environmentPath
    If profileCompilerPath <> "" Then
        If InStr(profileCompilerPath, "/") <> 0 OrElse _
           InStr(profileCompilerPath, Chr(92)) <> 0 Then _
            Return tiko_CompilerAbsolutePath(profileCompilerPath)
        Return profileCompilerPath
    End If
    configuredPath = tiko_CompilerConfiguredValue()
    If configuredPath <> "" Then Return configuredPath
    If tiko_CompilerCatalogReady = 0 Then tiko_CompilerCatalogRefresh
    If tiko_CompilerCandidateCount > 0 Then _
        Return tiko_CompilerCandidates(0)
#If Defined(__FB_WINCE__)
    ' CE runs the bridge packaged beside Tiko; the ARM compiler itself runs
    ' on the host and receives requests through the shared Storage Card.
    Return tiko_WinCEHostBridgePath()
#Else
    Return "fbc"
#EndIf

End Function


Private Function tiko_CompilerPathMatchesTarget( _
    ByRef compilerPath As Const String, ByVal targetBits As Integer _
) As Integer

    Dim As Integer lastSeparator = InStrRev(compilerPath, "/")
    Dim As Integer windowsSeparator = InStrRev(compilerPath, Chr(92))
    Dim As String filename

    If windowsSeparator > lastSeparator Then _
        lastSeparator = windowsSeparator
    filename = LCase(Mid(compilerPath, lastSeparator + 1))
    Select Case targetBits
    Case 32
        If filename = "fbc32" OrElse filename = "fbc32.exe" Then Return -1
    Case 64
        If filename = "fbc64" OrElse filename = "fbc64.exe" Then Return -1
    End Select
    Return 0

End Function

Function tiko_CompilerPathForTarget( _
    ByVal targetBits As Integer, ByVal profileCompilerPath As String _
) As String

    Dim As Integer nativeBits = IIf(SizeOf(Any Ptr) = 8, 64, 32)
    Dim As String environmentPath = Trim(Environ("TIKO_FBC"))
    Dim As String nativeFallback

    If targetBits <> 0 AndAlso targetBits <> 32 AndAlso targetBits <> 64 Then _
        Return ""
    If targetBits = 0 Then targetBits = nativeBits
    ' TIKO_FBC remains the process-wide override, including for cross targets.
    If environmentPath <> "" Then Return environmentPath
    If profileCompilerPath <> "" Then
        If tiko_CompilerPathMatchesTarget( _
            profileCompilerPath, IIf(targetBits = 32, 64, 32) _
        ) <> 0 AndAlso _
           tiko_CompilerPathMatchesTarget(profileCompilerPath, targetBits) = 0 Then _
            Return ""
        Return tiko_CompilerEffectivePath(profileCompilerPath)
    End If
    If tiko_ConfiguredCompilerPath <> "" Then
        If tiko_CompilerPathMatchesTarget( _
            tiko_ConfiguredCompilerPath, targetBits _
        ) <> 0 Then Return tiko_ConfiguredCompilerPath
        If tiko_CompilerPathMatchesTarget( _
            tiko_ConfiguredCompilerPath, IIf(targetBits = 32, 64, 32) _
        ) = 0 AndAlso targetBits = nativeBits Then _
            Return tiko_ConfiguredCompilerPath
    End If
    If targetBits = nativeBits Then
        Dim As String defaultCompiler = tiko_CompilerEffectivePath()
        If tiko_CompilerPathMatchesTarget( _
            defaultCompiler, IIf(targetBits = 32, 64, 32) _
        ) = 0 Then Return defaultCompiler
    End If
    If tiko_CompilerCatalogReady = 0 Then tiko_CompilerCatalogRefresh
    For candidateIndex As Integer = 0 To tiko_CompilerCandidateCount - 1
        If tiko_CompilerPathMatchesTarget( _
            tiko_CompilerCandidates(candidateIndex), targetBits _
        ) <> 0 Then Return tiko_CompilerCandidates(candidateIndex)
        If targetBits = nativeBits AndAlso nativeFallback = "" AndAlso _
           tiko_CompilerPathMatchesTarget( _
               tiko_CompilerCandidates(candidateIndex), _
               IIf(targetBits = 32, 64, 32) _
           ) = 0 Then _
            nativeFallback = tiko_CompilerCandidates(candidateIndex)
    Next candidateIndex

    If nativeFallback <> "" Then Return nativeFallback

    Return ""

End Function


Function tiko_CompilerPathIsValid( _
    ByRef compilerPath As Const String _
) As Integer

    If Len(compilerPath) > TIKO_COMPILER_PATH_LIMIT OrElse _
       InStr(compilerPath, Chr(0)) <> 0 OrElse _
       InStr(compilerPath, Chr(10)) <> 0 OrElse _
       InStr(compilerPath, Chr(13)) <> 0 Then Return 0
#If Defined(__FB_WIN32__)
    If InStr(compilerPath, Chr(34)) <> 0 OrElse _
       InStr(compilerPath, "%") <> 0 OrElse _
       InStr(compilerPath, "!") <> 0 Then Return 0
#EndIf
    Return -1

End Function


Function tiko_AppendNativeCompilerSetting( _
    ByRef settingsText As String _
) As Integer

    If tiko_CompilerPathIsValid(tiko_ConfiguredCompilerPath) = 0 Then _
        Return 0
    settingsText &= "FreeBASICCompiler=" & _
        tiko_ConfiguredCompilerPath & Chr(10)
    Return -1

End Function


Function tiko_ParseNativeCompilerSetting( _
    ByRef keyText As Const String, ByRef valueText As Const String _
) As Integer

    If LCase(keyText) <> "freebasiccompiler" Then Return 0
    If tiko_CompilerPathIsValid(valueText) <> 0 Then _
        tiko_ConfiguredCompilerPath = Trim(valueText)
    Return -1

End Function


Private Function tiko_CompilerOptionsRoot( _
    ByVal w As Widget Ptr _
) As Widget Ptr

    Dim As Widget Ptr current = w
    While current <> 0
        If current->parent = 0 Then Return current
        current = current->parent
    Wend
    Return 0

End Function


Private Sub tiko_CompilerOptionsDestroy(ByVal w As Widget Ptr)

    If w <> 0 AndAlso w->data <> 0 Then _
        Delete Cast(TikoCompilerOptionsData Ptr, w->data)

End Sub


Private Sub tiko_CompilerOptionsCancel(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_CompilerOptionsRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoCompilerOptionsData Ptr, root->data)->result = -1

End Sub


Private Sub tiko_CompilerOptionsAccept(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_CompilerOptionsRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoCompilerOptionsData Ptr, root->data)->result = 1

End Sub


Private Sub tiko_CompilerOptionsUseAutomatic(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_CompilerOptionsRoot(w)
    Dim As TikoCompilerOptionsData Ptr dialogData
    Dim As ListBoxData Ptr listData

    If root = 0 OrElse root->data = 0 Then Exit Sub
    dialogData = Cast(TikoCompilerOptionsData Ptr, root->data)
    textbox_SetText(dialogData->compilerPathBox, "", -1)
    listData = Cast(ListBoxData Ptr, dialogData->compilerList->data)
    If listData <> 0 Then listData->selected_index = -1
    dialogData->lastSelectedIndex = -1

End Sub


Private Function tiko_CompilerOptionsAddChild( _
    ByVal childWidget As Widget Ptr, ByVal parentWidget As Widget Ptr _
) As Integer

    If childWidget = 0 OrElse parentWidget = 0 Then Return 0
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, parentWidget)
    Return -1

End Function


Private Function tiko_CompilerOptionsCreate() As Widget Ptr

    Dim As Integer dialogHeight = 430
    Dim As Integer dialogWidth = 620
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer selectedIndex = -1
    Dim As Widget Ptr childWidget
    Dim As Widget Ptr root = New Widget
    Dim As TikoCompilerOptionsData Ptr dialogData = _
        New TikoCompilerOptionsData
    Dim As String initialPath

    If root = 0 OrElse dialogData = 0 Then
        If root <> 0 Then Delete root
        If dialogData <> 0 Then Delete dialogData
        Return 0
    End If
    backend_GetSize screenWidth, screenHeight
    If dialogWidth > screenWidth - 16 Then dialogWidth = screenWidth - 16
    If dialogHeight > screenHeight - 16 Then dialogHeight = screenHeight - 16
    If dialogWidth < 360 Then dialogWidth = 360
    If dialogHeight < 300 Then dialogHeight = 300

    tiko_CompilerCatalogRefresh
    initialPath = tiko_CompilerEffectivePath()
    root->name = "tiko_compiler_options_root"
    root->x = (screenWidth - dialogWidth) \ 2
    root->y = (screenHeight - dialogHeight) \ 2
    root->w = dialogWidth
    root->h = dialogHeight
    root->visible = -1
    root->enabled = -1
    root->data = dialogData
    root->destroy = @tiko_CompilerOptionsDestroy
    root->render = 0
    root->update = 0
    dialogData->lastSelectedIndex = -1
    dialogData->result = 0
    gui_AddWidget(root)

    dialogData->windowWidget = tiko_CreateDialogWindow( _
        "tiko_compiler_options_window", tiko_TranslateUI("Compiler Setup"), _
        0, 0, dialogWidth, dialogHeight _
    )
    If dialogData->windowWidget = 0 Then Goto create_failed
    subwindow_SetCloseHandler( _
        dialogData->windowWidget, @tiko_CompilerOptionsCancel _
    )
    If tiko_CompilerOptionsAddChild( _
        dialogData->windowWidget, root _
    ) = 0 Then Goto create_failed

    childWidget = label_Create( _
        "tiko_compiler_options_catalog_label", _
        tiko_TranslateUI( _
            "Detected FreeBASIC compilers in toolchains folders and PATH" _
        ), _
        18, 34, RGB(0, 0, 0) _
    )
    If tiko_CompilerOptionsAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->compilerList = listbox_Create( _
        "tiko_compiler_options_catalog", 18, 56, dialogWidth - 36, 174 _
    )
    If dialogData->compilerList = 0 Then Goto create_failed
    If tiko_CompilerOptionsAddChild( _
        dialogData->compilerList, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    For candidateIndex As Integer = 0 To tiko_CompilerCandidateCount - 1
        listbox_AddItem( _
            dialogData->compilerList, tiko_CompilerCandidates(candidateIndex) _
        )
        If tiko_CompilerPathSame( _
            initialPath, tiko_CompilerCandidates(candidateIndex) _
        ) <> 0 Then selectedIndex = candidateIndex
    Next candidateIndex
    If selectedIndex >= 0 Then
        Cast(ListBoxData Ptr, dialogData->compilerList->data)->selected_index = _
            selectedIndex
    End If
    dialogData->lastSelectedIndex = selectedIndex

    childWidget = label_Create( _
        "tiko_compiler_options_path_label", _
        tiko_TranslateUI("Compiler executable path"), _
        18, 244, RGB(0, 0, 0) _
    )
    If tiko_CompilerOptionsAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->compilerPathBox = textbox_Create( _
        "tiko_compiler_options_path", initialPath, _
        18, 266, dialogWidth - 36, 28, 0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    If dialogData->compilerPathBox = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->compilerPathBox, TIKO_COMPILER_PATH_LIMIT _
    )
    If tiko_CompilerOptionsAddChild( _
        dialogData->compilerPathBox, dialogData->windowWidget _
    ) = 0 Then Goto create_failed

    childWidget = label_Create( _
        "tiko_compiler_options_help", _
        tiko_TranslateUI( _
            "Leave blank to discover a compiler automatically. TIKO_FBC overrides this setting." _
        ), _
        18, 304, RGB(80, 80, 80) _
    )
    If tiko_CompilerOptionsAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed

    childWidget = button_Create( _
        "tiko_compiler_options_automatic", tiko_TranslateUI("Use Automatic"), _
        18, dialogHeight - 50, 120, 28, @tiko_CompilerOptionsUseAutomatic _
    )
    If tiko_CompilerOptionsAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    childWidget = button_Create( _
        "tiko_compiler_options_ok", tiko_TranslateUI("OK"), _
        dialogWidth - 190, _
        dialogHeight - 50, 78, 28, @tiko_CompilerOptionsAccept _
    )
    If tiko_CompilerOptionsAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    childWidget = button_Create( _
        "tiko_compiler_options_cancel", tiko_TranslateUI("Cancel"), _
        dialogWidth - 100, _
        dialogHeight - 50, 78, 28, @tiko_CompilerOptionsCancel _
    )
    If tiko_CompilerOptionsAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed

    gui_SetCancelAction(gui_FindWidget("tiko_compiler_options_cancel"), -1)
    gui_SetModalRoot(root)
    gui_BringToFront(root)
    Return root

create_failed:
    gui_RemoveWidget(root->name)
    Return 0

End Function


Sub tiko_OpenCompilerOptions()

    If tiko_ActiveDialog <> 0 Then Return
    tiko_ActiveDialog = tiko_CompilerOptionsCreate()
    If tiko_ActiveDialog = 0 Then
        tiko_SetStatus("Could not open Compiler Setup")
        Return
    End If
    tiko_ActiveDialogKind = TIKO_DIALOG_COMPILER_OPTIONS

End Sub


Function tiko_CompilerOptionsGetResult( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return -1
    Return Cast(TikoCompilerOptionsData Ptr, dialogRoot->data)->result

End Function


Sub tiko_CompilerOptionsUpdate(ByVal dialogRoot As Widget Ptr)

    Dim As Integer selectedIndex
    Dim As TikoCompilerOptionsData Ptr dialogData

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Exit Sub
    dialogData = Cast(TikoCompilerOptionsData Ptr, dialogRoot->data)
    selectedIndex = listbox_GetSelectedIndex(dialogData->compilerList)
    If selectedIndex = dialogData->lastSelectedIndex Then Exit Sub
    dialogData->lastSelectedIndex = selectedIndex
    If selectedIndex >= 0 AndAlso _
       selectedIndex < tiko_CompilerCandidateCount Then
        textbox_SetText( _
            dialogData->compilerPathBox, _
            tiko_CompilerCandidates(selectedIndex), -1 _
        )
    End If

End Sub


Function tiko_CompilerOptionsCommit( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    Dim As TikoCompilerOptionsData Ptr dialogData
    Dim As String compilerPath

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return 0
    dialogData = Cast(TikoCompilerOptionsData Ptr, dialogRoot->data)
    If dialogData->compilerPathBox = 0 OrElse _
       dialogData->compilerPathBox->data = 0 Then Return 0
    compilerPath = Trim( _
        Cast(TextBoxData Ptr, dialogData->compilerPathBox->data)->text _
    )
    If tiko_CompilerPathIsValid(compilerPath) = 0 Then
        tiko_SetStatus("Compiler path is too long or contains a line break")
        Return 0
    End If
    If InStr(compilerPath, "/") <> 0 OrElse _
       InStr(compilerPath, Chr(92)) <> 0 Then
        compilerPath = tiko_CompilerAbsolutePath(compilerPath)
        If tiko_CompilerFileExists(compilerPath) = 0 Then
            tiko_SetStatus("The selected FreeBASIC compiler does not exist")
            Return 0
        End If
    End If

    tiko_ConfiguredCompilerPath = compilerPath
    tiko_SaveNativeSettings
    If compilerPath = "" Then
        tiko_SetStatus("Compiler discovery enabled")
    Else
        tiko_SetStatus("Compiler path saved")
    End If
    Return -1

End Function

' end of tiko_native_compiler.bi
