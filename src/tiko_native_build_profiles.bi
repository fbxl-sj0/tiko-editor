/'
    Project: Tiko Editor Native Build Profiles
    ------------------------------------------

    File: tiko_native_build_profiles.bi

    Purpose:

        Manage portable FreeBASIC compiler profiles and their selection.

    Responsibilities:

        - persist profile targets, compiler overrides, options, and accelerators
        - control profile visibility in the status-bar selector
        - select profiles globally, per document, per project, or per session
        - edit profiles through native omaGUI widgets

    This file intentionally does NOT contain:

        - compiler process execution
        - architecture-specific compiler discovery
        - Windows API or registry access
'/ 

#pragma once

Const TIKO_BUILD_PROFILE_ACTION_NEW As Integer = 1
Const TIKO_BUILD_PROFILE_ACTION_SAVE As Integer = 2
Const TIKO_BUILD_PROFILE_ACTION_DELETE As Integer = 3
Const TIKO_BUILD_PROFILE_ACTION_ACTIVE As Integer = 4
Const TIKO_BUILD_PROFILE_ACTION_ACCEPT As Integer = 5
Const TIKO_BUILD_PROFILE_ACTION_CANCEL As Integer = 6
Const TIKO_BUILD_PROFILE_ACTION_UP As Integer = 7
Const TIKO_BUILD_PROFILE_ACTION_DOWN As Integer = 8
Const TIKO_BUILD_PROFILE_SHORTCUT_LIMIT As Integer = 48
Const TIKO_BUILD_OPTION_COUNT As Integer = 21

Type TikoBuildProfilesDialogData
    As Widget Ptr windowWidget
    As Widget Ptr listWidget
    As Widget Ptr descriptionBox
    As Widget Ptr optionsBox
    As Widget Ptr optionsLabel
    As Widget Ptr targetList
    As Widget Ptr compilerPathBox
    As Widget Ptr compilerLabel, compilerBrowseButton, compilerToggleButton
    As Widget Ptr compilerBrowseDialog
    As Widget Ptr shortcutBox
    As Widget Ptr optionsList
    As Widget Ptr activeCheck
    As Widget Ptr excludePopupCheck
    As ULong lastOptionsSerial
    As Integer optionChecks(0 To TIKO_BUILD_OPTION_COUNT - 1)
    As Integer lastActiveCheck
    As Integer loadedIndex
    As Integer result
    As Integer compilerExpanded
End Type

Private Function tiko_BuildProfileEncodeField( _
    ByRef fieldText As Const String _
) As String

    Dim As String encodedText
    Dim As String byteHex

    For charPosition As Integer = 1 To Len(fieldText)
        byteHex = Hex(Asc(Mid(fieldText, charPosition, 1)))
        If Len(byteHex) < 2 Then byteHex = "0" & byteHex
        encodedText &= byteHex
    Next charPosition

    Return encodedText

End Function


Private Function tiko_BuildProfileDecodeField( _
    ByRef encodedText As Const String, _
    ByRef isValid As Integer, _
    ByVal maximumBytes As Integer _
) As String

    Const HEX_DIGITS As String = "0123456789ABCDEF"
    Dim As Integer highNibble
    Dim As Integer lowNibble
    Dim As Integer firstDigit
    Dim As Integer secondDigit
    Dim As String decodedText

    isValid = 0
    If Len(encodedText) Mod 2 <> 0 OrElse _
       Len(encodedText) > maximumBytes * 2 Then Return ""

    For charPosition As Integer = 1 To Len(encodedText) Step 2
        firstDigit = Instr(HEX_DIGITS, UCase(Mid(encodedText, charPosition, 1)))
        secondDigit = Instr(HEX_DIGITS, UCase(Mid(encodedText, charPosition + 1, 1)))
        If firstDigit = 0 OrElse secondDigit = 0 Then Return ""
        highNibble = firstDigit - 1
        lowNibble = secondDigit - 1
        decodedText &= Chr(highNibble * 16 + lowNibble)
    Next charPosition

    isValid = -1
    Return decodedText

End Function


Private Function tiko_BuildProfileIdValid(ByRef profileId As Const String) As Integer

    If Len(profileId) < 1 OrElse _
       Len(profileId) > TIKO_BUILD_PROFILE_ID_LIMIT Then Return 0
    For charPosition As Integer = 1 To Len(profileId)
        Dim As Integer charCode = Asc(Mid(profileId, charPosition, 1))
        If (charCode >= 48 AndAlso charCode <= 57) OrElse _
           (charCode >= 65 AndAlso charCode <= 90) OrElse _
           (charCode >= 97 AndAlso charCode <= 122) OrElse _
           charCode = 45 OrElse charCode = 95 Then Continue For
        Return 0
    Next charPosition
    Return -1

End Function


Sub tiko_ClearBuildProfiles()

    For profileIndex As Integer = 0 To TIKO_MAX_BUILD_PROFILES - 1
        tiko_BuildProfiles(profileIndex).id = ""
        tiko_BuildProfiles(profileIndex).description = ""
        tiko_BuildProfiles(profileIndex).options = ""
        tiko_BuildProfiles(profileIndex).shortcut = ""
        tiko_BuildProfiles(profileIndex).compiler_path = ""
        tiko_BuildProfiles(profileIndex).target_bits = 0
        tiko_BuildProfiles(profileIndex).exclude_from_statusbar = 0
    Next profileIndex
    tiko_BuildProfileCount = 0
    tiko_BuildProfilesExpectedCount = 0

End Sub


Private Sub tiko_SetDefaultBuildProfile( _
    ByVal profileIndex As Integer, ByVal profileId As String, _
    ByVal description As String, ByVal optionsText As String, _
    ByVal targetBits As Integer, ByVal excludeFromStatusbar As Integer _
)

    If profileIndex < 0 OrElse profileIndex >= TIKO_MAX_BUILD_PROFILES Then Exit Sub
    With tiko_BuildProfiles(profileIndex)
        .id = profileId
        .description = description
        .options = optionsText
        .shortcut = ""
        .compiler_path = ""
        .target_bits = targetBits
        .exclude_from_statusbar = excludeFromStatusbar
    End With

End Sub


Sub tiko_ResetBuildProfiles()

    Dim As Integer nativeBits = IIf(SizeOf(Any Ptr) = 8, 64, 32)
    Dim As Integer otherBits = IIf(nativeBits = 64, 32, 64)
    Dim As String nativeArchitecture
    Dim As String otherArchitecture
    Dim As String nativeBackend
    Dim As String otherBackend
    Dim As String sharedOptions
    Dim As String sharedDescription
    Dim As String otherPrefix = "target" & LTrim(Str(otherBits))

    tiko_ClearBuildProfiles

#If Defined(__FB_WIN32__)
    nativeArchitecture = IIf(nativeBits = 64, "Win64", "Win32")
    otherArchitecture = IIf(otherBits = 64, "Win64", "Win32")
    sharedOptions = "-s gui -dll -export"
    sharedDescription = "Windows DLL"
    If nativeBits = 64 Then nativeBackend = " -gen gcc"
    If otherBits = 64 Then otherBackend = " -gen gcc"
#Else
    nativeArchitecture = LTrim(Str(nativeBits)) & "-bit"
    otherArchitecture = LTrim(Str(otherBits)) & "-bit"
    sharedOptions = "-dylib -export"
    sharedDescription = "Shared Library"
#EndIf

    tiko_SetDefaultBuildProfile( _
        0, otherPrefix & "-gui-release", _
        otherArchitecture & " GUI (Release)", _
        "-s gui" & otherBackend, otherBits, 0 _
    )
    tiko_SetDefaultBuildProfile( _
        1, otherPrefix & "-gui-debug", _
        otherArchitecture & " GUI (Debug)", _
        "-g -exx -s gui" & otherBackend, otherBits, -1 _
    )
    tiko_SetDefaultBuildProfile( _
        2, otherPrefix & "-console-release", _
        otherArchitecture & " Console (Release)", _
        "-s console" & otherBackend, otherBits, 0 _
    )
    tiko_SetDefaultBuildProfile( _
        3, otherPrefix & "-console-debug", _
        otherArchitecture & " Console (Debug)", _
        "-g -exx -s console" & otherBackend, otherBits, -1 _
    )
    tiko_SetDefaultBuildProfile( _
        4, otherPrefix & "-shared-library", _
        otherArchitecture & " " & sharedDescription, _
        sharedOptions & otherBackend, otherBits, -1 _
    )
    tiko_SetDefaultBuildProfile( _
        5, otherPrefix & "-static-library", _
        otherArchitecture & " Static Library", "-lib", otherBits, -1 _
    )
    tiko_SetDefaultBuildProfile( _
        6, "native-gui-release", nativeArchitecture & " GUI (Release)", _
        "-s gui" & nativeBackend, 0, 0 _
    )
    tiko_SetDefaultBuildProfile( _
        7, "native-gui-debug", nativeArchitecture & " GUI (Debug)", _
        "-g -exx -s gui" & nativeBackend, 0, -1 _
    )
    tiko_SetDefaultBuildProfile( _
        8, "native-console-release", _
        nativeArchitecture & " Console (Release)", _
        "-s console" & nativeBackend, 0, 0 _
    )
    tiko_SetDefaultBuildProfile( _
        9, "native-console-debug", _
        nativeArchitecture & " Console (Debug)", _
        "-g -exx -s console" & nativeBackend, 0, -1 _
    )
    tiko_SetDefaultBuildProfile( _
        10, "native-shared-library", _
        nativeArchitecture & " " & sharedDescription, _
        sharedOptions & nativeBackend, 0, -1 _
    )
    tiko_SetDefaultBuildProfile( _
        11, "native-static-library", _
        nativeArchitecture & " Static Library", "-lib", 0, -1 _
    )
    tiko_BuildProfileCount = 12
    tiko_ActiveBuildProfileId = "native-console-release"

End Sub


Function tiko_MigrateLegacyBuildProfiles() As Integer

    Dim As String savedActiveProfile

    If tiko_BuildProfileCount <> 4 OrElse _
       tiko_BuildProfilesExpectedCount <> 4 Then Return 0
    If tiko_BuildProfiles(0).id <> "native-console-release" OrElse _
       tiko_BuildProfiles(0).description <> "Console Release" OrElse _
       tiko_BuildProfiles(0).options <> "-s console" OrElse _
       tiko_BuildProfiles(1).id <> "native-console-debug" OrElse _
       tiko_BuildProfiles(1).description <> "Console Debug" OrElse _
       tiko_BuildProfiles(1).options <> "-g -exx -s console" OrElse _
       tiko_BuildProfiles(2).id <> "native-gui-release" OrElse _
       tiko_BuildProfiles(2).description <> "GUI Release" OrElse _
       tiko_BuildProfiles(2).options <> "-s gui" OrElse _
       tiko_BuildProfiles(3).id <> "native-gui-debug" OrElse _
       tiko_BuildProfiles(3).description <> "GUI Debug" OrElse _
       tiko_BuildProfiles(3).options <> "-g -exx -s gui" Then Return 0

    For profileIndex As Integer = 0 To 3
        With tiko_BuildProfiles(profileIndex)
            If .shortcut <> "" OrElse .compiler_path <> "" OrElse _
               .target_bits <> 0 OrElse .exclude_from_statusbar <> 0 Then _
                Return 0
        End With
    Next profileIndex

    savedActiveProfile = tiko_ActiveBuildProfileId
    tiko_ResetBuildProfiles
    If tiko_FindBuildProfile(savedActiveProfile) >= 0 Then _
        tiko_ActiveBuildProfileId = savedActiveProfile
    tiko_BuildProfilesExpectedCount = tiko_BuildProfileCount
    Return -1

End Function


Function tiko_FindBuildProfile(ByVal profileId As String) As Integer

    For profileIndex As Integer = 0 To tiko_BuildProfileCount - 1
        If tiko_BuildProfiles(profileIndex).id = profileId Then _
            Return profileIndex
    Next profileIndex
    Return -1

End Function


Private Function tiko_CurrentBuildProfileId() As String

    If tiko_ProjectActive <> 0 AndAlso tiko_ProjectBuildId <> "" AndAlso _
       tiko_FindBuildProfile(tiko_ProjectBuildId) >= 0 Then _
        Return tiko_ProjectBuildId
    If tiko_ProjectActive = 0 AndAlso tiko_ActiveDocument >= 0 AndAlso _
       tiko_ActiveDocument < tiko_DocumentCount AndAlso _
       tiko_FindBuildProfile( _
           tiko_Documents(tiko_ActiveDocument).build_profile_id _
       ) >= 0 Then _
        Return tiko_Documents(tiko_ActiveDocument).build_profile_id
    If tiko_SessionActive <> 0 AndAlso tiko_SessionBuildConfig <> "" AndAlso _
       tiko_FindBuildProfile(tiko_SessionBuildConfig) >= 0 Then _
        Return tiko_SessionBuildConfig
    Return tiko_ActiveBuildProfileId

End Function


Function tiko_DefaultDocumentBuildProfileId() As String

    If tiko_ProjectActive <> 0 Then Return ""
    If tiko_SessionActive <> 0 AndAlso _
       tiko_FindBuildProfile(tiko_SessionBuildConfig) >= 0 Then _
        Return tiko_SessionBuildConfig
    If tiko_FindBuildProfile(tiko_ActiveBuildProfileId) >= 0 Then _
        Return tiko_ActiveBuildProfileId
    If tiko_BuildProfileCount > 0 Then Return tiko_BuildProfiles(0).id
    Return ""

End Function


Function tiko_ActiveBuildProfileIndex() As Integer

    Dim As Integer profileIndex = _
        tiko_FindBuildProfile(tiko_CurrentBuildProfileId())
    If profileIndex >= 0 Then Return profileIndex
    profileIndex = tiko_FindBuildProfile(tiko_ActiveBuildProfileId)
    If profileIndex >= 0 Then Return profileIndex
    If tiko_BuildProfileCount > 0 Then Return 0
    Return -1

End Function


Function tiko_ParseNativeBuildProfileSetting( _
    ByVal keyText As String, ByVal valueText As String _
) As Integer

    Dim As Integer firstSeparator
    Dim As Integer secondSeparator
    Dim As Integer thirdSeparator
    Dim As Integer fourthSeparator
    Dim As Integer fieldValid
    Dim As Integer profileIndex
    Dim As Integer excludeFromStatusbar
    Dim As String profileId
    Dim As String description
    Dim As String optionsText
    Dim As String shortcutText
    Dim As String shortcutEncoded
    Dim As String excludeText
    Dim As String compilerPath
    Dim As String validatedOptions

    If keyText = "BuildProfileCount" Then
        tiko_ClearBuildProfiles
        If Len(valueText) < 1 OrElse Len(valueText) > 2 Then Return -1
        For charPosition As Integer = 1 To Len(valueText)
            If Asc(Mid(valueText, charPosition, 1)) < 48 OrElse _
               Asc(Mid(valueText, charPosition, 1)) > 57 Then Return -1
        Next charPosition
        tiko_BuildProfilesExpectedCount = Val(valueText)
        If tiko_BuildProfilesExpectedCount < 1 OrElse _
           tiko_BuildProfilesExpectedCount > TIKO_MAX_BUILD_PROFILES Then _
            tiko_BuildProfilesExpectedCount = 0
        Return -1
    End If
    If keyText = "ActiveBuildProfile" Then
        If tiko_BuildProfileIdValid(valueText) <> 0 Then _
            tiko_ActiveBuildProfileId = valueText
        Return -1
    End If
    If Left(keyText, 18) = "BuildProfileTarget" Then
        If Len(keyText) <> 20 OrElse _
           Asc(Mid(keyText, 19, 1)) < 48 OrElse _
           Asc(Mid(keyText, 19, 1)) > 57 OrElse _
           Asc(Mid(keyText, 20, 1)) < 48 OrElse _
           Asc(Mid(keyText, 20, 1)) > 57 Then Return -1
        profileIndex = Val(Mid(keyText, 19))
        If profileIndex < 0 OrElse _
           profileIndex >= tiko_BuildProfileCount Then Return -1
        Select Case valueText
        Case "0": tiko_BuildProfiles(profileIndex).target_bits = 0
        Case "32": tiko_BuildProfiles(profileIndex).target_bits = 32
        Case "64": tiko_BuildProfiles(profileIndex).target_bits = 64
        Case Else: Return -1
        End Select
        Return -1
    End If
    If Left(keyText, 20) = "BuildProfileCompiler" Then
        If Len(keyText) <> 22 OrElse _
           Asc(Mid(keyText, 21, 1)) < 48 OrElse _
           Asc(Mid(keyText, 21, 1)) > 57 OrElse _
           Asc(Mid(keyText, 22, 1)) < 48 OrElse _
           Asc(Mid(keyText, 22, 1)) > 57 Then Return -1
        profileIndex = Val(Mid(keyText, 21))
        If profileIndex < 0 OrElse _
           profileIndex >= tiko_BuildProfileCount Then Return -1
        compilerPath = tiko_BuildProfileDecodeField( _
            valueText, fieldValid, TIKO_COMPILER_PATH_LIMIT _
        )
        If fieldValid = 0 OrElse _
           tiko_CompilerPathIsValid(compilerPath) = 0 Then Return -1
        tiko_BuildProfiles(profileIndex).compiler_path = compilerPath
        Return -1
    End If
    If Left(keyText, 12) <> "BuildProfile" Then Return 0
    If Len(keyText) <> 14 OrElse _
       Asc(Mid(keyText, 13, 1)) < 48 OrElse _
       Asc(Mid(keyText, 13, 1)) > 57 OrElse _
       Asc(Mid(keyText, 14, 1)) < 48 OrElse _
       Asc(Mid(keyText, 14, 1)) > 57 Then Return -1

    profileIndex = Val(Mid(keyText, 13))
    If profileIndex < 0 OrElse _
       profileIndex >= tiko_BuildProfilesExpectedCount OrElse _
       profileIndex <> tiko_BuildProfileCount Then Return -1
    firstSeparator = Instr(valueText, "|")
    If firstSeparator = 0 Then Return -1
    secondSeparator = Instr(firstSeparator + 1, valueText, "|")
    If secondSeparator = 0 Then Return -1
    thirdSeparator = Instr(secondSeparator + 1, valueText, "|")
    If thirdSeparator > 0 Then _
        fourthSeparator = Instr(thirdSeparator + 1, valueText, "|")
    If fourthSeparator > 0 AndAlso _
       Instr(fourthSeparator + 1, valueText, "|") > 0 Then Return -1

    profileId = tiko_BuildProfileDecodeField( _
        Left(valueText, firstSeparator - 1), fieldValid, _
        TIKO_BUILD_PROFILE_ID_LIMIT _
    )
    If fieldValid = 0 OrElse tiko_BuildProfileIdValid(profileId) = 0 Then _
        Return -1
    description = tiko_BuildProfileDecodeField( _
        Mid(valueText, firstSeparator + 1, _
            secondSeparator - firstSeparator - 1), _
        fieldValid, TIKO_BUILD_PROFILE_NAME_LIMIT _
    )
    If fieldValid = 0 OrElse Trim(description) = "" Then Return -1
    For charPosition As Integer = 1 To Len(description)
        Dim As Integer charCode = Asc(Mid(description, charPosition, 1))
        If charCode < 32 OrElse charCode = 127 Then Return -1
    Next charPosition
    If thirdSeparator > 0 Then
        optionsText = tiko_BuildProfileDecodeField( _
            Mid(valueText, secondSeparator + 1, _
                thirdSeparator - secondSeparator - 1), _
            fieldValid, TIKO_BUILD_PROFILE_OPTIONS_LIMIT _
        )
    Else
        ' Older settings rows have no accelerator field.
        optionsText = tiko_BuildProfileDecodeField( _
            Mid(valueText, secondSeparator + 1), fieldValid, _
            TIKO_BUILD_PROFILE_OPTIONS_LIMIT _
        )
    End If
    If fieldValid = 0 Then Return -1
    If thirdSeparator > 0 Then
        If fourthSeparator > 0 Then
            shortcutEncoded = Mid( _
                valueText, thirdSeparator + 1, _
                fourthSeparator - thirdSeparator - 1 _
            )
        Else
            shortcutEncoded = Mid(valueText, thirdSeparator + 1)
        End If
        shortcutText = tiko_BuildProfileDecodeField( _
            shortcutEncoded, fieldValid, _
            TIKO_BUILD_PROFILE_SHORTCUT_LIMIT _
        )
        If fieldValid = 0 OrElse _
           (shortcutText <> "" AndAlso _
            tiko_ShortcutChordValid(shortcutText) = 0) Then Return -1
    End If
    If fourthSeparator > 0 Then
        excludeText = Mid(valueText, fourthSeparator + 1)
        If excludeText <> "0" AndAlso excludeText <> "1" Then Return -1
        excludeFromStatusbar = Val(excludeText)
    End If
    If tiko_AppendShellArguments(validatedOptions, optionsText) = 0 Then _
        Return -1

    For existingIndex As Integer = 0 To tiko_BuildProfileCount - 1
        If tiko_BuildProfiles(existingIndex).id = profileId Then Return -1
    Next existingIndex

    tiko_BuildProfiles(profileIndex).id = profileId
    tiko_BuildProfiles(profileIndex).description = description
    tiko_BuildProfiles(profileIndex).options = optionsText
    tiko_BuildProfiles(profileIndex).shortcut = shortcutText
    tiko_BuildProfiles(profileIndex).exclude_from_statusbar = _
        IIf(excludeFromStatusbar <> 0, -1, 0)
    If profileIndex >= tiko_BuildProfileCount Then _
        tiko_BuildProfileCount = profileIndex + 1
    Return -1

End Function


Function tiko_AppendNativeBuildProfileSettings( _
    ByRef settingsText As String _
) As Integer

    If tiko_BuildProfileCount < 1 OrElse _
       tiko_BuildProfileCount > TIKO_MAX_BUILD_PROFILES Then Return 0
    If tiko_FindBuildProfile(tiko_ActiveBuildProfileId) < 0 Then Return 0

    settingsText &= "BuildProfileCount=" & _
        LTrim(Str(tiko_BuildProfileCount)) & Chr(10)
    For profileIndex As Integer = 0 To tiko_BuildProfileCount - 1
        With tiko_BuildProfiles(profileIndex)
            If tiko_BuildProfileIdValid(.id) = 0 OrElse _
               Len(.description) < 1 OrElse _
               Len(.description) > TIKO_BUILD_PROFILE_NAME_LIMIT OrElse _
               Len(.options) > TIKO_BUILD_PROFILE_OPTIONS_LIMIT OrElse _
               Len(.shortcut) > TIKO_BUILD_PROFILE_SHORTCUT_LIMIT OrElse _
               tiko_CompilerPathIsValid(.compiler_path) = 0 OrElse _
               (.target_bits <> 0 AndAlso .target_bits <> 32 AndAlso _
                .target_bits <> 64) OrElse _
               (.exclude_from_statusbar <> 0 AndAlso _
                .exclude_from_statusbar <> -1) OrElse _
               (.shortcut <> "" AndAlso _
                tiko_ShortcutChordValid(.shortcut) = 0) OrElse _
               Instr(.description, Chr(10)) <> 0 OrElse _
               Instr(.description, Chr(13)) <> 0 OrElse _
               Instr(.options, Chr(10)) <> 0 OrElse _
               Instr(.options, Chr(13)) <> 0 Then Return 0
            settingsText &= "BuildProfile" & _
                Right("0" & LTrim(Str(profileIndex)), 2) & "=" & _
                tiko_BuildProfileEncodeField(.id) & "|" & _
                tiko_BuildProfileEncodeField(.description) & "|" & _
                tiko_BuildProfileEncodeField(.options) & "|" & _
                tiko_BuildProfileEncodeField(.shortcut) & "|" & _
                IIf(.exclude_from_statusbar <> 0, "1", "0") & Chr(10)
            settingsText &= "BuildProfileTarget" & _
                Right("0" & LTrim(Str(profileIndex)), 2) & "=" & _
                LTrim(Str(.target_bits)) & Chr(10)
            settingsText &= "BuildProfileCompiler" & _
                Right("0" & LTrim(Str(profileIndex)), 2) & "=" & _
                tiko_BuildProfileEncodeField(.compiler_path) & Chr(10)
        End With
    Next profileIndex
    settingsText &= "ActiveBuildProfile=" & _
        tiko_ActiveBuildProfileId & Chr(10)
    Return -1

End Function


Sub tiko_SelectBuildProfile(ByVal profileIndex As Integer)

    Dim As String oldProfileId
    Dim As String oldSessionProfile
    Dim As String oldProjectProfile
    Dim As String oldDocumentProfile
    Dim As Integer activeDocumentIndex = tiko_ActiveDocument

    If profileIndex < 0 OrElse profileIndex >= tiko_BuildProfileCount Then Return
    oldProfileId = tiko_ActiveBuildProfileId
    oldSessionProfile = tiko_SessionBuildConfig
    oldProjectProfile = tiko_ProjectBuildId
    If activeDocumentIndex >= 0 AndAlso _
       activeDocumentIndex < tiko_DocumentCount Then _
        oldDocumentProfile = _
            tiko_Documents(activeDocumentIndex).build_profile_id
    If tiko_ProjectActive <> 0 Then
        tiko_ProjectBuildId = tiko_BuildProfiles(profileIndex).id
        If tiko_ProjectPath <> "" AndAlso _
           tiko_SaveProjectFile(tiko_ProjectPath) = 0 Then
            tiko_ProjectBuildId = oldProjectProfile
            Return
        End If
    Else
        tiko_ActiveBuildProfileId = tiko_BuildProfiles(profileIndex).id
        If activeDocumentIndex >= 0 AndAlso _
           activeDocumentIndex < tiko_DocumentCount Then
            tiko_Documents(activeDocumentIndex).build_profile_id = _
                tiko_BuildProfiles(profileIndex).id
        End If
        If tiko_SessionActive <> 0 Then
            tiko_SessionBuildConfig = tiko_BuildProfiles(profileIndex).id
            If tiko_SessionPath <> "" AndAlso _
               tiko_SaveSessionFile(tiko_SessionPath) = 0 Then
                tiko_ActiveBuildProfileId = oldProfileId
                tiko_SessionBuildConfig = oldSessionProfile
                If activeDocumentIndex >= 0 AndAlso _
                   activeDocumentIndex < tiko_DocumentCount Then
                    tiko_Documents(activeDocumentIndex).build_profile_id = _
                        oldDocumentProfile
                End If
                Return
            End If
        End If
        tiko_SaveNativeSettings
    End If
    tiko_SetStatus("Build profile: " & _
        tiko_BuildProfiles(profileIndex).description)

End Sub


Private Function tiko_BuildProfilesRoot(ByVal w As Widget Ptr) As Widget Ptr

    Dim As Widget Ptr current = w
    While current <> 0
        If current->parent = 0 Then Return current
        current = current->parent
    Wend
    Return 0

End Function


Private Sub tiko_BuildProfilesDialogDestroy(ByVal w As Widget Ptr)
    If w <> 0 AndAlso w->data <> 0 Then _
        Delete Cast(TikoBuildProfilesDialogData Ptr, w->data)
End Sub


Private Sub tiko_BuildProfilesDialogCancel(ByVal w As Widget Ptr)
    Dim As Widget Ptr root = tiko_BuildProfilesRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then _
        Cast(TikoBuildProfilesDialogData Ptr, root->data)->result = -1
End Sub


Private Function tiko_BuildProfilesDialogAddChild( _
    ByVal childWidget As Widget Ptr, ByVal parentWidget As Widget Ptr _
 ) As Integer
    If childWidget = 0 OrElse parentWidget = 0 Then Return 0
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, parentWidget)
    Return -1
End Function


Private Sub tiko_BuildProfilesDialogRefreshList( _
    ByVal dialogData As TikoBuildProfilesDialogData Ptr, _
    ByVal selectedIndex As Integer _
)

    Dim As String profileLabel
    Dim As ListBoxData Ptr listData

    If dialogData = 0 OrElse dialogData->listWidget = 0 Then Exit Sub
    listbox_Clear(dialogData->listWidget)
    For profileIndex As Integer = 0 To tiko_BuildProfileCount - 1
        profileLabel = tiko_BuildProfiles(profileIndex).description
        If tiko_BuildProfiles(profileIndex).id = tiko_CurrentBuildProfileId() Then _
            profileLabel &= " (Active)"
        listbox_AddItem(dialogData->listWidget, profileLabel)
    Next profileIndex
    listData = Cast(ListBoxData Ptr, dialogData->listWidget->data)
    If listData <> 0 AndAlso selectedIndex >= 0 AndAlso _
       selectedIndex < tiko_BuildProfileCount Then _
        listData->selected_index = selectedIndex

End Sub


Declare Sub tiko_BuildProfilesRefreshOptions(ByVal dialogData As TikoBuildProfilesDialogData Ptr)

Private Sub tiko_BuildProfilesDialogLoadSelection( _
    ByVal dialogData As TikoBuildProfilesDialogData Ptr, _
    ByVal selectedIndex As Integer _
)

    Dim As Integer targetIndex

    If dialogData = 0 Then Exit Sub
    dialogData->loadedIndex = selectedIndex
    If selectedIndex < 0 OrElse selectedIndex >= tiko_BuildProfileCount Then
        dialogData->loadedIndex = -1
        textbox_SetText(dialogData->descriptionBox, "", -1)
        textbox_SetText(dialogData->optionsBox, "", -1)
        textbox_SetText(dialogData->compilerPathBox, "", -1)
        textbox_SetText(dialogData->shortcutBox, "", -1)
        Cast(ListBoxData Ptr, dialogData->targetList->data)->selected_index = 0
        Cast(CheckBoxData Ptr, dialogData->excludePopupCheck->data)->checked = 0
        Return
    End If
    textbox_SetText( _
        dialogData->descriptionBox, _
        tiko_BuildProfiles(selectedIndex).description, -1 _
    )
    textbox_SetText( _
        dialogData->optionsBox, tiko_BuildProfiles(selectedIndex).options, -1 _
    )
    textbox_SetText( _
        dialogData->compilerPathBox, _
        tiko_BuildProfiles(selectedIndex).compiler_path, -1 _
    )
    textbox_SetText( _
        dialogData->shortcutBox, _
        tiko_BuildProfiles(selectedIndex).shortcut, -1 _
    )
    Select Case tiko_BuildProfiles(selectedIndex).target_bits
    Case 32: targetIndex = 1
    Case 64: targetIndex = 2
    Case Else: targetIndex = 0
    End Select
    Cast(ListBoxData Ptr, dialogData->targetList->data)->selected_index = _
        targetIndex
    Cast(CheckBoxData Ptr, dialogData->excludePopupCheck->data)->checked = _
        tiko_BuildProfiles(selectedIndex).exclude_from_statusbar

    tiko_BuildProfilesRefreshOptions(dialogData)

End Sub


Private Function tiko_BuildProfilesDialogStoreSelection( _
    ByVal dialogData As TikoBuildProfilesDialogData Ptr _
) As Integer

    Dim As String description
    Dim As String optionsText
    Dim As String shortcutText
    Dim As String compilerPath
    Dim As String validatedOptions
    Dim As Integer excludeFromStatusbar
    Dim As Integer targetIndex
    Dim As Integer targetBits

    If dialogData = 0 OrElse dialogData->loadedIndex < 0 OrElse _
       dialogData->loadedIndex >= tiko_BuildProfileCount Then Return 0
    If dialogData->descriptionBox = 0 OrElse _
       dialogData->descriptionBox->data = 0 OrElse _
       dialogData->optionsBox = 0 OrElse dialogData->optionsBox->data = 0 OrElse _
       dialogData->compilerPathBox = 0 OrElse _
       dialogData->compilerPathBox->data = 0 OrElse _
       dialogData->targetList = 0 OrElse dialogData->targetList->data = 0 OrElse _
       dialogData->shortcutBox = 0 OrElse dialogData->shortcutBox->data = 0 OrElse _
       dialogData->excludePopupCheck = 0 OrElse _
       dialogData->excludePopupCheck->data = 0 Then _
        Return 0

    description = Trim(Cast( _
        TextBoxData Ptr, dialogData->descriptionBox->data _
    )->text)
    optionsText = Trim(Cast( _
        TextBoxData Ptr, dialogData->optionsBox->data _
    )->text)
    compilerPath = Trim(Cast( _
        TextBoxData Ptr, dialogData->compilerPathBox->data _
    )->text)
    shortcutText = Trim(Cast( _
        TextBoxData Ptr, dialogData->shortcutBox->data _
    )->text)
    targetIndex = listbox_GetSelectedIndex(dialogData->targetList)
    Select Case targetIndex
    Case 0: targetBits = 0
    Case 1: targetBits = 32
    Case 2: targetBits = 64
    Case Else
        tiko_SetStatus("Choose a valid compiler target")
        Return 0
    End Select
    If UCase(shortcutText) = "NONE" Then shortcutText = ""
    excludeFromStatusbar = IIf( _
        Cast(CheckBoxData Ptr, dialogData->excludePopupCheck->data)->checked _
        <> 0, -1, 0 _
    )
    If description = "" OrElse _
       Len(description) > TIKO_BUILD_PROFILE_NAME_LIMIT Then
        tiko_SetStatus("Build profile name must contain 1 to 128 bytes")
        Return 0
    End If
    If Len(optionsText) > TIKO_BUILD_PROFILE_OPTIONS_LIMIT Then
        tiko_SetStatus("Build profile compiler options exceed 1024 bytes")
        Return 0
    End If
    If tiko_CompilerPathIsValid(compilerPath) = 0 Then
        tiko_SetStatus("Profile compiler path is invalid or too long")
        Return 0
    End If
    If Len(shortcutText) > TIKO_BUILD_PROFILE_SHORTCUT_LIMIT OrElse _
       (shortcutText <> "" AndAlso _
        tiko_ShortcutChordValid(shortcutText) = 0) Then
        tiko_SetStatus("Accelerator must use a key name and optional modifiers")
        Return 0
    End If
    If Instr(description, Chr(10)) <> 0 OrElse _
       Instr(description, Chr(13)) <> 0 OrElse _
       Instr(optionsText, Chr(10)) <> 0 OrElse _
       Instr(optionsText, Chr(13)) <> 0 Then
        tiko_SetStatus("Build profile fields must be single-line text")
        Return 0
    End If
    For charPosition As Integer = 1 To Len(description)
        Dim As Integer charCode = Asc(Mid(description, charPosition, 1))
        If charCode < 32 OrElse charCode = 127 Then
            tiko_SetStatus("Build profile descriptions contain unsupported characters")
            Return 0
        End If
    Next charPosition
    If tiko_AppendShellArguments(validatedOptions, optionsText) = 0 Then
        tiko_SetStatus("Build profile compiler options are not valid arguments")
        Return 0
    End If

    tiko_BuildProfiles(dialogData->loadedIndex).description = description
    tiko_BuildProfiles(dialogData->loadedIndex).options = optionsText
    tiko_BuildProfiles(dialogData->loadedIndex).compiler_path = compilerPath
    tiko_BuildProfiles(dialogData->loadedIndex).shortcut = shortcutText
    tiko_BuildProfiles(dialogData->loadedIndex).target_bits = targetBits
    tiko_BuildProfiles(dialogData->loadedIndex).exclude_from_statusbar = _
        excludeFromStatusbar
    Return -1

End Function


Private Function tiko_BuildProfilesDialogAddButton( _
    ByVal w As Widget Ptr, ByVal commandCode As Integer _
) As Integer

    Dim As Integer selectedIndex
    Dim As TikoBuildProfilesDialogData Ptr dialogData
    Dim As Widget Ptr root = tiko_BuildProfilesRoot(w)

    If root = 0 OrElse root->data = 0 Then Return 0
    dialogData = Cast(TikoBuildProfilesDialogData Ptr, root->data)
    If tiko_BuildProfilesDialogStoreSelection(dialogData) = 0 Then Return 0
    selectedIndex = dialogData->loadedIndex
    If commandCode = TIKO_BUILD_PROFILE_ACTION_NEW Then
        If tiko_BuildProfileCount >= TIKO_MAX_BUILD_PROFILES Then
            tiko_SetStatus("The build profile limit is 16")
            Return 0
        End If
        tiko_BuildProfiles(tiko_BuildProfileCount).id = _
            tiko_BuildProfilesGenerateId()
        If tiko_BuildProfiles(tiko_BuildProfileCount).id = "" Then
            tiko_SetStatus("Could not assign a unique build profile identifier")
            Return 0
        End If
        tiko_BuildProfiles(tiko_BuildProfileCount).description = _
            "New Build Profile"
        tiko_BuildProfiles(tiko_BuildProfileCount).options = ""
        tiko_BuildProfiles(tiko_BuildProfileCount).shortcut = ""
        tiko_BuildProfiles(tiko_BuildProfileCount).compiler_path = ""
        tiko_BuildProfiles(tiko_BuildProfileCount).target_bits = 0
        tiko_BuildProfiles(tiko_BuildProfileCount).exclude_from_statusbar = 0
        selectedIndex = tiko_BuildProfileCount
        tiko_BuildProfileCount += 1
        tiko_BuildProfilesDialogRefreshList(dialogData, selectedIndex)
        tiko_BuildProfilesDialogLoadSelection(dialogData, selectedIndex)
        gui_SetFocus(dialogData->descriptionBox)
        Return -1
    End If

    If commandCode = TIKO_BUILD_PROFILE_ACTION_SAVE Then
        tiko_BuildProfilesDialogRefreshList(dialogData, selectedIndex)
        tiko_BuildProfilesDialogLoadSelection(dialogData, selectedIndex)
        tiko_SetStatus("Updated build profile")
        Return -1
    End If

    If commandCode = TIKO_BUILD_PROFILE_ACTION_UP OrElse commandCode = TIKO_BUILD_PROFILE_ACTION_DOWN Then
        Dim As Integer targetIndex = selectedIndex - 1
        If commandCode = TIKO_BUILD_PROFILE_ACTION_DOWN Then targetIndex = selectedIndex + 1
        If targetIndex < 0 OrElse targetIndex >= tiko_BuildProfileCount Then Return 0
        ' Profiles are referenced by stable IDs, so reordering keeps project
        ' selections and accelerator bindings attached to the same profile.
        Dim As TikoBuildProfile movedProfile = tiko_BuildProfiles(selectedIndex)
        tiko_BuildProfiles(selectedIndex) = tiko_BuildProfiles(targetIndex)
        tiko_BuildProfiles(targetIndex) = movedProfile
        tiko_BuildProfilesDialogRefreshList(dialogData, targetIndex)
        tiko_BuildProfilesDialogLoadSelection(dialogData, targetIndex)
        Return -1
    End If

    If commandCode = TIKO_BUILD_PROFILE_ACTION_DELETE Then
        If tiko_BuildProfileCount <= 1 Then
            tiko_SetStatus("At least one build profile must remain")
            Return 0
        End If
        If selectedIndex < 0 OrElse _
           selectedIndex >= tiko_BuildProfileCount Then Return 0
        For moveIndex As Integer = selectedIndex To tiko_BuildProfileCount - 2
            tiko_BuildProfiles(moveIndex) = tiko_BuildProfiles(moveIndex + 1)
        Next moveIndex
        tiko_BuildProfileCount -= 1
        tiko_BuildProfiles(tiko_BuildProfileCount).id = ""
        tiko_BuildProfiles(tiko_BuildProfileCount).description = ""
        tiko_BuildProfiles(tiko_BuildProfileCount).options = ""
        tiko_BuildProfiles(tiko_BuildProfileCount).shortcut = ""
        tiko_BuildProfiles(tiko_BuildProfileCount).compiler_path = ""
        tiko_BuildProfiles(tiko_BuildProfileCount).target_bits = 0
        tiko_BuildProfiles(tiko_BuildProfileCount).exclude_from_statusbar = 0
        If tiko_FindBuildProfile(tiko_ActiveBuildProfileId) < 0 Then _
            tiko_ActiveBuildProfileId = tiko_BuildProfiles(0).id
        If tiko_FindBuildProfile(tiko_ProjectBuildId) < 0 Then _
            tiko_ProjectBuildId = ""
        If tiko_FindBuildProfile(tiko_SessionBuildConfig) < 0 Then _
            tiko_SessionBuildConfig = ""
        selectedIndex = selectedIndex - 1
        If selectedIndex < 0 Then selectedIndex = 0
        tiko_BuildProfilesDialogRefreshList(dialogData, selectedIndex)
        tiko_BuildProfilesDialogLoadSelection(dialogData, selectedIndex)
        Return -1
    End If

    If commandCode = TIKO_BUILD_PROFILE_ACTION_ACTIVE Then
        If selectedIndex < 0 OrElse selectedIndex >= tiko_BuildProfileCount Then _
            Return 0
        If tiko_ProjectActive <> 0 Then
            tiko_ProjectBuildId = tiko_BuildProfiles(selectedIndex).id
        Elseif tiko_SessionActive <> 0 Then
            tiko_SessionBuildConfig = tiko_BuildProfiles(selectedIndex).id
        Else
            tiko_ActiveBuildProfileId = tiko_BuildProfiles(selectedIndex).id
        End If
        tiko_BuildProfilesDialogRefreshList(dialogData, selectedIndex)
        tiko_BuildProfilesDialogLoadSelection(dialogData, selectedIndex)
        tiko_SetStatus("Active build profile: " & _
            tiko_BuildProfiles(selectedIndex).description)
        Return -1
    End If

    If commandCode = TIKO_BUILD_PROFILE_ACTION_ACCEPT Then
        dialogData->result = 1
        Return -1
    End If
    If commandCode = TIKO_BUILD_PROFILE_ACTION_CANCEL Then
        dialogData->result = -1
        Return -1
    End If
    Return 0

End Function


Private Sub tiko_BuildProfilesDialogButton( _
    ByVal w As Widget Ptr, ByVal commandCode As Integer _
)
    tiko_BuildProfilesDialogAddButton(w, commandCode)
End Sub


Private Sub tiko_BuildProfilesNewButton(ByVal w As Widget Ptr)
    tiko_BuildProfilesDialogButton(w, TIKO_BUILD_PROFILE_ACTION_NEW)
End Sub


Private Sub tiko_BuildProfilesSaveButton(ByVal w As Widget Ptr)
    tiko_BuildProfilesDialogButton(w, TIKO_BUILD_PROFILE_ACTION_SAVE)
End Sub


Private Sub tiko_BuildProfilesDeleteButton(ByVal w As Widget Ptr)
    tiko_BuildProfilesDialogButton(w, TIKO_BUILD_PROFILE_ACTION_DELETE)
End Sub

Private Sub tiko_BuildProfilesMoveUpButton(ByVal w As Widget Ptr)
    tiko_BuildProfilesDialogButton(w, TIKO_BUILD_PROFILE_ACTION_UP)
End Sub

Private Sub tiko_BuildProfilesMoveDownButton(ByVal w As Widget Ptr)
    tiko_BuildProfilesDialogButton(w, TIKO_BUILD_PROFILE_ACTION_DOWN)
End Sub


Private Sub tiko_BuildProfilesActiveButton(ByVal w As Widget Ptr)
    tiko_BuildProfilesDialogButton(w, TIKO_BUILD_PROFILE_ACTION_ACTIVE)
End Sub


Private Sub tiko_BuildProfilesAcceptButton(ByVal w As Widget Ptr)
    tiko_BuildProfilesDialogButton(w, TIKO_BUILD_PROFILE_ACTION_ACCEPT)
End Sub


Private Sub tiko_BuildProfilesCancelButton(ByVal w As Widget Ptr)
    tiko_BuildProfilesDialogButton(w, TIKO_BUILD_PROFILE_ACTION_CANCEL)
End Sub


Dim Shared As ZString * 24 tiko_BuildOptionSwitches(0 To TIKO_BUILD_OPTION_COUNT - 1) = { _
    "-s console", "-s gui", "-gen gas", "-gen gas64", "-gen gcc", "-gen llvm", _
    "-e", "-ex", "-exx", "-g", "-O 1", "-O 2", "-O 3", "-w all", _
    "-lang fb", "-lang fblite", "-mt", "-static", "-dll", "-dylib", "-lib" _
}
Dim Shared As ZString * 64 tiko_BuildOptionCaptions(0 To TIKO_BUILD_OPTION_COUNT - 1) = { _
    "Subsystem to console (-s console)", "Subsystem to GUI (-s gui)", _
    "Compiler 32-bit assembler backend (-gen gas)", "Compiler 64-bit assembler backend (-gen gas64)", _
    "Compiler GCC backend (-gen gcc)", "Compiler LLVM backend (-gen llvm)", _
    "Add error checking (-e)", "Add error checking with RESUME support (-ex)", _
    "Array bounds and null pointer checks (-exx)", "Add debug information (-g)", _
    "Optimization level 1 (-O 1)", "Optimization level 2 (-O 2)", "Optimization level 3 (-O 3)", _
    "Enable all warnings (-w all)", "FreeBASIC language (-lang fb)", _
    "FreeBASIC Lite language (-lang fblite)", "Multithreaded runtime (-mt)", _
    "Static linking (-static)", "Create dynamic library (-dll)", _
    "Create shared library (-dylib)", "Create static library (-lib)" _
}

/'
    Locate complete compiler arguments while retaining their raw byte spans.
    Removing a known switch must not rewrite quoted paths or unfamiliar flags
    elsewhere in the user's option string.
'/
Private Function tiko_BuildOptionSpan(ByVal optionsText As String, ByVal wanted As String, _
    ByRef spanStart As Integer, ByRef spanLength As Integer, _
    ByVal lastMatch As Integer = 0) As Integer

    Dim As Integer found
    Dim As Integer splitPosition = InStr(wanted, " ")
    Dim As String firstToken = wanted, secondToken
    If splitPosition > 0 Then
        firstToken = Left(wanted, splitPosition - 1)
        secondToken = Mid(wanted, splitPosition + 1)
    End If
    Dim As Integer tokenStart, pendingStart, insideQuotes
    Dim As String tokenText
    For position As Integer = 1 To Len(optionsText) + 1
        Dim As Integer characterCode = 32
        If position <= Len(optionsText) Then characterCode = Asc(Mid(optionsText, position, 1))
        If characterCode = 9 Then characterCode = 32
        If characterCode = 34 Then
            If tokenStart = 0 Then tokenStart = position
            insideQuotes = Not insideQuotes
        ElseIf characterCode = 32 AndAlso insideQuotes = 0 Then
            If tokenStart <> 0 Then
                If pendingStart > 0 AndAlso _
                   UCase(tokenText) = UCase(secondToken) Then
                    spanStart = pendingStart
                    spanLength = position - pendingStart
                    found = -1
                    If lastMatch = 0 Then Return found
                End If
                pendingStart = 0
                If UCase(tokenText) = UCase(firstToken) Then
                    If secondToken = "" Then
                        spanStart = tokenStart
                        spanLength = position - tokenStart
                        found = -1
                        If lastMatch = 0 Then Return found
                    End If
                    pendingStart = tokenStart
                End If
                tokenStart = 0
                tokenText = ""
            End If
        Else
            If tokenStart = 0 Then tokenStart = position
            tokenText &= Chr(characterCode)
        End If
    Next position
    Return found

End Function


Private Function tiko_BuildEffectiveOptions(ByVal profileIndex As Integer) As String
    Dim As Integer targetBits = tiko_BuildProfiles(profileIndex).target_bits
    Dim As String optionsText = tiko_BuildProfiles(profileIndex).options & _
        " " & tiko_GlobalCompilerOptions
    If tiko_ProjectActive <> 0 Then
        If targetBits = 0 Then targetBits = IIf(SizeOf(Any Ptr) = 8, 64, 32)
        If targetBits = 64 Then
            optionsText &= " " & tiko_ProjectOther64
        Else
            optionsText &= " " & tiko_ProjectOther32
        End If
    End If
    Return optionsText
End Function


Private Function tiko_BuildUsesGuiSubsystem(ByRef optionsText As Const String) As Integer
    Dim As Integer guiPosition = 0, consolePosition = 0, spanLength = 0
    ' The selected subsystem still controls F5 routing on targets where FBC
    ' ignores these switches. Use the last selection in the profile options.
    tiko_BuildOptionSpan(optionsText, "-s gui", guiPosition, spanLength, -1)
    tiko_BuildOptionSpan(optionsText, "-s console", consolePosition, spanLength, -1)
    Return guiPosition > consolePosition
End Function


Private Function tiko_BuildOptionIsOutputKind( _
    ByVal optionText As String _
) As Integer

    Select Case UCase(Trim(optionText))
    Case "-DLL", "-DYLIB", "-LIB": Return -1
    End Select
    Return 0

End Function


Function tiko_BuildProfileOutputKind(ByVal profileIndex As Integer) As Integer

    Dim As Integer targetBits
    Dim As Integer spanStart
    Dim As Integer spanLength
    Dim As String optionsText

    If profileIndex < 0 OrElse profileIndex >= tiko_BuildProfileCount Then _
        Return TIKO_BUILD_OUTPUT_EXECUTABLE
    optionsText = tiko_BuildProfiles(profileIndex).options
    If tiko_ProjectActive <> 0 Then
        targetBits = tiko_BuildProfiles(profileIndex).target_bits
        If targetBits = 0 Then _
            targetBits = IIf(SizeOf(Any Ptr) = 8, 64, 32)
        If targetBits = 64 Then
            optionsText &= " " & tiko_ProjectOther64
        Else
            optionsText &= " " & tiko_ProjectOther32
        End If
    End If

    If tiko_BuildOptionSpan(optionsText, "-lib", spanStart, spanLength) <> 0 Then _
        Return TIKO_BUILD_OUTPUT_STATIC_LIBRARY
    If tiko_BuildOptionSpan(optionsText, "-dll", spanStart, spanLength) <> 0 OrElse _
       tiko_BuildOptionSpan(optionsText, "-dylib", spanStart, spanLength) <> 0 Then _
        Return TIKO_BUILD_OUTPUT_SHARED_LIBRARY
    Return TIKO_BUILD_OUTPUT_EXECUTABLE

End Function

Private Sub tiko_BuildProfilesRefreshOptions(ByVal dialogData As TikoBuildProfilesDialogData Ptr)

    If dialogData = 0 OrElse dialogData->optionsList = 0 Then Exit Sub
    Dim As TextBoxData Ptr textData = dialogData->optionsBox->data
    Dim As Integer spanStart, spanLength
    For optionIndex As Integer = 0 To TIKO_BUILD_OPTION_COUNT - 1
        Dim As Integer isChecked = tiko_BuildOptionSpan(textData->text, _
            tiko_BuildOptionSwitches(optionIndex), spanStart, spanLength)
        listbox_SetChecked(dialogData->optionsList, optionIndex, isChecked)
        dialogData->optionChecks(optionIndex) = isChecked
    Next optionIndex
    dialogData->lastOptionsSerial = textData->change_serial
    dialogData->lastActiveCheck = IIf(dialogData->loadedIndex >= 0 AndAlso _
        dialogData->loadedIndex = tiko_ActiveBuildProfileIndex(), -1, 0)
    Cast(CheckBoxData Ptr, dialogData->activeCheck->data)->checked = dialogData->lastActiveCheck

End Sub

Private Sub tiko_BuildProfilesSyncOptions(ByVal dialogData As TikoBuildProfilesDialogData Ptr)

    If dialogData = 0 OrElse dialogData->optionsList = 0 Then Exit Sub
    Dim As TextBoxData Ptr textData = dialogData->optionsBox->data
    If textData->change_serial <> dialogData->lastOptionsSerial Then _
        tiko_BuildProfilesRefreshOptions(dialogData)
    For optionIndex As Integer = 0 To TIKO_BUILD_OPTION_COUNT - 1
        Dim As Integer isChecked = listbox_IsChecked(dialogData->optionsList, optionIndex)
        If isChecked = dialogData->optionChecks(optionIndex) Then Continue For
        Dim As String optionsText = textData->text
        Dim As String selectedSwitch = tiko_BuildOptionSwitches(optionIndex)
        Dim As Integer spanStart, spanLength
        For otherIndex As Integer = 0 To TIKO_BUILD_OPTION_COUNT - 1
            Dim As String otherSwitch = tiko_BuildOptionSwitches(otherIndex)
            Dim As Integer removeSwitch = IIf(otherIndex = optionIndex, -1, 0)
            If isChecked <> 0 Then
                ' Subsystem, code generator, optimization, dialect, and output
                ' type switches are exclusive groups in a build profile.
                For groupPrefix As Integer = 0 To 4
                    Dim As String prefixText
                    Select Case groupPrefix
                    Case 0: prefixText = "-s "
                    Case 1: prefixText = "-gen "
                    Case 2: prefixText = "-O "
                    Case 3: prefixText = "-lang "
                    Case 4
                        If tiko_BuildOptionIsOutputKind(selectedSwitch) <> 0 Then _
                            prefixText = "-output-kind"
                    End Select
                    If prefixText = "-output-kind" Then
                        If tiko_BuildOptionIsOutputKind(otherSwitch) <> 0 Then _
                            removeSwitch = -1
                    ElseIf prefixText <> "" AndAlso _
                       Left(selectedSwitch, Len(prefixText)) = prefixText AndAlso _
                       Left(otherSwitch, Len(prefixText)) = prefixText Then removeSwitch = -1
                    End If
                Next groupPrefix
            End If
            If removeSwitch <> 0 Then
                Do While tiko_BuildOptionSpan(optionsText, otherSwitch, spanStart, spanLength) <> 0
                    optionsText = Left(optionsText, spanStart - 1) & Mid(optionsText, spanStart + spanLength)
                Loop
            End If
        Next otherIndex
        optionsText = Trim(optionsText)
        If isChecked <> 0 Then
            If optionsText <> "" Then optionsText &= " "
            optionsText &= selectedSwitch
        End If
        If Len(optionsText) <= TIKO_BUILD_PROFILE_OPTIONS_LIMIT Then
            textbox_SetText(dialogData->optionsBox, optionsText, 0)
        Else
            tiko_SetStatus("Build profile compiler options exceed 1024 bytes")
        End If
        tiko_BuildProfilesRefreshOptions(dialogData)
        Exit For
    Next optionIndex
    Dim As Integer activeChecked = IIf(Cast(CheckBoxData Ptr, dialogData->activeCheck->data)->checked <> 0, -1, 0)
    If activeChecked <> dialogData->lastActiveCheck Then
        If activeChecked <> 0 Then
            tiko_BuildProfilesDialogAddButton(dialogData->activeCheck, TIKO_BUILD_PROFILE_ACTION_ACTIVE)
        Else
            Cast(CheckBoxData Ptr, dialogData->activeCheck->data)->checked = dialogData->lastActiveCheck
        End If
    End If

End Sub

Private Sub tiko_BuildProfilesBrowseCompiler(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_BuildProfilesRoot(w)
    Dim As TikoBuildProfilesDialogData Ptr dialogData

    If root = 0 OrElse root->data = 0 Then Exit Sub
    dialogData = Cast(TikoBuildProfilesDialogData Ptr, root->data)
    If dialogData->compilerBrowseDialog <> 0 Then Exit Sub
    dialogData->compilerBrowseDialog = tiko_DialogBrowseFile(root, CurDir)

End Sub


Private Sub tiko_BuildProfilesSetCompilerExpanded(ByVal dialogData As TikoBuildProfilesDialogData Ptr, ByVal isExpanded As Integer)

    If dialogData = 0 Then Exit Sub
    dialogData->compilerExpanded = IIf(isExpanded <> 0, -1, 0)
    dialogData->compilerLabel->visible = dialogData->compilerExpanded
    dialogData->compilerPathBox->visible = dialogData->compilerExpanded
    dialogData->compilerBrowseButton->visible = dialogData->compilerExpanded
    Dim As Integer extraHeight = IIf(isExpanded <> 0, 52, 0)
    dialogData->optionsLabel->y = 132 + extraHeight
    dialogData->optionsBox->y = 150 + extraHeight
    dialogData->optionsList->y = 180 + extraHeight
    dialogData->optionsList->h = dialogData->windowWidget->h - 268 - extraHeight
    Cast(ButtonData Ptr, dialogData->compilerToggleButton->data)->text = _
        tiko_TranslateUI(IIf(isExpanded <> 0, "Hide Compiler", "Compiler..."))
    ' Rebase before the next layout pass so a saved resize baseline cannot
    ' restore the collapsed coordinates after toggling the compiler fields.
    gui_RebaseWidgetLayout(dialogData->windowWidget)
    gui_RefreshLayout

End Sub

Private Sub tiko_BuildProfilesToggleCompiler(ByVal w As Widget Ptr)
    Dim As Widget Ptr root = tiko_BuildProfilesRoot(w)
    If root = 0 OrElse root->data = 0 Then Exit Sub
    Dim As TikoBuildProfilesDialogData Ptr dialogData = root->data
    tiko_BuildProfilesSetCompilerExpanded(dialogData, IIf(dialogData->compilerExpanded = 0, -1, 0))
End Sub

Private Function tiko_BuildProfilesDialogCreate() As Widget Ptr

    Dim As Integer dialogHeight = 526
    Dim As Integer dialogWidth = 680
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer targetBits = IIf(SizeOf(Any Ptr) = 8, 64, 32)
    Dim As Integer optionListHeight
    Dim As Widget Ptr childWidget
    Dim As Widget Ptr root = New Widget
    Dim As TikoBuildProfilesDialogData Ptr dialogData = _
        New TikoBuildProfilesDialogData

    If root = 0 OrElse dialogData = 0 Then
        If root <> 0 Then Delete root
        If dialogData <> 0 Then Delete dialogData
        Return 0
    End If
    backend_GetSize screenWidth, screenHeight
    If dialogWidth > screenWidth - 16 Then dialogWidth = screenWidth - 16
    If dialogHeight > screenHeight - 16 Then dialogHeight = screenHeight - 16
    If dialogWidth < 640 OrElse dialogHeight < 440 Then
        Delete dialogData
        Delete root
        Return 0
    End If
    optionListHeight = dialogHeight - 268

    root->name = "tiko_build_profiles_root"
    root->x = (screenWidth - dialogWidth) \ 2
    root->y = (screenHeight - dialogHeight) \ 2
    root->w = dialogWidth
    root->h = dialogHeight
    root->visible = -1
    root->enabled = -1
    root->data = dialogData
    root->destroy = @tiko_BuildProfilesDialogDestroy
    root->render = 0
    root->update = 0
    dialogData->loadedIndex = -1
    dialogData->result = 0
    gui_AddWidget(root)

    dialogData->windowWidget = tiko_CreateDialogWindow( _
        "tiko_build_profiles_window", _
        tiko_TranslateUI("Build Configurations"), _
        0, 0, dialogWidth, dialogHeight _
    )
    If dialogData->windowWidget = 0 Then Goto create_failed
    subwindow_SetCloseHandler( _
        dialogData->windowWidget, @tiko_BuildProfilesDialogCancel _
    )
    If tiko_BuildProfilesDialogAddChild( _
        dialogData->windowWidget, root _
    ) = 0 Then Goto create_failed

    childWidget = label_Create( _
        "tiko_build_profiles_list_label", "", _
        16, 34, RGB(0, 0, 0) _
    )
    If tiko_BuildProfilesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->listWidget = listbox_Create( _
        "tiko_build_profiles_list", 14, 32, 216, dialogHeight - 94 _
    )
    If dialogData->listWidget = 0 Then Goto create_failed
    listbox_SetRowHeight(dialogData->listWidget, 20)
    If tiko_BuildProfilesDialogAddChild( _
        dialogData->listWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed

    childWidget = label_Create( _
        "tiko_build_profiles_name_label", tiko_TranslateUI("Description"), _
        246, 36, RGB(0, 0, 0) _
    )
    If tiko_BuildProfilesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->descriptionBox = textbox_Create( _
        "tiko_build_profiles_name", "", 246, 54, dialogWidth - 260, 24, _
        0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    If dialogData->descriptionBox = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->descriptionBox, TIKO_BUILD_PROFILE_NAME_LIMIT _
    )
    If tiko_BuildProfilesDialogAddChild( _
        dialogData->descriptionBox, dialogData->windowWidget _
    ) = 0 Then Goto create_failed

    dialogData->activeCheck = checkbox_Create("tiko_build_profiles_default", _
        tiko_TranslateUI("Set as default"), dialogWidth - 214, 35, 0)
    If tiko_BuildProfilesDialogAddChild(dialogData->activeCheck, dialogData->windowWidget) = 0 Then Goto create_failed
    childWidget = label_Create( _
        "tiko_build_profiles_target_label", _
        tiko_TranslateUI("Compiler target"), 246, 86, RGB(0, 0, 0) _
    )
    If tiko_BuildProfilesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->targetList = listbox_Create( _
        "tiko_build_profiles_target", 344, 82, 106, 24 _
    )
    If dialogData->targetList = 0 Then Goto create_failed
    listbox_SetDropdownStyle(dialogData->targetList)
    listbox_AddItem( _
        dialogData->targetList, _
        tiko_TranslateUI("Native") & " (" & LTrim(Str(targetBits)) & "-bit)" _
    )
    listbox_AddItem(dialogData->targetList, "32-bit")
    listbox_AddItem(dialogData->targetList, "64-bit")
    If tiko_BuildProfilesDialogAddChild( _
        dialogData->targetList, dialogData->windowWidget _
    ) = 0 Then Goto create_failed

    childWidget = label_Create( _
        "tiko_build_profiles_compiler_label", _
        tiko_TranslateUI("Compiler executable path") & " (optional):", _
        246, 116, RGB(0, 0, 0) _
    )
    If tiko_BuildProfilesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->compilerLabel = childWidget
    dialogData->compilerPathBox = textbox_Create( _
        "tiko_build_profiles_compiler", "", 246, 134, _
        dialogWidth - 310, 24, 0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    If dialogData->compilerPathBox = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->compilerPathBox, TIKO_COMPILER_PATH_LIMIT _
    )
    If tiko_BuildProfilesDialogAddChild( _
        dialogData->compilerPathBox, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    childWidget = button_Create( _
        "tiko_build_profiles_compiler_browse", "...", _
        dialogWidth - 48, 134, 30, 24, _
        @tiko_BuildProfilesBrowseCompiler _
    )
    If tiko_BuildProfilesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->compilerBrowseButton = childWidget

    childWidget = label_Create( _
        "tiko_build_profiles_options_label", _
        tiko_TranslateUI("FreeBASIC Compiler Options"), _
        246, 132, RGB(0, 0, 0) _
    )
    If tiko_BuildProfilesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->optionsLabel = childWidget
    dialogData->optionsBox = textbox_Create( _
        "tiko_build_profiles_options", "", 246, 150, dialogWidth - 260, 24, _
        0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    If dialogData->optionsBox = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->optionsBox, TIKO_BUILD_PROFILE_OPTIONS_LIMIT _
    )
    If tiko_BuildProfilesDialogAddChild( _
        dialogData->optionsBox, dialogData->windowWidget _
    ) = 0 Then Goto create_failed

    childWidget = label_Create( _
        "tiko_build_profiles_accelerator_label", _
        tiko_TranslateUI("Key") & ":", _
        464, 86, RGB(0, 0, 0) _
    )
    If tiko_BuildProfilesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->shortcutBox = textbox_Create( _
        "tiko_build_profiles_accelerator", "", 492, 82, _
        dialogWidth - 506, 24, 0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    If dialogData->shortcutBox = 0 Then Goto create_failed
    textbox_SetMaxTextBytes( _
        dialogData->shortcutBox, TIKO_BUILD_PROFILE_SHORTCUT_LIMIT _
    )
    If tiko_BuildProfilesDialogAddChild( _
        dialogData->shortcutBox, dialogData->windowWidget _
    ) = 0 Then Goto create_failed

    dialogData->excludePopupCheck = checkbox_Create( _
        "tiko_build_profiles_exclude_popup", _
        tiko_TranslateUI("Exclude build from status bar popup menu"), _
        246, dialogHeight - 78, 0 _
    )
    If tiko_BuildProfilesDialogAddChild( _
        dialogData->excludePopupCheck, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    dialogData->optionsList = listbox_Create("tiko_build_profiles_option_list", _
        246, 180, dialogWidth - 260, optionListHeight)
    If tiko_BuildProfilesDialogAddChild(dialogData->optionsList, dialogData->windowWidget) = 0 Then Goto create_failed
    listbox_SetChecklistStyle(dialogData->optionsList)
    listbox_SetRowHeight(dialogData->optionsList, 20)
    For optionIndex As Integer = 0 To TIKO_BUILD_OPTION_COUNT - 1
        listbox_AddItem(dialogData->optionsList, tiko_BuildOptionCaptions(optionIndex))
    Next optionIndex

    childWidget = button_Create( _
        "tiko_build_profiles_new", tiko_TranslateUI("Insert"), _
        14, dialogHeight - 42, 68, 26, _
        @tiko_BuildProfilesNewButton _
    )
    If tiko_BuildProfilesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    childWidget = button_Create( _
        "tiko_build_profiles_delete", tiko_TranslateUI("Delete"), 88, _
        dialogHeight - 42, 68, 26, @tiko_BuildProfilesDeleteButton _
    )
    If tiko_BuildProfilesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    childWidget = button_Create( _
        "tiko_build_profiles_up", "^", 166, _
        dialogHeight - 42, 28, 26, @tiko_BuildProfilesMoveUpButton _
    )
    If tiko_BuildProfilesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    childWidget = button_Create("tiko_build_profiles_down", "v", _
        200, dialogHeight - 42, 28, 26, @tiko_BuildProfilesMoveDownButton)
    If tiko_BuildProfilesDialogAddChild(childWidget, dialogData->windowWidget) = 0 Then Goto create_failed
    dialogData->compilerToggleButton = button_Create("tiko_build_profiles_compiler_toggle", _
        tiko_TranslateUI("Compiler..."), 246, dialogHeight - 42, 110, 26, @tiko_BuildProfilesToggleCompiler)
    If tiko_BuildProfilesDialogAddChild(dialogData->compilerToggleButton, dialogData->windowWidget) = 0 Then Goto create_failed
    childWidget = button_Create( _
        "tiko_build_profiles_ok", tiko_TranslateUI("OK"), _
        dialogWidth - 176, _
        dialogHeight - 42, 72, 26, @tiko_BuildProfilesAcceptButton _
    )
    If tiko_BuildProfilesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed
    childWidget = button_Create( _
        "tiko_build_profiles_cancel", tiko_TranslateUI("Cancel"), _
        dialogWidth - 92, _
        dialogHeight - 42, 72, 26, @tiko_BuildProfilesCancelButton _
    )
    If tiko_BuildProfilesDialogAddChild( _
        childWidget, dialogData->windowWidget _
    ) = 0 Then Goto create_failed

    button_SetDefault(gui_FindWidget("tiko_build_profiles_ok"), -1)
    button_SetArrow(gui_FindWidget("tiko_build_profiles_up"), -1)
    button_SetArrow(gui_FindWidget("tiko_build_profiles_down"), 1)
    tiko_BuildProfilesDialogRefreshList( _
        dialogData, tiko_ActiveBuildProfileIndex() _
    )
    tiko_BuildProfilesDialogLoadSelection( _
        dialogData, listbox_GetSelectedIndex(dialogData->listWidget) _
    )
    tiko_BuildProfilesSetCompilerExpanded(dialogData, _
        IIf(Cast(TextBoxData Ptr, dialogData->compilerPathBox->data)->text <> "", -1, 0))
    gui_SetCancelAction(gui_FindWidget("tiko_build_profiles_cancel"), -1)
    gui_SetModalRoot(root)
    gui_BringToFront(root)
    Return root

create_failed:
    gui_RemoveWidget(root->name)
    Return 0

End Function


Function tiko_BuildProfilesGenerateId() As String

    Static As Integer profileIdCounter
    Dim As String profileId

    For attempt As Integer = 1 To TIKO_TEMP_PATH_ATTEMPTS
        profileIdCounter += 1
        If profileIdCounter > 1000000 Then profileIdCounter = 1
        profileId = "custom-" & LTrim(Str(Int(Timer * 1000))) & "-" & _
            LTrim(Str(profileIdCounter))
        If tiko_FindBuildProfile(profileId) < 0 Then Return profileId
    Next attempt

    Return ""

End Function


Sub tiko_OpenBuildProfilesDialog()

    If tiko_ActiveDialog <> 0 Then Return
    tiko_BuildProfilesBackupCount = tiko_BuildProfileCount
    For profileIndex As Integer = 0 To TIKO_MAX_BUILD_PROFILES - 1
        tiko_BuildProfilesBackup(profileIndex) = _
            tiko_BuildProfiles(profileIndex)
    Next profileIndex
    tiko_ActiveBuildProfileIdBackup = tiko_ActiveBuildProfileId
    tiko_ProjectBuildIdBackup = tiko_ProjectBuildId
    tiko_SessionBuildConfigBackup = tiko_SessionBuildConfig

    tiko_ActiveDialog = tiko_BuildProfilesDialogCreate()
    If tiko_ActiveDialog = 0 Then
        tiko_RestoreBuildProfilesDialog
        tiko_SetStatus("Could not open Build Configurations")
        Return
    End If
    tiko_ActiveDialogKind = TIKO_DIALOG_BUILD_PROFILES
    If tiko_ActiveDialog->data <> 0 Then
        Dim As TikoBuildProfilesDialogData Ptr dialogData = _
            Cast(TikoBuildProfilesDialogData Ptr, tiko_ActiveDialog->data)
        gui_SetFocus(dialogData->descriptionBox)
    End If

End Sub


Sub tiko_RestoreBuildProfilesDialog()

    tiko_BuildProfileCount = tiko_BuildProfilesBackupCount
    If tiko_BuildProfileCount < 0 Then tiko_BuildProfileCount = 0
    If tiko_BuildProfileCount > TIKO_MAX_BUILD_PROFILES Then _
        tiko_BuildProfileCount = TIKO_MAX_BUILD_PROFILES
    For profileIndex As Integer = 0 To TIKO_MAX_BUILD_PROFILES - 1
        tiko_BuildProfiles(profileIndex) = _
            tiko_BuildProfilesBackup(profileIndex)
        tiko_BuildProfilesBackup(profileIndex).id = ""
        tiko_BuildProfilesBackup(profileIndex).description = ""
        tiko_BuildProfilesBackup(profileIndex).options = ""
        tiko_BuildProfilesBackup(profileIndex).shortcut = ""
        tiko_BuildProfilesBackup(profileIndex).compiler_path = ""
        tiko_BuildProfilesBackup(profileIndex).target_bits = 0
        tiko_BuildProfilesBackup(profileIndex).exclude_from_statusbar = 0
    Next profileIndex
    tiko_ActiveBuildProfileId = tiko_ActiveBuildProfileIdBackup
    tiko_ProjectBuildId = tiko_ProjectBuildIdBackup
    tiko_SessionBuildConfig = tiko_SessionBuildConfigBackup
    tiko_BuildProfilesBackupCount = 0

End Sub


Function tiko_BuildProfilesDialogGetResult( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return -1
    Dim As TikoBuildProfilesDialogData Ptr dialogData = _
        Cast(TikoBuildProfilesDialogData Ptr, dialogRoot->data)
    If tiko_DialogFinishBrowse( _
        dialogRoot, dialogData->compilerBrowseDialog, _
        dialogData->compilerPathBox _
    ) = 0 Then Return 0
    Return dialogData->result

End Function


Sub tiko_ProcessBuildProfilesDialog(ByVal dialogRoot As Widget Ptr)

    Dim As Integer selectedIndex
    Dim As TikoBuildProfilesDialogData Ptr dialogData

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Exit Sub
    dialogData = Cast(TikoBuildProfilesDialogData Ptr, dialogRoot->data)
    If tiko_DialogFinishBrowse( _
        dialogRoot, dialogData->compilerBrowseDialog, _
        dialogData->compilerPathBox _
    ) = 0 Then Return
    tiko_BuildProfilesSyncOptions(dialogData)
    If dialogData->listWidget = 0 Then Exit Sub
    selectedIndex = listbox_GetSelectedIndex(dialogData->listWidget)
    If selectedIndex = dialogData->loadedIndex Then Exit Sub
    If tiko_BuildProfilesDialogStoreSelection(dialogData) = 0 Then Exit Sub
    tiko_BuildProfilesDialogRefreshList(dialogData, selectedIndex)
    tiko_BuildProfilesDialogLoadSelection(dialogData, selectedIndex)

End Sub


Function tiko_BuildProfilesDialogCommit( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    Dim As String validatedOptions
    Dim As Integer documentIndex
    Dim As TikoBuildProfilesDialogData Ptr dialogData

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return 0
    dialogData = Cast(TikoBuildProfilesDialogData Ptr, dialogRoot->data)
    If tiko_BuildProfilesDialogStoreSelection(dialogData) = 0 Then Return 0
    If tiko_BuildProfileCount < 1 OrElse _
       tiko_BuildProfileCount > TIKO_MAX_BUILD_PROFILES Then
        tiko_SetStatus("The build profile list is empty or exceeds its limit")
        Return 0
    End If
    For profileIndex As Integer = 0 To tiko_BuildProfileCount - 1
        With tiko_BuildProfiles(profileIndex)
            If tiko_BuildProfileIdValid(.id) = 0 OrElse _
               Trim(.description) = "" OrElse _
               Len(.description) > TIKO_BUILD_PROFILE_NAME_LIMIT OrElse _
               Len(.options) > TIKO_BUILD_PROFILE_OPTIONS_LIMIT OrElse _
               tiko_CompilerPathIsValid(.compiler_path) = 0 OrElse _
               (.target_bits <> 0 AndAlso .target_bits <> 32 AndAlso _
                .target_bits <> 64) OrElse _
               Len(.shortcut) > TIKO_BUILD_PROFILE_SHORTCUT_LIMIT OrElse _
               (.exclude_from_statusbar <> 0 AndAlso _
                .exclude_from_statusbar <> -1) OrElse _
               (.shortcut <> "" AndAlso _
                tiko_ShortcutChordValid(.shortcut) = 0) Then
                tiko_SetStatus("A build profile contains an invalid field")
                Return 0
            End If
            If tiko_AppendShellArguments(validatedOptions, .options) = 0 Then
                tiko_SetStatus("A build profile contains invalid compiler options")
                Return 0
            End If
        End With
        For compareIndex As Integer = profileIndex + 1 To _
            tiko_BuildProfileCount - 1
            If tiko_BuildProfiles(compareIndex).id = _
               tiko_BuildProfiles(profileIndex).id Then
                tiko_SetStatus("Two build profiles share the same identifier")
                Return 0
            End If
        Next compareIndex
    Next profileIndex
    If tiko_FindBuildProfile(tiko_ActiveBuildProfileId) < 0 Then _
        tiko_ActiveBuildProfileId = tiko_BuildProfiles(0).id
    If tiko_FindBuildProfile(tiko_SessionBuildConfig) < 0 Then _
        tiko_SessionBuildConfig = tiko_ActiveBuildProfileId
    If tiko_FindBuildProfile(tiko_ProjectBuildId) < 0 Then _
        tiko_ProjectBuildId = ""
    If tiko_ProjectActive = 0 Then
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_FindBuildProfile( _
                tiko_Documents(documentIndex).build_profile_id _
            ) < 0 Then
                tiko_Documents(documentIndex).build_profile_id = _
                    tiko_DefaultDocumentBuildProfileId()
            End If
        Next documentIndex
    End If

    If tiko_ProjectActive <> 0 AndAlso tiko_ProjectPath <> "" Then
        If tiko_SaveProjectFile(tiko_ProjectPath) = 0 Then Return 0
    Elseif tiko_SessionActive <> 0 AndAlso tiko_SessionPath <> "" Then
        If tiko_SaveSessionFile(tiko_SessionPath) = 0 Then Return 0
    End If
    tiko_SaveNativeSettings
    tiko_BuildProfilesBackupCount = 0
    For profileIndex As Integer = 0 To TIKO_MAX_BUILD_PROFILES - 1
        tiko_BuildProfilesBackup(profileIndex).id = ""
        tiko_BuildProfilesBackup(profileIndex).description = ""
        tiko_BuildProfilesBackup(profileIndex).options = ""
        tiko_BuildProfilesBackup(profileIndex).shortcut = ""
        tiko_BuildProfilesBackup(profileIndex).compiler_path = ""
        tiko_BuildProfilesBackup(profileIndex).target_bits = 0
        tiko_BuildProfilesBackup(profileIndex).exclude_from_statusbar = 0
    Next profileIndex
    tiko_SetStatus("Build profiles saved")
    Return -1

End Function

/' end of tiko_native_build_profiles.bi '/
