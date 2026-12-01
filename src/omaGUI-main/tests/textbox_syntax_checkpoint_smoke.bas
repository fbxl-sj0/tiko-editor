/'
    Project: omaGUI Tests
    File: textbox_syntax_checkpoint_smoke.bas
    Purpose: Verify cached FreeBASIC comment state for large editor documents.
    Responsibilities: Compare cached and full syntax paints, measure prefix
        work, and check suffix invalidation after a block-comment edit.
    Targets:

        The FreeBASIC compiler and host selected by the omaGUI smoke-test suite.

    This file intentionally does NOT contain: IDE behavior or network timing.
'/

#lang "fb"
#define OMAGUI_PORTABLE_ONLY
#define OMAGUI_IMPLEMENTATION
#define OMAGUI_PROFILE_SYNTAX_CACHE
#include once "omaGUI.bi"
#include once "crt/string.bi"

Private Const SYNTAX_CACHE_SMOKE_WIDTH As Integer = 320
Private Const SYNTAX_CACHE_SMOKE_HEIGHT As Integer = 200
Private Const SYNTAX_CACHE_SMOKE_LINE_COUNT As Integer = 10000
Private Const SYNTAX_CACHE_SMOKE_LINE_BYTES As Integer = 8
Private Const SYNTAX_CACHE_SMOKE_TARGET_LINE As Integer = 9000
Private Const SYNTAX_CACHE_SMOKE_OPEN_LINE As Integer = 4000
Private Const SYNTAX_CACHE_SMOKE_CLOSE_LINE As Integer = 8000
Private Const SYNTAX_CACHE_SMOKE_BACKGROUND As ULong = RGB(23, 31, 39)

Private Sub Fail(ByRef messageText As Const String)
    gui_ResetForTest
    backend_Exit
    Print "textbox syntax checkpoint smoke failed: "; messageText
    End 1
End Sub

Private Sub RenderToImage(ByVal image As Any Ptr)
    ScreenLock
    backend_ResetClip
    backend_Clear SYNTAX_CACHE_SMOKE_BACKGROUND
    gui_SynchronizeLayout
    gui_RenderAllResolved
    ScreenUnlock 1, 0
    Get (0, 0)-(SYNTAX_CACHE_SMOKE_WIDTH - 1, _
        SYNTAX_CACHE_SMOKE_HEIGHT - 1), image
End Sub

Private Function ImagesMatch( _
    ByVal firstImage As Any Ptr, ByVal secondImage As Any Ptr _
) As Integer
    Dim As Integer imageWidth, imageHeight, bytesPerPixel, pitch
    Dim As Any Ptr firstPixels, secondPixels
    If ImageInfo( _
        firstImage, imageWidth, imageHeight, bytesPerPixel, pitch, firstPixels _
    ) <> 0 Then Return 0
    If ImageInfo( _
        secondImage, imageWidth, imageHeight, bytesPerPixel, pitch, secondPixels _
    ) <> 0 Then Return 0
    If imageWidth <> SYNTAX_CACHE_SMOKE_WIDTH OrElse _
       imageHeight <> SYNTAX_CACHE_SMOKE_HEIGHT OrElse _
       bytesPerPixel < 1 OrElse bytesPerPixel > 4 OrElse _
       pitch < imageWidth * bytesPerPixel Then Return 0
    Return IIf(memcmp( _
        firstPixels, secondPixels, pitch * imageHeight _
    ) = 0, -1, 0)
End Function

backend_Init SYNTAX_CACHE_SMOKE_WIDTH, SYNTAX_CACHE_SMOKE_HEIGHT, _
    BACKEND_HEADLESS_DRAWABLE, 0, BACKEND_COLOR_DEPTH_TRUE_COLOR
gui_Init

Dim As String document = Space( _
    SYNTAX_CACHE_SMOKE_LINE_COUNT * SYNTAX_CACHE_SMOKE_LINE_BYTES _
)
If Len(document) <> _
   SYNTAX_CACHE_SMOKE_LINE_COUNT * SYNTAX_CACHE_SMOKE_LINE_BYTES Then _
    Fail "source allocation"

For lineNumber As Integer = 0 To SYNTAX_CACHE_SMOKE_LINE_COUNT - 1
    Dim As Integer lineStart = _
        lineNumber * SYNTAX_CACHE_SMOKE_LINE_BYTES
    document[lineStart] = Asc("P")
    document[lineStart + 1] = Asc("R")
    document[lineStart + 2] = Asc("I")
    document[lineStart + 3] = Asc("N")
    document[lineStart + 4] = Asc("T")
    document[lineStart + 5] = Asc(" ")
    document[lineStart + 6] = Asc("0")
    document[lineStart + 7] = 10
Next lineNumber

Dim As Integer openPosition = _
    SYNTAX_CACHE_SMOKE_OPEN_LINE * SYNTAX_CACHE_SMOKE_LINE_BYTES
Dim As Integer closePosition = _
    SYNTAX_CACHE_SMOKE_CLOSE_LINE * SYNTAX_CACHE_SMOKE_LINE_BYTES
' Keep the scanner inside a malformed string across lines. The fake block
' opener inside it must not poison checkpoints before the real comment.
document[1000 * SYNTAX_CACHE_SMOKE_LINE_BYTES + 6] = Asc(Chr(34))
document[1500 * SYNTAX_CACHE_SMOKE_LINE_BYTES] = Asc("/")
document[1500 * SYNTAX_CACHE_SMOKE_LINE_BYTES + 1] = Asc("'")
document[2000 * SYNTAX_CACHE_SMOKE_LINE_BYTES] = Asc(Chr(34))
document[openPosition] = Asc("/")
document[openPosition + 1] = Asc("'")
document[closePosition] = Asc("'")
document[closePosition + 1] = Asc("/")

Dim As Widget Ptr editor = textbox_Create( _
    "syntax_checkpoint_editor", document, 8, 8, 304, 184, _
    -1, 0, TEXTBOX_SCROLLBAR_ALWAYS _
)
If editor = 0 Then Fail "editor allocation"
gui_AddWidget editor
If textbox_SetSyntaxMode(editor, TEXTBOX_SYNTAX_FREEBASIC) = 0 Then _
    Fail "FreeBASIC syntax mode"
If textbox_SetSyntaxSemanticLookup(editor, 0) = 0 Then _
    Fail "semantic lookup setting"
Dim As TextBoxData Ptr editorData = Cast(TextBoxData Ptr, editor->data)
If editorData = 0 Then Fail "TextBox data"
editorData->caret_visible = 0
If textbox_SetCursorPosition( _
    editor, SYNTAX_CACHE_SMOKE_TARGET_LINE * _
        SYNTAX_CACHE_SMOKE_LINE_BYTES + 3 _
) = 0 Then Fail "deep caret placement"
gui_SetFocus editor

Dim As Integer cachedCheckpointCount
For checkpointIndex As Integer = 0 To editorData->metrics_row_count - 1
    If editorData->metrics_row_comment_valid(checkpointIndex) <> 0 Then
        Dim As Integer expectedCommentState = IIf( _
            editorData->metrics_row_position(checkpointIndex) > openPosition AndAlso _
            editorData->metrics_row_position(checkpointIndex) <= closePosition, _
            1, 0 _
        )
        If editorData->metrics_row_comment_state(checkpointIndex) <> _
           expectedCommentState Then Fail "initial checkpoint comment state"
        cachedCheckpointCount += 1
    End If
Next checkpointIndex
If cachedCheckpointCount < 30 Then Fail "incomplete initial checkpoints"

Dim As Any Ptr cachedImage = ImageCreate( _
    SYNTAX_CACHE_SMOKE_WIDTH, SYNTAX_CACHE_SMOKE_HEIGHT, 0, 32 _
)
Dim As Any Ptr fullScanImage = ImageCreate( _
    SYNTAX_CACHE_SMOKE_WIDTH, SYNTAX_CACHE_SMOKE_HEIGHT, 0, 32 _
)
If cachedImage = 0 OrElse fullScanImage = 0 Then _
    Fail "framebuffer image allocation"

textbox_ProfileUseCommentCheckpoints = -1
textbox_ProfileFreeBasicScanBytes = 0
RenderToImage cachedImage
Dim As ULongInt cachedScanBytes = textbox_ProfileFreeBasicScanBytes

textbox_ProfileUseCommentCheckpoints = 0
textbox_ProfileFreeBasicScanBytes = 0
RenderToImage fullScanImage
Dim As ULongInt fullScanBytes = textbox_ProfileFreeBasicScanBytes
If cachedScanBytes * 8 >= fullScanBytes Then _
    Fail "deep repaint did not use a nearby checkpoint"
If ImagesMatch(cachedImage, fullScanImage) = 0 Then _
    Fail "cached initial paint differs from full syntax scan"
Print "initial syntax scan bytes: cached "; cachedScanBytes; ", full "; fullScanBytes

' Removing the close delimiter changes syntax after this row but not before it.
textbox_ProfileUseCommentCheckpoints = -1
If textbox_SetSelectionRange(editor, closePosition, 2) = 0 OrElse _
   textbox_InsertAtSelection(editor, "  ") = 0 Then _
    Fail "same-line block-comment edit"
If textbox_SetCursorPosition( _
    editor, SYNTAX_CACHE_SMOKE_TARGET_LINE * _
        SYNTAX_CACHE_SMOKE_LINE_BYTES + 3 _
) = 0 Then Fail "caret restore after comment edit"
textbox_ProfileFreeBasicScanBytes = 0
RenderToImage cachedImage
cachedScanBytes = textbox_ProfileFreeBasicScanBytes

Dim As Integer latestCheckpointPosition = -1
Dim As Integer latestCheckpointState = -1
For checkpointIndex As Integer = 0 To editorData->metrics_row_count - 1
    If editorData->metrics_row_comment_valid(checkpointIndex) <> 0 AndAlso _
       editorData->metrics_row_position(checkpointIndex) <= _
           SYNTAX_CACHE_SMOKE_TARGET_LINE * SYNTAX_CACHE_SMOKE_LINE_BYTES AndAlso _
       editorData->metrics_row_position(checkpointIndex) > latestCheckpointPosition Then
        latestCheckpointPosition = editorData->metrics_row_position(checkpointIndex)
        latestCheckpointState = _
            editorData->metrics_row_comment_state(checkpointIndex)
    End If
Next checkpointIndex
If latestCheckpointPosition <= closePosition OrElse _
   latestCheckpointState <> 1 Then _
    Fail "edited comment checkpoint suffix was not rebuilt"

textbox_ProfileUseCommentCheckpoints = 0
textbox_ProfileFreeBasicScanBytes = 0
RenderToImage fullScanImage
fullScanBytes = textbox_ProfileFreeBasicScanBytes
If cachedScanBytes * 2 >= fullScanBytes Then _
    Fail "edited repaint did not resume before the changed suffix"
If ImagesMatch(cachedImage, fullScanImage) = 0 Then _
    Fail "cached edited paint differs from full syntax scan"
Print "edited syntax scan bytes: cached "; cachedScanBytes; ", full "; fullScanBytes

ImageDestroy cachedImage
ImageDestroy fullScanImage
gui_ResetForTest
backend_Exit
Print "textbox_syntax_checkpoint_smoke: PASS (equivalent syntax, bounded prefix scans)"
/' end of textbox_syntax_checkpoint_smoke.bas '/
