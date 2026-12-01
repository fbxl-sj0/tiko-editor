/'
    Project: Tiko Editor Native Project Creation
    ---------------------------------------------

    File: tiko_native_project_create.bi

    Purpose:
        Prepare a new project and the optional bundled resource templates.

    Responsibilities:
        - create the requested project folder or project file
        - copy bounded resource and manifest templates without replacing files
        - write the existing UTF-16 Tiko project format
        - switch workspaces after the new project is ready to load

    This file intentionally does NOT contain:
        - dialog layout or project-file parsing
        - platform-specific resource compilation
        - replacement of existing project or source files
'/

#pragma once

Const TIKO_PROJECT_TEMPLATE_MAX_BYTES As Integer = 65536

Private Function tiko_ProjectReadTemplate(ByVal templateName As String, ByRef templateText As String) As Integer

    Dim As String templatePaths(0 To 2) = { _
        ExePath & "/settings/" & templateName, _
        ExePath & "/../settings/" & templateName, _
        CurDir & "/settings/" & templateName _
    }
    For pathIndex As Integer = 0 To UBound(templatePaths)
        Dim As Integer fileNumber = FreeFile
        If Open(templatePaths(pathIndex) For Binary Access Read As #fileNumber) <> 0 Then Continue For
        Dim As LongInt fileLength = Lof(fileNumber)
        If fileLength < 1 OrElse fileLength > TIKO_PROJECT_TEMPLATE_MAX_BYTES Then
            Close #fileNumber
            Continue For
        End If
        templateText = Space(CInt(fileLength))
        Dim As Integer readResult = Get(fileNumber, , templateText)
        Close #fileNumber
        If readResult = 0 Then Return -1
    Next pathIndex
    tiko_SetStatus("Could not read the bundled project template " & templateName)
    Return 0

End Function

Private Function tiko_EnsureProjectResources(ByVal projectFilename As String) As Integer

    Dim As String resourcePath = tiko_ResolveProjectPath(projectFilename, "resource.rc")
    Dim As String manifestPath = tiko_ResolveProjectPath(projectFilename, "manifest.xml")
    Dim As Integer needResource = IIf(tiko_NativeFileExists(resourcePath) = 0, -1, 0)
    Dim As Integer needManifest = IIf(tiko_NativeFileExists(manifestPath) = 0, -1, 0)
    Dim As String resourceText, manifestText, errorText

    ' Read both missing templates before creating either output. Existing
    ' resource files may contain user edits and are never replaced here.
    If needResource <> 0 AndAlso tiko_ProjectReadTemplate("backup_resource.rc", resourceText) = 0 Then Return 0
    If needManifest <> 0 AndAlso tiko_ProjectReadTemplate("backup_manifest.xml", manifestText) = 0 Then Return 0
    If needManifest <> 0 Then
        If tiko_SaveFile(manifestPath, manifestText, errorText) = 0 Then
            tiko_SetStatus(errorText)
            Return 0
        End If
    End If
    If needResource <> 0 Then
        If tiko_SaveFile(resourcePath, resourceText, errorText) = 0 Then
            If needManifest <> 0 Then Kill(manifestPath)
            tiko_SetStatus(errorText)
            Return 0
        End If
    End If
    Return -1

End Function

Private Function tiko_CreateNewProjectFiles( _
    ByVal requestedPath As String, ByVal options32 As String, _
    ByVal options64 As String, ByVal createResources As Integer _
) As Integer

    Dim As String folderPath, projectFilename, projectText, errorText
    Dim As String lineEnding = Chr(13) & Chr(10)
    Dim As String normalizedPath = tiko_NormalizeProjectPath(Trim(requestedPath))
    Dim As Integer isAbsolute = IIf(Left(normalizedPath, 1) = "/", -1, 0)
    If Len(requestedPath) > TIKO_MAX_PROJECT_OPTION_BYTES OrElse _
       Len(options32) > TIKO_MAX_PROJECT_OPTION_BYTES OrElse Len(options64) > TIKO_MAX_PROJECT_OPTION_BYTES OrElse _
       InStr(requestedPath, Chr(0)) <> 0 OrElse InStr(requestedPath, Chr(10)) <> 0 OrElse InStr(requestedPath, Chr(13)) <> 0 OrElse _
       InStr(options32, Chr(0)) <> 0 OrElse InStr(options32, Chr(10)) <> 0 OrElse InStr(options32, Chr(13)) <> 0 OrElse _
       InStr(options64, Chr(0)) <> 0 OrElse InStr(options64, Chr(10)) <> 0 OrElse InStr(options64, Chr(13)) <> 0 Then
        tiko_SetStatus("Project paths and compiler options must be bounded single-line text")
        Return 0
    End If
#If Defined(__FB_WIN32__)
    If Len(normalizedPath) >= 3 AndAlso Mid(normalizedPath, 2, 1) = ":" Then isAbsolute = -1
#EndIf
    If normalizedPath = "" Then Return 0
    If isAbsolute = 0 Then normalizedPath = tiko_NormalizeProjectPath(CurDir) & "/" & normalizedPath
    While Len(normalizedPath) > 1 AndAlso Right(normalizedPath, 1) = "/"
        normalizedPath = Left(normalizedPath, Len(normalizedPath) - 1)
    Wend
    If LCase(Right(normalizedPath, 5)) = ".tiko" Then
        projectFilename = normalizedPath
        folderPath = tiko_ProjectDirectory(projectFilename)
    Else
        folderPath = normalizedPath
        Dim As String folderName = tiko_GetBaseName(folderPath)
        If folderName = "" OrElse folderName = "." OrElse folderName = ".." OrElse InStr(folderName, ":") <> 0 Then
            tiko_SetStatus("Choose a named project folder")
            Return 0
        End If
        projectFilename = folderPath & "/" & tiko_GetBaseName(folderPath) & ".tiko"
    End If
    If Len(projectFilename) > TIKO_MAX_PROJECT_OPTION_BYTES OrElse tiko_NativeFileExists(projectFilename) <> 0 OrElse _
       system_IsDirectory(projectFilename) <> 0 Then
        tiko_SetStatus("Choose a new project path; existing projects are not replaced")
        Return 0
    End If
    If system_IsDirectory(folderPath) = 0 Then
        If MkDir(folderPath) <> 0 Then
            tiko_SetStatus("Could not create the project folder " & folderPath)
            Return 0
        End If
    End If
    If createResources <> 0 AndAlso tiko_EnsureProjectResources(projectFilename) = 0 Then Return 0

    /'
        Tiko project records are line-oriented UTF-16 LE. Empty projects do
        not need a source record. Optional resource records use the same
        File/FileType/FileEnd fields as the ordinary project serializer.
    '/
    projectText = "' PROJECT FILE" & lineEnding
    projectText &= "ProjectBuild=" & tiko_CurrentBuildProfileId() & lineEnding
    projectText &= "ProjectOther32=" & options32 & lineEnding
    projectText &= "ProjectOther64=" & options64 & lineEnding
    projectText &= "ProjectManifest=" & IIf(createResources <> 0, "1", "0") & lineEnding
    projectText &= "ProjectCommandLine=" & lineEnding & "ActiveTab=0" & lineEnding
    If createResources <> 0 Then
        projectText &= "File=resource.rc" & lineEnding & "FileType=4" & lineEnding
        projectText &= "TabIndex=0" & lineEnding & "FileEnd=[-]" & lineEnding
    End If
    projectText &= lineEnding & "[Notes]" & lineEnding & "NOTES-START" & lineEnding & "NOTES-END" & lineEnding
    If tiko_SaveFile(projectFilename, tiko_EncodeProjectBytes(projectText), errorText) = 0 Then
        tiko_SetStatus(errorText)
        Return 0
    End If
    If tiko_LoadProjectFile(projectFilename) = 0 Then Return 0
    If createResources <> 0 Then
        ' Resources belong in the Explorer. The first visible tab is a new
        ' FreeBASIC main source, ready for the user to name and save.
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            tiko_Documents(documentIndex).tab_visible = 0
        Next documentIndex
        tiko_CreateDocument
        If tiko_ActiveDocument >= 0 Then tiko_Documents(tiko_ActiveDocument).file_type = 1
        tiko_RefreshDocumentList
    End If
    tiko_SetStatus("Created project " & tiko_ProjectName)
    Return -1

End Function

' end of tiko_native_project_create.bi
