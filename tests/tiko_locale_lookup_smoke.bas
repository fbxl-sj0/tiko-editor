/'
    Project: Tiko Native Localization Tests
    File: tiko_locale_lookup_smoke.bas
    Purpose: Compare cached lookups with the original translation rules.
    Responsibilities: Exercise shipped phrases, ambiguity and direct mutations.
    This file does not create windows, modify catalogs or write user settings.
'/
#lang "fb"
#define TIKO_NO_MAIN
#define TIKO_TEST_SETTINGS
#include once "../src/tiko.bas"
#include once "../src/omaGUI-main/tests/test_harness.bi"

Private Function localeLookup_Reference(ByVal text As String) As String

    Dim As Integer ambiguousMatch
    Dim As Integer foundCaseInsensitiveMatch
    Dim As String caseInsensitiveTranslation
    Dim As String candidateTranslation
    Dim As String normalizedText
    Dim As String ellipsisNormalizedText

    If text = "" Then Return text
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
        If tiko_EnglishLocale(entryIndex) = "" OrElse _
           LCase(tiko_EnglishLocale(entryIndex)) <> normalizedText Then _
            Continue For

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
        If tiko_EnglishLocale(entryIndex) = "" OrElse _
           tiko_LocaleNormalizeEllipsis( _
               tiko_EnglishLocale(entryIndex) _
           ) <> ellipsisNormalizedText Then Continue For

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

Private Sub localeLookup_Check(ByVal phrase As String)
    Dim As String expectedText = localeLookup_Reference(phrase)
    AssertTrue(tiko_TranslateUI(phrase) = expectedText, "lookup agrees: " & phrase)
    AssertTrue(tiko_TranslateUI(phrase) = expectedText, "warm lookup agrees: " & phrase)
    Dim As Integer readStarted = tiko_LocaleBeginRead()
    AssertTrue(readStarted <> 0, "begin indexed read: " & phrase)
    If readStarted <> 0 Then
        AssertTrue(tiko_TranslateUI(phrase) = expectedText, "indexed lookup agrees: " & phrase)
        AssertTrue(tiko_LocaleEndRead() <> 0, "end indexed read: " & phrase)
    End If
End Sub

test_Section "shipped English catalog"
AssertTrue(tiko_LocaleLoadCatalog("english.lang", tiko_EnglishLocale()) <> 0, "load real shipped English")
For entryIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
    tiko_SelectedLocale(entryIndex) = tiko_EnglishLocale(entryIndex)
Next entryIndex
Dim As String phrases(0 To 11) = {"EXPLORER", "Function List", "Bookmarks", "Open...", _
    "Save As...", "FILE", "Exit", "Preferences...", "New", "Find...", "OK", "unknown caption"}
For phraseIndex As Integer = 0 To 11
    localeLookup_Check phrases(phraseIndex)
Next phraseIndex

test_Section "mutable catalogs and ambiguity"
For entryIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
    tiko_EnglishLocale(entryIndex) = ""
    tiko_SelectedLocale(entryIndex) = ""
Next entryIndex
tiko_EnglishLocale(0) = "Open"
tiko_SelectedLocale(0) = "ouvrir"
localeLookup_Check "OPEN"
localeLookup_Check "Open..."
localeLookup_Check "open" & Chr(226, 128, 166)
tiko_SelectedLocale(0) = "abrir"
localeLookup_Check "OPEN"
AssertTrue(tiko_TranslateUI("Open...") = "abrir...", "selected translation changes immediately")
tiko_EnglishLocale(0) = "Save"
localeLookup_Check "OPEN"
localeLookup_Check "SAVE"
AssertTrue(tiko_TranslateUI("SAVE") = "abrir", "same-length source mutation refreshes cache")
tiko_EnglishLocale(1) = "SAVE"
tiko_SelectedLocale(1) = "guardar"
localeLookup_Check "save"
localeLookup_Check "SAVE"
AssertTrue(tiko_TranslateUI("save") = "save", "conflicting case matches remain ambiguous")
tiko_SelectedLocale(1) = "abrir"
localeLookup_Check "save"
tiko_EnglishLocale(1) = " Save... "
tiko_SelectedLocale(1) = "guardar"
localeLookup_Check "save..."
localeLookup_Check "Save" & Chr(226, 128, 166)
tiko_EnglishLocale(0) = ""
localeLookup_Check "SAVE"
tiko_EnglishLocale(0) = "Save"
tiko_SelectedLocale(0) = ""
localeLookup_Check "SAVE"
localeLookup_Check ""
localeLookup_Check "..."
localeLookup_Check "   "
test_Section "bounded read scopes and index refresh"
AssertTrue(tiko_LocaleEndRead() = 0, "unmatched end is declined")
tiko_EnglishLocale(0) = "Beta"
tiko_SelectedLocale(0) = "first"
tiko_EnglishLocale(1) = "Beta"
tiko_SelectedLocale(1) = "second"
localeLookup_Check "Beta"
AssertTrue(tiko_LocaleBeginRead() <> 0, "open outer read scope")
AssertTrue(tiko_LocaleBeginRead() <> 0, "open nested read scope")
tiko_SelectedLocale(0) = "live"
AssertTrue(tiko_TranslateUI("Beta") = "live", "selected translations remain live inside a scope")
AssertTrue(tiko_LocaleEndRead() <> 0 AndAlso tiko_LocaleReadDepth = 1, "nested end retains the outer read")
AssertTrue(tiko_LocaleEndRead() <> 0 AndAlso tiko_LocaleReadDepth = 0, "outer end restores legacy lookup")
' Refresh normalization through the legacy path before beginning another read.
' The index must notice those changed cache strings as well as direct writes.
tiko_EnglishLocale(0) = "Zeta"
localeLookup_Check "ZETA"
localeLookup_Check "Beta"
tiko_EnglishLocale(1) = ""
localeLookup_Check "Beta"
localeLookup_Check "Zeta..."
For depth As Integer = 1 To TIKO_LOCALE_MAX_READ_DEPTH
    If tiko_LocaleBeginRead() = 0 Then End 2
Next depth
AssertTrue(tiko_LocaleBeginRead() = 0 AndAlso tiko_LocaleReadDepth = TIKO_LOCALE_MAX_READ_DEPTH, "read depth overflow leaves existing scopes intact")
For depth As Integer = 1 To TIKO_LOCALE_MAX_READ_DEPTH
    If tiko_LocaleEndRead() = 0 Then End 2
Next depth
AssertTrue(tiko_LocaleReadDepth = 0 AndAlso tiko_LocaleEndRead() = 0, "all nested scopes balance without underflow")

test_Section "full bounded catalog"
For entryIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
    ' Reverse source order exercises every sort heap and the search endpoints.
    tiko_EnglishLocale(entryIndex) = "Phrase " & Str(TIKO_LOCALE_ENTRY_COUNT - entryIndex)
    tiko_SelectedLocale(entryIndex) = "Translation " & Str(entryIndex)
Next entryIndex
localeLookup_Check "Phrase 1"
localeLookup_Check "Phrase 1000"
localeLookup_Check "PHRASE 500"
localeLookup_Check "Phrase 501..."
localeLookup_Check "Missing"
AssertTrue(tiko_LocaleIndexCount = TIKO_LOCALE_ENTRY_COUNT, "all catalog entries fit the fixed index")
For entryIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
    tiko_EnglishLocale(entryIndex) = "duplicate"
    tiko_SelectedLocale(entryIndex) = "same"
Next entryIndex
localeLookup_Check "duplicate"
localeLookup_Check "DUPLICATE"
tiko_SelectedLocale(TIKO_LOCALE_ENTRY_COUNT - 1) = "different"
localeLookup_Check "DUPLICATE..."
For entryIndex As Integer = 0 To TIKO_LOCALE_ENTRY_COUNT - 1
    tiko_EnglishLocale(entryIndex) = ""
    tiko_SelectedLocale(entryIndex) = ""
Next entryIndex
localeLookup_Check "Missing"
AssertTrue(tiko_LocaleIndexCount = 0, "cleared catalogs publish an empty index")

test_Summary
/' end of tiko_locale_lookup_smoke.bas '/
