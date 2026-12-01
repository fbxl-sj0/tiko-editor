/'
    Project: Tiko Editor Native Localization
    -----------------------------------------

    File: tiko_native_localization.bi

    Purpose:

        Load the shipped UTF-16 language catalogs and translate exact UI
        captions while retaining English text as the fallback.

    Responsibilities:

        - bound and validate language catalog reads
        - decode UTF-16 into the UTF-8 strings used by omaGUI
        - register the embedded glyphs required by shipped translations
        - select translations by their English source caption

    This file intentionally does NOT contain:

        - application document translation
        - locale discovery from the operating system
        - platform-specific file APIs
'/

#pragma once

Const TIKO_LOCALE_ENTRY_COUNT As Integer = 1000
Const TIKO_LOCALE_FILE_MAX_BYTES As Integer = 262144
Const TIKO_LOCALE_TEXT_MAX_BYTES As Integer = 262144
Const TIKO_LOCALE_COUNT As Integer = 6
Const TIKO_LOCALE_CATALOG_MAX As Integer = 64
Const TIKO_LOCALE_FILENAME_MAX_BYTES As Integer = 128
Const TIKO_LOCALE_PHRASE_MAX_BYTES As Integer = 2048

Dim Shared As String tiko_EnglishLocale(0 To TIKO_LOCALE_ENTRY_COUNT - 1)
Dim Shared As String tiko_SelectedLocale(0 To TIKO_LOCALE_ENTRY_COUNT - 1)

/'
    The GUI thread owns these fixed catalog slots. Keep normalized English
    entries only, with their exact source bytes, so direct catalog writes are
    detected. Selected translations remain live and are never cached here.
    Each slot replaces its strings; loading catalogs cannot grow the cache.
'/
Private Dim Shared As String tiko_LocaleCacheSource(0 To TIKO_LOCALE_ENTRY_COUNT - 1)
Private Dim Shared As String tiko_LocaleCacheLower(0 To TIKO_LOCALE_ENTRY_COUNT - 1)
Private Dim Shared As String tiko_LocaleCacheEllipsis(0 To TIKO_LOCALE_ENTRY_COUNT - 1)
Private Dim Shared As Integer tiko_LocaleCacheValid(0 To TIKO_LOCALE_ENTRY_COUNT - 1)
' Normalization outside a read scope can change the strings an index orders.
Private Dim Shared As Integer tiko_LocaleCacheIndexDirty = -1
' The shipped entries lead the catalog; user-owned files follow in filename order.
Dim Shared As String tiko_LanguageCatalog(0 To TIKO_LOCALE_CATALOG_MAX - 1)
Dim Shared As Integer tiko_LanguageCatalogCount


Private Function tiko_LocaleJoinPath( _
    ByVal directoryPath As String, ByVal childPath As String _
) As String

    If directoryPath = "" Then Return childPath
    If Right(directoryPath, 1) = "/" OrElse _
       Right(directoryPath, 1) = Chr(92) Then _
        Return directoryPath & childPath
#If Defined(__FB_WIN32__)
    Return directoryPath & Chr(92) & childPath
#Else
    Return directoryPath & "/" & childPath
#EndIf

End Function


Private Function tiko_LocaleCandidateDirectory( _
    ByVal candidateIndex As Integer _
) As String

    Dim As String baseDirectory

    Select Case candidateIndex
    Case 0
        baseDirectory = tiko_LocaleJoinPath(ExePath(), "settings")
    Case 1
        baseDirectory = tiko_LocaleJoinPath(ExePath(), "..")
        baseDirectory = tiko_LocaleJoinPath(baseDirectory, "settings")
    Case Else
        baseDirectory = tiko_LocaleJoinPath(CurDir(), "settings")
    End Select

    Return tiko_LocaleJoinPath(baseDirectory, "languages")

End Function


Private Function tiko_ShippedLanguageFilename(ByVal languageIndex As Integer) As String

    Select Case languageIndex
    Case 0: Return "english.lang"
    Case 1: Return "deutsch.lang"
    Case 2: Return "french.lang"
    Case 3: Return "español.lang"
    Case 4: Return "norwegian.lang"
    Case 5: Return "chinese_simplified.lang"
    End Select

    Return ""

End Function

Private Function tiko_LocaleUserDirectory() As String
    Return tiko_LocaleJoinPath(tiko_SettingsDirectory(), "languages")
End Function

Function tiko_LanguageFilenameIsValid(ByRef filename As Const String) As Integer
    If Len(filename) < 6 OrElse Len(filename) > TIKO_LOCALE_FILENAME_MAX_BYTES Then Return 0
    If Trim(filename) <> filename Then Return 0
    If Left(filename, 1) = "." OrElse Right(LCase(filename), 5) <> ".lang" Then Return 0
    For bytePosition As Integer = 0 To Len(filename) - 1
        Dim As Integer characterCode = filename[bytePosition]
        If characterCode < 32 OrElse characterCode = 127 OrElse _
           characterCode = 47 OrElse characterCode = 92 OrElse characterCode = 58 OrElse _
           characterCode = 34 OrElse characterCode = 42 OrElse characterCode = 63 OrElse _
           characterCode = 60 OrElse characterCode = 62 OrElse characterCode = 124 Then Return 0
    Next bytePosition
    ' Windows reserves device names even when an extension is present. Keep
    ' catalog names usable when settings move between platforms.
    Dim As String baseName = UCase(RTrim(Left(filename, InStr(filename, ".") - 1)))
    Select Case baseName
    Case "CON", "PRN", "AUX", "NUL": Return 0
    End Select
    If Len(baseName) = 4 AndAlso _
       (Left(baseName, 3) = "COM" OrElse Left(baseName, 3) = "LPT") Then
        If Right(baseName, 1) >= "1" AndAlso Right(baseName, 1) <= "9" Then _
            Return 0
    End If
    Dim As Integer utf8Position
    Dim As ULong codePoint
    While utf8Position < Len(filename)
        If tiko_EncodingDecodeUtf8At(filename, utf8Position, codePoint) = 0 Then _
            Return 0
    Wend
    Return -1
End Function

Private Function tiko_LocaleIsEnglish(ByVal filename As String) As Integer
    Return IIf(LCase(filename) = "english.lang", -1, 0)
End Function

Private Function tiko_LocaleCanonicalFilename(ByVal filename As String) As String
    For index As Integer = 0 To TIKO_LOCALE_COUNT - 1
        Dim As String shippedName = tiko_ShippedLanguageFilename(index)
        If LCase(shippedName) = LCase(filename) Then Return shippedName
    Next index
    For index As Integer = TIKO_LOCALE_COUNT To tiko_LanguageCatalogCount - 1
        If LCase(tiko_LanguageCatalog(index)) = LCase(filename) Then Return tiko_LanguageCatalog(index)
    Next index
    Return filename
End Function

Private Function tiko_LocaleUserPath(ByVal filename As String) As String
    If tiko_LanguageFilenameIsValid(filename) = 0 OrElse tiko_LocaleIsEnglish(filename) <> 0 Then Return ""
    Return tiko_LocaleJoinPath(tiko_LocaleUserDirectory(), tiko_LocaleCanonicalFilename(filename))
End Function

Private Function tiko_LocaleCollectFile(ByRef entryName As Const String, ByVal attributes As UInteger, ByVal context As Any Ptr) As Integer
    If (attributes And SYSTEM_FILE_ATTRIBUTE_DIRECTORY) <> 0 OrElse tiko_LanguageFilenameIsValid(entryName) = 0 Then Return 0
    If tiko_LanguageCatalogCount >= TIKO_LOCALE_CATALOG_MAX Then Return -1
    For index As Integer = 0 To tiko_LanguageCatalogCount - 1
        If LCase(tiko_LanguageCatalog(index)) = LCase(entryName) Then Return 0
    Next index
    tiko_LanguageCatalog(tiko_LanguageCatalogCount) = entryName
    tiko_LanguageCatalogCount += 1
    Return 0
End Function

Private Sub tiko_LanguageRefreshCatalogs()
    tiko_LanguageCatalogCount = TIKO_LOCALE_COUNT
    For index As Integer = 0 To TIKO_LOCALE_COUNT - 1
        tiko_LanguageCatalog(index) = tiko_ShippedLanguageFilename(index)
    Next index
    Dim As String userDirectory = tiko_LocaleUserDirectory()
    If system_IsDirectory(userDirectory) <> 0 Then _
        system_EnumerateDirectory(userDirectory, SYSTEM_DIRECTORY_FILES, @tiko_LocaleCollectFile, 0)
    For index As Integer = TIKO_LOCALE_COUNT + 1 To tiko_LanguageCatalogCount - 1
        Dim As String filename = tiko_LanguageCatalog(index)
        Dim As Integer insertIndex = index
        While insertIndex > TIKO_LOCALE_COUNT
            If LCase(tiko_LanguageCatalog(insertIndex - 1)) <= LCase(filename) Then Exit While
            tiko_LanguageCatalog(insertIndex) = tiko_LanguageCatalog(insertIndex - 1)
            insertIndex -= 1
        Wend
        tiko_LanguageCatalog(insertIndex) = filename
    Next index
End Sub

Function tiko_LanguageFilename(ByVal languageIndex As Integer) As String
    If tiko_LanguageCatalogCount = 0 Then tiko_LanguageRefreshCatalogs
    If languageIndex < 0 OrElse languageIndex >= tiko_LanguageCatalogCount Then Return ""
    Return tiko_LanguageCatalog(languageIndex)
End Function


Function tiko_LanguageIndex( _
    ByRef filename As Const String _
) As Integer

    If tiko_LanguageCatalogCount = 0 Then tiko_LanguageRefreshCatalogs
    For languageIndex As Integer = 0 To tiko_LanguageCatalogCount - 1
        If LCase(filename) = LCase(tiko_LanguageCatalog(languageIndex)) Then _
            Return languageIndex
    Next languageIndex

    Return -1

End Function


Private Function tiko_LocaleEncodeCodepoint( _
    ByVal codepoint As UInteger _
) As String

    If codepoint <= &H7F Then Return Chr(CInt(codepoint))
    If codepoint <= &H7FF Then
        Return Chr(&HC0 Or (codepoint Shr 6)) & _
            Chr(&H80 Or (codepoint And &H3F))
    End If
    If codepoint <= &HFFFF Then
        Return Chr(&HE0 Or (codepoint Shr 12)) & _
            Chr(&H80 Or ((codepoint Shr 6) And &H3F)) & _
            Chr(&H80 Or (codepoint And &H3F))
    End If

    Return Chr(&HF0 Or (codepoint Shr 18)) & _
        Chr(&H80 Or ((codepoint Shr 12) And &H3F)) & _
        Chr(&H80 Or ((codepoint Shr 6) And &H3F)) & _
        Chr(&H80 Or (codepoint And &H3F))

End Function


Private Function tiko_LocaleDecodeUTF16( _
    ByRef fileBytes As Const String, ByRef decodedText As String _
) As Integer

    Dim As Integer byteOrderLittleEndian
    Dim As Integer byteOffset = 2
    Dim As Integer lowByte
    Dim As Integer highByte
    Dim As UInteger codeUnit
    Dim As UInteger lowSurrogate
    Dim As UInteger codepoint

    decodedText = ""
    If Len(fileBytes) < 2 OrElse _
       Len(fileBytes) > TIKO_LOCALE_FILE_MAX_BYTES OrElse _
       (Len(fileBytes) Mod 2) <> 0 Then Return 0

    If Asc(Mid(fileBytes, 1, 1)) = &HFF AndAlso _
       Asc(Mid(fileBytes, 2, 1)) = &HFE Then
        byteOrderLittleEndian = -1
    Elseif Asc(Mid(fileBytes, 1, 1)) = &HFE AndAlso _
           Asc(Mid(fileBytes, 2, 1)) = &HFF Then
        byteOrderLittleEndian = 0
    Else
        Return 0
    End If

    While byteOffset < Len(fileBytes)
        lowByte = Asc(Mid(fileBytes, byteOffset + 1, 1))
        highByte = Asc(Mid(fileBytes, byteOffset + 2, 1))
        If byteOrderLittleEndian <> 0 Then
            codeUnit = CUInt(lowByte) Or (CUInt(highByte) Shl 8)
        Else
            codeUnit = (CUInt(lowByte) Shl 8) Or CUInt(highByte)
        End If

        byteOffset += 2
        If codeUnit >= &HD800 AndAlso codeUnit <= &HDBFF Then
            If byteOffset >= Len(fileBytes) Then Return 0
            lowByte = Asc(Mid(fileBytes, byteOffset + 1, 1))
            highByte = Asc(Mid(fileBytes, byteOffset + 2, 1))
            If byteOrderLittleEndian <> 0 Then
                lowSurrogate = CUInt(lowByte) Or (CUInt(highByte) Shl 8)
            Else
                lowSurrogate = (CUInt(lowByte) Shl 8) Or CUInt(highByte)
            End If
            If lowSurrogate < &HDC00 OrElse lowSurrogate > &HDFFF Then _
                Return 0
            codepoint = &H10000 + _
                ((codeUnit - &HD800) Shl 10) + (lowSurrogate - &HDC00)
            byteOffset += 2
        Elseif codeUnit >= &HDC00 AndAlso codeUnit <= &HDFFF Then
            Return 0
        Else
            codepoint = codeUnit
        End If

        If codepoint = 0 Then Return 0
        decodedText &= tiko_LocaleEncodeCodepoint(codepoint)
        If Len(decodedText) > TIKO_LOCALE_TEXT_MAX_BYTES Then Return 0
    Wend

    Return -1

End Function


Private Function tiko_LocaleParseNumber( _
    ByRef numberText As Const String, ByRef numberValue As Integer _
) As Integer

    Dim As Integer characterCode

    If Len(numberText) < 1 OrElse Len(numberText) > 5 Then Return 0
    numberValue = 0
    For characterIndex As Integer = 1 To Len(numberText)
        characterCode = Asc(Mid(numberText, characterIndex, 1))
        If characterCode < 48 OrElse characterCode > 57 Then Return 0
        numberValue = numberValue * 10 + characterCode - 48
    Next characterIndex

    Return -1

End Function


Private Function tiko_LocaleReadCatalog( _
    ByVal filename As String, phrases() As String _
) As Integer

    Dim As Integer fileNumber
    Dim As Integer lineStart = 1
    Dim As Integer lineEnd
    Dim As Integer maximumEntries = TIKO_LOCALE_ENTRY_COUNT
    Dim As Integer fileLength
    Dim As Integer colonPosition
    Dim As Integer semicolonPosition
    Dim As Integer entryIndex
    Dim As Integer numberValue
    Dim As Integer foundMaximum
    Dim As LongInt fileLengthWide
    Dim As String fileBytes
    Dim As String catalogText
    Dim As String lineText
    Dim As String keyText
    Dim As String valueText

    For entryIndex = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
        phrases(entryIndex) = ""
    Next entryIndex

    fileNumber = FreeFile
    If Open(filename For Binary Access Read As #fileNumber) <> 0 Then _
        Return 0
    fileLengthWide = LOF(fileNumber)
    If fileLengthWide < 2 OrElse _
       fileLengthWide > TIKO_LOCALE_FILE_MAX_BYTES Then
        Close #fileNumber
        Return 0
    End If
    fileLength = CInt(fileLengthWide)
    If (fileLength Mod 2) <> 0 Then
        Close #fileNumber
        Return 0
    End If

    fileBytes = String(fileLength, Chr(0))
    If Get(fileNumber, , fileBytes) <> 0 Then
        Close #fileNumber
        Return 0
    End If
    Close #fileNumber

    If tiko_LocaleDecodeUTF16(fileBytes, catalogText) = 0 Then Return 0

    While lineStart <= Len(catalogText) + 1
        lineEnd = InStr(lineStart, catalogText, Chr(10))
        If lineEnd = 0 Then
            lineText = Mid(catalogText, lineStart)
            lineStart = Len(catalogText) + 2
        Else
            lineText = Mid(catalogText, lineStart, lineEnd - lineStart)
            lineStart = lineEnd + 1
        End If

        If Right(lineText, 1) = Chr(13) Then _
            lineText = Left(lineText, Len(lineText) - 1)
        lineText = Trim(lineText)
        If lineText = "" OrElse Left(lineText, 1) = "'" Then Continue While

        colonPosition = InStr(lineText, ":")
        If colonPosition <= 1 Then Continue While
        keyText = Trim(Left(lineText, colonPosition - 1))
        valueText = Mid(lineText, colonPosition + 1)
        semicolonPosition = InStr(valueText, ";")
        If semicolonPosition > 0 Then _
            valueText = Left(valueText, semicolonPosition - 1)
        valueText = Trim(valueText)

        If UCase(keyText) = "MAXIMUM" Then
            If tiko_LocaleParseNumber(valueText, numberValue) = 0 OrElse _
               numberValue < 1 OrElse _
               numberValue > TIKO_LOCALE_ENTRY_COUNT Then Return 0
            maximumEntries = numberValue
            foundMaximum = -1
            Continue While
        End If

        If Len(keyText) <> 5 Then Continue While
        If tiko_LocaleParseNumber(keyText, entryIndex) = 0 Then _
            Continue While
        If entryIndex >= maximumEntries Then Continue While
        phrases(entryIndex) = valueText
    Wend

    Return foundMaximum

End Function


Private Function tiko_LocaleLoadCatalog( _
    ByRef filename As Const String, phrases() As String _
) As Integer

    Dim As String candidateFilename

    If tiko_LanguageFilenameIsValid(filename) = 0 Then Return 0
    Dim As String canonicalName = tiko_LocaleCanonicalFilename(filename)
    candidateFilename = tiko_LocaleUserPath(filename)
    If candidateFilename <> "" Then
        If tiko_LocaleReadCatalog(candidateFilename, phrases()) <> 0 Then Return -1
    End If

    For directoryIndex As Integer = 0 To 2
        candidateFilename = tiko_LocaleJoinPath( _
            tiko_LocaleCandidateDirectory(directoryIndex), canonicalName _
        )
        If tiko_LocaleReadCatalog(candidateFilename, phrases()) <> 0 Then _
            Return -1
    Next directoryIndex

    For entryIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
        phrases(entryIndex) = ""
    Next entryIndex
    Return 0

End Function

Private Function tiko_LocaleCatalogPath(ByVal filename As String) As String
    If tiko_LanguageFilenameIsValid(filename) = 0 Then Return ""
    filename = tiko_LocaleCanonicalFilename(filename)
    Dim As String candidatePath = tiko_LocaleUserPath(filename)
    If candidatePath <> "" AndAlso tiko_NativeFileExists(candidatePath) <> 0 Then Return candidatePath
    For directoryIndex As Integer = 0 To 2
        candidatePath = tiko_LocaleJoinPath(tiko_LocaleCandidateDirectory(directoryIndex), filename)
        If tiko_NativeFileExists(candidatePath) <> 0 Then Return candidatePath
    Next directoryIndex
    Return ""
End Function

Private Function tiko_LocalePhraseValid(ByVal phrase As String) As Integer
    If Len(phrase) > TIKO_LOCALE_PHRASE_MAX_BYTES Then Return 0
    Dim As Integer bytePosition
    Dim As ULong codePoint
    While bytePosition < Len(phrase)
        If tiko_EncodingDecodeUtf8At(phrase, bytePosition, codePoint) = 0 Then Return 0
        ' The catalog uses one phrase per line; a semicolon begins its comment.
        If codePoint < 32 OrElse codePoint = 127 OrElse codePoint = 59 Then Return 0
    Wend
    Return -1
End Function

Private Function tiko_LocaleSaveCatalog(ByVal filename As String, phrases() As String, ByVal newFile As Integer, ByRef errorText As String) As Integer
    Dim As String targetPath = tiko_LocaleUserPath(filename)
    If targetPath = "" Then
        errorText = "Choose a language filename other than english.lang"
        Return 0
    End If
    If newFile <> 0 AndAlso tiko_LocaleCatalogPath(filename) <> "" Then
        errorText = "A language catalog with that filename already exists"
        Return 0
    End If
    Dim As String catalogText = "' Tiko language catalog: " & filename & Chr(13, 10) & _
        "' UTF-16 LE with BOM; semicolon starts an English reference comment." & Chr(13, 10) & _
        "MAXIMUM:" & LTrim(Str(TIKO_LOCALE_ENTRY_COUNT)) & Chr(13, 10)
    For phraseIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
        If tiko_LocalePhraseValid(phrases(phraseIndex)) = 0 Then
            errorText = "Phrases must fit on one line without semicolons and use 2048 bytes or less"
            Return 0
        End If
        Dim As String keyText = Right("00000" & LTrim(Str(phraseIndex)), 5)
        catalogText &= keyText & ":" & phrases(phraseIndex)
        If tiko_EnglishLocale(phraseIndex) <> "" Then catalogText &= "; " & tiko_EnglishLocale(phraseIndex)
        catalogText &= Chr(13, 10)
        If Len(catalogText) > TIKO_LOCALE_TEXT_MAX_BYTES Then
            errorText = "The language catalog exceeds the 256 KiB text limit"
            Return 0
        End If
    Next phraseIndex
    Dim As String fileBytes
    If tiko_EncodingEncodeFileBytes(catalogText, TIKO_FILE_ENCODING_UTF16_BOM, fileBytes, errorText) = 0 Then Return 0
    If Len(fileBytes) > TIKO_LOCALE_FILE_MAX_BYTES Then
        errorText = "The encoded language catalog exceeds the 256 KiB file limit"
        Return 0
    End If
    Dim As String userDirectory = tiko_LocaleUserDirectory()
    If tiko_EnsureSettingsDirectory(userDirectory) = 0 Then
        errorText = "Could not create the user language directory"
        Return 0
    End If
    If tiko_SaveFile(targetPath, fileBytes, errorText) = 0 Then Return 0
    tiko_LanguageRefreshCatalogs
    Return -1
End Function

Private Function tiko_LocaleDeleteCatalog(ByVal filename As String, ByRef errorText As String) As Integer
    Dim As String targetPath = tiko_LocaleUserPath(filename)
    If targetPath = "" OrElse tiko_NativeFileExists(targetPath) = 0 Then
        errorText = "Only a saved user language catalog can be deleted"
        Return 0
    End If
    If Kill(targetPath) <> 0 Then
        errorText = "Could not delete " & filename
        Return 0
    End If
    tiko_LanguageRefreshCatalogs
    Return -1
End Function


Private Function tiko_LocaleNormalizeEllipsis( _
    ByVal text As String _
) As String

    Dim As String normalizedText = LCase(Trim(text))
    Dim As String unicodeEllipsis = _
        Chr(&HE2) & Chr(&H80) & Chr(&HA6)

    If Right(normalizedText, 3) = "..." Then
        normalizedText = Left(normalizedText, Len(normalizedText) - 3)
    Elseif Len(normalizedText) >= 3 AndAlso _
           Right(normalizedText, 3) = unicodeEllipsis Then
        normalizedText = Left(normalizedText, Len(normalizedText) - 3)
    End If

    Return normalizedText

End Function


Private Function tiko_LocalePreserveDialogCue(ByVal sourceText As String, ByVal translatedText As String) As String

    ' A dialog command keeps its ellipsis even when its catalog entry omits it.
    Dim As String unicodeEllipsis = Chr(226, 128, 166)
    If (Right(sourceText, 3) = "..." OrElse Right(sourceText, 3) = unicodeEllipsis) AndAlso _
       Right(translatedText, 3) <> "..." AndAlso Right(translatedText, 3) <> unicodeEllipsis Then _
        translatedText &= "..."
    Return translatedText

End Function

Private Function tiko_LocaleCacheRefresh(ByVal entryIndex As Integer) As Integer

    If entryIndex < 0 OrElse entryIndex >= TIKO_LOCALE_ENTRY_COUNT Then Return 0
    If tiko_LocaleCacheValid(entryIndex) <> 0 AndAlso _
       tiko_LocaleCacheSource(entryIndex) = tiko_EnglishLocale(entryIndex) Then Return -1

    ' Publish only complete strings. A failed allocation uses the uncached path.
    tiko_LocaleCacheIndexDirty = -1
    tiko_LocaleCacheValid(entryIndex) = 0
    Dim As String sourceText = tiko_EnglishLocale(entryIndex)
    If Len(sourceText) <> Len(tiko_EnglishLocale(entryIndex)) Then Return 0
    Dim As String lowerText = LCase(sourceText)
    If Len(lowerText) <> Len(sourceText) Then Return 0
    Dim As Integer firstByte = 1, lastByte = Len(sourceText)
    ' FreeBASIC's default Trim removes ASCII spaces, not arbitrary whitespace.
    While firstByte <= lastByte AndAlso Asc(sourceText, firstByte) = 32
        firstByte += 1
    Wend
    While lastByte >= firstByte AndAlso Asc(sourceText, lastByte) = 32
        lastByte -= 1
    Wend
    Dim As String trimmedText = Trim(sourceText)
    If Len(trimmedText) <> lastByte - firstByte + 1 Then Return 0
    Dim As Integer expectedLength = Len(trimmedText)
    If Right(trimmedText, 3) = "..." OrElse _
       Right(trimmedText, 3) = Chr(226, 128, 166) Then expectedLength -= 3
    Dim As String ellipsisText = tiko_LocaleNormalizeEllipsis(sourceText)
    If Len(ellipsisText) <> expectedLength Then Return 0

    tiko_LocaleCacheSource(entryIndex) = sourceText
    tiko_LocaleCacheLower(entryIndex) = lowerText
    tiko_LocaleCacheEllipsis(entryIndex) = ellipsisText
    If tiko_LocaleCacheSource(entryIndex) <> sourceText OrElse _
       tiko_LocaleCacheLower(entryIndex) <> lowerText OrElse _
       tiko_LocaleCacheEllipsis(entryIndex) <> ellipsisText Then Return 0
    tiko_LocaleCacheValid(entryIndex) = -1
    Return -1

End Function


#include once "tiko_native_locale_index.bi"

Function tiko_TranslateUI(ByVal text As String) As String

    Dim As Integer ambiguousMatch
    Dim As Integer foundCaseInsensitiveMatch
    Dim As String caseInsensitiveTranslation
    Dim As String candidateTranslation
    Dim As String normalizedText
    Dim As String ellipsisNormalizedText

    If text = "" Then Return text
    If tiko_LocaleReadDepth > 0 AndAlso tiko_LocaleIndexValid <> 0 Then Return tiko_LocaleTranslateIndexed(text)
    For entryIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
        If tiko_EnglishLocale(entryIndex) <> "" AndAlso _
           tiko_EnglishLocale(entryIndex) = text Then
            If tiko_SelectedLocale(entryIndex) <> "" Then _
                Return tiko_LocalePreserveDialogCue(text, tiko_SelectedLocale(entryIndex))
            Return text
        End If
    Next entryIndex

    /'
        The native shell uppercases several headings for visual parity. Apply
        a case-insensitive fallback only when every matching catalog entry
        resolves to the same text; otherwise the original phrase is ambiguous.
    '/
    normalizedText = LCase(text)
    For entryIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
        If tiko_EnglishLocale(entryIndex) = "" Then Continue For
        If tiko_LocaleCacheRefresh(entryIndex) <> 0 Then
            If tiko_LocaleCacheLower(entryIndex) <> normalizedText Then Continue For
        Else
            If LCase(tiko_EnglishLocale(entryIndex)) <> normalizedText Then Continue For
        End If

        candidateTranslation = tiko_SelectedLocale(entryIndex)
        If candidateTranslation = "" Then candidateTranslation = text
        If foundCaseInsensitiveMatch = 0 Then
            caseInsensitiveTranslation = candidateTranslation
            foundCaseInsensitiveMatch = -1
        Elseif candidateTranslation <> caseInsensitiveTranslation Then
            ambiguousMatch = -1
        End If
    Next entryIndex

    If foundCaseInsensitiveMatch <> 0 AndAlso ambiguousMatch = 0 Then
        Return tiko_LocalePreserveDialogCue(text, caseInsensitiveTranslation)
    End If

    /'
        Native menu commands commonly add an ellipsis to indicate that a
        dialog follows, while the legacy language catalog stores the same
        command without it. Only accept this punctuation match when all
        matching catalog entries resolve to one translation.
    '/
    ellipsisNormalizedText = tiko_LocaleNormalizeEllipsis(text)
    If ellipsisNormalizedText = "" Then Return text

    foundCaseInsensitiveMatch = 0
    ambiguousMatch = 0
    caseInsensitiveTranslation = ""
    For entryIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
        If tiko_EnglishLocale(entryIndex) = "" Then Continue For
        If tiko_LocaleCacheRefresh(entryIndex) <> 0 Then
            If tiko_LocaleCacheEllipsis(entryIndex) <> ellipsisNormalizedText Then Continue For
        Else
            If tiko_LocaleNormalizeEllipsis(tiko_EnglishLocale(entryIndex)) <> _
               ellipsisNormalizedText Then Continue For
        End If

        candidateTranslation = tiko_SelectedLocale(entryIndex)
        If candidateTranslation = "" Then candidateTranslation = text
        If foundCaseInsensitiveMatch = 0 Then
            caseInsensitiveTranslation = candidateTranslation
            foundCaseInsensitiveMatch = -1
        Elseif candidateTranslation <> caseInsensitiveTranslation Then
            ambiguousMatch = -1
        End If
    Next entryIndex

    If foundCaseInsensitiveMatch <> 0 AndAlso ambiguousMatch = 0 Then _
        Return tiko_LocalePreserveDialogCue(text, caseInsensitiveTranslation)

    Return text

End Function


Private Function tiko_LocaleTemplateCapture( _
    ByRef templateText As Const String, ByRef sourceText As Const String, _
    ByRef valueCount As Integer, ByRef valueZero As String, _
    ByRef valueOne As String, ByRef valueTwo As String _
) As Integer

    Dim As Integer markerPositions(0 To 2)
    Dim As Integer markerIds(0 To 2)
    Dim As Integer markerCount
    Dim As Integer markerPosition
    Dim As Integer sourcePosition
    Dim As Integer sourceMiddleEnd
    Dim As Integer delimiterEnd
    Dim As Integer nextDelimiter
    Dim As Integer tokenId
    Dim As String markerText
    Dim As String prefixText
    Dim As String suffixText
    Dim As String delimiterText
    Dim As String capturedValue

    valueCount = 0
    valueZero = ""
    valueOne = ""
    valueTwo = ""

    /'
        Runtime status messages can contain paths and counts. Catalog patterns
        mark up to three variable fields as {0}, {1}, and {2}. When the fixed
        text between fields is repeated inside a path or filename, leave the
        message in English rather than splitting the user value incorrectly.
    '/
    For tokenIndex As Integer = 0 To 2
        Select Case tokenIndex
        Case 0: markerText = "{0}"
        Case 1: markerText = "{1}"
        Case Else: markerText = "{2}"
        End Select

        markerPosition = InStr(templateText, markerText)
        If markerPosition = 0 Then Continue For
        If InStr( _
            markerPosition + Len(markerText), templateText, markerText _
        ) <> 0 Then Return 0

        markerPositions(markerCount) = markerPosition
        markerIds(markerCount) = tokenIndex
        markerCount += 1
    Next tokenIndex

    If markerCount < 1 Then Return 0
    For firstIndex As Integer = 0 To markerCount - 2
        For secondIndex As Integer = firstIndex + 1 To markerCount - 1
            If markerPositions(firstIndex) > markerPositions(secondIndex) Then
                Swap markerPositions(firstIndex), markerPositions(secondIndex)
                Swap markerIds(firstIndex), markerIds(secondIndex)
            End If
        Next secondIndex
    Next firstIndex

    For tokenIndex As Integer = 0 To markerCount - 1
        If markerIds(tokenIndex) <> tokenIndex Then Return 0
    Next tokenIndex

    prefixText = Left(templateText, markerPositions(0) - 1)
    suffixText = Mid(templateText, markerPositions(markerCount - 1) + 3)
    If Len(sourceText) < Len(prefixText) + Len(suffixText) Then Return 0
    If Left(sourceText, Len(prefixText)) <> prefixText Then Return 0
    If suffixText <> "" AndAlso _
       Right(sourceText, Len(suffixText)) <> suffixText Then Return 0

    sourcePosition = Len(prefixText) + 1
    sourceMiddleEnd = Len(sourceText) - Len(suffixText)
    For markerIndex As Integer = 0 To markerCount - 2
        delimiterText = Mid( _
            templateText, markerPositions(markerIndex) + 3, _
            markerPositions(markerIndex + 1) - _
                markerPositions(markerIndex) - 3 _
        )
        If delimiterText = "" Then Return 0

        markerPosition = InStr(sourcePosition, sourceText, delimiterText)
        If markerPosition = 0 Then Return 0
        delimiterEnd = markerPosition + Len(delimiterText) - 1
        If delimiterEnd > sourceMiddleEnd Then Return 0

        nextDelimiter = InStr( _
            delimiterEnd + 1, sourceText, delimiterText _
        )
        If nextDelimiter <> 0 AndAlso _
           nextDelimiter + Len(delimiterText) - 1 <= sourceMiddleEnd Then _
            Return 0

        capturedValue = Mid( _
            sourceText, sourcePosition, markerPosition - sourcePosition _
        )
        Select Case markerIds(markerIndex)
        Case 0: valueZero = capturedValue
        Case 1: valueOne = capturedValue
        Case 2: valueTwo = capturedValue
        End Select
        sourcePosition = delimiterEnd + 1
    Next markerIndex

    capturedValue = Mid( _
        sourceText, sourcePosition, sourceMiddleEnd - sourcePosition + 1 _
    )
    Select Case markerIds(markerCount - 1)
    Case 0: valueZero = capturedValue
    Case 1: valueOne = capturedValue
    Case 2: valueTwo = capturedValue
    End Select

    valueCount = markerCount
    Return -1

End Function


Private Function tiko_LocaleTemplateRender( _
    ByRef templateText As Const String, ByVal valueCount As Integer, _
    ByRef valueZero As Const String, ByRef valueOne As Const String, _
    ByRef valueTwo As Const String, ByRef renderedText As String _
) As Integer

    Dim As Integer markerPosition
    Dim As Integer characterPosition = 1
    Dim As String markerText

    renderedText = ""
    For tokenIndex As Integer = 0 To 2
        Select Case tokenIndex
        Case 0: markerText = "{0}"
        Case 1: markerText = "{1}"
        Case Else: markerText = "{2}"
        End Select
        markerPosition = InStr(templateText, markerText)
        If tokenIndex < valueCount Then
            If markerPosition = 0 OrElse _
               InStr(markerPosition + 3, templateText, markerText) <> 0 Then _
                Return 0
        Elseif markerPosition <> 0 Then
            Return 0
        End If
    Next tokenIndex

    While characterPosition <= Len(templateText)
        If Mid(templateText, characterPosition, 3) = "{0}" Then
            renderedText &= valueZero
            characterPosition += 3
        Elseif Mid(templateText, characterPosition, 3) = "{1}" Then
            renderedText &= valueOne
            characterPosition += 3
        Elseif Mid(templateText, characterPosition, 3) = "{2}" Then
            renderedText &= valueTwo
            characterPosition += 3
        Else
            renderedText &= Mid(templateText, characterPosition, 1)
            characterPosition += 1
        End If
    Wend

    Return -1

End Function


Function tiko_TranslateStatus(ByVal text As String) As String

    Dim As Integer valueCount
    Dim As Integer patternSpecificity
    Dim As Integer bestSpecificity = -1
    Dim As Integer foundPattern
    Dim As Integer ambiguousPattern
    Dim As String exactTranslation = tiko_TranslateUI(text)
    Dim As String valueZero
    Dim As String valueOne
    Dim As String valueTwo
    Dim As String candidatePattern
    Dim As String candidateTranslation
    Dim As String renderedTranslation
    Dim As String bestTranslation

    If exactTranslation <> text Then Return exactTranslation

    For entryIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
        candidatePattern = tiko_EnglishLocale(entryIndex)
        If candidatePattern = "" OrElse _
           tiko_LocaleTemplateCapture( _
               candidatePattern, text, valueCount, valueZero, _
               valueOne, valueTwo _
           ) = 0 Then Continue For

        candidateTranslation = tiko_SelectedLocale(entryIndex)
        If candidateTranslation = "" Then candidateTranslation = candidatePattern
        If tiko_LocaleTemplateRender( _
            candidateTranslation, valueCount, valueZero, valueOne, _
            valueTwo, renderedTranslation _
        ) = 0 Then Continue For

        patternSpecificity = Len(candidatePattern) - (valueCount * 3)
        If patternSpecificity > bestSpecificity Then
            bestSpecificity = patternSpecificity
            bestTranslation = renderedTranslation
            foundPattern = -1
            ambiguousPattern = 0
        Elseif patternSpecificity = bestSpecificity AndAlso _
               renderedTranslation <> bestTranslation Then
            ambiguousPattern = -1
        End If
    Next entryIndex

    If foundPattern <> 0 AndAlso ambiguousPattern = 0 Then _
        Return bestTranslation
    Return text

End Function


Function tiko_TranslateUIKey( _
    ByVal text As String, ByVal localeKey As Integer _
) As String

    If localeKey < 0 OrElse localeKey >= TIKO_LOCALE_ENTRY_COUNT Then _
        Return text
    If tiko_SelectedLocale(localeKey) <> "" Then _
        Return tiko_SelectedLocale(localeKey)
    Return text

End Function


Sub tiko_LocalizationInit()

    Dim As String fontDirectory = tiko_LocaleJoinPath( _
        tiko_LocaleJoinPath(ExePath(), "assets"), "fonts" _
    )

    ' Use bundled desktop-size UI glyphs on every target. The backend retains
    ' its embedded faces if an optional pack is absent or invalid.
    backend_LoadFontPack(BACKEND_FONT_DEFAULT, tiko_LocaleJoinPath(fontDirectory, "noto_sans_ui.ogf"))
    backend_LoadFontPack(BACKEND_FONT_ARIAL_12_BOLD, tiko_LocaleJoinPath(fontDirectory, "noto_sans_ui_bold.ogf"))

    backend_LoadFontPack( _
        BACKEND_FONT_CASCADIA_MONO, _
        tiko_LocaleJoinPath(fontDirectory, "cascadia_mono.ogf") _
    )
    backend_LoadFontPack( _
        BACKEND_FONT_CASCADIA_MONO_9, _
        tiko_LocaleJoinPath(fontDirectory, "cascadia_mono_9.ogf") _
    )
    backend_LoadFontPack( _
        BACKEND_FONT_UNICODE_FALLBACK, _
        tiko_LocaleJoinPath(fontDirectory, "noto_sans_cjk_sc.ogf") _
    )
    backend_LoadFontPack( _
        BACKEND_FONT_TERMINAL, _
        tiko_LocaleJoinPath(fontDirectory, "terminal_spleen_8x16.ogf") _
    )

    tiko_locale_font_init_pointers()
    tiko_locale_font_init_unicode_pointers()
    backend_SetUnicodeGlyphs( _
        @tiko_locale_font_unicode_codepoints(0), _
        @tiko_locale_font_unicode_glyphs(0), _
        tiko_locale_font_unicode_glyph_count _
    )

    If tiko_LanguageFilenameIsValid(tiko_LanguageFile) = 0 Then _
        tiko_LanguageFile = "english.lang"

    tiko_LocaleLoadCatalog( _
        "english.lang", tiko_EnglishLocale() _
    )
    If tiko_LocaleLoadCatalog( _
        tiko_LanguageFile, tiko_SelectedLocale() _
    ) = 0 Then
        For entryIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
            tiko_SelectedLocale(entryIndex) = tiko_EnglishLocale(entryIndex)
        Next entryIndex
        tiko_LanguageFile = "english.lang"
    End If

    ' Prepare the bounded index during startup rather than the first click.
    If tiko_LocaleBeginRead() <> 0 Then tiko_LocaleEndRead()

End Sub

' end of tiko_native_localization.bi
