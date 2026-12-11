/'
    Project: Tiko Editor
    -------------------

    File: tiko.bas

    Purpose:

        Provide the native FreeBASIC application entry point for Tiko.

    Responsibilities:

        - compose the editor interface from omaGUI widgets
        - manage a bounded set of open source documents
        - load and save source files through the FreeBASIC runtime
        - build and run source through the configured FreeBASIC compiler
        - provide FreeBASIC syntax colors and editor keyboard commands

    This file intentionally does NOT contain:

        - omaGUI widget or platform backend implementation
        - Windows API, Afx, Scintilla, or COM dependencies
        - compiler parsing or debugger implementation

    Tiko Editor is Copyright (C) 2016-2026 Paul Squires,
    PlanetSquires Software. It is distributed under the GNU GPLv3 or later.
'/

#lang "fb"

#If Defined(__FB_WINCE__)
#include once "win/shellapi.bi"
#EndIf

#If Defined(__FB_ANDROID__)
Declare Function fb_android_run_shared_program CDecl _
    Alias "fb_android_run_shared_program" ( _
        ByVal programPath As ZString Ptr, ByVal showConsole As Integer _
    ) As Integer
Declare Function fb_android_export_program_apk CDecl _
    Alias "fb_android_export_program_apk" ( _
        ByVal templateAsset As ZString Ptr, _
        ByVal outputPath As ZString Ptr, _
        ByVal armLibrary As ZString Ptr, _
        ByVal arm64Library As ZString Ptr, _
        ByVal x86Library As ZString Ptr _
    ) As Integer
Private Declare Function tiko_RunAbsolutePath( _
    ByVal filename As String _
) As String
#EndIf

#If Defined(__FB_WIN32__) And Not Defined(TIKO_NO_MAIN)
#cmdline "-s gui"
#EndIf

#define OMAGUI_IMPLEMENTATION
#include once "omaGUI.bi"
#include once "tiko_icon_font.bi"
#include once "tiko_native_locale_font.bi"

' -------------------------------------------------------------------------
' Application limits and command state
' -------------------------------------------------------------------------

#If Defined(__FB_AMIGA__)
' AGA's Super72 mode provides a readable 800x600 editor screen.
Const TIKO_INITIAL_WIDTH As Integer = 800
Const TIKO_INITIAL_HEIGHT As Integer = 600
#ElseIf Defined(__FB_WINCE__)
' WinCE devices commonly provide a VGA display; keep the editor viewport usable.
Const TIKO_INITIAL_WIDTH As Integer = 640
Const TIKO_INITIAL_HEIGHT As Integer = 480
#ElseIf Defined(__FB_RISCOS__)
' Stay within a common RISC OS desktop mode while keeping Tiko's main layout.
Const TIKO_INITIAL_WIDTH As Integer = 800
Const TIKO_INITIAL_HEIGHT As Integer = 600
#ElseIf Defined(__FB_DOS__)
' Use a standard VESA mode; DOS has no arbitrary-sized desktop windows.
Const TIKO_INITIAL_WIDTH As Integer = 1024
Const TIKO_INITIAL_HEIGHT As Integer = 768
#Else
Const TIKO_INITIAL_WIDTH As Integer = 1280
Const TIKO_INITIAL_HEIGHT As Integer = 800
#EndIf
' Keep the native version in sync with APPVERSION in the Windows source.
Const TIKO_NATIVE_VERSION As String = "1.3.2"
Const TIKO_MINIMUM_WIDTH As Integer = 640
Const TIKO_MINIMUM_HEIGHT As Integer = 480
' Legacy frmOptionsGeneral compact sizes are retained for native parity.
Const TIKO_MENU_HEIGHT_NORMAL As Integer = 30
Const TIKO_MENU_HEIGHT_COMPACT As Integer = 28
Const TIKO_MENU_ITEM_HEIGHT_NORMAL As Integer = 24
Const TIKO_MENU_ITEM_HEIGHT_COMPACT As Integer = 20
Const TIKO_EXPLORER_ROW_HEIGHT_NORMAL As Integer = 22
Const TIKO_EXPLORER_ROW_HEIGHT_COMPACT As Integer = 19
Const TIKO_PANEL_TOOLBAR_HEIGHT As Integer = 40
' The panel tools and document tabs occupy the same row in the Win32 shell.
Const TIKO_TAB_HEIGHT As Integer = TIKO_PANEL_TOOLBAR_HEIGHT
Const TIKO_STATUS_HEIGHT As Integer = 24
Const TIKO_BUILD_RESULT_NONE As Integer = 0
Const TIKO_BUILD_RESULT_SUCCESS As Integer = 1
Const TIKO_BUILD_RESULT_FAILURE As Integer = 2
Const TIKO_SPLIT_DIVIDER_SIZE As Integer = 2
' Keep a visible editor, gutter, and scrollbar on each side of a split.
Const TIKO_SPLIT_MIN_PANE_EXTENT As Integer = 48
' omaGUI reports the right mouse button in bit 1 of its button mask.
Const TIKO_MOUSE_BUTTON_RIGHT As Integer = 2
Const TIKO_OUTPUT_HEIGHT As Integer = 128
Const TIKO_OUTPUT_HEADER_HEIGHT As Integer = 36
Const TIKO_OUTPUT_PAGE_TODO As Integer = 3
Const TIKO_OUTPUT_PAGE_NOTES As Integer = 4
Const TIKO_KEYWORD_CASE_LOWER As Integer = 0
Const TIKO_KEYWORD_CASE_UPPER As Integer = 1
Const TIKO_KEYWORD_CASE_MIXED As Integer = 2
Const TIKO_KEYWORD_CASE_ORIGINAL As Integer = 3
Const TIKO_FIND_BAR_HEIGHT As Integer = 38
Const TIKO_SIDEBAR_WIDTH As Integer = 250
Const TIKO_MENU_COUNT As Integer = 8
Const TIKO_CONTEXT_MENU_INDEX As Integer = TIKO_MENU_COUNT
Const TIKO_MAX_DOCUMENTS As Integer = 256
' Bound incoming paths independently of the larger source-file limits.
Const TIKO_MAX_STARTUP_ARGUMENT_BYTES As Integer = 4096
Const TIKO_MAX_EXPLORER_CATEGORIES As Integer = 32
Const TIKO_MAX_SOURCE_BYTES As Integer = 2097152
Const TIKO_MAX_SOURCE_FILE_BYTES As Integer = 4194304
' Windows-1252 bytes may expand to three UTF-8 bytes during disk search.
Const TIKO_MAX_DECODED_SOURCE_FILE_BYTES As Integer = _
    TIKO_MAX_SOURCE_FILE_BYTES * 3
Const TIKO_MAX_OUTPUT_BYTES As Integer = 131072
Const TIKO_MAX_PROJECT_BYTES As Integer = 4194304
Const TIKO_MAX_SESSION_BYTES As Integer = 4194304
' Includes the three editable keyword lists as well as native build/tool settings.
Const TIKO_MAX_NATIVE_SETTINGS_BYTES As Integer = 524288
' The three user keyword lists each retain the legacy 100 KiB edit limit.
Const TIKO_KEYWORD_LIST_COUNT As Integer = 3
Const TIKO_KEYWORD_LIST_MAX_BYTES As Integer = 102400
' A term longer than this cannot match Tiko's bounded source token scan.
Const TIKO_KEYWORD_TERM_MAX_BYTES As Integer = 256
Const TIKO_MAX_PROJECT_OPTION_BYTES As Integer = 4096
Const TIKO_MAX_COMPILER_INCLUDE_PATHS_BYTES As Integer = 4096
Const TIKO_MAX_SHELL_COMMAND_BYTES As Integer = 30000
Const TIKO_DOS_COMMAND_TAIL_LIMIT As Integer = 120
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
' The AROS package smoke uses a 1 MiB CLI stack before starting FreeBASIC.
Const TIKO_AMIGADOS_CLI_STACK_BYTES As Integer = 1048576
' Let compiler failures reach the build script's exit-status writer.
Const TIKO_AMIGADOS_FAIL_LEVEL As Integer = 2147483647
#EndIf
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__) Or Defined(__FB_RISCOS__)
' A compiler should finish within five minutes on the supported guest systems.
Const TIKO_NATIVE_BUILD_TIMEOUT_SECONDS As Double = 300
#EndIf
Const TIKO_DEBUGGER_OUTPUT_LIMIT As Integer = 65536
Const TIKO_DEBUGGER_LOG_LIMIT As Integer = 4194304
Const TIKO_DEBUGGER_READ_CHUNK As Integer = 32768
Const TIKO_DEBUGGER_START_TIMEOUT_FRAMES As Integer = 600
Const TIKO_DEBUGGER_VARIABLE_LIMIT As Integer = 1024
Const TIKO_RECENT_SESSION_COUNT As Integer = 10
Const TIKO_RECENT_PATH_COUNT As Integer = 10
Const TIKO_TEMP_PATH_ATTEMPTS As Integer = 32
Const TIKO_MAX_BOOKMARKS As Integer = 64
Const TIKO_MAX_BREAKPOINTS As Integer = 256
Const TIKO_MAX_FOLD_POINTS As Integer = 256
' The legacy fold margin is 16 pixels wide.
Const TIKO_FOLD_GUTTER_WIDTH As Integer = 16
' Allow one file row for each document plus 4096 procedure rows.
Const TIKO_MAX_FUNCTIONS As Integer = TIKO_MAX_DOCUMENTS + 4096
Const TIKO_MAX_BUILD_PROFILES As Integer = 16
Const TIKO_BUILD_PROFILE_NAME_LIMIT As Integer = 128
Const TIKO_BUILD_PROFILE_ID_LIMIT As Integer = 64
Const TIKO_BUILD_PROFILE_OPTIONS_LIMIT As Integer = 1024
Const TIKO_BUILD_OUTPUT_EXECUTABLE As Integer = 0
Const TIKO_BUILD_OUTPUT_SHARED_LIBRARY As Integer = 1
Const TIKO_BUILD_OUTPUT_STATIC_LIBRARY As Integer = 2
Const TIKO_MAX_USER_TOOLS As Integer = 16
Const TIKO_USER_TOOL_MENU_ACTION_BASE As Integer = 2000
Const TIKO_MAX_THEME_FILENAME As Integer = 128

Const TIKO_DIALOG_NONE As Integer = 0
Const TIKO_DIALOG_OPEN As Integer = 1
Const TIKO_DIALOG_SAVE As Integer = 2
Const TIKO_DIALOG_CONFIRM As Integer = 3
Const TIKO_DIALOG_PROJECT_OPEN As Integer = 4
Const TIKO_DIALOG_PROJECT_SAVE As Integer = 5
Const TIKO_DIALOG_SESSION_OPEN As Integer = 6
Const TIKO_DIALOG_SESSION_SAVE As Integer = 7
Const TIKO_DIALOG_PROJECT_ADD_FILE As Integer = 8
Const TIKO_DIALOG_PROJECT_OPTIONS As Integer = 9
Const TIKO_DIALOG_COMMAND_LINE As Integer = 10
Const TIKO_DIALOG_OPEN_TEMPLATE As Integer = 11
Const TIKO_DIALOG_ENVIRONMENT_OPTIONS As Integer = 12
Const TIKO_DIALOG_RENAME As Integer = 13
Const TIKO_DIALOG_USER_TOOLS As Integer = 14
Const TIKO_DIALOG_BUILD_PROFILES As Integer = 15
Const TIKO_DIALOG_INSERT_FILE As Integer = 16
Const TIKO_DIALOG_FIND_IN_FILES As Integer = 17
Const TIKO_DIALOG_KEYBOARD_SHORTCUTS As Integer = 18
Const TIKO_DIALOG_KEYWORD_LISTS As Integer = 19
Const TIKO_DIALOG_COMPILER_OPTIONS As Integer = 20
Const TIKO_DIALOG_EXPLORER_CATEGORIES As Integer = 21
Const TIKO_DIALOG_THEME_EDITOR As Integer = 22

Const TIKO_AFTER_SAVE_NONE As Integer = 0
Const TIKO_AFTER_SAVE_BUILD As Integer = 1
Const TIKO_AFTER_SAVE_RUN As Integer = 2
Const TIKO_AFTER_SAVE_SAVE_ALL As Integer = 3
Const TIKO_AFTER_SAVE_ALL_BUILD_PROJECT As Integer = 4
Const TIKO_AFTER_SAVE_ALL_RUN_PROJECT As Integer = 5
Const TIKO_AFTER_SAVE_DEBUG As Integer = 6
Const TIKO_AFTER_SAVE_ALL_DEBUG_PROJECT As Integer = 7
Const TIKO_AFTER_SAVE_ALL_BUILD_CURRENT As Integer = 8
Const TIKO_AFTER_SAVE_ALL_RUN_CURRENT As Integer = 9
Const TIKO_AFTER_SAVE_ALL_DEBUG_CURRENT As Integer = 10

Const TIKO_CONFIRM_NONE As Integer = 0
Const TIKO_CONFIRM_CLOSE_DOCUMENT As Integer = 1
Const TIKO_CONFIRM_EXIT As Integer = 2
Const TIKO_CONFIRM_CLOSE_ALL As Integer = 3
Const TIKO_CONFIRM_CLOSE_SESSION As Integer = 4
Const TIKO_CONFIRM_DELETE_BREAKPOINTS As Integer = 5
Const TIKO_CONFIRM_USER_TOOL As Integer = 6
Const TIKO_CONFIRM_CLOSE_TABS As Integer = 7
Const TIKO_CONFIRM_REMOVE_PROJECT_DOCUMENT As Integer = 8
Const TIKO_CONFIRM_REPLACE_ALL_FILES As Integer = 9
Const TIKO_CONFIRM_CLEAR_BOOKMARKS As Integer = 10

Const TIKO_ACTION_NONE As Integer = 0
Const TIKO_ACTION_NEW As Integer = 1
Const TIKO_ACTION_OPEN As Integer = 2
Const TIKO_ACTION_SAVE As Integer = 3
Const TIKO_ACTION_SAVE_AS As Integer = 4
Const TIKO_ACTION_CLOSE As Integer = 5
Const TIKO_ACTION_EXIT As Integer = 6
Const TIKO_ACTION_BUILD As Integer = 7
Const TIKO_ACTION_BUILD_RUN As Integer = 8
Const TIKO_ACTION_FIND As Integer = 9
Const TIKO_ACTION_FIND_NEXT As Integer = 10
Const TIKO_ACTION_SELECT_ALL As Integer = 11
Const TIKO_ACTION_UNDO As Integer = 12
Const TIKO_ACTION_REDO As Integer = 13
Const TIKO_ACTION_TOGGLE_PANEL As Integer = 14
Const TIKO_ACTION_TOGGLE_OUTPUT As Integer = 15
Const TIKO_ACTION_EXPLORER As Integer = 16
Const TIKO_ACTION_FUNCTIONS As Integer = 17
Const TIKO_ACTION_BOOKMARKS As Integer = 18
Const TIKO_ACTION_ABOUT As Integer = 19
Const TIKO_ACTION_CUT As Integer = 20
Const TIKO_ACTION_COPY As Integer = 21
Const TIKO_ACTION_PASTE As Integer = 22
Const TIKO_ACTION_DELETE_LINE As Integer = 23
Const TIKO_ACTION_DUPLICATE_LINE As Integer = 24
Const TIKO_ACTION_MOVE_LINE_UP As Integer = 25
Const TIKO_ACTION_MOVE_LINE_DOWN As Integer = 26
Const TIKO_ACTION_COMMENT_BLOCK As Integer = 27
Const TIKO_ACTION_UNCOMMENT_BLOCK As Integer = 28
Const TIKO_ACTION_SELECT_LINE As Integer = 29
Const TIKO_ACTION_BOOKMARK_TOGGLE As Integer = 30
Const TIKO_ACTION_BOOKMARK_NEXT As Integer = 31
Const TIKO_ACTION_BOOKMARK_PREVIOUS As Integer = 32
Const TIKO_ACTION_BOOKMARK_CLEAR As Integer = 33
Const TIKO_ACTION_SAVE_ALL As Integer = 34
Const TIKO_ACTION_CLOSE_ALL As Integer = 35
Const TIKO_ACTION_PROJECT_NEW As Integer = 36
Const TIKO_ACTION_PROJECT_OPEN As Integer = 37
Const TIKO_ACTION_PROJECT_CLOSE As Integer = 38
Const TIKO_ACTION_PROJECT_SAVE As Integer = 39
Const TIKO_ACTION_PROJECT_SAVE_AS As Integer = 40
Const TIKO_ACTION_FIND_IN_FILES As Integer = 41
Const TIKO_ACTION_REPLACE As Integer = 42
Const TIKO_ACTION_GOTO_LINE As Integer = 43
Const TIKO_ACTION_NEXT_FUNCTION As Integer = 44
Const TIKO_ACTION_PREVIOUS_FUNCTION As Integer = 45
Const TIKO_ACTION_GOTO_DEFINITION As Integer = 46
Const TIKO_ACTION_LAST_POSITION As Integer = 47
Const TIKO_ACTION_NEXT_DOCUMENT As Integer = 48
Const TIKO_ACTION_PREVIOUS_DOCUMENT As Integer = 49
Const TIKO_ACTION_SESSION_LOAD As Integer = 50
Const TIKO_ACTION_SESSION_SAVE As Integer = 51
Const TIKO_ACTION_SESSION_CLOSE As Integer = 52
Const TIKO_ACTION_PROJECT_ADD_FILE As Integer = 53
Const TIKO_ACTION_RECENT_SESSIONS As Integer = 54
Const TIKO_ACTION_SESSION_RECENT_BASE As Integer = 100
Const TIKO_ACTION_PROJECT_OPTIONS As Integer = 55
Const TIKO_ACTION_COMMAND_LINE As Integer = 56
Const TIKO_ACTION_RECENT_FILES As Integer = 57
Const TIKO_ACTION_RECENT_PROJECTS As Integer = 58
Const TIKO_ACTION_CLEAR_RECENT_FILES As Integer = 59
Const TIKO_ACTION_CLEAR_RECENT_PROJECTS As Integer = 60
Const TIKO_ACTION_OPEN_TEMPLATE As Integer = 61
Const TIKO_ACTION_GOTO_HEADER As Integer = 62
Const TIKO_ACTION_GOTO_SOURCE As Integer = 63
Const TIKO_ACTION_GOTO_MAIN As Integer = 64
Const TIKO_ACTION_GOTO_RESOURCE As Integer = 65
Const TIKO_ACTION_ENVIRONMENT_OPTIONS As Integer = 66
Const TIKO_ACTION_RUN_EXECUTABLE As Integer = 67
Const TIKO_ACTION_RENAME As Integer = 68
Const TIKO_ACTION_TOGGLE_BREAKPOINT As Integer = 69
Const TIKO_ACTION_DELETE_BREAKPOINTS As Integer = 70
Const TIKO_ACTION_ZOOM_IN As Integer = 71
Const TIKO_ACTION_ZOOM_OUT As Integer = 72
Const TIKO_ACTION_ZOOM_RESET As Integer = 73
Const TIKO_ACTION_FOLD_TOGGLE As Integer = 74
Const TIKO_ACTION_FOLD_BELOW As Integer = 75
Const TIKO_ACTION_FOLD_ALL As Integer = 76
Const TIKO_ACTION_UNFOLD_ALL As Integer = 77
Const TIKO_ACTION_EXPLORER_POSITION As Integer = 78
Const TIKO_ACTION_RESTORE_WINDOW As Integer = 79
Const TIKO_ACTION_SPLIT_LEFT_RIGHT As Integer = 80
Const TIKO_ACTION_SPLIT_TOP_BOTTOM As Integer = 81
Const TIKO_ACTION_FREEBASIC_HELP As Integer = 82
Const TIKO_ACTION_TIKO_HELP As Integer = 83
Const TIKO_ACTION_USER_TOOLS As Integer = 84
Const TIKO_ACTION_VIEW_TODO As Integer = 85
Const TIKO_ACTION_VIEW_NOTES As Integer = 86
Const TIKO_ACTION_OPEN_INCLUDE As Integer = 87
Const TIKO_ACTION_INDENT_BLOCK As Integer = 88
Const TIKO_ACTION_UNINDENT_BLOCK As Integer = 89
Const TIKO_ACTION_DEBUG_START As Integer = 90
Const TIKO_ACTION_DEBUG_STOP As Integer = 91
Const TIKO_ACTION_DEBUG_STEP_INTO As Integer = 92
Const TIKO_ACTION_DEBUG_STEP_OVER As Integer = 93
Const TIKO_ACTION_DEBUG_STEP_OUT As Integer = 94
Const TIKO_ACTION_DEBUG_RUN_TO_CURSOR As Integer = 95
Const TIKO_ACTION_QUICK_RUN As Integer = 96
Const TIKO_ACTION_BUILD_PROFILE_CONFIGURE As Integer = 97
Const TIKO_ACTION_CLOSE_OTHERS As Integer = 98
Const TIKO_ACTION_KEYBOARD_SHORTCUTS As Integer = 99
Const TIKO_ACTION_CHECK_UPDATES As Integer = 165
Const TIKO_ACTION_OPEN_RELEASES As Integer = 166
Const TIKO_ACTION_BUILD_ANDROID_APK As Integer = 167
Const TIKO_ACTION_FILE_RECENT_BASE As Integer = 200
Const TIKO_ACTION_PROJECT_RECENT_BASE As Integer = 300
Const TIKO_ACTION_BUILD_PROFILE_BASE As Integer = 400
Const TIKO_ACTION_INDENT_WIDTH_BASE As Integer = 120
Const TIKO_ACTION_EOL_CRLF As Integer = 130
Const TIKO_ACTION_EOL_LF As Integer = 131
Const TIKO_ACTION_TABS_TO_SPACES As Integer = 132
Const TIKO_ACTION_FILE_ENCODING_BASE As Integer = 170
Const TIKO_ACTION_CLOSE_TABS_LEFT As Integer = 133
Const TIKO_ACTION_CLOSE_TABS_RIGHT As Integer = 134
Const TIKO_ACTION_REMOVE_PROJECT_FILE As Integer = 136
Const TIKO_ACTION_INSERT_FILE As Integer = 137
Const TIKO_ACTION_TO_UPPERCASE As Integer = 138
Const TIKO_ACTION_TO_LOWERCASE As Integer = 139
Const TIKO_ACTION_TO_MIXEDCASE As Integer = 140
Const TIKO_ACTION_NEWLINE_BELOW As Integer = 141
Const TIKO_ACTION_FOCUS_EDITOR As Integer = 142
Const TIKO_ACTION_FIND_PREVIOUS As Integer = 143
Const TIKO_ACTION_REBUILD_ALL As Integer = 144
Const TIKO_ACTION_EXPLORER_EXPAND_ALL As Integer = 145
Const TIKO_ACTION_EXPLORER_COLLAPSE_ALL As Integer = 146
Const TIKO_ACTION_FUNCTIONS_EXPAND_ALL As Integer = 147
Const TIKO_ACTION_FUNCTIONS_COLLAPSE_ALL As Integer = 148
Const TIKO_ACTION_FUNCTIONS_VIEW_TREE As Integer = 149
Const TIKO_ACTION_FUNCTIONS_VIEW_LIST As Integer = 150
Const TIKO_ACTION_BOOKMARKS_EXPAND_ALL As Integer = 151
Const TIKO_ACTION_BOOKMARKS_COLLAPSE_ALL As Integer = 152
Const TIKO_ACTION_BOOKMARKS_CLEAR_ALL As Integer = 153
Const TIKO_ACTION_CLOSE_PANEL As Integer = 154
Const TIKO_ACTION_NEXT_COMPILER_DIAGNOSTIC As Integer = 155
Const TIKO_ACTION_PREVIOUS_COMPILER_DIAGNOSTIC As Integer = 156
Const TIKO_ACTION_TOGGLE_TAB_INDENT As Integer = 157
Const TIKO_ACTION_CLEAR_RECENT_SESSIONS As Integer = 158
Const TIKO_ACTION_EXPLORER_CATEGORIES As Integer = 159
Const TIKO_ACTION_BOOKMARK_CLEAR_DOCUMENT As Integer = 160
Const TIKO_ACTION_BOOKMARK_REMOVE_ENTRY As Integer = 161
Const TIKO_ACTION_PREFERENCES_MENU As Integer = 162
Const TIKO_ACTION_USER_TOOLS_MENU As Integer = 163
Const TIKO_ACTION_BUILD_PROFILES_MENU As Integer = 164
Const TIKO_ACTION_PROJECT_FILETYPE_BASE As Integer = 2200
Const TIKO_ACTION_TAB_SELECT_BASE As Integer = 3000

Const TIKO_CLOSE_TABS_OTHERS As Integer = 0
Const TIKO_CLOSE_TABS_LEFT As Integer = 1
Const TIKO_CLOSE_TABS_RIGHT As Integer = 2

Const TIKO_USER_TOOL_SELECTED As Integer = 0
Const TIKO_USER_TOOL_PRECOMPILE As Integer = 1
Const TIKO_USER_TOOL_POSTCOMPILE As Integer = 2
Const TIKO_USER_TOOL_STARTUP As Integer = 3

Const TIKO_SPLIT_NONE As Integer = 0
Const TIKO_SPLIT_LEFT_RIGHT As Integer = 1
Const TIKO_SPLIT_TOP_BOTTOM As Integer = 2
' Persisted window coordinates fit the signed coordinate range used by gfxlib.
Const TIKO_MAX_WINDOW_COORDINATE As Integer = 32767
Const TIKO_FUNCTIONS_VIEW_TREE As Integer = 0
Const TIKO_FUNCTIONS_VIEW_LIST As Integer = 1

Const TIKO_HELP_EDITOR As Integer = 0
Const TIKO_HELP_FREEBASIC As Integer = 1
Const TIKO_HELP_ABOUT As Integer = 2

Const TIKO_FIND_MODE_FIND As Integer = 0
Const TIKO_FIND_MODE_REPLACE As Integer = 1
Const TIKO_FIND_MODE_GOTO As Integer = 2
Const TIKO_FIND_MODE_FILES As Integer = 3

Const TIKO_FILE_ENCODING_ANSI As Integer = 0
Const TIKO_FILE_ENCODING_UTF8 As Integer = 1
Const TIKO_FILE_ENCODING_UTF8_BOM As Integer = 2
Const TIKO_FILE_ENCODING_UTF16_BOM As Integer = 3

Type TikoDocument
    As String path
    As String title
    As String build_profile_id
    As String text
    As String saved_text
    As Integer cursor_pos
    ' Extra caret columns are persisted separately from source byte offsets.
    As Integer cursor_virtual_space
    As Integer vertical_scroll
    ' Split panes share text while retaining independent caret, scroll, and
    ' divider state.
    As Integer primary_cursor_pos
    As Integer primary_cursor_virtual_space
    As Integer primary_vertical_scroll
    As Integer secondary_cursor_pos
    As Integer secondary_cursor_virtual_space
    As Integer secondary_vertical_scroll
    As Integer split_mode
    As Integer split_position_x, split_position_y
    As Integer split_focus
    As Integer dirty
    As Integer file_encoding
    As Integer saved_file_encoding
    As Integer line_ending
    As Integer saved_line_ending
    As Integer file_type
    As String file_type_id
    As Integer tab_visible
    As Integer is_missing
    As Integer functions_collapsed
    As Integer bookmarks_collapsed
    As Integer bookmark_count
    As Integer bookmark_offsets(0 To TIKO_MAX_BOOKMARKS - 1)
    As Integer breakpoint_count
    As Integer breakpoint_offsets(0 To TIKO_MAX_BREAKPOINTS - 1)
    As String breakpoints
    As Integer fold_count
    As Integer fold_offsets(0 To TIKO_MAX_FOLD_POINTS - 1)
    As Integer fold_end_offsets(0 To TIKO_MAX_FOLD_POINTS - 1)
    As Integer fold_header_cache_valid
    As Integer fold_header_count
    As Integer fold_header_offsets(0 To TIKO_MAX_FOLD_POINTS - 1)
    As Integer fold_header_end_offsets(0 To TIKO_MAX_FOLD_POINTS - 1)
    As String foldpoints
End Type

Type TikoTextIndicatorRange
    As Integer startPosition, endPosition
End Type

Type TikoBraceToken
    As Integer position, characterCode
End Type

Type TikoVisualData
    As Integer pointer_down
    As Integer right_pointer_down
End Type

Type TikoFunctionEntry
    As Integer document_index
    As Integer is_document_header
    As Integer line_number
    As Integer position
    As String name
End Type

#include once "tiko_native_encoding.bi"

Type TikoUserTool
    As String description
    As String command
    As String parameters
    As String key
    As String working_folder
    As Integer key_control
    As Integer key_alt
    As Integer key_shift
    As Integer prompt_run
    As Integer run_minimized
    As Integer wait_finish
    As Integer display_menu
    As Integer action
End Type

Type TikoBuildProfile
    As String id
    As String description
    As String options
    As String shortcut
    As String compiler_path
    ' Zero uses the Tiko host target; 32 and 64 select an explicit target.
    As Integer target_bits
    As Integer exclude_from_statusbar
End Type

Const TIKO_COMMAND_BUILD As Integer = 1
Const TIKO_COMMAND_RUN As Integer = 2

Type TikoCommandTask
    As Integer taskKind
    As String shellCommand
    As String commandScriptPath
    As String commandResponsePath
    As String nativeStatusPath
    As String logPath
    As String outputPath
    As String sourceOverride
    As String programArguments
    As String runArguments
    As String buildOutput
    As String cleanupExecutable
    As String cleanupSource
    As Integer sourceDocument
    As Integer commandResult
    As Integer finished
    As Integer runAfterBuild
    As Integer runAsGui
    As Integer startDebugging
    As Integer nativeAsync
    As Double nativeStartTime
    As Integer androidApk
    As String apkBuildDirectory
    As String apkTemplateAsset
End Type

Dim Shared As TikoDocument tiko_Documents(0 To TIKO_MAX_DOCUMENTS - 1)
Dim Shared As TikoTextIndicatorRange tiko_OccurrenceRanges()
Dim Shared As TikoBraceToken tiko_BraceTokens()
Dim Shared As String tiko_BraceIgnoredMap
Dim Shared As Integer tiko_OccurrenceRangeCount
Dim Shared As Integer tiko_OccurrenceRangeCapacity
Dim Shared As String tiko_FindHighlightMap
Dim Shared As String tiko_FindHighlightText
Dim Shared As Integer tiko_BraceTokenCount
Dim Shared As Integer tiko_BraceTokenCapacity
Dim Shared As Widget Ptr tiko_OccurrenceEditor
Dim Shared As Widget Ptr tiko_BraceEditor
Dim Shared As ULong tiko_OccurrenceTextSerial
Dim Shared As ULong tiko_FindHighlightTextSerial
Dim Shared As ULong tiko_BraceTextSerial
Dim Shared As String tiko_OccurrenceWord
Dim Shared As Integer tiko_FindHighlightDocument = -1
Dim Shared As Integer tiko_FindHighlightStart = -1
Dim Shared As Integer tiko_FindHighlightEnd = -1
Dim Shared As Integer tiko_FindHighlightMatchCase = -1
Dim Shared As Integer tiko_FindHighlightWholeWord = -1
Dim Shared As Integer tiko_FindHighlightEnabledCache = -1
Dim Shared As Integer tiko_FindHighlightCacheInitialized
Dim Shared As Integer tiko_OccurrenceEnabledCache = -1
Dim Shared As Integer tiko_BraceEnabledCache = -1
Dim Shared As Integer tiko_OccurrenceCacheInitialized
Dim Shared As Integer tiko_BraceCacheInitialized
Dim Shared As Integer tiko_BraceCursorCache = -1
Dim Shared As Integer tiko_BracePositionA = -1
Dim Shared As Integer tiko_BracePositionB = -1
Dim Shared As Integer tiko_BracePositionAIsBad
Dim Shared As Integer tiko_DocumentCount
Dim Shared As Integer tiko_ActiveDocument
Dim Shared As Widget Ptr tiko_Editor
Dim Shared As Widget Ptr tiko_EditorPrimary
Dim Shared As Widget Ptr tiko_EditorSecondary
Dim Shared As Widget Ptr tiko_LastEditorFocus
Dim Shared As Integer tiko_EditorSplitMode
Dim Shared As ULong tiko_SplitPrimarySerial
Dim Shared As ULong tiko_SplitSecondarySerial
Dim Shared As Integer tiko_SplitDividerX
Dim Shared As Integer tiko_SplitDividerY
Dim Shared As Widget Ptr tiko_FileList
Dim Shared As Widget Ptr tiko_FindBox
Dim Shared As Widget Ptr tiko_FindLabel
Dim Shared As Widget Ptr tiko_FindNextButton
Dim Shared As Widget Ptr tiko_FindMatchCaseButton
Dim Shared As Widget Ptr tiko_FindWholeWordButton
Dim Shared As Widget Ptr tiko_FindSelectionButton
Dim Shared As Widget Ptr tiko_FindPreserveCaseButton
Dim Shared As Widget Ptr tiko_FindBar
Dim Shared As Widget Ptr tiko_FindPreviousButton
Dim Shared As Widget Ptr tiko_ReplaceBox
Dim Shared As Widget Ptr tiko_ReplaceButton
Dim Shared As Widget Ptr tiko_ReplaceAllButton
Dim Shared As Widget Ptr tiko_FindCloseButton
Dim Shared As Widget Ptr tiko_Output
Dim Shared As Widget Ptr tiko_OutputHeading
Dim Shared As Widget Ptr tiko_Status
Dim Shared As Widget Ptr tiko_MenuBar
Dim Shared As Widget Ptr tiko_Panel
Dim Shared As Widget Ptr tiko_TabStrip
' Tab ordinal used as the first visible tab in the native strip.
Dim Shared As Integer tiko_TabFirstVisible
Dim Shared As Widget Ptr tiko_StatusBar
Dim Shared As Widget Ptr tiko_PopupMenu
Dim Shared As Widget Ptr tiko_HelpWindow
Dim Shared As Widget Ptr tiko_HelpText
Dim Shared As Widget Ptr tiko_CompletionPopup
Dim Shared As Integer tiko_CodeTipsEnabled = -1
Dim Shared As Widget Ptr tiko_ActiveDialog
Dim Shared As Integer tiko_ActiveDialogKind
Dim Shared As Integer tiko_AfterSaveAction
Dim Shared As Integer tiko_SaveAllPending
Dim Shared As Integer tiko_SaveAllOriginalActive
Dim Shared As Integer tiko_SaveAllNextDocument
Dim Shared As Integer tiko_BuildAfterSaveAll
Dim Shared As Integer tiko_ConfirmAction
Dim Shared As Integer tiko_PendingDocument
Dim Shared As Integer tiko_PendingCloseTabScope
Dim Shared As Integer tiko_PendingProjectRemoval = -1
Dim Shared As Integer tiko_ExitRequested
' A modal can consume Escape before Tiko processes global hotkeys that frame.
Dim Shared As Integer tiko_DialogClosedThisFrame
Dim Shared As Integer tiko_ProjectActive
Dim Shared As Integer tiko_ProjectActiveTab
Dim Shared As Integer tiko_ProjectMissingCount
Dim Shared As Integer tiko_SessionActive
Dim Shared As String tiko_SessionPath
Dim Shared As String tiko_SessionName
Dim Shared As String tiko_SessionBuildConfig
Dim Shared As String tiko_SessionCommandLine
Dim Shared As String tiko_LastWorkspacePath
Dim Shared As String tiko_GlobalCompilerIncludePaths
Dim Shared As String tiko_GlobalCompilerOptions
Dim Shared As String tiko_ConfiguredHelpPath
Dim Shared As Integer tiko_RestoreWorkspaceEnabled = -1
Dim Shared As Integer tiko_AskBeforeExitEnabled
Dim Shared As Integer tiko_MultipleInstancesEnabled = -1
Dim Shared As Integer tiko_CompactMenusEnabled
Dim Shared As Integer tiko_CheckUpdatesEnabled = -1
Dim Shared As Integer tiko_DisableCompileBeep
Dim Shared As Integer tiko_RunViaTerminalEnabled
Dim Shared As Integer tiko_RunOwnsCleanup
Dim Shared As Integer tiko_CompileAutoSaveEnabled = -1
Dim Shared As Integer tiko_AutoIndentEnabled = -1
Dim Shared As Integer tiko_ConfineCaretEnabled = -1
Dim Shared As Integer tiko_ForNextVariableEnabled
Dim Shared As Integer tiko_TabIndentSpacesEnabled = -1
Dim Shared As Integer tiko_CharacterAutoCompleteEnabled
Dim Shared As Integer tiko_AutoCompleteEnabled = -1
Dim Shared As Integer tiko_SyntaxHighlightingEnabled = -1
Dim Shared As Integer tiko_KeywordCase = TIKO_KEYWORD_CASE_ORIGINAL
Dim Shared As Integer tiko_LineNumberingEnabled = -1
Dim Shared As Integer tiko_CurrentLineHighlightEnabled = -1
Dim Shared As Integer tiko_EditorMarginEnabled = -1
Dim Shared As Integer tiko_FoldMarginEnabled
Dim Shared As Integer tiko_IndentGuidesEnabled
Dim Shared As Integer tiko_BraceHighlightEnabled
Dim Shared As Integer tiko_OccurrenceHighlightEnabled
Dim Shared As Integer tiko_RightEdgeEnabled
Dim Shared As Integer tiko_RightEdgeColumn = 80
Dim Shared As Integer tiko_PositionMiddle
Dim Shared As Integer tiko_ClickToggleBreakpoint
Dim Shared As Integer tiko_IndentWidth = 4
Dim Shared As Integer tiko_EditorFontId = BACKEND_FONT_CASCADIA_MONO
Dim Shared As Integer tiko_EditorFontSize = 11
Dim Shared As Integer tiko_EditorLineSpacing = 2
Dim Shared As String tiko_KeywordLists(0 To TIKO_KEYWORD_LIST_COUNT - 1)
Dim Shared As String tiko_RecentSessions(0 To TIKO_RECENT_SESSION_COUNT - 1)
Dim Shared As String tiko_RecentFiles(0 To TIKO_RECENT_PATH_COUNT - 1)
Dim Shared As String tiko_RecentProjects(0 To TIKO_RECENT_PATH_COUNT - 1)
Dim Shared As Integer tiko_ExplorerScroll
Dim Shared As Integer tiko_BookmarkScroll
Dim Shared As Integer tiko_FunctionScroll
Dim Shared As Integer tiko_FunctionCount
Dim Shared As Integer tiko_FunctionDocument = -1
Dim Shared As Integer tiko_FunctionViewMode
Dim Shared As ULong tiko_FunctionChangeSerial
Dim Shared As Integer tiko_FunctionCacheDocumentCount = -1
Dim Shared As Integer tiko_FunctionCacheViewMode = -1
Dim Shared As String tiko_FunctionCacheTitles(0 To TIKO_MAX_DOCUMENTS - 1)
Dim Shared As String tiko_FunctionCachePaths(0 To TIKO_MAX_DOCUMENTS - 1)
Dim Shared As Integer tiko_FunctionCacheMissing(0 To TIKO_MAX_DOCUMENTS - 1)
Dim Shared As Integer tiko_FunctionCacheCollapsed(0 To TIKO_MAX_DOCUMENTS - 1)
Dim Shared As TikoFunctionEntry tiko_FunctionEntries(0 To TIKO_MAX_FUNCTIONS - 1)
Dim Shared As TikoUserTool tiko_UserTools(0 To TIKO_MAX_USER_TOOLS - 1)
Dim Shared As TikoUserTool tiko_UserToolsBackup(0 To TIKO_MAX_USER_TOOLS - 1)
Dim Shared As Integer tiko_UserToolCount
Dim Shared As Integer tiko_UserToolsBackupCount
Dim Shared As Integer tiko_PendingUserTool = -1
Dim Shared As Integer tiko_PendingUserToolHotkey = -1
Dim Shared As Integer tiko_StartupToolsPending
Dim Shared As Integer tiko_UserToolHotkeyHandled
Dim Shared As Integer tiko_PendingShortcutAction
Dim Shared As TikoBuildProfile tiko_BuildProfiles( _
    0 To TIKO_MAX_BUILD_PROFILES - 1 _
)
Dim Shared As TikoBuildProfile tiko_BuildProfilesBackup( _
    0 To TIKO_MAX_BUILD_PROFILES - 1 _
)
Dim Shared As Integer tiko_BuildProfileCount
Dim Shared As Integer tiko_BuildProfilesExpectedCount
Dim Shared As Integer tiko_BuildProfilesBackupCount
Dim Shared As String tiko_ActiveBuildProfileId
Dim Shared As String tiko_ActiveBuildProfileIdBackup
Dim Shared As String tiko_ProjectBuildIdBackup
Dim Shared As String tiko_SessionBuildConfigBackup
Dim Shared As Integer tiko_CategoryExpanded( _
    0 To TIKO_MAX_EXPLORER_CATEGORIES - 1 _
)
Dim Shared As Integer tiko_TempNameCounter
Dim Shared As Integer tiko_KeyHeld(0 To 511)
Dim Shared As Integer tiko_KeyTriggered(0 To 511)
Dim Shared As Integer tiko_LastListSelection
Dim Shared As Integer tiko_CompletionMode
Dim Shared As Integer tiko_CompletionDocument = -1
Dim Shared As Integer tiko_CompletionLastCursor = -1
Dim Shared As ULong tiko_CompletionLastChange
Dim Shared As Integer tiko_CompletionPointerDown
Dim Shared As Integer tiko_CompletionPointerIndex = -1
Dim Shared As Integer tiko_CompletionEnterAccepted
Dim Shared As Integer tiko_CompletionCacheDocumentCount = -1
Dim Shared As Integer tiko_CompletionCacheActiveDocument = -1
Dim Shared As Integer tiko_DebuggerActive
Dim Shared As Integer tiko_DebuggerPipeNumber = -1
Dim Shared As Integer tiko_DebuggerPipeOpen
Dim Shared As Integer tiko_DebuggerStopRequested
Dim Shared As Integer tiko_DebuggerStartFrames
Dim Shared As Integer tiko_DebuggerSawPrompt
Dim Shared As Integer tiko_DebuggerCommandsSent
Dim Shared As Integer tiko_DebuggerExitSent
Dim Shared As Integer tiko_DebuggerLaunchFailed
Dim Shared As Integer tiko_DebuggerVariablesPending
Dim Shared As Integer tiko_DebuggerCurrentDocument = -1
Dim Shared As Integer tiko_DebuggerCurrentLine = -1
Dim Shared As Integer tiko_DebuggerRootDocument = -1
Dim Shared As LongInt tiko_DebuggerReadPosition
Dim Shared As Widget Ptr tiko_DebuggerWindow
Dim Shared As Widget Ptr tiko_DebuggerOutput
Dim Shared As Widget Ptr tiko_DebuggerLocals
Dim Shared As Widget Ptr tiko_DebuggerButtons(0 To 5)
Dim Shared As String tiko_DebuggerLogPath
Dim Shared As String tiko_DebuggerPendingText
Dim Shared As String tiko_DebuggerOutputText
Dim Shared As String tiko_DebuggerLocalsText
Dim Shared As String tiko_DebuggerExecutable
Dim Shared As String tiko_DebuggerMIArguments
Dim Shared As String tiko_DebuggerWorkingDirectory
Dim Shared As Integer tiko_LastPositionDocument = -1
Dim Shared As Integer tiko_LastPositionCursor
Dim Shared As ULong tiko_LastCapturedChange
Dim Shared As Integer tiko_ShowOutput
Dim Shared As Integer tiko_OutputPage
Dim Shared As ULong tiko_OutputChangeSerial
Dim Shared As Integer tiko_ShowFindBar
Dim Shared As Integer tiko_FindMode
Dim Shared As Integer tiko_FindMatchCase
Dim Shared As Integer tiko_FindWholeWord
Dim Shared As Integer tiko_FindSelectionActive
Dim Shared As Integer tiko_FindSelectionStart
Dim Shared As Integer tiko_FindSelectionEnd
Dim Shared As Integer tiko_FindSelectionDocument = -1
Dim Shared As ULong tiko_FindSelectionChangeSerial
Dim Shared As Integer tiko_FindPreserveCase
Dim Shared As Integer tiko_ShowSidePanel
Dim Shared As Integer tiko_SidePanelRight
Dim Shared As Integer tiko_SidePanelPage
Dim Shared As Integer tiko_ActiveMenuIndex
Dim Shared As Integer tiko_ExplorerContextDocument = -1
Dim Shared As Integer tiko_BookmarkContextDocument = -1
Dim Shared As Integer tiko_BookmarkContextIndex = -1
Dim Shared As Integer tiko_ExplorerActionRestorePending
Dim Shared As String tiko_ExplorerActionOriginalPath
Dim Shared As String tiko_ExplorerActionOriginalTitle
Dim Shared As Integer tiko_CurrentMenuActionCount
Dim Shared As Integer tiko_CurrentMenuActions(0 To 63)
Dim Shared As String tiko_ContextIncludePath
Dim Shared As String tiko_LastWindowTitle
Dim Shared As String tiko_LastFindText
Dim Shared As String tiko_ProjectPath
Dim Shared As String tiko_ProjectName
Dim Shared As String tiko_ProjectBuildId
Dim Shared As String tiko_ProjectOther32
Dim Shared As String tiko_ProjectOther64
Dim Shared As Integer tiko_ProjectManifestEnabled
Dim Shared As String tiko_ProjectCommandLine
Dim Shared As String tiko_CommandLine
Dim Shared As String tiko_ProjectNotes
Dim Shared As String tiko_UserNotes
Dim Shared As String tiko_BuildOutput
Dim Shared As String tiko_CompilerLogOutput
Dim Shared As String tiko_SearchOutput
Dim Shared As String tiko_StatusText
Dim Shared As Integer tiko_StatusNotFound
Dim Shared As Integer tiko_BuildResultState
Dim Shared As TikoCommandTask Ptr tiko_ActiveCommandTask
Dim Shared As Any Ptr tiko_CommandThread
Dim Shared As Any Ptr tiko_CommandStateMutex
Dim Shared As Integer tiko_BuildRequestStarted
Dim Shared As Integer tiko_CloseAfterProcess
Dim Shared As String tiko_LanguageFile
Dim Shared As ZString * 16 tiko_MenuNames(0 To TIKO_MENU_COUNT - 1) = _
    {"File", "Edit", "Search", "View", "Project", "Compile", "Debug", "Help"}

Dim Shared As ULong tiko_ColorWindow = RGB(30, 34, 42)
Dim Shared As ULong tiko_ColorMenu = RGB(31, 35, 43)
Dim Shared As ULong tiko_ColorPanel = RGB(32, 36, 44)
Dim Shared As ULong tiko_ColorToolbar = RGB(36, 41, 49)
Dim Shared As ULong tiko_ColorEditor = RGB(33, 37, 45)
Dim Shared As ULong tiko_ColorTab = RGB(29, 33, 40)
Dim Shared As ULong tiko_ColorLine = RGB(54, 59, 68)
Dim Shared As ULong tiko_ColorHover = RGB(49, 56, 68)
Dim Shared As ULong tiko_ColorActive = RGB(41, 47, 57)
Dim Shared As ULong tiko_ColorText = RGB(197, 204, 216)
Dim Shared As ULong tiko_ColorMuted = RGB(139, 149, 165)
Dim Shared As ULong tiko_ColorAccent = RGB(95, 173, 210)
Dim Shared As ULong tiko_ColorStatusBar = RGB(29, 33, 40)
Dim Shared As ULong tiko_ColorStatusText = RGB(139, 149, 165)
Dim Shared As ULong tiko_ColorCompileSuccess = RGB(0, 128, 0)
Dim Shared As ULong tiko_ColorCompileFailure = RGB(255, 0, 0)
Dim Shared As ULong tiko_ColorOutput = RGB(33, 37, 45)
Dim Shared As ULong tiko_ColorFindPanel = RGB(33, 37, 43)
Dim Shared As ULong tiko_ColorFindText = RGB(215, 218, 224)
Dim Shared As ULong tiko_ColorFindLeftEdge = RGB(58, 63, 75)
Dim Shared As ULong tiko_ColorFindNotFound = RGB(244, 135, 113)
Dim Shared As ULong tiko_ColorFindCueBanner = RGB(115, 116, 119)
Dim Shared As ULong tiko_ColorFindTextboxBackground = RGB(27, 29, 35)
Dim Shared As ULong tiko_ColorFindHotText = RGB(215, 218, 224)
Dim Shared As ULong tiko_ColorFindIconHotBackground = RGB(56, 59, 65)
Dim Shared As ULong tiko_ColorFindIconSelectedBackground = RGB(49, 73, 123)
Dim Shared As ULong tiko_ColorOutputText = RGB(124, 127, 133)
Dim Shared As ULong tiko_ColorOutputTextBackground = RGB(40, 44, 52)
Dim Shared As ULong tiko_ColorOutputHotText = RGB(215, 218, 224)
Dim Shared As ULong tiko_ColorOutputHotBackground = RGB(40, 44, 52)
Dim Shared As ULong tiko_ColorOutputDivider = RGB(124, 127, 133)
Dim Shared As ULong tiko_ColorOutputCloseHot = RGB(56, 59, 65)
Dim Shared As ULong tiko_ColorMenuText = RGB(157, 165, 180)
Dim Shared As ULong tiko_ColorMenuHotText = RGB(157, 165, 180)
Dim Shared As ULong tiko_ColorMenuHot = RGB(56, 59, 65)
Dim Shared As ULong tiko_ColorPanelText = RGB(215, 218, 224)
Dim Shared As ULong tiko_ColorPanelTextBackground = RGB(33, 37, 43)
Dim Shared As ULong tiko_ColorPanelHotText = RGB(215, 218, 224)
Dim Shared As ULong tiko_ColorPanelHot = RGB(44, 49, 58)
Dim Shared As ULong tiko_ColorPanelButtonText = RGB(215, 218, 224)
Dim Shared As ULong tiko_ColorPanelButtonHotText = RGB(215, 218, 224)
Dim Shared As ULong tiko_ColorPanelButtonHot = RGB(53, 59, 69)
Dim Shared As ULong tiko_ColorTabText = RGB(124, 127, 133)
Dim Shared As ULong tiko_ColorTabTextBackground = RGB(33, 37, 43)
Dim Shared As ULong tiko_ColorTabHotText = RGB(215, 218, 224)
Dim Shared As ULong tiko_ColorTabHot = RGB(40, 44, 52)
Dim Shared As ULong tiko_ColorTabCloseHot = RGB(56, 59, 65)
Dim Shared As ULong tiko_ColorCaret = RGB(204, 204, 204)
Dim Shared As ULong tiko_ColorSyntaxComment = RGB(112, 150, 118)
Dim Shared As ULong tiko_ColorSyntaxKeyword = RGB(125, 175, 235)
Dim Shared As ULong tiko_ColorSyntaxKeyword2 = RGB(187, 111, 78)
Dim Shared As ULong tiko_ColorSyntaxKeyword3 = RGB(179, 48, 142)
Dim Shared As ULong tiko_ColorSyntaxOperator = RGB(204, 204, 204)
Dim Shared As ULong tiko_ColorSyntaxString = RGB(215, 175, 125)
Dim Shared As ULong tiko_ColorSyntaxNumber = RGB(150, 190, 235)
Dim Shared As ULong tiko_ColorSyntaxPreprocessor = RGB(165, 134, 181)
Dim Shared As ULong tiko_ColorBraceGood = RGB(255, 255, 0)
Dim Shared As ULong tiko_ColorBraceBad = RGB(196, 0, 0)
Dim Shared As ULong tiko_ColorOccurrence = RGB(53, 70, 107)
Dim Shared As ULong tiko_ColorBookmark = RGB(255, 255, 255)
Dim Shared As ULong tiko_ColorBreakpoint = RGB(196, 68, 80)
Dim Shared As ULong tiko_ColorDebugLine = RGB(151, 217, 247)
Dim Shared As ULong tiko_ColorBookmarkBackground = RGB(255, 255, 255)
Dim Shared As ULong tiko_ColorBreakpointBackground = RGB(196, 68, 80)
Dim Shared As ULong tiko_ColorDebugLineBackground = RGB(151, 217, 247)
Dim Shared As ULong tiko_ColorLineNumber = RGB(135, 148, 164)
Dim Shared As ULong tiko_ColorLineNumberBackground = RGB(37, 42, 50)
Dim Shared As ULong tiko_ColorCurrentLine = RGB(44, 49, 60)
Dim Shared As ULong tiko_ColorIndentGuide = RGB(33, 37, 43)
Dim Shared As String tiko_ThemeFilename

' -------------------------------------------------------------------------
' Application procedure declarations
' -------------------------------------------------------------------------

Declare Sub tiko_SetStatus(ByVal message As String)
Declare Sub tiko_UpdateWindowTitle()
Declare Sub tiko_SetOutput(ByVal message As String)
Declare Sub tiko_ShowOutputPage(ByVal pageIndex As Integer)
Declare Sub tiko_CaptureOutputNotes()
Declare Sub tiko_RefreshDocumentList()
Declare Sub tiko_ResizeWidgets(ByVal onlyIfSizeChanged As Integer = 0)
Declare Sub tiko_ApplyEditorDisplayHandler(ByVal w As Widget Ptr)
Declare Sub tiko_UpdateTextIndicators()
Declare Function tiko_TextIndicator( _
    ByVal w As Widget Ptr, ByVal sourcePosition As Integer, _
    ByRef indicatorColor As ULong, ByRef indicatorAlpha As Integer, _
    ByRef indicatorStyle As Integer _
) As Integer
Declare Sub tiko_CaptureActiveDocument()
Declare Sub tiko_ResetDocumentSplitState(ByVal documentIndex As Integer)
Declare Sub tiko_DisplayDocument(ByVal documentIndex As Integer)
Declare Sub tiko_ClearDocumentRecords()
Declare Sub tiko_ClearDocumentView()
Declare Sub tiko_ActivateDocument(ByVal documentIndex As Integer)
Declare Sub tiko_CreateDocument()
Declare Sub tiko_RemoveDocument(ByVal documentIndex As Integer)
Declare Sub tiko_InsertFile(ByVal filename As String)
Declare Sub tiko_CloseAllDocuments()
Declare Sub tiko_CloseOtherDocuments()
Declare Sub tiko_CloseTabsOnLeft()
Declare Sub tiko_CloseTabsOnRight()
Declare Sub tiko_RequestRemoveProjectDocument()
Declare Function tiko_TabVisibleDocumentAt(ByVal tabIndex As Integer) As Integer
Declare Sub tiko_EnsureActiveTabVisible()
Declare Sub tiko_ShowTabListMenu(ByVal menuX As Integer, ByVal menuY As Integer)
Declare Sub tiko_OpenDocument(ByVal filename As String)
Declare Sub tiko_OpenFileDialog()
Declare Sub tiko_OpenInsertFileDialog()
Declare Sub tiko_OpenTemplateDialog()
Declare Sub tiko_OpenRenameDialog()
Declare Sub tiko_OpenProjectDialog()
Declare Sub tiko_OpenProjectAddFilesDialog()
Declare Sub tiko_AddProjectFile(ByVal filename As String)
Declare Sub tiko_OpenProjectSaveDialog()
Declare Sub tiko_LoadProject(ByVal filename As String)
Declare Sub tiko_SaveProject()
Declare Sub tiko_SaveProjectAs()
Declare Sub tiko_SetProjectFileType(ByVal fileType As Integer)
Declare Sub tiko_SetProjectFileTypeCategory(ByVal categoryIndex As Integer)
Declare Function tiko_ProjectFileTypeRole( _
    ByRef fileTypeId As Const String _
) As Integer
Declare Function tiko_ProjectFileTypeNameById( _
    ByRef fileTypeId As Const String _
) As String
Declare Sub tiko_NewProject()
Declare Sub tiko_CloseProject()
Declare Function tiko_LoadProjectFile(ByVal filename As String) As Integer
Declare Function tiko_SaveProjectFile(ByVal filename As String) As Integer
Declare Sub tiko_OpenSessionDialog()
Declare Sub tiko_OpenSessionSaveDialog()
Declare Sub tiko_SaveSession()
Declare Sub tiko_LoadSession(ByVal filename As String)
Declare Sub tiko_CloseSession()
Declare Function tiko_SaveSessionFile(ByVal filename As String) As Integer
Declare Function tiko_LoadSessionFile(ByVal filename As String) As Integer
Declare Function tiko_SaveWorkspaceBeforeExit() As Integer
Declare Sub tiko_CompleteCloseSession()
Declare Sub tiko_ResetBuildProfiles()
Declare Sub tiko_ClearBuildProfiles()
Declare Function tiko_MigrateLegacyBuildProfiles() As Integer
Declare Function tiko_BuildProfilesGenerateId() As String
Declare Function tiko_ParseNativeBuildProfileSetting( _
    ByVal keyText As String, ByVal valueText As String _
) As Integer
Declare Function tiko_AppendNativeBuildProfileSettings( _
    ByRef settingsText As String _
) As Integer
Declare Function tiko_FindBuildProfile(ByVal profileId As String) As Integer
Declare Function tiko_ActiveBuildProfileIndex() As Integer
Declare Function tiko_DefaultDocumentBuildProfileId() As String
Declare Function tiko_BuildProfileOutputKind(ByVal profileIndex As Integer) As Integer
Declare Sub tiko_SelectBuildProfile(ByVal profileIndex As Integer)
Declare Sub tiko_OpenBuildProfilesDialog()
Declare Function tiko_BuildProfilesDialogGetResult( _
    ByVal dialogRoot As Widget Ptr _
) As Integer
Declare Function tiko_BuildProfilesDialogCommit( _
    ByVal dialogRoot As Widget Ptr _
) As Integer
Declare Sub tiko_ProcessBuildProfilesDialog(ByVal dialogRoot As Widget Ptr)
Declare Sub tiko_RestoreBuildProfilesDialog()
Declare Function tiko_ShortcutChordValid( _
    ByVal chordText As String _
) As Integer
Declare Sub tiko_LoadNativeSettings()
Declare Sub tiko_SaveNativeSettings()
Declare Function tiko_LanguageFilenameIsValid( _
    ByRef filename As Const String _
) As Integer
Declare Function tiko_LanguageFilename(ByVal languageIndex As Integer) As String
Declare Function tiko_LanguageIndex(ByRef filename As Const String) As Integer
Declare Function tiko_TranslateUI(ByVal text As String) As String
Declare Function tiko_TranslateUIKey( _
    ByVal text As String, ByVal localeKey As Integer _
) As String
Declare Sub tiko_LocalizationInit()
Declare Sub tiko_KeywordLoadDefaults()
Declare Sub tiko_RebuildKeywordLookup()
Declare Function tiko_NormalizeKeywordList(ByVal sourceText As String) As String
Declare Function tiko_KeywordListIsValid(ByVal keywordText As String) As Integer
Declare Function tiko_KeywordCategory(ByVal wordText As String) As Integer
Declare Sub tiko_ResetNativeShortcuts()
Declare Function tiko_AppendNativeShortcutSettings( _
    ByRef settingsText As String _
) As Integer
Declare Function tiko_ParseNativeShortcutSetting( _
    ByRef keyText As Const String, ByRef valueText As Const String _
) As Integer
Declare Sub tiko_RestoreWorkspace()
Declare Sub tiko_RecordWorkspace(ByVal filename As String, ByVal isProject As Integer)
Declare Sub tiko_RecordRecentFile(ByVal filename As String)
Declare Sub tiko_GotoRelatedFile(ByVal relatedKind As Integer)
Declare Sub tiko_ClearLastWorkspace()
Declare Sub tiko_OpenEnvironmentOptions()
Declare Sub tiko_OpenEnvironmentOptionsPage(ByVal pageIndex As Integer)
Declare Function tiko_EnvironmentOptionsGetResult(ByVal dialogRoot As Widget Ptr) As Integer
Declare Function tiko_EnvironmentOptionsCommit(ByVal dialogRoot As Widget Ptr) As Integer
Declare Sub tiko_OpenThemeEditor()
Declare Function tiko_ThemeEditorGetResult(ByVal dialogRoot As Widget Ptr) As Integer
Declare Function tiko_ThemeEditorCommit(ByVal dialogRoot As Widget Ptr) As Integer
Declare Sub tiko_OpenKeywordOptions(ByVal initialList As Integer)
Declare Sub tiko_KeywordOptionsUpdate(ByVal dialogRoot As Widget Ptr)
Declare Function tiko_KeywordOptionsGetResult(ByVal dialogRoot As Widget Ptr) As Integer
Declare Function tiko_KeywordOptionsCommit(ByVal dialogRoot As Widget Ptr) As Integer
Declare Sub tiko_OpenUserToolsDialog()
Declare Function tiko_UserToolsDialogGetResult(ByVal dialogRoot As Widget Ptr) As Integer
Declare Function tiko_UserToolsDialogCommit(ByVal dialogRoot As Widget Ptr) As Integer
Declare Sub tiko_ProcessUserToolsDialog(ByVal dialogRoot As Widget Ptr)
Declare Sub tiko_RestoreUserToolsDialog()
Declare Sub tiko_RunUserTool(ByVal toolIndex As Integer, ByVal runPrompt As Integer = -1)
Declare Sub tiko_RunUserToolsForAction(ByVal actionCode As Integer)
Declare Sub tiko_ProcessUserToolHotkeys()
Declare Function tiko_ToolKeyCode(ByRef keyName As String) As Integer
Declare Function tiko_AppendNativeUserToolSettings(ByRef settingsText As String) As Integer
Declare Function tiko_ParseNativeUserToolSetting( _
    ByVal keyText As String, ByVal valueText As String _
) As Integer
Declare Sub tiko_ResetNativeUserTools()
Declare Sub tiko_OpenProjectOptions()
Declare Sub tiko_OpenNewProjectOptions()
Declare Function tiko_ProjectOptionsGetResult(ByVal dialogRoot As Widget Ptr) As Integer
Declare Function tiko_ProjectOptionsCommit(ByVal dialogRoot As Widget Ptr) As Integer
Declare Sub tiko_OpenCommandLineDialog()
Declare Function tiko_CommandLineGetResult(ByVal dialogRoot As Widget Ptr) As Integer
Declare Function tiko_CommandLineCommit(ByVal dialogRoot As Widget Ptr) As Integer
Declare Sub tiko_CloseAllTabs()
Declare Sub tiko_ShowHelp(ByVal helpKind As Integer)
Declare Sub tiko_CloseHelpWindow()
Declare Sub tiko_UpdateActiveEditor()
Declare Sub tiko_SyncSplitEditors()
Declare Sub tiko_CopyEditorState( _
    ByVal sourceEditor As Widget Ptr, ByVal targetEditor As Widget Ptr, _
    ByVal resetHistory As Integer _
)
Declare Function tiko_IsEditorWidget(ByVal w As Widget Ptr) As Integer
Declare Sub tiko_ChangeSelectionCase(ByVal caseMode As Integer)
Declare Sub tiko_NewLineBelowCurrent()
Declare Sub tiko_ApplyIndentWidth()
Declare Sub tiko_SetIndentWidth(ByVal indentWidth As Integer)
Declare Sub tiko_SetTabIndentSpaces(ByVal useSpaces As Integer)
Declare Sub tiko_SetCurrentLineEnding(ByVal lineEnding As Integer)
Declare Sub tiko_ConvertTabsToSpaces()
Declare Sub tiko_ToggleEditorSplit(ByVal splitMode As Integer)
Declare Sub tiko_OpenSaveDialog(ByVal afterSaveAction As Integer)
Declare Sub tiko_ProcessDialog()
Declare Sub tiko_SaveCurrentDocument()
Declare Sub tiko_SaveCurrentAs()
Declare Sub tiko_SaveAllDocuments()
Declare Sub tiko_ContinueSaveAll(ByVal firstDocument As Integer)
Declare Sub tiko_RequestBuild( _
    ByVal runAfterBuild As Integer, ByVal startDebugging As Integer = 0 _
)
Declare Function tiko_CanBuildAndroidApk() As Integer
Declare Sub tiko_RequestAndroidApk()
Declare Sub tiko_FinishBuildTask(ByVal task As TikoCommandTask Ptr)
#If Not Defined(__FB_AROS__) And Not Defined(__FB_AMIGA__) And _
    Not Defined(__FB_RISCOS__)
Declare Sub tiko_CommandWorker(ByVal userData As Any Ptr)
#EndIf
Declare Sub tiko_RequestQuickRun()
Declare Sub tiko_RequestDebugging()
Declare Sub tiko_BuildCurrentDocument( _
    ByVal runAfterBuild As Integer, ByVal startDebugging As Integer = 0, _
    ByVal sourceOverride As String = "", _
    ByVal sourceDocument As Integer = -1 _
)
#If Defined(__FB_RISCOS__)
Declare Function tiko_QuoteRiscosCommandArgument( _
    ByVal argumentText As String _
) As String
Declare Function tiko_RiscosCommandPath(ByVal filename As String) As String
Declare Function tiko_StartRiscosTask(ByVal taskCommand As String) As Integer
Declare Function tiko_MakeRiscosTemporaryPath() As String
#EndIf
Declare Sub tiko_DebuggerStart( _
    ByVal executablePath As String, ByVal arguments As String _
)
Declare Sub tiko_DebuggerUpdate()
Declare Sub tiko_DebuggerStop()
Declare Sub tiko_DebuggerShutdown()
Declare Sub tiko_DebuggerContinue()
Declare Sub tiko_DebuggerInterrupt()
Declare Sub tiko_DebuggerStepInto()
Declare Sub tiko_DebuggerStepOver()
Declare Sub tiko_DebuggerStepOut()
Declare Sub tiko_DebuggerRunToCursor()
Declare Sub tiko_DebuggerRemoveAllBreakpoints()
Declare Sub tiko_DebuggerSetBreakpoint( _
    ByVal filename As String, ByVal lineNumber As Integer _
)
Declare Sub tiko_DebuggerRemoveBreakpoint( _
    ByVal filename As String, ByVal lineNumber As Integer _
)
Declare Function tiko_DebuggerGutterColor( _
    ByVal documentIndex As Integer, ByVal lineNumber As Integer _
) As ULong
Declare Function tiko_OutputPathForSource(ByVal sourcePath As String) As String
Declare Sub tiko_RunExecutable( _
    ByVal executablePath As String, ByVal runArguments As String, _
    ByVal buildOutput As String = "", _
    ByVal cleanupExecutable As String = "", _
    ByVal cleanupSource As String = "", _
    ByVal runAsGui As Integer = 0, _
    ByVal forceTerminal As Integer = 0 _
)
Declare Sub tiko_RunCurrentExecutable()
Declare Sub tiko_FindNext()
Declare Sub tiko_FindPrevious()
Declare Sub tiko_RecordCompilerOutput( _
    ByRef rawLog As String, ByRef compilerCommand As String, _
    ByVal commandResult As Integer, ByVal sourceAlias As String, _
    ByVal sourceDocument As Integer _
)
Declare Sub tiko_FindInFiles()
Declare Sub tiko_OpenFindInFilesDialog()
Declare Function tiko_FindInFilesDialogGetResult( _
    ByVal dialogRoot As Widget Ptr _
) As Integer
Declare Function tiko_FindInFilesDialogCommit( _
    ByVal dialogRoot As Widget Ptr _
) As Integer
Declare Sub tiko_OpenKeyboardShortcuts()
Declare Function tiko_KeyboardShortcutsDialogGetResult( _
    ByVal dialogRoot As Widget Ptr _
) As Integer
Declare Function tiko_KeyboardShortcutsDialogCommit( _
    ByVal dialogRoot As Widget Ptr _
) As Integer
Declare Sub tiko_KeyboardShortcutsDialogCancel(ByVal dialogRoot As Widget Ptr)
Declare Sub tiko_KeyboardShortcutsDialogUpdate(ByVal dialogRoot As Widget Ptr)
Declare Function tiko_ProcessShortcutInput() As Integer
Declare Function tiko_HandleEditorNavigationShortcut( _
    ByVal w As Widget Ptr, ByVal keyCode As Integer _
) As Integer
Declare Function tiko_HandleEditorControlShortcut( _
    ByVal w As Widget Ptr, ByVal keyCode As Integer _
) As Integer
Declare Sub tiko_FindInFilesExecute(ByVal replaceAll As Integer)
Declare Sub tiko_FindInFilesConfirmReplaceAll()
Declare Sub tiko_GotoLine()
Declare Sub tiko_ReplaceCurrent(ByVal direction As Integer = 1)
Declare Sub tiko_ReplaceAll()
Declare Sub tiko_ShowReplace()
Declare Sub tiko_ShowFindInFiles()
Declare Sub tiko_ShowGotoLine()
Declare Sub tiko_SetFindBarMode(ByVal mode As Integer)
Declare Sub tiko_HideFindBar()
Declare Sub tiko_ActivateRelativeDocument(ByVal direction As Integer)
Declare Sub tiko_GotoNextFunction()
Declare Sub tiko_GotoPreviousFunction()
Declare Sub tiko_GotoDefinition()
Declare Sub tiko_GotoDefinitionInIncludes( _
    ByVal searchName As String, ByVal originalDocument As Integer, _
    ByVal originalPosition As Integer _
)
Declare Sub tiko_GotoLastPosition()
Declare Sub tiko_RebuildFunctionList()
Declare Sub tiko_GotoFunctionIndex(ByVal functionIndex As Integer)
Declare Sub tiko_FunctionsSetExpanded(ByVal expanded As Integer)
Declare Sub tiko_FunctionsSetViewMode(ByVal viewMode As Integer)
Declare Sub tiko_BookmarksSetExpanded(ByVal expanded As Integer)
Declare Sub tiko_ClearBookmarksAt(ByVal documentIndex As Integer)
Declare Sub tiko_RemoveBookmarkAt( _
    ByVal documentIndex As Integer, ByVal bookmarkIndex As Integer _
)
Declare Sub tiko_RequestClearAllBookmarks()
Declare Sub tiko_DeleteAllBookmarks()
Declare Function tiko_BookmarkPanelRowCount() As Integer
Declare Function tiko_GetFunctionName(ByRef lineText As Const String) As String
Declare Sub tiko_ProcessHotkeys()
Declare Sub tiko_ProcessDocumentSelection()
Declare Sub tiko_RequestCloseDocument()
Declare Sub tiko_RequestExit()
Declare Sub tiko_CloseAfterConfirmation()
Declare Sub tiko_ShowFind()
Declare Sub tiko_ShowMenu(ByVal menuIndex As Integer, ByVal menuX As Integer)
Declare Sub tiko_CloseMenu()
Declare Sub tiko_BeginExplorerDocumentAction(ByVal documentIndex As Integer)
Declare Sub tiko_EndExplorerDocumentAction()
Declare Sub tiko_AddPopupItem(ByVal labelText As String, ByVal actionId As Integer)
Declare Sub tiko_AddPopupSeparator()
Declare Sub tiko_ShowExplorerDocumentContextMenu( _
    ByVal documentIndex As Integer, ByVal mouseX As Integer, _
    ByVal mouseY As Integer _
)
Declare Sub tiko_ShowBookmarkContextMenu( _
    ByVal documentIndex As Integer, ByVal bookmarkIndex As Integer, _
    ByVal mouseX As Integer, ByVal mouseY As Integer _
)
Declare Sub tiko_AddProjectFileTypeItems(ByVal documentIndex As Integer)
Declare Sub tiko_ExecuteMenuAction(ByVal actionId As Integer, ByVal itemText As String)
Declare Sub tiko_OnMenuSelection(ByVal context As Any Ptr, ByVal itemIndex As Integer)
Declare Sub tiko_InitRetainedRendering()
Declare Sub tiko_MenuBarRender(ByVal w As Widget Ptr)
Declare Sub tiko_MenuBarUpdate(ByVal w As Widget Ptr)
Declare Sub tiko_PanelRender(ByVal w As Widget Ptr)
Declare Sub tiko_PanelUpdate(ByVal w As Widget Ptr)
Declare Sub tiko_TabStripRender(ByVal w As Widget Ptr)
Declare Sub tiko_TabStripUpdate(ByVal w As Widget Ptr)
Declare Sub tiko_StatusBarRender(ByVal w As Widget Ptr)
Declare Sub tiko_VisualDestroy(ByVal w As Widget Ptr)
Declare Function tiko_CreateVisualWidget( _
    ByVal widgetName As String, ByVal x As Integer, ByVal y As Integer, _
    ByVal width As Integer, ByVal height As Integer, ByVal controlKind As Integer _
) As Widget Ptr
Declare Function tiko_MenuIndexAt(ByVal mouseX As Integer, ByVal mouseY As Integer) As Integer
Declare Function tiko_MenuLeft(ByVal menuIndex As Integer) As Integer
Declare Function tiko_MenuBarHeight() As Integer
Declare Function tiko_MenuItemHeight() As Integer
Declare Function tiko_ExplorerRowHeight() As Integer
Declare Function tiko_ExplorerDocumentAt(ByVal localY As Integer) As Integer
Declare Function tiko_LineVisibility( _
    ByVal w As Widget Ptr, _
    ByVal lineNumber As Integer, _
    ByVal lineStart As Integer _
) As Integer
Declare Sub tiko_AdjustBookmarks( _
    ByRef document As TikoDocument, _
    ByRef oldText As Const String, _
    ByRef newText As Const String _
)
Declare Sub tiko_RebuildFoldPoints( _
    ByRef document As TikoDocument, ByRef sourceText As Const String _
)
Declare Sub tiko_RebuildFoldHeaders( _
    ByRef document As TikoDocument, ByRef sourceText As Const String _
)
Declare Function tiko_GutterFoldMarkerState( _
    ByVal w As Widget Ptr, _
    ByVal lineNumber As Integer, _
    ByVal lineStart As Integer _
) As Integer
Declare Sub tiko_GutterFoldClickHandler( _
    ByVal w As Widget Ptr, _
    ByVal lineNumber As Integer, _
    ByVal lineStart As Integer _
)
Declare Sub tiko_GotoBookmarkByIndex(ByVal bookmarkIndex As Integer)
Declare Function tiko_KeyJustPressed(ByVal keyCode As Integer) As Integer
Declare Function tiko_TextDisplayCharacter( _
    ByRef lineText As Const String, _
    ByVal characterIndex As Integer, _
    ByRef state As Integer _
) As Integer
Declare Function tiko_BookmarkEntryAtPanelRow( _
    ByVal localY As Integer, ByRef documentIndex As Integer, _
    ByRef bookmarkIndex As Integer _
) As Integer

#include once "tiko_native_match.bi"
#include once "tiko_native_edit.bi"
#include once "tiko_native_indicators.bi"
#include once "tiko_native_completion.bi"
#include once "tiko_native_calltips.bi"

' -------------------------------------------------------------------------
' Small string and file helpers
' -------------------------------------------------------------------------

Private Function tiko_GetBaseName(ByVal filename As String) As String

    Dim As Integer separatorPosition

    separatorPosition = 0
    For charPosition As Integer = 1 To Len(filename)
        If Mid(filename, charPosition, 1) = "/" OrElse _
           Mid(filename, charPosition, 1) = Chr(92) Then
            separatorPosition = charPosition
        End If
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
        If Mid(filename, charPosition, 1) = ":" Then _
            separatorPosition = charPosition
#EndIf
    Next charPosition

    Return Mid(filename, separatorPosition + 1)

End Function


Private Function tiko_PathsEqual( _
    ByVal firstPath As String, ByVal secondPath As String _
) As Integer

#If Defined(__FB_WIN32__)
    Return IIf(LCase(firstPath) = LCase(secondPath), -1, 0)
#Else
    Return IIf(firstPath = secondPath, -1, 0)
#EndIf

End Function


Private Function tiko_IsPathOpen( _
    ByVal filename As String, ByVal exceptIndex As Integer _
) As Integer

    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If documentIndex <> exceptIndex AndAlso _
           tiko_PathsEqual(tiko_Documents(documentIndex).path, filename) <> 0 Then
            Return -1
        End If
    Next documentIndex

    Return 0

End Function


Private Function tiko_NormalizeLineEndings( _
    ByVal sourceText As String, ByRef lineEnding As Integer _
) As String

    Dim As Integer characterCode
    Dim As Integer charPosition
    Dim As Integer lineEndingFound
    Dim As Integer outputPosition
    Dim As String normalizedText

    lineEnding = 0
    lineEndingFound = 0
    normalizedText = String(Len(sourceText), Chr(0))
    charPosition = 0
    outputPosition = 0
    While charPosition < Len(sourceText)
        characterCode = sourceText[charPosition]
        Select Case characterCode
        Case 13
            If lineEndingFound = 0 Then
                If charPosition + 1 < Len(sourceText) AndAlso _
                   sourceText[charPosition + 1] = 10 Then
                    lineEnding = 1
                Else
                    lineEnding = 2
                End If
                lineEndingFound = -1
            End If
            normalizedText[outputPosition] = 10
            outputPosition += 1
            If charPosition + 1 < Len(sourceText) AndAlso _
               sourceText[charPosition + 1] = 10 Then
                charPosition += 1
            End If
        Case 10
            If lineEndingFound = 0 Then lineEndingFound = -1
            normalizedText[outputPosition] = 10
            outputPosition += 1
        Case Else
            normalizedText[outputPosition] = characterCode
            outputPosition += 1
        End Select
        charPosition += 1
    Wend

    Return Left(normalizedText, outputPosition)

End Function


Private Function tiko_ReadFile( _
    ByVal filename As String, _
    ByRef fileText As String, _
    ByRef errorText As String, _
    ByRef fileEncoding As Integer, _
    ByRef lineEnding As Integer _
) As Integer

    Dim As Integer fileNumber
    Dim As LongInt fileLength
    Dim As String decodedText

    fileText = ""
    errorText = ""
    fileEncoding = TIKO_FILE_ENCODING_ANSI
    lineEnding = 0

    fileNumber = FreeFile
    If Open(filename For Binary Access Read As #fileNumber) <> 0 Then
        errorText = "Could not open " & filename
        Return 0
    End If

    fileLength = LOF(fileNumber)
    If fileLength < 0 OrElse fileLength > TIKO_MAX_SOURCE_FILE_BYTES Then
        Close #fileNumber
        errorText = "File exceeds the 4 MiB input limit: " & filename
        Return 0
    End If

    If fileLength > 0 Then
        fileText = String(CInt(fileLength), Chr(0))
        If Get(fileNumber, , fileText) <> 0 Then
            Close #fileNumber
            fileText = ""
            errorText = "Could not read " & filename
            Return 0
        End If
    End If

    Close #fileNumber

    If tiko_EncodingDecodeFileBytes( _
        fileText, decodedText, fileEncoding, errorText _
    ) = 0 Then
        fileText = ""
        Return 0
    End If

    ' The editor keeps UTF-8 internally so cursor positions and text editing
    ' use one byte representation regardless of the file's saved encoding.
    fileText = tiko_NormalizeLineEndings(decodedText, lineEnding)
    If Len(fileText) > TIKO_MAX_SOURCE_BYTES Then
        fileText = ""
        errorText = "File expands beyond the 2 MiB editor limit: " & filename
        Return 0
    End If
    Return -1

End Function


Sub tiko_InsertFile(ByVal filename As String)

    Dim As Integer fileEncoding
    Dim As Integer fileLineEnding
    Dim As Integer selectionStart
    Dim As Integer selectionEnd
    Dim As String errorText
    Dim As String fileText
    Dim As String replacementText
    Dim As TextBoxData Ptr textData

    If filename = "" Then Return
    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Return
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    If textData->read_only <> 0 Then
        tiko_SetStatus("The current document is read only")
        Return
    End If
    If tiko_ReadFile( _
        filename, fileText, errorText, fileEncoding, fileLineEnding _
    ) = 0 Then
        tiko_SetStatus(errorText)
        Return
    End If
    If fileText = "" Then
        tiko_SetStatus("The selected file contains no text")
        Return
    End If

    selectionStart = tiko_ClampEditPosition( _
        textData->text, textData->sel_start _
    )
    selectionEnd = tiko_ClampEditPosition(textData->text, textData->sel_end)
    If selectionEnd < selectionStart Then Swap selectionStart, selectionEnd
    If Len(textData->text) - (selectionEnd - selectionStart) + _
       Len(fileText) > TIKO_MAX_SOURCE_BYTES Then
        tiko_SetStatus("Inserted text exceeds the 2 MiB source limit")
        Return
    End If

    ' Source files are normalized to LF on read; the current document keeps
    ' control of the line-ending style used when the combined buffer is saved.
    replacementText = Left(textData->text, selectionStart) & fileText & _
        Mid(textData->text, selectionEnd + 1)
    selectionStart += Len(fileText)
    If tiko_ApplyEditorText( _
        replacementText, selectionStart, selectionStart, selectionStart _
    ) <> 0 Then
        tiko_SetStatus("Inserted " & tiko_GetBaseName(filename))
    End If

End Sub


Private Function tiko_FormatDocumentForSave( _
    ByVal documentIndex As Integer, ByRef errorText As String _
) As String

    Dim As Integer characterCode
    Dim As Integer outputPosition
    Dim As Integer outputLength
    Dim As Integer newlineCount
    Dim As String formattedText
    Dim As String sourceText
    Dim As String encodedText

    errorText = ""
    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then _
        Return ""

    sourceText = tiko_Documents(documentIndex).text
    For charPosition As Integer = 0 To Len(sourceText) - 1
        If sourceText[charPosition] = 10 Then newlineCount += 1
    Next charPosition
    outputLength = Len(sourceText)
    If tiko_Documents(documentIndex).line_ending = 1 Then _
        outputLength += newlineCount
    formattedText = String(outputLength, Chr(0))
    outputPosition = 0

    For charPosition As Integer = 0 To Len(sourceText) - 1
        characterCode = sourceText[charPosition]
        If characterCode = 10 Then
            Select Case tiko_Documents(documentIndex).line_ending
            Case 1
                formattedText[outputPosition] = 13
                outputPosition += 1
                formattedText[outputPosition] = 10
                outputPosition += 1
            Case 2
                formattedText[outputPosition] = 13
                outputPosition += 1
            Case Else
                formattedText[outputPosition] = 10
                outputPosition += 1
            End Select
        Else
            formattedText[outputPosition] = characterCode
            outputPosition += 1
        End If
    Next charPosition

    formattedText = Left(formattedText, outputPosition)
    If tiko_EncodingEncodeFileBytes( _
        formattedText, tiko_Documents(documentIndex).file_encoding, _
        encodedText, errorText _
    ) = 0 Then Return ""
    Return encodedText

End Function


Private Function tiko_SaveFile( _
    ByVal filename As String, _
    ByVal fileText As String, _
    ByRef errorText As String _
) As Integer

    Dim As Integer fileNumber
    Dim As Integer hadOriginal
    Dim As Integer writeError
    Dim As String backupPath
    Dim As String temporaryPath
#If Defined(__FB_DOS__)
    Dim As Integer dosSaveAttempt
    Dim As Integer dosPathPosition, dosPathSeparator
    Dim As String dosDirectoryPath, dosSaveBase
#EndIf

    errorText = ""
    If filename = "" Then
        errorText = "Choose a filename before saving"
        Return 0
    End If
    If Len(fileText) > TIKO_MAX_SOURCE_FILE_BYTES + 3 Then
        errorText = "The source is larger than the 4 MiB file limit"
        Return 0
    End If

    ' A sibling temporary file lets the save finish before the old file is
    ' moved out of the way. The backup remains available if the final rename
    ' fails, including on platforms that do not replace an existing target.
#If Defined(__FB_DOS__)
    /' DOS file systems may only accept 8.3 names. Keep save recovery
        files beside the destination, with short unique leaves that can
        be renamed atomically on the same volume.
    '/
    For dosPathPosition = 1 To Len(filename)
        If Mid(filename, dosPathPosition, 1) = Chr(92) OrElse _
           Mid(filename, dosPathPosition, 1) = "/" Then _
            dosPathSeparator = dosPathPosition
    Next dosPathPosition
    If dosPathSeparator > 0 Then _
        dosDirectoryPath = Left(filename, dosPathSeparator)
    For dosSaveAttempt = 1 To TIKO_TEMP_PATH_ATTEMPTS
        tiko_TempNameCounter += 1
        If tiko_TempNameCounter > 99999 Then tiko_TempNameCounter = 1
        dosSaveBase = "TIK" & _
            Right("00000" & LTrim(Str(tiko_TempNameCounter)), 5)
        temporaryPath = dosDirectoryPath & dosSaveBase & ".TMP"
        backupPath = dosDirectoryPath & dosSaveBase & ".BAK"
        If Dir(temporaryPath) = "" AndAlso Dir(backupPath) = "" Then Exit For
    Next dosSaveAttempt
    If dosSaveAttempt > TIKO_TEMP_PATH_ATTEMPTS Then
        errorText = "Could not find a free 8.3 save name beside " & filename
        Return 0
    End If
#Else
    temporaryPath = filename & ".tiko-tmp"
    backupPath = filename & ".tiko-backup"
    If Dir(temporaryPath) <> "" OrElse Dir(backupPath) <> "" Then
        errorText = "A Tiko save recovery file already exists beside " & filename
        Return 0
    End If
#EndIf

    fileNumber = FreeFile
    If Open(temporaryPath For Binary Access Write As #fileNumber) <> 0 Then
        errorText = "Could not create a temporary file beside " & filename
        Return 0
    End If

    writeError = 0
    If Len(fileText) > 0 Then writeError = Put(fileNumber, , fileText)
    Close #fileNumber

    If writeError <> 0 Then
        Kill temporaryPath
        errorText = "Could not write all source bytes to " & filename
        Return 0
    End If

    hadOriginal = IIf(Dir(filename) <> "", -1, 0)
    If hadOriginal <> 0 Then
        If Name(filename, backupPath) <> 0 Then
            Kill temporaryPath
            errorText = "Could not protect the previous file before saving"
            Return 0
        End If
    End If

    If Name(temporaryPath, filename) <> 0 Then
        If hadOriginal <> 0 Then Name(backupPath, filename)
        Kill temporaryPath
        errorText = "Could not replace " & filename
        Return 0
    End If

    If hadOriginal <> 0 Then Kill backupPath
    Return -1

End Function


Private Function tiko_GetTemporaryDirectory() As String

    Dim As String directoryPath

#If Defined(__FB_WIN32__)
    directoryPath = Environ("TEMP")
    If directoryPath = "" Then directoryPath = Environ("TMP")
#Else
    directoryPath = Environ("TMPDIR")
#EndIf

    If directoryPath = "" Then
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
        /'
            T: is the standard writable temporary volume on Amiga systems.
            It also keeps compiler scripts out of user folders with spaces.
        '/
        directoryPath = "T:"
#Else
        directoryPath = CurDir
#EndIf
    End If
    If Right(directoryPath, 1) <> "/" AndAlso _
       Right(directoryPath, 1) <> Chr(92) Then
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
        ' A volume colon already separates the volume from its root directory.
        If Right(directoryPath, 1) <> ":" Then directoryPath &= "/"
#ElseIf Defined(__FB_DOS__)
        directoryPath &= Chr(92)
#ElseIf Defined(__FB_WIN32__)
        directoryPath &= Chr(92)
#Else
        directoryPath &= "/"
#EndIf
    End If

    Return directoryPath

End Function


Private Function tiko_MakeTemporaryPath(ByVal extension As String) As String

    Dim As String candidatePath
    Dim As String temporaryDirectory = tiko_GetTemporaryDirectory()

#If Defined(__FB_DOS__)
    Dim As String dosExtension = Left(LCase(extension), 3)
    If dosExtension = "" Then Return ""
    For attempt As Integer = 1 To TIKO_TEMP_PATH_ATTEMPTS
        tiko_TempNameCounter += 1
        If tiko_TempNameCounter > 99999 Then tiko_TempNameCounter = 1
        candidatePath = temporaryDirectory & "TIK" & _
            Right("00000" & LTrim(Str(tiko_TempNameCounter)), 5) & _
            "." & dosExtension
        If Dir(candidatePath) = "" Then Return candidatePath
    Next attempt
#Else
    For attempt As Integer = 1 To TIKO_TEMP_PATH_ATTEMPTS
        tiko_TempNameCounter += 1
        candidatePath = temporaryDirectory & "tiko-" & _
            LTrim(Str(Int(Timer * 1000))) & "-" & _
            LTrim(Str(tiko_TempNameCounter)) & "." & extension
        If Dir(candidatePath) = "" Then Return candidatePath
    Next attempt
#EndIf

    Return ""

End Function

#If Defined(__FB_RISCOS__)
Private Function tiko_MakeRiscosTemporaryPath() As String

    Dim As String candidatePath
    Dim As String temporaryDirectory = tiko_GetTemporaryDirectory()

    /'
        RISC OS OS_CLI uses dots as directory separators. Keep temporary
        Obey, status, and log leaves dotless so the CLI sees the whole name.
    '/
    For attempt As Integer = 1 To TIKO_TEMP_PATH_ATTEMPTS
        tiko_TempNameCounter += 1
        candidatePath = temporaryDirectory & "tiko-" & _
            LTrim(Str(Int(Timer * 1000))) & "-" & _
            LTrim(Str(tiko_TempNameCounter))
        If Dir(candidatePath) = "" Then Return candidatePath
    Next attempt

    Return ""

End Function
#EndIf


Private Function tiko_MakeQuickRunSourcePath( _
    ByVal originalPath As String _
) As String

    Dim As String directoryPath
    Dim As String candidatePath
    Dim As String separatorText
    Dim As Integer lastSeparator

    If originalPath = "" Then Return tiko_MakeTemporaryPath("bas")
    For charPosition As Integer = 1 To Len(originalPath)
        If Mid(originalPath, charPosition, 1) = "/" OrElse _
           Mid(originalPath, charPosition, 1) = Chr(92) Then _
            lastSeparator = charPosition
    Next charPosition
    If lastSeparator = 0 Then
        directoryPath = "."
    Elseif lastSeparator = 1 Then
        directoryPath = Left(originalPath, 1)
    Else
        directoryPath = Left(originalPath, lastSeparator - 1)
    End If
#If Defined(__FB_WIN32__)
    separatorText = Chr(92)
#Else
    separatorText = "/"
#EndIf
    If Right(directoryPath, 1) <> "/" AndAlso _
       Right(directoryPath, 1) <> Chr(92) Then _
        directoryPath &= separatorText

    For attempt As Integer = 1 To TIKO_TEMP_PATH_ATTEMPTS
        tiko_TempNameCounter += 1
        candidatePath = directoryPath & "tiko-quickrun-" & _
            LTrim(Str(Int(Timer * 1000))) & "-" & _
            LTrim(Str(tiko_TempNameCounter)) & ".bas"
        If Dir(candidatePath) = "" AndAlso _
           Dir(tiko_OutputPathForSource(candidatePath)) = "" Then _
            Return candidatePath
    Next attempt

    tiko_MakeQuickRunSourcePath = ""

End Function


Private Function tiko_QuoteShellArgument(ByVal argumentText As String) As String

    Dim As String quotedText

    If argumentText = "" OrElse _
       Instr(argumentText, Chr(10)) <> 0 OrElse _
       Instr(argumentText, Chr(13)) <> 0 Then Return ""

#If Defined(__FB_WIN32__)
    ' cmd.exe expands these even inside double quotes. Reject them rather
    ' than risk running a command with an altered path.
    If Instr(argumentText, Chr(34)) <> 0 OrElse _
       Instr(argumentText, "%") <> 0 OrElse _
       Instr(argumentText, "!") <> 0 Then Return ""
    Return Chr(34) & argumentText & Chr(34)
#ElseIf Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
    ' AmigaDOS treats single quotes as ordinary characters. Double quotes
    ' keep spaces in volume paths and command arguments together.
    If Instr(argumentText, Chr(34)) <> 0 Then Return ""
    Return Chr(34) & argumentText & Chr(34)
#ElseIf Defined(__FB_RISCOS__)
    ' RISC OS CLI accepts double-quoted command arguments, not POSIX quotes.
    If Instr(argumentText, Chr(34)) <> 0 Then Return ""
    Return Chr(34) & argumentText & Chr(34)
#ElseIf Defined(__FB_DOS__)
    ' COMMAND.COM does not understand POSIX single-quote escaping.
    If Instr(argumentText, Chr(34)) <> 0 OrElse _
       Instr(argumentText, "%") <> 0 OrElse _
       Instr(argumentText, "!") <> 0 OrElse _
       Instr(argumentText, "&") <> 0 OrElse _
       Instr(argumentText, "|") <> 0 OrElse _
       Instr(argumentText, "<") <> 0 OrElse _
       Instr(argumentText, ">") <> 0 OrElse _
       Instr(argumentText, "^") <> 0 Then Return ""
    Return Chr(34) & argumentText & Chr(34)
#Else
    quotedText = Chr(39)
    For charPosition As Integer = 1 To Len(argumentText)
        If Mid(argumentText, charPosition, 1) = Chr(39) Then
            quotedText &= Chr(39) & Chr(92) & Chr(39) & Chr(39)
        Else
            quotedText &= Mid(argumentText, charPosition, 1)
        End If
    Next charPosition
    Return quotedText & Chr(39)
#EndIf

End Function


Private Function tiko_AppendShellArguments( _
    ByRef quotedArguments As String, ByVal argumentText As String _
) As Integer

    Dim As Integer characterCode
    Dim As Integer insideQuotes
    Dim As Integer tokenStarted
    Dim As String currentArgument
    Dim As String quotedArgument

    If Len(argumentText) > TIKO_MAX_PROJECT_OPTION_BYTES Then Return 0
    For charPosition As Integer = 1 To Len(argumentText)
        characterCode = Asc(Mid(argumentText, charPosition, 1))
        If characterCode = 34 Then
            insideQuotes = IIf(insideQuotes = 0, -1, 0)
            tokenStarted = -1
        Elseif characterCode = 32 OrElse characterCode = 9 Then
            If insideQuotes <> 0 Then
                currentArgument &= Chr(characterCode)
                tokenStarted = -1
            Elseif tokenStarted <> 0 Then
                quotedArgument = tiko_QuoteShellArgument(currentArgument)
                If quotedArgument = "" Then Return 0
                quotedArguments &= " " & quotedArgument
                currentArgument = ""
                tokenStarted = 0
            End If
        Else
            If characterCode < 32 OrElse characterCode = 127 Then Return 0
            currentArgument &= Chr(characterCode)
            tokenStarted = -1
        End If
    Next charPosition

    If insideQuotes <> 0 Then Return 0
    If tokenStarted <> 0 Then
        quotedArgument = tiko_QuoteShellArgument(currentArgument)
        If quotedArgument = "" Then Return 0
        quotedArguments &= " " & quotedArgument
    End If

    Return -1

End Function


Private Function tiko_CompilerIncludePathsValid( _
    ByRef includePaths As Const String _
) As Integer

    Dim As Integer separatorPosition
    Dim As Integer pathStart = 1
    Dim As String includePath

    If Len(includePaths) > TIKO_MAX_COMPILER_INCLUDE_PATHS_BYTES Then _
        Return 0

    For charPosition As Integer = 1 To Len(includePaths)
        Dim As Integer characterCode = _
            Asc(Mid(includePaths, charPosition, 1))
        If characterCode < 32 OrElse characterCode = 127 OrElse _
           characterCode = 34 Then Return 0
    Next charPosition

    While pathStart <= Len(includePaths)
        separatorPosition = InStr(pathStart, includePaths, ";")
        If separatorPosition = 0 Then _
            separatorPosition = Len(includePaths) + 1
        includePath = Trim(Mid( _
            includePaths, pathStart, separatorPosition - pathStart _
        ))
        If includePath <> "" AndAlso _
           tiko_QuoteShellArgument(includePath) = "" Then Return 0
        pathStart = separatorPosition + 1
    Wend

    Return -1

End Function

Private Function tiko_CompilerSwitchesValid(ByRef optionsText As Const String) As Integer
    Dim As String quotedArguments
    Return tiko_AppendShellArguments(quotedArguments, optionsText)
End Function

Private Function tiko_CompilerHelpPathValid(ByRef helpPath As Const String) As Integer
    If Len(helpPath) > TIKO_MAX_STARTUP_ARGUMENT_BYTES Then Return 0
    If helpPath <> "" AndAlso Right(LCase(helpPath), 4) <> ".chm" Then Return 0
    For bytePosition As Integer = 0 To Len(helpPath) - 1
        If helpPath[bytePosition] < 32 OrElse helpPath[bytePosition] = 127 Then Return 0
    Next bytePosition
    Return -1
End Function

Declare Function tiko_HelpEffectiveChmPath() As String


Private Function tiko_AppendCompilerIncludePaths( _
    ByRef quotedArguments As String, _
    ByRef includePaths As Const String _
) As Integer

    Dim As Integer separatorPosition
    Dim As Integer pathStart = 1
    Dim As String includePath
    Dim As String quotedPath

    If tiko_CompilerIncludePathsValid(includePaths) = 0 Then Return 0

    While pathStart <= Len(includePaths)
        separatorPosition = InStr(pathStart, includePaths, ";")
        If separatorPosition = 0 Then _
            separatorPosition = Len(includePaths) + 1

        includePath = Trim(Mid( _
            includePaths, pathStart, separatorPosition - pathStart _
        ))
        If includePath <> "" Then
            quotedPath = tiko_QuoteShellArgument(includePath)
            If quotedPath = "" Then Return 0
            quotedArguments &= " -i " & quotedPath
            If Len(quotedArguments) > TIKO_MAX_SHELL_COMMAND_BYTES Then _
                Return 0
        End If

        pathStart = separatorPosition + 1
    Wend

    Return -1

End Function


#include once "tiko_native_dialogs.bi"
#include once "tiko_native_categories.bi"
#include once "tiko_native_project.bi"
#include once "tiko_native_compiler.bi"
#include once "tiko_native_session.bi"

Private Function tiko_AssetDirectory() As String
#If Defined(__FB_DARWIN__)
    Dim As String bundledAssets = ExePath() & "/../Resources/assets"
    If system_IsDirectory(bundledAssets) <> 0 Then Return bundledAssets
#EndIf
    Return ExePath() & "/assets"
End Function

#include once "tiko_native_localization.bi"
#include once "tiko_native_locale_page.bi"
#include once "tiko_native_instances.bi"
#include once "tiko_native_themes.bi"
#include once "tiko_native_theme_editor.bi"
#include once "tiko_native_build_profiles.bi"
#include once "tiko_native_project_create.bi"
#include once "tiko_native_project_options.bi"
#include once "tiko_native_options.bi"
#include once "tiko_native_keywords.bi"
#include once "tiko_native_tools.bi"
#include once "tiko_native_update.bi"
#include once "tiko_native_debugger.bi"
#include once "tiko_native_find.bi"
#include once "tiko_native_shortcuts.bi"
#include once "tiko_native_diagnostics.bi"
#include once "tiko_native_branding.bi"
#include once "tiko_native_about.bi"
#include once "tiko_native_help.bi"
#include once "tiko_native_symbols.bi"

Private Function tiko_AppendCompilerSwitches(ByRef quotedArguments As String, ByVal optionsText As String, ByVal windowsTarget As Integer) As Integer
#If Not Defined(__FB_WIN32__) Or Defined(__FB_WINCE__)
    If windowsTarget = 0 Then
        ' Unix, DOS, and WinCE targets reject desktop subsystem switches.
        ' Keep the portable profile choices on disk, but omit them
        ' from the FBC command line when the selected compiler cannot use them.
        Dim As Integer spanStart, spanLength
        Dim As String subsystemOptions(0 To 1) = {"-s gui", "-s console"}
        For optionIndex As Integer = 0 To UBound(subsystemOptions)
            Do While tiko_BuildOptionSpan(optionsText, subsystemOptions(optionIndex), spanStart, spanLength) <> 0
                optionsText = Left(optionsText, spanStart - 1) & Mid(optionsText, spanStart + spanLength)
            Loop
        Next optionIndex
    End If
#EndIf
    Return tiko_AppendShellArguments(quotedArguments, optionsText)
End Function

' -------------------------------------------------------------------------
' FreeBASIC source color callback
' -------------------------------------------------------------------------

Private Function tiko_IsWordCharacter(ByVal characterCode As Integer) As Integer

    If characterCode >= 48 AndAlso characterCode <= 57 Then Return -1
    If characterCode >= 65 AndAlso characterCode <= 90 Then Return -1
    If characterCode >= 97 AndAlso characterCode <= 122 Then Return -1
    If characterCode = 95 Then Return -1
    Return 0

End Function


Private Function tiko_IsBuiltinKeyword(ByVal wordText As String) As Integer

    Static As String keywordList

    If keywordList = "" Then
        keywordList = _
            ",and,as,asm,assert,bit,byref,byval,call,case,cast,cbool,cbyte," & _
            "cint,clng,continue,csng,cstr,declare,defint,dim,do,double,else," & _
            "elseif,end,enum,erase,error,exit,extern,false,for,function,if," & _
            "include,integer,is,let,lib,loop,mod,new,next,null,or,preserve," & _
            "private,property,ptr,public,redim,return,select,shared,static," & _
            "step,stop,string,sub,then,this,to,true,type,until,using,wend," & _
            "while,with,xor,"
    End If

    If InStr(keywordList, "," & LCase(wordText) & ",") > 0 Then Return -1
    Return 0

End Function


Private Function tiko_SyntaxKeywordColor(ByVal keywordState As Integer) As ULong

    Select Case keywordState
    Case 12: Return tiko_ColorSyntaxKeyword2
    Case 13: Return tiko_ColorSyntaxKeyword3
    Case Else: Return tiko_ColorSyntaxKeyword
    End Select

End Function


Private Function tiko_TextStyleColor( _
    ByRef lineText As Const String, _
    ByVal characterIndex As Integer, _
    ByRef state As Integer, _
    ByRef keywordCharacter As Integer, _
    ByRef styleCategory As Integer _
) As ULong

    Dim As Integer characterCode
    Dim As Integer nextCode
    Dim As Integer tokenEnd
    Dim As String tokenText

    keywordCharacter = 0
    styleCategory = TIKO_THEME_STYLE_TEXT
    If characterIndex < 0 OrElse characterIndex >= Len(lineText) Then _
        Return current_theme.text_main
    If tiko_SyntaxHighlightingEnabled = 0 Then _
        Return current_theme.text_main

    characterCode = lineText[characterIndex]
    nextCode = 0
    If characterIndex + 1 < Len(lineText) Then _
        nextCode = lineText[characterIndex + 1]

    If state = 5 Then
        styleCategory = TIKO_THEME_STYLE_COMMENTS
        Return tiko_ColorSyntaxComment
    End If

    If state = 11 Then
        styleCategory = TIKO_THEME_STYLE_PREPROCESSOR
        If characterIndex = Len(lineText) - 1 Then state = 0
        Return tiko_ColorSyntaxPreprocessor
    End If

    ' State 11 remains reserved for preprocessor text; these states keep each
    ' configured keyword group's color while a token is rendered characterwise.
    If state = 10 OrElse state = 12 OrElse state = 13 Then
        If tiko_IsWordCharacter(characterCode) <> 0 Then
            Dim As Integer keywordState = state
            keywordCharacter = -1
            Select Case keywordState
            Case 12: styleCategory = TIKO_THEME_STYLE_KEYWORD2
            Case 13: styleCategory = TIKO_THEME_STYLE_KEYWORD3
            Case Else: styleCategory = TIKO_THEME_STYLE_KEYWORD
            End Select
            If characterIndex = Len(lineText) - 1 Then state = 0
            Return tiko_SyntaxKeywordColor(keywordState)
        End If
        state = 0
    End If

    If state = 1 Then
        If characterCode = 39 AndAlso nextCode = 47 Then
            state = 6
        End If
        styleCategory = TIKO_THEME_STYLE_COMMENTS
        Return tiko_ColorSyntaxComment
    Elseif state = 6 Then
        state = 0
        styleCategory = TIKO_THEME_STYLE_COMMENTS
        Return tiko_ColorSyntaxComment
    Elseif state = 2 Then
        If characterCode = 34 Then
            If nextCode <> 34 Then state = 0
        Elseif characterIndex = Len(lineText) - 1 Then
            state = 0
        End If
        styleCategory = TIKO_THEME_STYLE_STRINGS
        Return tiko_ColorSyntaxString
    End If

    If characterCode = 47 AndAlso nextCode = 39 Then
        state = 1
        styleCategory = TIKO_THEME_STYLE_COMMENTS
        Return tiko_ColorSyntaxComment
    End If

    If characterCode = 39 Then
        state = 5
        styleCategory = TIKO_THEME_STYLE_COMMENTS
        Return tiko_ColorSyntaxComment
    End If

    If characterCode = 34 Then
        state = 2
        styleCategory = TIKO_THEME_STYLE_STRINGS
        Return tiko_ColorSyntaxString
    End If

    If characterCode = 35 Then
        Dim As Integer isDirectiveStart = -1
        For prefixIndex As Integer = 0 To characterIndex - 1
            characterCode = lineText[prefixIndex]
            If characterCode <> 32 AndAlso characterCode <> 9 Then
                isDirectiveStart = 0
                Exit For
            End If
        Next prefixIndex
        If isDirectiveStart <> 0 Then
            state = 11
            styleCategory = TIKO_THEME_STYLE_PREPROCESSOR
            If characterIndex = Len(lineText) - 1 Then state = 0
            Return tiko_ColorSyntaxPreprocessor
        End If
        characterCode = lineText[characterIndex]
    End If

    If (characterCode >= 48 AndAlso characterCode <= 57) OrElse _
       (characterCode = 46 AndAlso nextCode >= 48 AndAlso nextCode <= 57) Then
        styleCategory = TIKO_THEME_STYLE_NUMBERS
        Return tiko_ColorSyntaxNumber
    End If

    Select Case characterCode
    Case 43, 45, 42, 47, 92, 94, 38, 61, 60, 62
        styleCategory = TIKO_THEME_STYLE_OPERATORS
        Return tiko_ColorSyntaxOperator
    End Select

    If tiko_IsWordCharacter(characterCode) <> 0 AndAlso _
       (characterIndex = 0 OrElse _
        tiko_IsWordCharacter(lineText[characterIndex - 1]) = 0) Then
        tokenEnd = characterIndex
        While tokenEnd < Len(lineText) AndAlso _
              tiko_IsWordCharacter(lineText[tokenEnd]) <> 0
            tokenEnd += 1
        Wend
        tokenText = Mid(lineText, characterIndex + 1, tokenEnd - characterIndex)

        If UCase(tokenText) = "REM" AndAlso _
           (tokenEnd = Len(lineText) OrElse _
            tiko_IsWordCharacter(lineText[tokenEnd]) = 0) Then
            state = 5
            styleCategory = TIKO_THEME_STYLE_COMMENTS
            Return tiko_ColorSyntaxComment
        End If

        Dim As Integer keywordCategory = tiko_KeywordCategory(tokenText)
        If tiko_IsBuiltinKeyword(tokenText) <> 0 OrElse keywordCategory = 0 Then
            state = 10
            styleCategory = TIKO_THEME_STYLE_KEYWORD
            keywordCharacter = -1
            If characterIndex = Len(lineText) - 1 Then state = 0
            Return tiko_ColorSyntaxKeyword
        Elseif keywordCategory = 1 Then
            state = 12
            styleCategory = TIKO_THEME_STYLE_KEYWORD2
            keywordCharacter = -1
            If characterIndex = Len(lineText) - 1 Then state = 0
            Return tiko_ColorSyntaxKeyword2
        Elseif keywordCategory = 2 Then
            state = 13
            styleCategory = TIKO_THEME_STYLE_KEYWORD3
            keywordCharacter = -1
            If characterIndex = Len(lineText) - 1 Then state = 0
            Return tiko_ColorSyntaxKeyword3
        End If
    End If

    Return current_theme.text_main

End Function


Sub tiko_ApplyEditorDisplayHandler(ByVal w As Widget Ptr)
    ' Original-case text needs no transformed document. Avoid copying and
    ' visiting every source byte after each keystroke in the normal editor.
    If tiko_SyntaxHighlightingEnabled = 0 OrElse _
       tiko_KeywordCase = TIKO_KEYWORD_CASE_ORIGINAL Then
        textbox_SetTextDisplayHandler(w, 0)
    Else
        textbox_SetTextDisplayHandler(w, @tiko_TextDisplayCharacter)
    End If
End Sub


Private Function tiko_PrepareTextRenderState( _
    ByVal w As Widget Ptr, ByVal sourcePosition As Integer, _
    ByRef colorState As Integer, ByRef styleState As Integer _
) As Integer

    ' Keep lexical checkpoints at logical row starts, indexed by source byte
    ' offset. Scrolling upward reuses existing checkpoints; scrolling downward
    ' extends them. Only changed prefixes need ordinary lexer replay.
    ' Two source snapshots and byte maps are bounded by the editor's source
    ' limit. Their strings and callbacks belong to the GUI thread.
    Static As String cachedPrefix(0 To 1), cachedStates(0 To 1)
    Static As Integer cachedEnabled(0 To 1), cacheValid(0 To 1)
    Static As ULong cachedSerial(0 To 1)
    ' An absent editor handle must not match an absent widget argument.
    If w = 0 Then Return 0
    Dim As Integer editorIndex
    If w = tiko_EditorSecondary Then
        editorIndex = 1
    ElseIf w <> tiko_EditorPrimary Then
        Return 0
    End If
    If w->data = 0 Then Return 0
    Dim As TextBoxData Ptr textData = Cast(TextBoxData Ptr, w->data)
    If sourcePosition < 0 OrElse sourcePosition > Len(textData->text) Then Return 0
    If sourcePosition > 0 AndAlso textData->text[sourcePosition - 1] <> 10 AndAlso _
       textData->text[sourcePosition - 1] <> 13 Then Return 0
    Dim As Integer cachedLength = Len(cachedPrefix(editorIndex))
    Dim As Integer samePolicy = IIf(cacheValid(editorIndex) <> 0 AndAlso _
        cachedEnabled(editorIndex) = tiko_SyntaxHighlightingEnabled, -1, 0)

    If samePolicy AndAlso sourcePosition <= cachedLength AndAlso _
       oma_BytesEqual(StrPtr(cachedPrefix(editorIndex)), StrPtr(textData->text), sourcePosition) <> 0 Then
        styleState = cachedStates(editorIndex)[sourcePosition]
        colorState = 0
        If cachedSerial(editorIndex) <> textData->change_serial Then
            ' A current-row edit leaves this prefix intact, but can invalidate
            ' checkpoints farther down. Retain only the proven prefix.
            cachedPrefix(editorIndex) = Left(textData->text, sourcePosition)
            cachedStates(editorIndex) = Left(cachedStates(editorIndex), sourcePosition + 1)
            cachedSerial(editorIndex) = textData->change_serial
        End If
        Return -1
    End If

    ' A cache hit needs no temporary prefix strings. Allocate the bounded
    ' replay source only when changed bytes or a later row require scanning.
    Dim As String sourcePrefix = Left(textData->text, sourcePosition)
    Dim As Integer lineStart, lineEnd, lineAfter, state
    If samePolicy AndAlso sourcePosition > cachedLength AndAlso _
       oma_BytesEqual(StrPtr(sourcePrefix), StrPtr(cachedPrefix(editorIndex)), cachedLength) <> 0 Then
        lineStart = cachedLength
        state = cachedStates(editorIndex)[cachedLength]
        cachedStates(editorIndex) &= String(sourcePosition - cachedLength, Chr(0))
    Else
        cachedStates(editorIndex) = String(sourcePosition + 1, Chr(0))
    End If
    Dim As Integer keywordCharacter, styleCategory
    While lineStart < sourcePosition
        tiko_GetLineRange sourcePrefix, lineStart, lineEnd, lineAfter
        Dim As String lineText = Mid(sourcePrefix, lineStart + 1, lineEnd - lineStart)
        For characterIndex As Integer = 0 To Len(lineText) - 1
            tiko_TextStyleColor(lineText, characterIndex, state, keywordCharacter, styleCategory)
        Next characterIndex
        If state = 5 Then state = 0
        If lineAfter <= lineStart OrElse lineAfter > sourcePosition Then Exit While
        cachedStates(editorIndex)[lineAfter] = CUByte(state)
        lineStart = lineAfter
    Wend
    cachedPrefix(editorIndex) = sourcePrefix
    cachedEnabled(editorIndex) = tiko_SyntaxHighlightingEnabled
    cachedSerial(editorIndex) = textData->change_serial
    cacheValid(editorIndex) = -1
    colorState = 0
    styleState = state
    Return -1

End Function


Private Function tiko_TextCharacterStyle( _
    ByRef lineText As Const String, _
    ByVal characterIndex As Integer, _
    ByRef state As Integer, _
    ByRef characterStyle As TextBoxCharacterStyle _
) As Integer

    Dim As Integer keywordCharacter
    Dim As Integer styleCategory
    Dim As ULong ignoredColor

    ignoredColor = tiko_TextStyleColor( _
        lineText, characterIndex, state, keywordCharacter, styleCategory _
    )
    If styleCategory < 0 OrElse _
       styleCategory >= TIKO_THEME_STYLE_COUNT Then
        styleCategory = TIKO_THEME_STYLE_TEXT
    End If

    characterStyle.foreground = _
        tiko_ThemeTextStyles(styleCategory).foreground
    characterStyle.background = _
        tiko_ThemeTextStyles(styleCategory).background
    characterStyle.flags = 0
    If tiko_ThemeTextStyles(styleCategory).bold <> 0 Then _
        characterStyle.flags = _
            characterStyle.flags Or TEXTBOX_TEXT_STYLE_BOLD
    If tiko_ThemeTextStyles(styleCategory).underline <> 0 Then _
        characterStyle.flags = _
            characterStyle.flags Or TEXTBOX_TEXT_STYLE_UNDERLINE
    If tiko_ThemeTextStyles(styleCategory).italic <> 0 Then _
        characterStyle.flags = _
            characterStyle.flags Or TEXTBOX_TEXT_STYLE_ITALIC

    Return -1

End Function


Function tiko_TextDisplayCharacter( _
    ByRef lineText As Const String, _
    ByVal characterIndex As Integer, _
    ByRef state As Integer _
) As Integer

    Dim As Integer characterCode
    Dim As Integer keywordCharacter
    Dim As Integer ignoredStyleCategory
    Dim As Integer tokenStart
    Dim As ULong ignoredColor

    If characterIndex < 0 OrElse characterIndex >= Len(lineText) Then _
        Return 0
    characterCode = Asc(Mid(lineText, characterIndex + 1, 1))
    If tiko_SyntaxHighlightingEnabled = 0 OrElse _
       tiko_KeywordCase = TIKO_KEYWORD_CASE_ORIGINAL Then Return characterCode
    ignoredColor = tiko_TextStyleColor( _
        lineText, characterIndex, state, keywordCharacter, _
        ignoredStyleCategory _
    )
    If keywordCharacter = 0 Then Return characterCode

    Select Case tiko_KeywordCase
    Case TIKO_KEYWORD_CASE_LOWER
        If characterCode >= 65 AndAlso characterCode <= 90 Then _
            characterCode += 32
    Case TIKO_KEYWORD_CASE_UPPER
        If characterCode >= 97 AndAlso characterCode <= 122 Then _
            characterCode -= 32
    Case TIKO_KEYWORD_CASE_MIXED
        tokenStart = characterIndex
        While tokenStart > 0 AndAlso _
              tiko_IsWordCharacter(Asc(Mid(lineText, tokenStart, 1))) <> 0
            tokenStart -= 1
        Wend
        If characterIndex = tokenStart Then
            If characterCode >= 97 AndAlso characterCode <= 122 Then _
                characterCode -= 32
        Else
            If characterCode >= 65 AndAlso characterCode <= 90 Then _
                characterCode += 32
        End If
    End Select

    Return characterCode

End Function

' -------------------------------------------------------------------------
' Shared user interface helpers
' -------------------------------------------------------------------------

Private Sub tiko_SetStatus(ByVal message As String)

    tiko_StatusText = tiko_TranslateStatus(message)
    tiko_StatusNotFound = IIf(Left(message, 11) = "Not found: ", -1, 0)
    tiko_BuildResultState = TIKO_BUILD_RESULT_NONE

End Sub


Private Sub tiko_SetBuildResultStatus( _
    ByVal message As String, ByVal resultState As Integer _
)

    tiko_StatusText = tiko_TranslateStatus(message)
    tiko_StatusNotFound = 0
    If resultState < TIKO_BUILD_RESULT_SUCCESS OrElse _
       resultState > TIKO_BUILD_RESULT_FAILURE Then
        resultState = TIKO_BUILD_RESULT_NONE
    End If
    tiko_BuildResultState = resultState

End Sub


Private Sub tiko_SetOutput(ByVal message As String)

    If tiko_Output = 0 OrElse tiko_Output->data = 0 Then Exit Sub
    tiko_CompilerResultsVisible = 0
    tiko_LastOutputResultLine = -1
    tiko_LastOutputResultPage = -1
    tiko_LastOutputResultClickTime = 0
    tiko_BuildOutput = message
    tiko_ShowOutputPage(0)
    tiko_ShowOutput = -1
    If tiko_OutputHeading <> 0 Then tiko_OutputHeading->visible = -1
    tiko_ResizeWidgets

End Sub


Private Sub tiko_ShowOutputPage(ByVal pageIndex As Integer)

    Dim As Integer lineStart
    Dim As Integer lineEnd
    Dim As Integer lineAfter
    Dim As Integer lineNumber = 1
    Dim As Integer inBlockComment
    Dim As Integer todoOutputTruncated
    Dim As String pageText
    Dim As String sourceText
    Dim As String todoText

    If pageIndex < 0 OrElse pageIndex > TIKO_OUTPUT_PAGE_NOTES Then Return
    If tiko_Output = 0 Then Return
    tiko_CaptureOutputNotes
    tiko_OutputPage = pageIndex

    Select Case pageIndex
    Case 0
        pageText = tiko_BuildOutput
    Case 1
        pageText = tiko_CompilerLogOutput
        If Trim(pageText) = "" Then pageText = "No compiler log file exists."
    Case 2
        pageText = tiko_SearchOutput
    Case TIKO_OUTPUT_PAGE_TODO
        For resultIndex As Integer = 0 To _
            tiko_TodoResultLocationCount - 1
            tiko_TodoResultLocations(resultIndex).filename = ""
            tiko_TodoResultLocations(resultIndex).source_path = ""
        Next resultIndex
        tiko_TodoResultLocationCount = 0

        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).is_missing <> 0 Then Continue For
            sourceText = tiko_Documents(documentIndex).text
            Dim As String sourceName = tiko_Documents(documentIndex).path
            If sourceName = "" Then sourceName = tiko_Documents(documentIndex).title
            lineStart = 0
            lineNumber = 1
            inBlockComment = 0
            While lineStart <= Len(sourceText)
                tiko_GetLineRange sourceText, lineStart, lineEnd, lineAfter
                Dim As String lineText = Mid( _
                    sourceText, lineStart + 1, lineEnd - lineStart _
                )
                If tiko_TodoDirectiveText( _
                    lineText, inBlockComment, todoText _
                ) <> 0 Then
                    Dim As String todoLine = sourceName & _
                        ":" & LTrim(Str(lineNumber)) & ": " & _
                        Trim(todoText) & Chr(10)
                    If Len(pageText) + Len(todoLine) > _
                       TIKO_MAX_OUTPUT_BYTES - 48 OrElse _
                       tiko_TodoResultLocationCount >= _
                           TIKO_MAX_OUTPUT_SOURCE_LOCATIONS Then
                        pageText &= "... TODO output truncated ..." & Chr(10)
                        todoOutputTruncated = -1
                        Exit While
                    End If
                    tiko_RecordTodoLocation( _
                        documentIndex, lineNumber, _
                        tiko_TodoResultLocationCount _
                    )
                    pageText &= todoLine
                End If
                lineNumber += 1
                If lineAfter <= lineStart Then Exit While
                lineStart = lineAfter
            Wend
            If todoOutputTruncated <> 0 Then Exit For
        Next documentIndex
        If pageText = "" Then pageText = "No TODO comments in this project."
    Case TIKO_OUTPUT_PAGE_NOTES
        If tiko_ProjectActive <> 0 Then
            pageText = tiko_ProjectNotes
        Else
            pageText = tiko_UserNotes
        End If
    End Select

    textbox_SetText(tiko_Output, pageText, -1)
    textbox_SetReadOnly( _
        tiko_Output, IIf(pageIndex = TIKO_OUTPUT_PAGE_NOTES, 0, -1) _
    )
    If tiko_Output->data <> 0 Then
        tiko_OutputChangeSerial = _
            Cast(TextBoxData Ptr, tiko_Output->data)->change_serial
    End If
    If pageIndex = TIKO_OUTPUT_PAGE_NOTES Then gui_SetFocus(tiko_Output)

End Sub


Private Sub tiko_CaptureOutputNotes()

    Dim As TextBoxData Ptr textData

    If tiko_OutputPage <> TIKO_OUTPUT_PAGE_NOTES OrElse _
       tiko_Output = 0 OrElse _
       tiko_Output->data = 0 Then Exit Sub
    textData = Cast(TextBoxData Ptr, tiko_Output->data)
    If textData->change_serial = tiko_OutputChangeSerial Then Exit Sub

    If tiko_ProjectActive <> 0 Then
        tiko_ProjectNotes = textData->text
    Else
        tiko_UserNotes = textData->text
    End If
    tiko_OutputChangeSerial = textData->change_serial

End Sub


Private Sub tiko_RefreshDocumentList()

    Dim As ListBoxData Ptr listData

    If tiko_FileList = 0 OrElse tiko_FileList->data = 0 Then Exit Sub

    listbox_Clear(tiko_FileList)
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        Dim As String itemText = tiko_Documents(documentIndex).title
        If tiko_Documents(documentIndex).dirty <> 0 Then _
            itemText = "* " & itemText
        If documentIndex = tiko_ActiveDocument Then _
            itemText = "> " & itemText
        listbox_AddItem(tiko_FileList, itemText)
    Next documentIndex

    listData = Cast(ListBoxData Ptr, tiko_FileList->data)
    If tiko_DocumentCount > 0 Then
        listData->selected_index = tiko_ActiveDocument
    End If
    tiko_LastListSelection = tiko_ActiveDocument

End Sub


Private Function tiko_HasActiveDocument() As Integer

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return 0
    If tiko_Documents(tiko_ActiveDocument).is_missing <> 0 OrElse _
       tiko_Documents(tiko_ActiveDocument).tab_visible = 0 Then Return 0
    Return -1

End Function


Private Function tiko_HasLoadedDocuments() As Integer

    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).is_missing = 0 Then Return -1
    Next documentIndex

    Return 0

End Function


Private Sub tiko_UpdateWindowTitle()

    Dim As String titleText = "Tiko Editor"

    If tiko_HasLoadedDocuments() <> 0 Then titleText = "Tiko"
    If tiko_ProjectActive <> 0 AndAlso tiko_ProjectName <> "" Then
        titleText &= " - [" & tiko_ProjectName & "]"
    Elseif tiko_SessionActive <> 0 AndAlso tiko_SessionName <> "" Then
        titleText &= " - [" & tiko_SessionName & "]"
    End If

    If tiko_HasActiveDocument() <> 0 Then
        If tiko_Documents(tiko_ActiveDocument).path <> "" Then
            titleText &= " - [" & tiko_Documents(tiko_ActiveDocument).path & "]"
        Else
            titleText &= " - [" & tiko_Documents(tiko_ActiveDocument).title & "]"
        End If
        If tiko_Documents(tiko_ActiveDocument).dirty <> 0 Then _
            titleText &= " *"
    End If

    If titleText <> tiko_LastWindowTitle Then
        WindowTitle titleText
        tiko_LastWindowTitle = titleText
    End If

End Sub


Private Sub tiko_ResizeWidgets(ByVal onlyIfSizeChanged As Integer)

    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Integer editorHeight
    Dim As Integer outputHeight
    Dim As Integer sidebarWidth
    Dim As Integer editorTop
    Dim As Integer findBarTop
    Dim As Integer findBarHeight
    Dim As Integer findInputLeft
    Dim As Integer findInputWidth
    Dim As Integer contentWidth
    Dim As Integer firstEditorExtent
    Dim As Integer maximumFirstExtent
    Dim As Integer savedDividerPosition
    Dim As Integer remainingEditorExtent
    Dim As Integer previousButtonX
    Dim As Integer nextButtonX
    Dim As Integer matchCaseButtonX
    Dim As Integer wholeWordButtonX
    Dim As Integer selectionButtonX
    Dim As Integer findOptionsVisible
    Dim As Integer hasActiveDocument
    Dim As Integer statusTop
    Dim As Integer outputTop
    Dim As Integer findLeft
    Dim As Integer contentLeft

    Static As Integer layoutWidth, layoutHeight
    backend_GetSize screenWidth, screenHeight
    If screenWidth < TIKO_MINIMUM_WIDTH Then screenWidth = TIKO_MINIMUM_WIDTH
    If screenHeight < TIKO_MINIMUM_HEIGHT Then screenHeight = TIKO_MINIMUM_HEIGHT
    If onlyIfSizeChanged <> 0 AndAlso _
       screenWidth = layoutWidth AndAlso screenHeight = layoutHeight Then Exit Sub
    layoutWidth = screenWidth
    layoutHeight = screenHeight
    hasActiveDocument = tiko_HasActiveDocument()

    sidebarWidth = TIKO_SIDEBAR_WIDTH
    If sidebarWidth > screenWidth \ 3 Then sidebarWidth = screenWidth \ 3
    contentLeft = 0
    contentWidth = screenWidth
    If tiko_ShowSidePanel <> 0 Then
        contentWidth -= sidebarWidth
        If tiko_SidePanelRight = 0 Then contentLeft = sidebarWidth
    End If
    findBarTop = tiko_MenuBarHeight() + TIKO_TAB_HEIGHT
    findBarHeight = 0
    If tiko_ShowFindBar <> 0 Then
        findBarHeight = TIKO_FIND_BAR_HEIGHT
        If tiko_FindMode = TIKO_FIND_MODE_REPLACE Then findBarHeight = 64
    End If
    editorTop = findBarTop + findBarHeight
    statusTop = screenHeight - TIKO_STATUS_HEIGHT
    outputHeight = IIf(tiko_ShowOutput <> 0, TIKO_OUTPUT_HEIGHT, 0)
    If outputHeight > screenHeight - editorTop - TIKO_STATUS_HEIGHT - 100 Then _
        outputHeight = screenHeight - editorTop - TIKO_STATUS_HEIGHT - 100
    outputTop = statusTop - outputHeight
    editorHeight = outputTop - editorTop
    If editorHeight < 100 Then editorHeight = 100

    If tiko_MenuBar <> 0 Then
        tiko_MenuBar->x = 0
        tiko_MenuBar->y = 0
        tiko_MenuBar->w = screenWidth
        tiko_MenuBar->h = tiko_MenuBarHeight()
    End If
    If tiko_Panel <> 0 Then
        tiko_Panel->x = IIf( _
            tiko_SidePanelRight <> 0, screenWidth - sidebarWidth, 0 _
        )
        tiko_Panel->y = tiko_MenuBarHeight()
        tiko_Panel->w = sidebarWidth
        tiko_Panel->h = _
            screenHeight - tiko_MenuBarHeight() - TIKO_STATUS_HEIGHT
        tiko_Panel->visible = tiko_ShowSidePanel
    End If
    If tiko_TabStrip <> 0 Then
        tiko_TabStrip->x = contentLeft
        tiko_TabStrip->y = tiko_MenuBarHeight()
        tiko_TabStrip->w = contentWidth
        tiko_TabStrip->h = TIKO_TAB_HEIGHT
        tiko_TabStrip->visible = hasActiveDocument
    End If
    If tiko_FileList <> 0 Then
        tiko_FileList->h = editorHeight
        tiko_FileList->visible = 0
    End If
    tiko_SplitDividerX = -1
    tiko_SplitDividerY = -1
    If tiko_EditorPrimary <> 0 Then
        tiko_EditorPrimary->visible = hasActiveDocument
        tiko_EditorPrimary->x = contentLeft
        tiko_EditorPrimary->y = editorTop
        tiko_EditorPrimary->w = contentWidth
        tiko_EditorPrimary->h = editorHeight

        If tiko_EditorSplitMode = TIKO_SPLIT_LEFT_RIGHT AndAlso _
           tiko_EditorSecondary <> 0 Then
            firstEditorExtent = _
                (contentWidth - TIKO_SPLIT_DIVIDER_SIZE) \ 2
            maximumFirstExtent = contentWidth - _
                TIKO_SPLIT_DIVIDER_SIZE - TIKO_SPLIT_MIN_PANE_EXTENT
            If contentWidth >= _
               (TIKO_SPLIT_MIN_PANE_EXTENT * 2) + _
               TIKO_SPLIT_DIVIDER_SIZE Then
                savedDividerPosition = 0
                If tiko_ActiveDocument >= 0 AndAlso _
                   tiko_ActiveDocument < tiko_DocumentCount Then _
                    savedDividerPosition = tiko_Documents( _
                        tiko_ActiveDocument _
                    ).split_position_x
                If savedDividerPosition > 0 Then _
                    firstEditorExtent = savedDividerPosition - contentLeft
                If firstEditorExtent < TIKO_SPLIT_MIN_PANE_EXTENT Then _
                    firstEditorExtent = TIKO_SPLIT_MIN_PANE_EXTENT
                If firstEditorExtent > maximumFirstExtent Then _
                    firstEditorExtent = maximumFirstExtent
            End If
            remainingEditorExtent = _
                contentWidth - firstEditorExtent - TIKO_SPLIT_DIVIDER_SIZE
            tiko_EditorPrimary->w = firstEditorExtent
            tiko_EditorSecondary->x = _
                contentLeft + firstEditorExtent + TIKO_SPLIT_DIVIDER_SIZE
            tiko_EditorSecondary->y = editorTop
            tiko_EditorSecondary->w = remainingEditorExtent
            tiko_EditorSecondary->h = editorHeight
            tiko_SplitDividerX = contentLeft + firstEditorExtent
            tiko_SplitDividerY = editorTop
        Elseif tiko_EditorSplitMode = TIKO_SPLIT_TOP_BOTTOM AndAlso _
               tiko_EditorSecondary <> 0 Then
            firstEditorExtent = _
                (editorHeight - TIKO_SPLIT_DIVIDER_SIZE) \ 2
            maximumFirstExtent = editorHeight - _
                TIKO_SPLIT_DIVIDER_SIZE - TIKO_SPLIT_MIN_PANE_EXTENT
            If editorHeight >= _
               (TIKO_SPLIT_MIN_PANE_EXTENT * 2) + _
               TIKO_SPLIT_DIVIDER_SIZE Then
                savedDividerPosition = 0
                If tiko_ActiveDocument >= 0 AndAlso _
                   tiko_ActiveDocument < tiko_DocumentCount Then _
                    savedDividerPosition = tiko_Documents( _
                        tiko_ActiveDocument _
                    ).split_position_y
                If savedDividerPosition > 0 Then _
                    firstEditorExtent = savedDividerPosition - editorTop
                If firstEditorExtent < TIKO_SPLIT_MIN_PANE_EXTENT Then _
                    firstEditorExtent = TIKO_SPLIT_MIN_PANE_EXTENT
                If firstEditorExtent > maximumFirstExtent Then _
                    firstEditorExtent = maximumFirstExtent
            End If
            remainingEditorExtent = _
                editorHeight - firstEditorExtent - TIKO_SPLIT_DIVIDER_SIZE
            tiko_EditorPrimary->h = firstEditorExtent
            tiko_EditorSecondary->x = contentLeft
            tiko_EditorSecondary->y = _
                editorTop + firstEditorExtent + TIKO_SPLIT_DIVIDER_SIZE
            tiko_EditorSecondary->w = contentWidth
            tiko_EditorSecondary->h = remainingEditorExtent
            tiko_SplitDividerX = contentLeft
            tiko_SplitDividerY = editorTop + firstEditorExtent
        End If
    End If
    If tiko_EditorSecondary <> 0 Then
        tiko_EditorSecondary->visible = IIf( _
            hasActiveDocument <> 0 AndAlso _
            tiko_EditorSplitMode <> TIKO_SPLIT_NONE, -1, 0 _
        )
    End If
    If tiko_StatusBar <> 0 Then
        tiko_StatusBar->x = 0
        tiko_StatusBar->y = statusTop
        tiko_StatusBar->w = screenWidth
        tiko_StatusBar->h = TIKO_STATUS_HEIGHT
    End If
    If tiko_Status <> 0 Then
        tiko_Status->x = 0
        tiko_Status->y = statusTop
        tiko_Status->w = screenWidth
        tiko_Status->h = TIKO_STATUS_HEIGHT
    End If
    If tiko_Output <> 0 Then
        tiko_Output->visible = IIf(tiko_ShowOutput <> 0, -1, 0)
        tiko_Output->x = contentLeft
        tiko_Output->y = outputTop + TIKO_OUTPUT_HEADER_HEIGHT
        tiko_Output->w = contentWidth
        tiko_Output->h = outputHeight - TIKO_OUTPUT_HEADER_HEIGHT
        If tiko_Output->h < 60 Then tiko_Output->h = 60
    End If
    If tiko_OutputHeading <> 0 Then
        tiko_OutputHeading->x = contentLeft
        tiko_OutputHeading->y = outputTop
        tiko_OutputHeading->w = contentWidth
        tiko_OutputHeading->h = TIKO_OUTPUT_HEADER_HEIGHT
        tiko_OutputHeading->visible = IIf(tiko_ShowOutput <> 0, -1, 0)
    End If
    If tiko_FindBar <> 0 Then
        tiko_FindBar->x = contentLeft
        tiko_FindBar->y = findBarTop
        tiko_FindBar->w = contentWidth
        tiko_FindBar->h = findBarHeight
        tiko_FindBar->visible = IIf(tiko_ShowFindBar <> 0, -1, 0)
    End If
    findLeft = contentLeft + 12
    previousButtonX = screenWidth - 210
    nextButtonX = screenWidth - 132
    If tiko_FindMode = TIKO_FIND_MODE_FILES OrElse _
       tiko_FindMode = TIKO_FIND_MODE_GOTO Then
        previousButtonX = nextButtonX
    End If
    findInputLeft = findLeft + 58
    If tiko_FindMode = TIKO_FIND_MODE_FILES Then _
        findInputLeft = findLeft + backend_GetTextWidth("Find in files") + 12
    findOptionsVisible = 0
    matchCaseButtonX = screenWidth - 354
    wholeWordButtonX = screenWidth - 318
    selectionButtonX = screenWidth - 282
    If tiko_FindMode = TIKO_FIND_MODE_FIND OrElse _
       tiko_FindMode = TIKO_FIND_MODE_REPLACE Then
        findInputWidth = matchCaseButtonX - findInputLeft - 8
        If findInputWidth >= 72 Then
            findOptionsVisible = -1
        Else
            findInputWidth = previousButtonX - findInputLeft - 8
        End If
    Else
        findInputWidth = nextButtonX - findInputLeft - 8
    End If
    If findInputWidth < 72 Then findInputWidth = 72
    If tiko_FindLabel <> 0 Then
        tiko_FindLabel->x = findLeft
        tiko_FindLabel->y = findBarTop + 10
    End If
    If tiko_FindBox <> 0 Then
        tiko_FindBox->x = findInputLeft
        tiko_FindBox->y = findBarTop + 5
        tiko_FindBox->w = findInputWidth
        tiko_FindBox->h = 28
    End If
    If tiko_FindNextButton <> 0 Then
        tiko_FindNextButton->x = nextButtonX
        tiko_FindNextButton->y = findBarTop + 4
        tiko_FindNextButton->w = IIf( _
            tiko_FindMode = TIKO_FIND_MODE_FILES, 94, _
            IIf(tiko_FindMode = TIKO_FIND_MODE_GOTO, 94, 72) _
        )
        tiko_FindNextButton->h = 30
    End If
    If tiko_FindMatchCaseButton <> 0 Then
        tiko_FindMatchCaseButton->x = matchCaseButtonX
        tiko_FindMatchCaseButton->y = findBarTop + 4
        tiko_FindMatchCaseButton->w = 32
        tiko_FindMatchCaseButton->h = 30
        tiko_FindMatchCaseButton->visible = IIf( _
            tiko_ShowFindBar <> 0 AndAlso findOptionsVisible <> 0, -1, 0 _
        )
    End If
    If tiko_FindWholeWordButton <> 0 Then
        tiko_FindWholeWordButton->x = wholeWordButtonX
        tiko_FindWholeWordButton->y = findBarTop + 4
        tiko_FindWholeWordButton->w = 32
        tiko_FindWholeWordButton->h = 30
        tiko_FindWholeWordButton->visible = IIf( _
            tiko_ShowFindBar <> 0 AndAlso findOptionsVisible <> 0, -1, 0 _
        )
    End If
    If tiko_FindSelectionButton <> 0 Then
        tiko_FindSelectionButton->x = selectionButtonX
        tiko_FindSelectionButton->y = findBarTop + 4
        tiko_FindSelectionButton->w = 32
        tiko_FindSelectionButton->h = 30
        tiko_FindSelectionButton->visible = IIf( _
            tiko_ShowFindBar <> 0 AndAlso findOptionsVisible <> 0, -1, 0 _
        )
    End If
    If tiko_FindPreserveCaseButton <> 0 Then
        tiko_FindPreserveCaseButton->x = matchCaseButtonX
        tiko_FindPreserveCaseButton->y = findBarTop + 34
        tiko_FindPreserveCaseButton->w = 32
        tiko_FindPreserveCaseButton->h = 30
        tiko_FindPreserveCaseButton->visible = IIf( _
            tiko_ShowFindBar <> 0 AndAlso _
            tiko_FindMode = TIKO_FIND_MODE_REPLACE, -1, 0 _
        )
    End If
    If tiko_FindPreviousButton <> 0 Then
        tiko_FindPreviousButton->x = previousButtonX
        tiko_FindPreviousButton->y = findBarTop + 4
        tiko_FindPreviousButton->w = 72
        tiko_FindPreviousButton->h = 30
    End If
    If tiko_ReplaceBox <> 0 Then
        tiko_ReplaceBox->x = findInputLeft
        tiko_ReplaceBox->y = findBarTop + 34
        tiko_ReplaceBox->w = findInputWidth
        tiko_ReplaceBox->h = 28
    End If
    If tiko_ReplaceButton <> 0 Then
        tiko_ReplaceButton->x = screenWidth - 210
        tiko_ReplaceButton->y = findBarTop + 34
        tiko_ReplaceButton->w = 72
        tiko_ReplaceButton->h = 30
    End If
    If tiko_ReplaceAllButton <> 0 Then
        tiko_ReplaceAllButton->x = screenWidth - 132
        tiko_ReplaceAllButton->y = findBarTop + 34
        tiko_ReplaceAllButton->w = 90
        tiko_ReplaceAllButton->h = 30
    End If
    If tiko_FindCloseButton <> 0 Then
        tiko_FindCloseButton->x = screenWidth - 36
        tiko_FindCloseButton->y = findBarTop + 4
        tiko_FindCloseButton->w = 28
        tiko_FindCloseButton->h = 30
    End If
    tiko_EnsureActiveTabVisible

End Sub


Private Sub tiko_CaptureActiveDocument()

    Dim As Integer oldDirty
    Dim As TextBoxData Ptr textData
    Dim As TextBoxData Ptr primaryData
    Dim As TextBoxData Ptr secondaryData

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Editor = 0 OrElse tiko_Editor->data = 0 Then Exit Sub

    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    tiko_Documents(tiko_ActiveDocument).cursor_pos = textData->cursor_pos
    tiko_Documents(tiko_ActiveDocument).cursor_virtual_space = _
        textData->cursor_virtual_space
    tiko_Documents(tiko_ActiveDocument).vertical_scroll = textData->v_scroll

    If gui_GetFocus() = tiko_EditorPrimary Then _
        tiko_LastEditorFocus = tiko_EditorPrimary
    If tiko_EditorSplitMode <> TIKO_SPLIT_NONE AndAlso _
       gui_GetFocus() = tiko_EditorSecondary Then _
        tiko_LastEditorFocus = tiko_EditorSecondary

    If tiko_EditorSplitMode <> TIKO_SPLIT_NONE AndAlso _
       tiko_EditorPrimary <> 0 AndAlso tiko_EditorSecondary <> 0 AndAlso _
       tiko_EditorPrimary->data <> 0 AndAlso _
       tiko_EditorSecondary->data <> 0 Then
        primaryData = Cast(TextBoxData Ptr, tiko_EditorPrimary->data)
        secondaryData = Cast(TextBoxData Ptr, tiko_EditorSecondary->data)
        With tiko_Documents(tiko_ActiveDocument)
            .primary_cursor_pos = primaryData->cursor_pos
            .primary_cursor_virtual_space = _
                primaryData->cursor_virtual_space
            .primary_vertical_scroll = primaryData->v_scroll
            .secondary_cursor_pos = secondaryData->cursor_pos
            .secondary_cursor_virtual_space = _
                secondaryData->cursor_virtual_space
            .secondary_vertical_scroll = secondaryData->v_scroll
            .split_mode = tiko_EditorSplitMode
            .split_focus = IIf( _
                tiko_LastEditorFocus = tiko_EditorSecondary, 1, 0 _
            )
            If tiko_EditorSplitMode = TIKO_SPLIT_LEFT_RIGHT AndAlso _
               tiko_SplitDividerX >= 0 Then
                .split_position_x = tiko_SplitDividerX
                If .split_position_x > TIKO_MAX_WINDOW_COORDINATE Then _
                    .split_position_x = TIKO_MAX_WINDOW_COORDINATE
            End If
            If tiko_EditorSplitMode = TIKO_SPLIT_TOP_BOTTOM AndAlso _
               tiko_SplitDividerY >= 0 Then
                .split_position_y = tiko_SplitDividerY
                If .split_position_y > TIKO_MAX_WINDOW_COORDINATE Then _
                    .split_position_y = TIKO_MAX_WINDOW_COORDINATE
            End If
        End With
    Else
        With tiko_Documents(tiko_ActiveDocument)
            .primary_cursor_pos = textData->cursor_pos
            .primary_cursor_virtual_space = _
                textData->cursor_virtual_space
            .primary_vertical_scroll = textData->v_scroll
            .secondary_cursor_pos = 0
            .secondary_cursor_virtual_space = 0
            .secondary_vertical_scroll = 0
            .split_mode = TIKO_SPLIT_NONE
            .split_position_x = 0
            .split_position_y = 0
            .split_focus = 0
        End With
    End If

    If textData->change_serial <> tiko_LastCapturedChange Then
        oldDirty = tiko_Documents(tiko_ActiveDocument).dirty
        tiko_AdjustBookmarks( _
            tiko_Documents(tiko_ActiveDocument), _
            tiko_Documents(tiko_ActiveDocument).text, textData->text _
        )
        tiko_Documents(tiko_ActiveDocument).text = textData->text
        tiko_Documents(tiko_ActiveDocument).dirty = IIf( _
            textData->text <> tiko_Documents(tiko_ActiveDocument).saved_text OrElse _
            tiko_Documents(tiko_ActiveDocument).line_ending <> _
                tiko_Documents(tiko_ActiveDocument).saved_line_ending OrElse _
            tiko_Documents(tiko_ActiveDocument).file_encoding <> _
                tiko_Documents(tiko_ActiveDocument).saved_file_encoding, _
            -1, 0 _
        )
        tiko_LastCapturedChange = textData->change_serial
        tiko_CallTipInvalidate
        If oldDirty <> tiko_Documents(tiko_ActiveDocument).dirty Then
            tiko_RefreshDocumentList
            tiko_UpdateWindowTitle
        End If
    End If

End Sub


Sub tiko_ResetDocumentSplitState(ByVal documentIndex As Integer)

    If documentIndex < 0 OrElse documentIndex >= TIKO_MAX_DOCUMENTS Then _
        Exit Sub

    With tiko_Documents(documentIndex)
        .primary_cursor_pos = .cursor_pos
        .primary_cursor_virtual_space = .cursor_virtual_space
        .primary_vertical_scroll = .vertical_scroll
        .secondary_cursor_pos = 0
        .secondary_cursor_virtual_space = 0
        .secondary_vertical_scroll = 0
        .split_mode = TIKO_SPLIT_NONE
        .split_position_x = 0
        .split_position_y = 0
        .split_focus = 0
    End With

End Sub


Private Sub tiko_ToggleOutputPage(ByVal pageIndex As Integer)

    If pageIndex < TIKO_OUTPUT_PAGE_TODO OrElse _
       pageIndex > TIKO_OUTPUT_PAGE_NOTES Then Return

    tiko_CaptureOutputNotes
    If tiko_ShowOutput <> 0 AndAlso tiko_OutputPage = pageIndex Then
        tiko_ShowOutput = 0
        tiko_ResizeWidgets
        gui_SetFocus(tiko_Editor)
        Return
    End If

    tiko_ShowOutput = -1
    tiko_ShowOutputPage(pageIndex)
    tiko_ResizeWidgets
    If pageIndex = TIKO_OUTPUT_PAGE_NOTES Then
        gui_SetFocus(tiko_Output)
    Else
        gui_SetFocus(tiko_Editor)
    End If

End Sub


Function tiko_IsEditorWidget(ByVal w As Widget Ptr) As Integer

    If w = 0 Then Return 0
    If w = tiko_EditorPrimary OrElse w = tiko_EditorSecondary Then Return -1
    Return 0

End Function


Sub tiko_UpdateActiveEditor()

    If tiko_EditorPrimary = 0 Then Exit Sub
    If gui_GetFocus() = tiko_EditorPrimary Then _
        tiko_LastEditorFocus = tiko_EditorPrimary
    If tiko_EditorSplitMode <> TIKO_SPLIT_NONE AndAlso _
       gui_GetFocus() = tiko_EditorSecondary Then _
        tiko_LastEditorFocus = tiko_EditorSecondary

    If tiko_EditorSplitMode = TIKO_SPLIT_NONE OrElse _
       tiko_LastEditorFocus <> tiko_EditorSecondary Then
        tiko_Editor = tiko_EditorPrimary
    Else
        tiko_Editor = tiko_EditorSecondary
    End If

    tiko_UpdateTextIndicators

End Sub


Sub tiko_CopyEditorState( _
    ByVal sourceEditor As Widget Ptr, ByVal targetEditor As Widget Ptr, _
    ByVal resetHistory As Integer _
)

    Dim As TextBoxData Ptr sourceData
    Dim As TextBoxData Ptr targetData
    Dim As Integer cursorPosition
    Dim As Integer selectionStart
    Dim As Integer selectionEnd
    Dim As Integer selectionAnchor
    Dim As Integer cursorVirtualSpace
    Dim As Integer selectionStartVirtualSpace
    Dim As Integer selectionEndVirtualSpace
    Dim As Integer selectionAnchorVirtualSpace
    Dim As Integer horizontalScroll
    Dim As Integer verticalScroll

    If sourceEditor = 0 OrElse sourceEditor->data = 0 OrElse _
       targetEditor = 0 OrElse targetEditor->data = 0 OrElse _
       sourceEditor = targetEditor Then Exit Sub

    sourceData = Cast(TextBoxData Ptr, sourceEditor->data)
    targetData = Cast(TextBoxData Ptr, targetEditor->data)
    If targetData->max_text_bytes > 0 AndAlso _
       Len(sourceData->text) > targetData->max_text_bytes Then Exit Sub

    If resetHistory <> 0 Then
        cursorPosition = sourceData->cursor_pos
        selectionStart = sourceData->sel_start
        selectionEnd = sourceData->sel_end
        selectionAnchor = sourceData->selection_anchor
        cursorVirtualSpace = sourceData->cursor_virtual_space
        selectionStartVirtualSpace = sourceData->sel_start_virtual_space
        selectionEndVirtualSpace = sourceData->sel_end_virtual_space
        selectionAnchorVirtualSpace = _
            sourceData->selection_anchor_virtual_space
        horizontalScroll = sourceData->scroll_offset
        verticalScroll = sourceData->v_scroll
    Else
        cursorPosition = targetData->cursor_pos
        selectionStart = targetData->sel_start
        selectionEnd = targetData->sel_end
        selectionAnchor = targetData->selection_anchor
        cursorVirtualSpace = targetData->cursor_virtual_space
        selectionStartVirtualSpace = targetData->sel_start_virtual_space
        selectionEndVirtualSpace = targetData->sel_end_virtual_space
        selectionAnchorVirtualSpace = _
            targetData->selection_anchor_virtual_space
        horizontalScroll = targetData->scroll_offset
        verticalScroll = targetData->v_scroll
    End If

    If resetHistory <> 0 Then
        If textbox_SetText( _
            targetEditor, sourceData->text, -1 _
        ) = 0 Then Exit Sub
    Else
        /'
            Both panes edit one source file, so their undo history must describe
            the same changes. The target keeps its own caret and scroll state.
        '/
        targetData->text = sourceData->text
        For historyIndex As Integer = 0 To TEXTBOX_HISTORY_MAX_ENTRIES - 1
            targetData->undoEntries(historyIndex) = _
                sourceData->undoEntries(historyIndex)
            targetData->redoEntries(historyIndex) = _
                sourceData->redoEntries(historyIndex)
        Next historyIndex
        targetData->undoCount = sourceData->undoCount
        targetData->redoCount = sourceData->redoCount
        targetData->historyStoredBytes = sourceData->historyStoredBytes
        targetData->historyGroup = sourceData->historyGroup
        targetData->historyIdleFrames = sourceData->historyIdleFrames
    End If

    targetData = Cast(TextBoxData Ptr, targetEditor->data)
    targetData->cursor_pos = tiko_ClampEditPosition( _
        targetData->text, cursorPosition _
    )
    targetData->sel_start = tiko_ClampEditPosition( _
        targetData->text, selectionStart _
    )
    targetData->sel_end = tiko_ClampEditPosition( _
        targetData->text, selectionEnd _
    )
    If targetData->sel_end < targetData->sel_start Then _
        Swap targetData->sel_start, targetData->sel_end
    targetData->selection_anchor = tiko_ClampEditPosition( _
        targetData->text, selectionAnchor _
    )
    targetData->cursor_virtual_space = cursorVirtualSpace
    targetData->sel_start_virtual_space = selectionStartVirtualSpace
    targetData->sel_end_virtual_space = selectionEndVirtualSpace
    targetData->selection_anchor_virtual_space = _
        selectionAnchorVirtualSpace
    targetData->scroll_offset = horizontalScroll
    targetData->v_scroll = verticalScroll
    If resetHistory <> 0 Then _
        targetData->zoom_percent = sourceData->zoom_percent
    targetData->active = 0
    targetData->viewport_dirty = -1
    targetData->change_serial = sourceData->change_serial
    targetData->observed_cursor_pos = targetData->cursor_pos
    targetData->observed_cursor_virtual_space = _
        targetData->cursor_virtual_space

End Sub


Sub tiko_SyncSplitEditors()

    Dim As Widget Ptr sourceEditor
    Dim As Widget Ptr targetEditor
    Dim As TextBoxData Ptr primaryData
    Dim As TextBoxData Ptr secondaryData
    Dim As Integer primaryChanged
    Dim As Integer secondaryChanged

    If tiko_EditorSplitMode = TIKO_SPLIT_NONE OrElse _
       tiko_EditorPrimary = 0 OrElse tiko_EditorSecondary = 0 OrElse _
       tiko_EditorPrimary->data = 0 OrElse tiko_EditorSecondary->data = 0 Then _
        Exit Sub

    primaryData = Cast(TextBoxData Ptr, tiko_EditorPrimary->data)
    secondaryData = Cast(TextBoxData Ptr, tiko_EditorSecondary->data)
    primaryChanged = IIf( _
        primaryData->change_serial <> tiko_SplitPrimarySerial, -1, 0 _
    )
    secondaryChanged = IIf( _
        secondaryData->change_serial <> tiko_SplitSecondarySerial, -1, 0 _
    )

    If primaryChanged = 0 AndAlso secondaryChanged = 0 AndAlso _
       primaryData->text = secondaryData->text Then Return

    If gui_GetFocus() = tiko_EditorSecondary Then
        sourceEditor = tiko_EditorSecondary
        targetEditor = tiko_EditorPrimary
    Elseif gui_GetFocus() = tiko_EditorPrimary Then
        sourceEditor = tiko_EditorPrimary
        targetEditor = tiko_EditorSecondary
    Elseif secondaryChanged <> 0 Then
        sourceEditor = tiko_EditorSecondary
        targetEditor = tiko_EditorPrimary
    Else
        sourceEditor = tiko_EditorPrimary
        targetEditor = tiko_EditorSecondary
    End If

    tiko_CopyEditorState(sourceEditor, targetEditor, 0)

    primaryData = Cast(TextBoxData Ptr, tiko_EditorPrimary->data)
    secondaryData = Cast(TextBoxData Ptr, tiko_EditorSecondary->data)
    tiko_SplitPrimarySerial = primaryData->change_serial
    tiko_SplitSecondarySerial = secondaryData->change_serial

End Sub


Private Sub tiko_SetEditorViewState( _
    ByVal editor As Widget Ptr, ByVal cursorPosition As Integer, _
    ByVal cursorVirtualSpace As Integer, ByVal verticalScroll As Integer _
)

    Dim As TextBoxData Ptr textData

    If editor = 0 OrElse editor->data = 0 Then Exit Sub
    textData = Cast(TextBoxData Ptr, editor->data)
    If cursorPosition < 0 OrElse cursorPosition > Len(textData->text) Then _
        cursorPosition = Len(textData->text)
    If cursorVirtualSpace < 0 Then cursorVirtualSpace = 0
    If cursorVirtualSpace > TEXTBOX_MAX_VIRTUAL_SPACE Then _
        cursorVirtualSpace = TEXTBOX_MAX_VIRTUAL_SPACE
    If textData->virtual_space_enabled = 0 Then cursorVirtualSpace = 0

    textData->cursor_pos = cursorPosition
    textData->cursor_virtual_space = cursorVirtualSpace
    textData->sel_start = cursorPosition
    textData->sel_end = cursorPosition
    textData->selection_anchor = cursorPosition
    textData->sel_start_virtual_space = cursorVirtualSpace
    textData->sel_end_virtual_space = cursorVirtualSpace
    textData->selection_anchor_virtual_space = cursorVirtualSpace
    textData->observed_cursor_pos = cursorPosition
    textData->observed_cursor_virtual_space = cursorVirtualSpace
    textData->v_scroll = IIf(verticalScroll < 0, 0, verticalScroll)
    textData->viewport_dirty = -1

End Sub


Private Sub tiko_DisplayDocument(ByVal documentIndex As Integer)

    Dim As TextBoxData Ptr textData
    Dim As TextBoxData Ptr secondaryData = 0

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then Exit Sub

    tiko_CompletionClose
    tiko_CompletionInvalidateCaches
    tiko_CallTipClose
    tiko_CallTipInvalidate
    tiko_ActiveDocument = documentIndex
    tiko_EnsureActiveTabVisible
    tiko_EditorSplitMode = tiko_Documents(documentIndex).split_mode
    If tiko_EditorSplitMode <> TIKO_SPLIT_LEFT_RIGHT AndAlso _
       tiko_EditorSplitMode <> TIKO_SPLIT_TOP_BOTTOM Then _
        tiko_EditorSplitMode = TIKO_SPLIT_NONE
    tiko_Editor = tiko_EditorPrimary
    tiko_LastEditorFocus = tiko_EditorPrimary
    textbox_SetText(tiko_Editor, tiko_Documents(documentIndex).text, -1)
    textData = Cast(TextBoxData Ptr, tiko_Editor->data)
    tiko_LastCapturedChange = textData->change_serial
    tiko_SetEditorViewState( _
        tiko_EditorPrimary, _
        tiko_Documents(documentIndex).primary_cursor_pos, _
        tiko_Documents(documentIndex).primary_cursor_virtual_space, _
        tiko_Documents(documentIndex).primary_vertical_scroll _
    )

    If tiko_EditorSplitMode <> TIKO_SPLIT_NONE AndAlso _
       tiko_EditorSecondary <> 0 AndAlso tiko_EditorSecondary->data <> 0 Then
        tiko_CopyEditorState(tiko_EditorPrimary, tiko_EditorSecondary, -1)
        secondaryData = Cast(TextBoxData Ptr, tiko_EditorSecondary->data)
        tiko_SetEditorViewState( _
            tiko_EditorSecondary, _
            tiko_Documents(documentIndex).secondary_cursor_pos, _
            tiko_Documents(documentIndex).secondary_cursor_virtual_space, _
            tiko_Documents(documentIndex).secondary_vertical_scroll _
        )
        tiko_SplitPrimarySerial = textData->change_serial
        tiko_SplitSecondarySerial = secondaryData->change_serial
        If tiko_Documents(documentIndex).split_focus <> 0 Then
            tiko_Editor = tiko_EditorSecondary
            tiko_LastEditorFocus = tiko_EditorSecondary
        End If
    Else
        tiko_EditorSplitMode = TIKO_SPLIT_NONE
        tiko_Editor = tiko_EditorPrimary
        tiko_LastEditorFocus = tiko_EditorPrimary
    End If

    If tiko_Editor = tiko_EditorSecondary AndAlso secondaryData <> 0 Then
        tiko_Documents(documentIndex).cursor_pos = _
            secondaryData->cursor_pos
        tiko_Documents(documentIndex).cursor_virtual_space = _
            secondaryData->cursor_virtual_space
        tiko_Documents(documentIndex).vertical_scroll = secondaryData->v_scroll
    Else
        tiko_Documents(documentIndex).cursor_pos = textData->cursor_pos
        tiko_Documents(documentIndex).cursor_virtual_space = _
            textData->cursor_virtual_space
        tiko_Documents(documentIndex).vertical_scroll = textData->v_scroll
    End If

    tiko_ResizeWidgets
    If tiko_Editor <> 0 AndAlso tiko_Editor->data <> 0 Then _
        tiko_LastCapturedChange = _
            Cast(TextBoxData Ptr, tiko_Editor->data)->change_serial
    gui_SetFocus(tiko_Editor)

    tiko_RefreshDocumentList
    tiko_UpdateWindowTitle
    tiko_SetStatus(tiko_Documents(documentIndex).path)

End Sub


Private Sub tiko_ActivateDocument(ByVal documentIndex As Integer)

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then Exit Sub
    tiko_CaptureActiveDocument
    tiko_Documents(documentIndex).tab_visible = -1
    tiko_DisplayDocument(documentIndex)

End Sub


Private Sub tiko_CreateDocument()

    If tiko_DocumentCount >= TIKO_MAX_DOCUMENTS Then
        tiko_SetStatus("The open document limit is 256")
        Exit Sub
    End If

    tiko_CaptureActiveDocument
    tiko_DocumentCount += 1
    tiko_ActiveDocument = tiko_DocumentCount - 1
    tiko_Documents(tiko_ActiveDocument).path = ""
    tiko_Documents(tiko_ActiveDocument).title = _
        "Untitled " & LTrim(Str(tiko_ActiveDocument + 1))
    tiko_Documents(tiko_ActiveDocument).build_profile_id = _
        tiko_DefaultDocumentBuildProfileId()
    tiko_Documents(tiko_ActiveDocument).text = ""
    tiko_Documents(tiko_ActiveDocument).saved_text = ""
    tiko_Documents(tiko_ActiveDocument).cursor_pos = 0
    tiko_Documents(tiko_ActiveDocument).cursor_virtual_space = 0
    tiko_Documents(tiko_ActiveDocument).vertical_scroll = 0
    tiko_ResetDocumentSplitState(tiko_ActiveDocument)
    tiko_Documents(tiko_ActiveDocument).dirty = 0
    tiko_Documents(tiko_ActiveDocument).file_encoding = _
        TIKO_FILE_ENCODING_UTF8
    tiko_Documents(tiko_ActiveDocument).saved_file_encoding = _
        TIKO_FILE_ENCODING_UTF8
    tiko_Documents(tiko_ActiveDocument).line_ending = 0
    tiko_Documents(tiko_ActiveDocument).saved_line_ending = 0
    tiko_Documents(tiko_ActiveDocument).file_type = 3
    tiko_Documents(tiko_ActiveDocument).file_type_id = ""
    tiko_Documents(tiko_ActiveDocument).tab_visible = -1
    tiko_Documents(tiko_ActiveDocument).is_missing = 0
    tiko_Documents(tiko_ActiveDocument).functions_collapsed = 0
    tiko_Documents(tiko_ActiveDocument).bookmarks_collapsed = 0
    tiko_Documents(tiko_ActiveDocument).bookmark_count = 0
    tiko_Documents(tiko_ActiveDocument).breakpoint_count = 0
    tiko_Documents(tiko_ActiveDocument).fold_count = 0
    tiko_Documents(tiko_ActiveDocument).fold_header_cache_valid = 0
    tiko_Documents(tiko_ActiveDocument).fold_header_count = 0
    tiko_Documents(tiko_ActiveDocument).breakpoints = ""
    tiko_Documents(tiko_ActiveDocument).foldpoints = ""
    tiko_CallTipInvalidate

    textbox_SetText(tiko_Editor, "", -1)
    tiko_LastCapturedChange = Cast(TextBoxData Ptr, tiko_Editor->data)->change_serial
    gui_SetFocus(tiko_Editor)
    tiko_RefreshDocumentList
    tiko_UpdateWindowTitle
    tiko_SetStatus("New FreeBASIC source file")

End Sub


Private Sub tiko_RemoveDocument(ByVal documentIndex As Integer)

    If documentIndex < 0 OrElse documentIndex >= tiko_DocumentCount Then Exit Sub
    tiko_CaptureActiveDocument

    If tiko_LastPositionDocument = documentIndex Then
        tiko_LastPositionDocument = -1
        tiko_LastPositionCursor = 0
    Elseif tiko_LastPositionDocument > documentIndex Then
        tiko_LastPositionDocument -= 1
    End If

    If tiko_ProjectActive <> 0 Then
        If tiko_Documents(documentIndex).dirty <> 0 Then
            tiko_AdjustBookmarks( _
                tiko_Documents(documentIndex), tiko_Documents(documentIndex).text, _
                tiko_Documents(documentIndex).saved_text _
            )
            tiko_Documents(documentIndex).text = _
                tiko_Documents(documentIndex).saved_text
            tiko_Documents(documentIndex).dirty = 0
        End If
        tiko_Documents(documentIndex).tab_visible = 0
        If tiko_ActiveDocument = documentIndex Then
            tiko_ActiveDocument = -1
            For candidateIndex As Integer = documentIndex - 1 To 0 Step -1
                If tiko_Documents(candidateIndex).tab_visible <> 0 AndAlso _
                   tiko_Documents(candidateIndex).is_missing = 0 Then
                    tiko_ActiveDocument = candidateIndex
                    Exit For
                End If
            Next candidateIndex
            If tiko_ActiveDocument < 0 Then
                For candidateIndex As Integer = documentIndex + 1 To _
                    tiko_DocumentCount - 1
                    If tiko_Documents(candidateIndex).tab_visible <> 0 AndAlso _
                       tiko_Documents(candidateIndex).is_missing = 0 Then
                        tiko_ActiveDocument = candidateIndex
                        Exit For
                    End If
                Next candidateIndex
            End If
        End If
        If tiko_ActiveDocument >= 0 Then
            tiko_DisplayDocument(tiko_ActiveDocument)
        Else
            textbox_SetText(tiko_Editor, "", -1)
            tiko_LastCapturedChange = _
                Cast(TextBoxData Ptr, tiko_Editor->data)->change_serial
            tiko_UpdateWindowTitle
            tiko_RefreshDocumentList
        End If
        Return
    End If

    For moveIndex As Integer = documentIndex To tiko_DocumentCount - 2
        tiko_Documents(moveIndex) = tiko_Documents(moveIndex + 1)
    Next moveIndex

    tiko_DocumentCount -= 1
    tiko_Documents(tiko_DocumentCount).path = ""
    tiko_Documents(tiko_DocumentCount).title = ""
    tiko_Documents(tiko_DocumentCount).build_profile_id = ""
    tiko_Documents(tiko_DocumentCount).text = ""
    tiko_Documents(tiko_DocumentCount).saved_text = ""
    tiko_Documents(tiko_DocumentCount).cursor_pos = 0
    tiko_Documents(tiko_DocumentCount).cursor_virtual_space = 0
    tiko_Documents(tiko_DocumentCount).vertical_scroll = 0
    tiko_ResetDocumentSplitState(tiko_DocumentCount)
    tiko_Documents(tiko_DocumentCount).dirty = 0
    tiko_Documents(tiko_DocumentCount).file_encoding = _
        TIKO_FILE_ENCODING_UTF8
    tiko_Documents(tiko_DocumentCount).saved_file_encoding = _
        TIKO_FILE_ENCODING_UTF8
    tiko_Documents(tiko_DocumentCount).line_ending = 0
    tiko_Documents(tiko_DocumentCount).saved_line_ending = 0
    tiko_Documents(tiko_DocumentCount).file_type = 0
    tiko_Documents(tiko_DocumentCount).file_type_id = ""
    tiko_Documents(tiko_DocumentCount).tab_visible = 0
    tiko_Documents(tiko_DocumentCount).is_missing = 0
    tiko_Documents(tiko_DocumentCount).functions_collapsed = 0
    tiko_Documents(tiko_DocumentCount).bookmarks_collapsed = 0
    tiko_Documents(tiko_DocumentCount).bookmark_count = 0
    tiko_Documents(tiko_DocumentCount).breakpoint_count = 0
    tiko_Documents(tiko_DocumentCount).fold_count = 0
    tiko_Documents(tiko_DocumentCount).fold_header_cache_valid = 0
    tiko_Documents(tiko_DocumentCount).fold_header_count = 0
    tiko_Documents(tiko_DocumentCount).breakpoints = ""
    tiko_Documents(tiko_DocumentCount).foldpoints = ""

    If tiko_DocumentCount = 0 Then
        tiko_ActiveDocument = -1
        tiko_ClearDocumentView
    Else
        If tiko_ActiveDocument > documentIndex Then tiko_ActiveDocument -= 1
        If tiko_ActiveDocument >= tiko_DocumentCount Then _
            tiko_ActiveDocument = tiko_DocumentCount - 1
        tiko_DisplayDocument(tiko_ActiveDocument)
    End If

End Sub


Sub tiko_ClearDocumentRecords()

    ' Release each source and metadata string before replacing a workspace.
    Dim As Integer documentLimit = tiko_DocumentCount
    Dim As Integer functionLimit = tiko_FunctionCount

    If documentLimit < 0 Then documentLimit = 0
    If documentLimit > TIKO_MAX_DOCUMENTS Then _
        documentLimit = TIKO_MAX_DOCUMENTS
    If functionLimit < 0 Then functionLimit = 0
    If functionLimit > TIKO_MAX_FUNCTIONS Then _
        functionLimit = TIKO_MAX_FUNCTIONS

    For documentIndex As Integer = 0 To documentLimit - 1
        With tiko_Documents(documentIndex)
            .path = ""
            .title = ""
            .build_profile_id = ""
            .text = ""
            .saved_text = ""
            .cursor_pos = 0
            .cursor_virtual_space = 0
            .vertical_scroll = 0
            .dirty = 0
            .file_encoding = TIKO_FILE_ENCODING_UTF8
            .saved_file_encoding = TIKO_FILE_ENCODING_UTF8
            .line_ending = 0
            .saved_line_ending = 0
            .file_type = 0
            .file_type_id = ""
            .tab_visible = 0
            .is_missing = 0
            .functions_collapsed = 0
            .bookmarks_collapsed = 0
            .bookmark_count = 0
            .breakpoint_count = 0
            .breakpoints = ""
            .fold_count = 0
            .fold_header_cache_valid = 0
            .fold_header_count = 0
            .foldpoints = ""
        End With
        tiko_ResetDocumentSplitState(documentIndex)
    Next documentIndex

    For functionIndex As Integer = 0 To functionLimit - 1
        tiko_FunctionEntries(functionIndex).name = ""
        tiko_FunctionEntries(functionIndex).document_index = -1
        tiko_FunctionEntries(functionIndex).is_document_header = 0
        tiko_FunctionEntries(functionIndex).line_number = 0
        tiko_FunctionEntries(functionIndex).position = 0
    Next functionIndex

    tiko_DocumentCount = 0
    tiko_ActiveDocument = -1
    tiko_FunctionCount = 0
    tiko_FunctionDocument = -1
    tiko_LastPositionDocument = -1
    tiko_LastPositionCursor = 0
    tiko_ExplorerContextDocument = -1
    tiko_BookmarkContextDocument = -1
    tiko_BookmarkContextIndex = -1

End Sub


Sub tiko_ClearDocumentView()

    ' Tiko permits an empty workspace with no selected tab. Keep the editor
    ' hidden and unfocused until the user opens or creates a source file.
    Dim As Integer functionLimit = tiko_FunctionCount
    Dim As TextBoxData Ptr editorData

    tiko_CompletionClose
    tiko_CompletionInvalidateCaches
    tiko_CallTipClose
    tiko_CallTipInvalidate

    If tiko_EditorPrimary <> 0 AndAlso tiko_EditorPrimary->data <> 0 Then
        textbox_SetText(tiko_EditorPrimary, "", -1)
        editorData = Cast(TextBoxData Ptr, tiko_EditorPrimary->data)
        tiko_LastCapturedChange = editorData->change_serial
        tiko_SplitPrimarySerial = editorData->change_serial
    End If

    If tiko_EditorSecondary <> 0 AndAlso _
       tiko_EditorSecondary->data <> 0 Then
        textbox_SetText(tiko_EditorSecondary, "", -1)
        editorData = Cast(TextBoxData Ptr, tiko_EditorSecondary->data)
        tiko_SplitSecondarySerial = editorData->change_serial
    End If

    If gui_GetFocus() = tiko_EditorPrimary OrElse _
       gui_GetFocus() = tiko_EditorSecondary Then gui_SetFocus(0)

    tiko_ActiveDocument = -1
    tiko_Editor = tiko_EditorPrimary
    tiko_LastEditorFocus = tiko_EditorPrimary
    tiko_EditorSplitMode = TIKO_SPLIT_NONE
    tiko_SplitDividerX = -1
    tiko_SplitDividerY = -1
    If tiko_DocumentCount = 0 Then
        If functionLimit < 0 Then functionLimit = 0
        If functionLimit > TIKO_MAX_FUNCTIONS Then _
            functionLimit = TIKO_MAX_FUNCTIONS
        For functionIndex As Integer = 0 To functionLimit - 1
            tiko_FunctionEntries(functionIndex).name = ""
            tiko_FunctionEntries(functionIndex).document_index = -1
            tiko_FunctionEntries(functionIndex).is_document_header = 0
            tiko_FunctionEntries(functionIndex).line_number = 0
            tiko_FunctionEntries(functionIndex).position = 0
        Next functionIndex
        tiko_FunctionCount = 0
        tiko_FunctionDocument = -1
        tiko_LastPositionDocument = -1
        tiko_LastPositionCursor = 0
        tiko_ExplorerContextDocument = -1
        tiko_BookmarkContextDocument = -1
        tiko_BookmarkContextIndex = -1
    End If
    tiko_RefreshDocumentList
    tiko_UpdateWindowTitle
    tiko_ResizeWidgets

End Sub


Private Sub tiko_CloseAllTabs()

    If tiko_ProjectActive <> 0 Then
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).dirty <> 0 Then
                tiko_AdjustBookmarks( _
                    tiko_Documents(documentIndex), tiko_Documents(documentIndex).text, _
                    tiko_Documents(documentIndex).saved_text _
                )
                tiko_Documents(documentIndex).text = _
                    tiko_Documents(documentIndex).saved_text
                tiko_Documents(documentIndex).dirty = 0
            End If
            tiko_Documents(documentIndex).tab_visible = 0
        Next documentIndex
        tiko_ActiveDocument = -1
        tiko_ClearDocumentView
        tiko_SetStatus("All project files closed")
    Else
        tiko_ClearDocumentRecords
        tiko_ClearDocumentView
        tiko_SetStatus("All files closed")
    End If

End Sub


Private Sub tiko_CloseAllDocuments()

    Dim As Integer dialogHeight = 150
    Dim As Integer dialogWidth = 420
    Dim As Integer screenHeight
    Dim As Integer screenWidth

    tiko_CaptureActiveDocument
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).tab_visible = 0 Then Continue For
        If tiko_Documents(documentIndex).dirty = 0 Then Continue For
        If tiko_ActiveDialog <> 0 Then Return
        backend_GetSize screenWidth, screenHeight
        tiko_ConfirmAction = TIKO_CONFIRM_CLOSE_ALL
        tiko_ActiveDialog = confirmdialog_Create( _
            "tiko_close_all_confirm", tiko_TranslateUI("Unsaved source"), _
            tiko_TranslateUI("Discard all unsaved document changes?"), _
            (screenWidth - dialogWidth) \ 2, _
            (screenHeight - dialogHeight) \ 2, _
            tiko_TranslateUI("Discard All") _
        )
        If tiko_ActiveDialog <> 0 Then
            tiko_ActiveDialogKind = TIKO_DIALOG_CONFIRM
            gui_AddWidget(tiko_ActiveDialog)
        End If
        Return
    Next documentIndex

    tiko_CloseAllTabs

End Sub


Private Sub tiko_CloseTabsNow(ByVal closeScope As Integer)

    Dim As Integer activeTabIndex = -1
    Dim As Integer shouldClose(0 To TIKO_MAX_DOCUMENTS - 1)

    If closeScope < TIKO_CLOSE_TABS_OTHERS OrElse _
       closeScope > TIKO_CLOSE_TABS_RIGHT Then Return
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return

    For documentIndex As Integer = 0 To TIKO_MAX_DOCUMENTS - 1
        shouldClose(documentIndex) = 0
    Next documentIndex

    For tabIndex As Integer = 0 To tiko_DocumentCount - 1
        Dim As Integer documentIndex = tiko_TabVisibleDocumentAt(tabIndex)
        If documentIndex < 0 Then Exit For
        If documentIndex = tiko_ActiveDocument Then
            activeTabIndex = tabIndex
            Exit For
        End If
    Next tabIndex
    If activeTabIndex < 0 Then Return

    ' Record targets before mutating the document list; removals shift indices.
    For tabIndex As Integer = 0 To tiko_DocumentCount - 1
        Dim As Integer documentIndex = tiko_TabVisibleDocumentAt(tabIndex)
        If documentIndex < 0 Then Exit For
        Select Case closeScope
        Case TIKO_CLOSE_TABS_OTHERS
            If documentIndex <> tiko_ActiveDocument Then _
                shouldClose(documentIndex) = -1
        Case TIKO_CLOSE_TABS_LEFT
            If tabIndex < activeTabIndex Then shouldClose(documentIndex) = -1
        Case TIKO_CLOSE_TABS_RIGHT
            If tabIndex > activeTabIndex Then shouldClose(documentIndex) = -1
        End Select
    Next tabIndex

    If tiko_ProjectActive <> 0 Then
        ' Closing a project tab keeps the source in the project explorer.
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If shouldClose(documentIndex) = 0 Then Continue For
            If tiko_Documents(documentIndex).dirty <> 0 Then
                tiko_AdjustBookmarks( _
                    tiko_Documents(documentIndex), _
                    tiko_Documents(documentIndex).text, _
                    tiko_Documents(documentIndex).saved_text _
                )
                tiko_Documents(documentIndex).text = _
                    tiko_Documents(documentIndex).saved_text
                tiko_Documents(documentIndex).dirty = 0
            End If
            tiko_Documents(documentIndex).tab_visible = 0
        Next documentIndex
        tiko_DisplayDocument(tiko_ActiveDocument)
    Else
        For documentIndex As Integer = tiko_DocumentCount - 1 To 0 Step -1
            If shouldClose(documentIndex) <> 0 Then _
                tiko_RemoveDocument(documentIndex)
        Next documentIndex
        If tiko_ActiveDocument >= 0 AndAlso _
           tiko_ActiveDocument < tiko_DocumentCount Then _
            tiko_DisplayDocument(tiko_ActiveDocument)
    End If

    tiko_CallTipInvalidate
    Select Case closeScope
    Case TIKO_CLOSE_TABS_LEFT: tiko_SetStatus("Closed tabs on the left")
    Case TIKO_CLOSE_TABS_RIGHT: tiko_SetStatus("Closed tabs on the right")
    Case Else: tiko_SetStatus("Closed all other files")
    End Select

End Sub


Private Sub tiko_RequestCloseTabs(ByVal closeScope As Integer)

    Dim As Integer activeTabIndex = -1
    Dim As Integer dialogHeight = 150
    Dim As Integer dialogWidth = 420
    Dim As Integer hasTargetTabs
    Dim As Integer hasDirtyTargetTabs
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As String confirmMessage
    Dim As String confirmButton
    Dim As String confirmName

    If closeScope < TIKO_CLOSE_TABS_OTHERS OrElse _
       closeScope > TIKO_CLOSE_TABS_RIGHT Then Return

    tiko_CaptureActiveDocument
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then
        tiko_SetStatus("There is no active file")
        Return
    End If

    For tabIndex As Integer = 0 To tiko_DocumentCount - 1
        Dim As Integer documentIndex = tiko_TabVisibleDocumentAt(tabIndex)
        If documentIndex < 0 Then Exit For
        If documentIndex = tiko_ActiveDocument Then
            activeTabIndex = tabIndex
            Exit For
        End If
    Next tabIndex
    If activeTabIndex < 0 Then Return

    For tabIndex As Integer = 0 To tiko_DocumentCount - 1
        Dim As Integer documentIndex = tiko_TabVisibleDocumentAt(tabIndex)
        If documentIndex < 0 Then Exit For
        Select Case closeScope
        Case TIKO_CLOSE_TABS_OTHERS
            If documentIndex = tiko_ActiveDocument Then Continue For
        Case TIKO_CLOSE_TABS_LEFT
            If tabIndex >= activeTabIndex Then Continue For
        Case TIKO_CLOSE_TABS_RIGHT
            If tabIndex <= activeTabIndex Then Continue For
        End Select
        hasTargetTabs = -1
        If tiko_Documents(documentIndex).dirty <> 0 Then _
            hasDirtyTargetTabs = -1
    Next tabIndex

    If hasTargetTabs = 0 Then
        Select Case closeScope
        Case TIKO_CLOSE_TABS_LEFT
            tiko_SetStatus("There are no tabs on the left")
        Case TIKO_CLOSE_TABS_RIGHT
            tiko_SetStatus("There are no tabs on the right")
        Case Else
            tiko_SetStatus("There are no other open files")
        End Select
        Return
    End If

    If hasDirtyTargetTabs = 0 Then
        tiko_CloseTabsNow(closeScope)
        Return
    End If

    Select Case closeScope
    Case TIKO_CLOSE_TABS_LEFT
        confirmMessage = "Discard changes to all tabs on the left?"
        confirmButton = "Discard Left"
        confirmName = "tiko_close_left_confirm"
    Case TIKO_CLOSE_TABS_RIGHT
        confirmMessage = "Discard changes to all tabs on the right?"
        confirmButton = "Discard Right"
        confirmName = "tiko_close_right_confirm"
    Case Else
        confirmMessage = "Discard changes to all other open files?"
        confirmButton = "Discard Others"
        confirmName = "tiko_close_others_confirm"
    End Select

    If tiko_ActiveDialog <> 0 Then Return
    backend_GetSize screenWidth, screenHeight
    tiko_PendingCloseTabScope = closeScope
    tiko_ConfirmAction = TIKO_CONFIRM_CLOSE_TABS
    tiko_ActiveDialog = confirmdialog_Create( _
        confirmName, tiko_TranslateUI("Unsaved source"), _
        tiko_TranslateUI(confirmMessage), _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, tiko_TranslateUI(confirmButton) _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_CONFIRM
        gui_AddWidget(tiko_ActiveDialog)
    Else
        tiko_ConfirmAction = TIKO_CONFIRM_NONE
        tiko_SetStatus("Could not open the close confirmation")
    End If

End Sub


Sub tiko_CloseOtherDocuments()
    tiko_RequestCloseTabs(TIKO_CLOSE_TABS_OTHERS)
End Sub


Sub tiko_CloseTabsOnLeft()
    tiko_RequestCloseTabs(TIKO_CLOSE_TABS_LEFT)
End Sub


Sub tiko_CloseTabsOnRight()
    tiko_RequestCloseTabs(TIKO_CLOSE_TABS_RIGHT)
End Sub


Private Sub tiko_RemoveProjectDocumentNow(ByVal documentIndex As Integer)

    Dim As Integer newActiveDocument = -1
    Dim As String removedFilename
    Dim As String projectFilename = tiko_ProjectPath

    If tiko_ProjectActive = 0 OrElse documentIndex < 0 OrElse _
       documentIndex >= tiko_DocumentCount Then Return

    tiko_CaptureActiveDocument
    removedFilename = tiko_Documents(documentIndex).path
    If removedFilename = "" Then
        tiko_SetStatus("The selected file is not saved in the project")
        Return
    End If

    If tiko_Documents(documentIndex).is_missing <> 0 AndAlso _
       tiko_ProjectMissingCount > 0 Then tiko_ProjectMissingCount -= 1

    If documentIndex = tiko_ActiveDocument Then
        For candidateIndex As Integer = documentIndex - 1 To 0 Step -1
            If tiko_Documents(candidateIndex).tab_visible <> 0 AndAlso _
               tiko_Documents(candidateIndex).is_missing = 0 Then
                newActiveDocument = candidateIndex
                Exit For
            End If
        Next candidateIndex
        If newActiveDocument < 0 Then
            For candidateIndex As Integer = documentIndex + 1 To _
                tiko_DocumentCount - 1
                If tiko_Documents(candidateIndex).tab_visible <> 0 AndAlso _
                   tiko_Documents(candidateIndex).is_missing = 0 Then
                    newActiveDocument = candidateIndex - 1
                    Exit For
                End If
            Next candidateIndex
        End If
    Else
        newActiveDocument = tiko_ActiveDocument
        If newActiveDocument > documentIndex Then newActiveDocument -= 1
    End If

    ' Project serialization follows this list; removing the entry leaves the
    ' source file on disk while removing its project membership.
    For moveIndex As Integer = documentIndex To tiko_DocumentCount - 2
        tiko_Documents(moveIndex) = tiko_Documents(moveIndex + 1)
    Next moveIndex

    tiko_DocumentCount -= 1
    With tiko_Documents(tiko_DocumentCount)
        .path = ""
        .title = ""
        .text = ""
        .saved_text = ""
        .cursor_pos = 0
        .cursor_virtual_space = 0
        .vertical_scroll = 0
        .dirty = 0
        .file_encoding = TIKO_FILE_ENCODING_UTF8
        .saved_file_encoding = TIKO_FILE_ENCODING_UTF8
        .line_ending = 0
        .saved_line_ending = 0
        .file_type = 0
        .file_type_id = ""
        .tab_visible = 0
        .is_missing = 0
        .functions_collapsed = 0
        .bookmarks_collapsed = 0
        .bookmark_count = 0
        .breakpoint_count = 0
        .fold_count = 0
        .fold_header_cache_valid = 0
        .fold_header_count = 0
        .breakpoints = ""
        .foldpoints = ""
    End With
    tiko_ResetDocumentSplitState(tiko_DocumentCount)

    tiko_ActiveDocument = newActiveDocument
    If tiko_LastPositionDocument = documentIndex Then
        tiko_LastPositionDocument = -1
    Elseif tiko_LastPositionDocument > documentIndex Then
        tiko_LastPositionDocument -= 1
    End If
    tiko_FunctionDocument = -1
    tiko_FunctionCount = 0
    tiko_CompletionClose
    tiko_CallTipInvalidate
    If tiko_DocumentCount > 0 AndAlso _
       (tiko_ActiveDocument < 0 OrElse _
        tiko_ActiveDocument >= tiko_DocumentCount) Then
        For candidateIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(candidateIndex).is_missing = 0 Then
                tiko_ActiveDocument = candidateIndex
                tiko_Documents(candidateIndex).tab_visible = -1
                Exit For
            End If
        Next candidateIndex
    End If

    If tiko_ActiveDocument >= 0 AndAlso _
       tiko_ActiveDocument < tiko_DocumentCount Then
        tiko_DisplayDocument(tiko_ActiveDocument)
    Else
        tiko_ActiveDocument = -1
        textbox_SetText(tiko_Editor, "", -1)
        If tiko_Editor <> 0 AndAlso tiko_Editor->data <> 0 Then _
            tiko_LastCapturedChange = _
                Cast(TextBoxData Ptr, tiko_Editor->data)->change_serial
    End If

    tiko_RefreshDocumentList
    tiko_UpdateWindowTitle
    tiko_ResizeWidgets
    tiko_PendingProjectRemoval = -1
    If projectFilename <> "" Then
        If tiko_SaveProjectFile(projectFilename) <> 0 Then _
            tiko_SetStatus( _
                "Removed " & tiko_GetBaseName(removedFilename) & _
                " from project" _
            )
    Else
        tiko_SetStatus( _
            "Removed " & tiko_GetBaseName(removedFilename) & " from project" _
        )
    End If

End Sub


Sub tiko_RequestRemoveProjectDocument()

    Dim As Integer dialogHeight = 150
    Dim As Integer dialogWidth = 420
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As String documentName

    If tiko_ProjectActive = 0 Then Return
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return
    If tiko_ActiveDialog <> 0 Then Return
    If tiko_DebuggerActive <> 0 Then
        tiko_SetStatus("Stop debugging before removing a project file")
        Return
    End If

    tiko_CaptureActiveDocument
    If tiko_Documents(tiko_ActiveDocument).path = "" Then
        tiko_SetStatus("The selected file is not saved in the project")
        Return
    End If
    If tiko_Documents(tiko_ActiveDocument).dirty = 0 Then
        tiko_RemoveProjectDocumentNow(tiko_ActiveDocument)
        Return
    End If

    backend_GetSize screenWidth, screenHeight
    documentName = tiko_Documents(tiko_ActiveDocument).title
    tiko_PendingProjectRemoval = tiko_ActiveDocument
    tiko_ConfirmAction = TIKO_CONFIRM_REMOVE_PROJECT_DOCUMENT
    tiko_ActiveDialog = confirmdialog_Create( _
        "tiko_remove_project_file_confirm", _
        tiko_TranslateUI("Unsaved source"), _
        tiko_TranslateUI("Discard changes to") & " " & documentName & " " & _
            tiko_TranslateUI("and remove it from the project?"), _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, tiko_TranslateUI("Remove") _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_CONFIRM
        gui_AddWidget(tiko_ActiveDialog)
    Else
        tiko_PendingProjectRemoval = -1
        tiko_ConfirmAction = TIKO_CONFIRM_NONE
        tiko_SetStatus("Could not open the remove confirmation")
    End If

End Sub

' -------------------------------------------------------------------------
' File dialogs and document persistence
' -------------------------------------------------------------------------

Private Sub tiko_OpenFileDialog()

    Dim As Integer dialogHeight = 340
    Dim As Integer dialogWidth = 400
    Dim As Integer screenHeight
    Dim As Integer screenWidth

    If tiko_ActiveDialog <> 0 Then Exit Sub
    backend_GetSize screenWidth, screenHeight
    tiko_ActiveDialog = filedialog_CreateAtPath( _
        "tiko_open_dialog", _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, CurDir _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_OPEN
        gui_AddWidget(tiko_ActiveDialog)
    End If

End Sub


Sub tiko_OpenInsertFileDialog()

    Dim As Integer dialogHeight = 340
    Dim As Integer dialogWidth = 400
    Dim As Integer screenHeight
    Dim As Integer screenWidth

    If tiko_ActiveDialog <> 0 Then Exit Sub
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then
        tiko_SetStatus("There is no active file")
        Return
    End If

    tiko_CaptureActiveDocument
    backend_GetSize screenWidth, screenHeight
    tiko_ActiveDialog = filedialog_CreateAtPath( _
        "tiko_insert_file_dialog", _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, CurDir _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_INSERT_FILE
        gui_AddWidget(tiko_ActiveDialog)
    Else
        tiko_SetStatus("Could not open Insert File")
    End If

End Sub


Private Sub tiko_OpenTemplateDialog()

    Dim As Integer dialogHeight = 340
    Dim As Integer dialogWidth = 400
    Dim As Integer screenHeight
    Dim As Integer screenWidth

    If tiko_ActiveDialog <> 0 Then Exit Sub
    backend_GetSize screenWidth, screenHeight
    tiko_ActiveDialog = filedialog_CreateAtPath( _
        "tiko_template_dialog", _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, CurDir _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_OPEN_TEMPLATE
        gui_AddWidget(tiko_ActiveDialog)
    End If

End Sub


Private Sub tiko_OpenSaveDialog(ByVal afterSaveAction As Integer)

    Dim As Integer dialogHeight = 340
    Dim As Integer dialogWidth = 400
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As String suggestedName = "untitled.bas"

    If tiko_ActiveDialog <> 0 Then Exit Sub
    If tiko_ActiveDocument >= 0 AndAlso _
       tiko_ActiveDocument < tiko_DocumentCount AndAlso _
       tiko_Documents(tiko_ActiveDocument).path <> "" Then
        suggestedName = tiko_GetBaseName( _
            tiko_Documents(tiko_ActiveDocument).path _
        )
    End If

    backend_GetSize screenWidth, screenHeight
    tiko_ActiveDialog = filedialog_CreateSaveAtPath( _
        "tiko_save_dialog", _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, CurDir, suggestedName _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_SAVE
        tiko_AfterSaveAction = afterSaveAction
        gui_AddWidget(tiko_ActiveDialog)
    End If

End Sub


Sub tiko_OpenRenameDialog()

    Dim As Integer dialogHeight = 340
    Dim As Integer dialogWidth = 400
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As String sourcePath
    Dim As String sourceDirectory

    If tiko_ActiveDialog <> 0 Then Exit Sub
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then
        tiko_SetStatus("There is no active document to rename")
        Return
    End If
    sourcePath = tiko_Documents(tiko_ActiveDocument).path
    If sourcePath = "" Then
        tiko_SetStatus("Save the document before renaming it")
        Return
    End If

    sourceDirectory = tiko_ProjectDirectory(sourcePath)
    If sourceDirectory = "" Then sourceDirectory = CurDir
    backend_GetSize screenWidth, screenHeight
    tiko_ActiveDialog = filedialog_CreateSaveAtPath( _
        "tiko_rename_dialog", _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, sourceDirectory, _
        tiko_GetBaseName(sourcePath) _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_RENAME
        gui_AddWidget(tiko_ActiveDialog)
    Else
        tiko_SetStatus("Could not open Rename")
    End If

End Sub


Private Sub tiko_RenameCurrentDocument(ByVal destinationPath As String)

    Dim As Integer attributes
    Dim As Integer destinationExists
    Dim As String sourcePath

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return
    sourcePath = tiko_Documents(tiko_ActiveDocument).path
    If sourcePath = "" OrElse destinationPath = "" Then Return
    If InStr(destinationPath, Chr(10)) <> 0 OrElse _
       InStr(destinationPath, Chr(13)) <> 0 OrElse _
       Len(destinationPath) > 4096 Then
        tiko_SetStatus("The new file path is invalid or too long")
        Return
    End If
    If tiko_PathsEqual(sourcePath, destinationPath) <> 0 Then
        tiko_SetStatus("The source already has that filename")
        Return
    End If
    If tiko_IsPathOpen(destinationPath, tiko_ActiveDocument) <> 0 Then
        tiko_SetStatus("That file is already open in another document")
        Return
    End If
    attributes = 0
    If Dir( _
        sourcePath, _
        fbNormal Or fbReadOnly Or fbHidden Or fbSystem Or fbArchive, _
        attributes _
    ) = "" Then
        tiko_SetStatus("The source file no longer exists: " & sourcePath)
        Return
    End If

    attributes = 0
    If Dir(destinationPath, fbDirectory, attributes) <> "" AndAlso _
       (attributes And fbDirectory) <> 0 Then
        tiko_SetStatus("Choose a filename, not a directory")
        Return
    End If
    attributes = 0
    destinationExists = IIf( _
        Dir( _
            destinationPath, _
            fbNormal Or fbReadOnly Or fbHidden Or fbSystem Or fbArchive, _
            attributes _
        ) <> "", -1, 0 _
    )
    If destinationExists <> 0 Then
        tiko_SetStatus("That filename already exists, choose another name")
        Return
    End If

    If Name(sourcePath, destinationPath) <> 0 Then
        tiko_SetStatus("Could not rename the source file")
        Return
    End If

    tiko_Documents(tiko_ActiveDocument).path = destinationPath
    tiko_Documents(tiko_ActiveDocument).title = _
        tiko_GetBaseName(destinationPath)
    If tiko_ProjectActive = 0 Then _
        tiko_Documents(tiko_ActiveDocument).file_type = _
            tiko_InferFileType(destinationPath)
    tiko_RecordRecentFile(destinationPath)
    tiko_RefreshDocumentList
    tiko_UpdateWindowTitle

    tiko_SetStatus("Renamed to " & destinationPath)

End Sub


Private Sub tiko_OpenDocument(ByVal filename As String)

    Dim As Integer fileLineEnding
    Dim As Integer fileEncoding
    Dim As String errorText
    Dim As String fileText

    If filename = "" Then Exit Sub

    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_PathsEqual(tiko_Documents(documentIndex).path, filename) <> 0 Then
            tiko_ActivateDocument(documentIndex)
            tiko_RecordRecentFile(filename)
            tiko_SetStatus("Already open: " & filename)
            Exit Sub
        End If
    Next documentIndex

    If tiko_DocumentCount >= TIKO_MAX_DOCUMENTS Then
        tiko_SetStatus("Close a document before opening another")
        Exit Sub
    End If

    If tiko_ReadFile( _
        filename, fileText, errorText, fileEncoding, fileLineEnding _
    ) = 0 Then
        tiko_SetStatus(errorText)
        Return
    End If

    If tiko_DocumentCount = 1 AndAlso tiko_ActiveDocument = 0 AndAlso _
       tiko_Documents(0).path = "" AndAlso _
       tiko_Documents(0).dirty = 0 AndAlso _
       tiko_Documents(0).text = "" Then
        tiko_Documents(0).path = filename
        tiko_Documents(0).title = tiko_GetBaseName(filename)
        tiko_Documents(0).text = fileText
        tiko_Documents(0).saved_text = fileText
        tiko_Documents(0).cursor_pos = 0
        tiko_Documents(0).cursor_virtual_space = 0
        tiko_Documents(0).vertical_scroll = 0
        tiko_ResetDocumentSplitState(0)
        tiko_Documents(0).dirty = 0
        tiko_Documents(0).file_encoding = fileEncoding
        tiko_Documents(0).saved_file_encoding = fileEncoding
        tiko_Documents(0).line_ending = fileLineEnding
        tiko_Documents(0).saved_line_ending = fileLineEnding
        tiko_Documents(0).file_type = tiko_InferFileType(filename)
        tiko_Documents(0).file_type_id = ""
        tiko_Documents(0).tab_visible = -1
        tiko_Documents(0).is_missing = 0
        tiko_Documents(0).functions_collapsed = 0
        tiko_Documents(0).bookmarks_collapsed = 0
        tiko_Documents(0).bookmark_count = 0
        tiko_Documents(0).breakpoint_count = 0
        tiko_Documents(0).fold_count = 0
        tiko_Documents(0).fold_header_cache_valid = 0
        tiko_Documents(0).fold_header_count = 0
        tiko_Documents(0).breakpoints = ""
        tiko_Documents(0).foldpoints = ""
        tiko_DisplayDocument(0)
        tiko_RecordRecentFile(filename)
        tiko_SetStatus("Opened " & filename)
        Return
    End If

    tiko_CaptureActiveDocument
    tiko_ActiveDocument = tiko_DocumentCount
    tiko_DocumentCount += 1
    tiko_Documents(tiko_ActiveDocument).path = filename
    tiko_Documents(tiko_ActiveDocument).title = tiko_GetBaseName(filename)
    tiko_Documents(tiko_ActiveDocument).build_profile_id = _
        tiko_DefaultDocumentBuildProfileId()
    tiko_Documents(tiko_ActiveDocument).text = fileText
    tiko_Documents(tiko_ActiveDocument).saved_text = fileText
    tiko_Documents(tiko_ActiveDocument).cursor_pos = 0
    tiko_Documents(tiko_ActiveDocument).cursor_virtual_space = 0
    tiko_Documents(tiko_ActiveDocument).vertical_scroll = 0
    tiko_ResetDocumentSplitState(tiko_ActiveDocument)
    tiko_Documents(tiko_ActiveDocument).dirty = 0
    tiko_Documents(tiko_ActiveDocument).file_encoding = fileEncoding
    tiko_Documents(tiko_ActiveDocument).saved_file_encoding = fileEncoding
    tiko_Documents(tiko_ActiveDocument).line_ending = fileLineEnding
    tiko_Documents(tiko_ActiveDocument).saved_line_ending = fileLineEnding
    tiko_Documents(tiko_ActiveDocument).file_type = tiko_InferFileType(filename)
    tiko_Documents(tiko_ActiveDocument).file_type_id = ""
    tiko_Documents(tiko_ActiveDocument).tab_visible = -1
    tiko_Documents(tiko_ActiveDocument).is_missing = 0
    tiko_Documents(tiko_ActiveDocument).functions_collapsed = 0
    tiko_Documents(tiko_ActiveDocument).bookmarks_collapsed = 0
    tiko_Documents(tiko_ActiveDocument).bookmark_count = 0
    tiko_Documents(tiko_ActiveDocument).breakpoint_count = 0
    tiko_Documents(tiko_ActiveDocument).fold_count = 0
    tiko_Documents(tiko_ActiveDocument).fold_header_cache_valid = 0
    tiko_Documents(tiko_ActiveDocument).fold_header_count = 0
    tiko_Documents(tiko_ActiveDocument).breakpoints = ""
    tiko_Documents(tiko_ActiveDocument).foldpoints = ""

    textbox_SetText(tiko_Editor, fileText, -1)
    tiko_LastCapturedChange = Cast(TextBoxData Ptr, tiko_Editor->data)->change_serial
    gui_SetFocus(tiko_Editor)
    tiko_RefreshDocumentList
    tiko_UpdateWindowTitle
    tiko_RecordRecentFile(filename)
    tiko_SetStatus("Opened " & filename)

End Sub


Private Sub tiko_OpenTemplate(ByVal filename As String)

    Dim As Integer fileLineEnding
    Dim As Integer fileEncoding
    Dim As String errorText
    Dim As String fileText

    If filename = "" Then Exit Sub
    If tiko_DocumentCount >= TIKO_MAX_DOCUMENTS Then
        tiko_SetStatus("Close a document before opening another")
        Return
    End If
    If tiko_ReadFile( _
        filename, fileText, errorText, fileEncoding, fileLineEnding _
    ) = 0 Then
        tiko_SetStatus(errorText)
        Return
    End If

    tiko_CreateDocument
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return

    With tiko_Documents(tiko_ActiveDocument)
        .text = fileText
        .saved_text = ""
        .dirty = -1
        .file_encoding = fileEncoding
        .saved_file_encoding = TIKO_FILE_ENCODING_UTF8
        .line_ending = fileLineEnding
        .saved_line_ending = 0
        .file_type = tiko_InferFileType(filename)
        .file_type_id = ""
    End With
    If textbox_SetText(tiko_Editor, fileText, -1) = 0 Then
        tiko_Documents(tiko_ActiveDocument).text = ""
        tiko_Documents(tiko_ActiveDocument).saved_text = ""
        tiko_Documents(tiko_ActiveDocument).dirty = 0
        tiko_SetStatus("Could not load the template into the editor")
        Return
    End If
    tiko_LastCapturedChange = Cast(TextBoxData Ptr, tiko_Editor->data)->change_serial
    tiko_RefreshDocumentList
    tiko_UpdateWindowTitle
    tiko_SetStatus("Opened template " & filename)

End Sub


Private Sub tiko_SaveCurrentDocument()

    Dim As String errorText
    Dim As String sourceText

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Exit Sub
    tiko_CaptureActiveDocument
    If tiko_Documents(tiko_ActiveDocument).path = "" Then
        tiko_OpenSaveDialog(TIKO_AFTER_SAVE_NONE)
        Return
    End If

    sourceText = tiko_FormatDocumentForSave( _
        tiko_ActiveDocument, errorText _
    )
    If errorText <> "" Then
        tiko_SetStatus(errorText)
        Return
    End If
    If tiko_SaveFile( _
        tiko_Documents(tiko_ActiveDocument).path, sourceText, errorText _
    ) = 0 Then
        tiko_SetStatus(errorText)
        Return
    End If

    tiko_Documents(tiko_ActiveDocument).saved_text = _
        tiko_Documents(tiko_ActiveDocument).text
    tiko_Documents(tiko_ActiveDocument).saved_line_ending = _
        tiko_Documents(tiko_ActiveDocument).line_ending
    tiko_Documents(tiko_ActiveDocument).saved_file_encoding = _
        tiko_Documents(tiko_ActiveDocument).file_encoding
    tiko_Documents(tiko_ActiveDocument).dirty = 0
    tiko_RecordRecentFile(tiko_Documents(tiko_ActiveDocument).path)
    tiko_RefreshDocumentList
    tiko_UpdateWindowTitle
    tiko_SetStatus("Saved " & tiko_Documents(tiko_ActiveDocument).path)

End Sub


Private Sub tiko_SaveCurrentAs()
    tiko_CaptureActiveDocument
    tiko_OpenSaveDialog(TIKO_AFTER_SAVE_NONE)
End Sub


Private Sub tiko_SaveAllDocuments()

    If tiko_SaveAllPending <> 0 OrElse tiko_DocumentCount <= 0 Then Return
    tiko_CaptureActiveDocument
    tiko_SaveAllOriginalActive = tiko_ActiveDocument
    tiko_SaveAllPending = -1
    tiko_ContinueSaveAll(0)

End Sub


Private Sub tiko_ContinueSaveAll(ByVal firstDocument As Integer)

    Dim As String errorText
    Dim As String sourceText

    For documentIndex As Integer = firstDocument To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).dirty = 0 Then Continue For

        If tiko_Documents(documentIndex).path = "" Then
            tiko_SaveAllNextDocument = documentIndex + 1
            tiko_DisplayDocument(documentIndex)
            tiko_OpenSaveDialog(TIKO_AFTER_SAVE_SAVE_ALL)
            If tiko_ActiveDialog = 0 Then
                tiko_SaveAllPending = 0
                tiko_BuildAfterSaveAll = 0
                If tiko_SaveAllOriginalActive >= 0 AndAlso _
                   tiko_SaveAllOriginalActive < tiko_DocumentCount Then _
                    tiko_DisplayDocument(tiko_SaveAllOriginalActive)
                tiko_SetStatus("Could not open Save As for Save All")
            End If
            Return
        End If

        sourceText = tiko_FormatDocumentForSave(documentIndex, errorText)
        If errorText <> "" Then
            tiko_SaveAllPending = 0
            tiko_BuildAfterSaveAll = 0
            If tiko_SaveAllOriginalActive >= 0 AndAlso _
               tiko_SaveAllOriginalActive < tiko_DocumentCount Then _
                tiko_DisplayDocument(tiko_SaveAllOriginalActive)
            tiko_SetStatus(errorText)
            Return
        End If
        If tiko_SaveFile( _
            tiko_Documents(documentIndex).path, sourceText, errorText _
        ) = 0 Then
            tiko_SaveAllPending = 0
            tiko_BuildAfterSaveAll = 0
            If tiko_SaveAllOriginalActive >= 0 AndAlso _
               tiko_SaveAllOriginalActive < tiko_DocumentCount Then _
                tiko_DisplayDocument(tiko_SaveAllOriginalActive)
            tiko_SetStatus(errorText)
            Return
        End If

        tiko_Documents(documentIndex).saved_text = _
            tiko_Documents(documentIndex).text
        tiko_Documents(documentIndex).saved_line_ending = _
            tiko_Documents(documentIndex).line_ending
        tiko_Documents(documentIndex).saved_file_encoding = _
            tiko_Documents(documentIndex).file_encoding
        tiko_Documents(documentIndex).dirty = 0
        tiko_RecordRecentFile(tiko_Documents(documentIndex).path)
    Next documentIndex

    tiko_SaveAllPending = 0
    If tiko_SaveAllOriginalActive >= 0 AndAlso _
       tiko_SaveAllOriginalActive < tiko_DocumentCount AndAlso _
       tiko_ActiveDocument <> tiko_SaveAllOriginalActive Then _
        tiko_DisplayDocument(tiko_SaveAllOriginalActive)
    tiko_RefreshDocumentList
    tiko_UpdateWindowTitle
    If tiko_BuildAfterSaveAll <> 0 Then
        Dim As Integer projectBuildAction = tiko_BuildAfterSaveAll
        Dim As Integer runAfterBuild
        Dim As Integer startDebugging
        tiko_BuildAfterSaveAll = 0
        Select Case projectBuildAction
        Case TIKO_AFTER_SAVE_ALL_RUN_PROJECT, _
             TIKO_AFTER_SAVE_ALL_RUN_CURRENT
            runAfterBuild = -1
        Case TIKO_AFTER_SAVE_ALL_DEBUG_PROJECT, _
             TIKO_AFTER_SAVE_ALL_DEBUG_CURRENT
            startDebugging = -1
        End Select
        tiko_BuildCurrentDocument(runAfterBuild, startDebugging)
    Else
        tiko_SetStatus("Saved all modified documents")
    End If

End Sub


Private Sub tiko_ProcessDialog()

    Dim As Integer dialogResult
    Dim As Integer afterSaveAction
    Dim As String dialogName
    Dim As String selectedFile
    Dim As String saveAllStatus

    If tiko_ActiveDialog = 0 Then Exit Sub

    Select Case tiko_ActiveDialogKind
    Case TIKO_DIALOG_OPEN, TIKO_DIALOG_SAVE, _
         TIKO_DIALOG_INSERT_FILE, _
         TIKO_DIALOG_OPEN_TEMPLATE, _
         TIKO_DIALOG_RENAME, _
         TIKO_DIALOG_PROJECT_OPEN, TIKO_DIALOG_PROJECT_SAVE, _
         TIKO_DIALOG_SESSION_OPEN, TIKO_DIALOG_SESSION_SAVE, _
         TIKO_DIALOG_PROJECT_ADD_FILE
        dialogResult = filedialog_GetResultState(tiko_ActiveDialog)
        selectedFile = filedialog_GetSelectedFile(tiko_ActiveDialog)
    Case TIKO_DIALOG_CONFIRM
        dialogResult = confirmdialog_GetResultState(tiko_ActiveDialog)
    Case TIKO_DIALOG_PROJECT_OPTIONS
        dialogResult = tiko_ProjectOptionsGetResult(tiko_ActiveDialog)
    Case TIKO_DIALOG_COMMAND_LINE
        dialogResult = tiko_CommandLineGetResult(tiko_ActiveDialog)
    Case TIKO_DIALOG_ENVIRONMENT_OPTIONS
        dialogResult = tiko_EnvironmentOptionsGetResult(tiko_ActiveDialog)
    Case TIKO_DIALOG_THEME_EDITOR
        dialogResult = tiko_ThemeEditorGetResult(tiko_ActiveDialog)
    Case TIKO_DIALOG_COMPILER_OPTIONS
        tiko_CompilerOptionsUpdate(tiko_ActiveDialog)
        dialogResult = tiko_CompilerOptionsGetResult(tiko_ActiveDialog)
    Case TIKO_DIALOG_EXPLORER_CATEGORIES
        dialogResult = tiko_ExplorerCategoriesDialogGetResult( _
            tiko_ActiveDialog _
        )
    Case TIKO_DIALOG_KEYWORD_LISTS
        tiko_KeywordOptionsUpdate(tiko_ActiveDialog)
        dialogResult = tiko_KeywordOptionsGetResult(tiko_ActiveDialog)
    Case TIKO_DIALOG_USER_TOOLS
        tiko_ProcessUserToolsDialog(tiko_ActiveDialog)
        dialogResult = tiko_UserToolsDialogGetResult(tiko_ActiveDialog)
    Case TIKO_DIALOG_BUILD_PROFILES
        tiko_ProcessBuildProfilesDialog(tiko_ActiveDialog)
        dialogResult = tiko_BuildProfilesDialogGetResult(tiko_ActiveDialog)
    Case TIKO_DIALOG_FIND_IN_FILES
        dialogResult = tiko_FindInFilesDialogGetResult(tiko_ActiveDialog)
    Case TIKO_DIALOG_KEYBOARD_SHORTCUTS
        tiko_KeyboardShortcutsDialogUpdate(tiko_ActiveDialog)
        dialogResult = tiko_KeyboardShortcutsDialogGetResult(tiko_ActiveDialog)
    End Select

    If dialogResult = 0 Then Exit Sub
    If tiko_ActiveDialogKind = TIKO_DIALOG_PROJECT_OPTIONS AndAlso _
       dialogResult > 0 AndAlso _
       tiko_ProjectOptionsCommit(tiko_ActiveDialog) = 0 Then Exit Sub
    If tiko_ActiveDialogKind = TIKO_DIALOG_COMMAND_LINE AndAlso _
       dialogResult > 0 AndAlso _
       tiko_CommandLineCommit(tiko_ActiveDialog) = 0 Then Exit Sub
    If tiko_ActiveDialogKind = TIKO_DIALOG_ENVIRONMENT_OPTIONS AndAlso _
       dialogResult > 0 AndAlso _
       tiko_EnvironmentOptionsCommit(tiko_ActiveDialog) = 0 Then Exit Sub
    If tiko_ActiveDialogKind = TIKO_DIALOG_THEME_EDITOR AndAlso _
       dialogResult > 0 AndAlso _
       tiko_ThemeEditorCommit(tiko_ActiveDialog) = 0 Then Exit Sub
    If tiko_ActiveDialogKind = TIKO_DIALOG_KEYWORD_LISTS AndAlso _
       dialogResult > 0 AndAlso _
       tiko_KeywordOptionsCommit(tiko_ActiveDialog) = 0 Then Exit Sub
    If tiko_ActiveDialogKind = TIKO_DIALOG_USER_TOOLS AndAlso _
       dialogResult > 0 AndAlso _
       tiko_UserToolsDialogCommit(tiko_ActiveDialog) = 0 Then Exit Sub
    If tiko_ActiveDialogKind = TIKO_DIALOG_BUILD_PROFILES AndAlso _
       dialogResult > 0 AndAlso _
       tiko_BuildProfilesDialogCommit(tiko_ActiveDialog) = 0 Then Exit Sub
    If tiko_ActiveDialogKind = TIKO_DIALOG_FIND_IN_FILES AndAlso _
       dialogResult > 0 AndAlso _
       tiko_FindInFilesDialogCommit(tiko_ActiveDialog) = 0 Then Exit Sub
    If tiko_ActiveDialogKind = TIKO_DIALOG_KEYBOARD_SHORTCUTS AndAlso _
       dialogResult > 0 AndAlso _
       tiko_KeyboardShortcutsDialogCommit(tiko_ActiveDialog) = 0 Then Exit Sub
    If tiko_ActiveDialogKind = TIKO_DIALOG_KEYBOARD_SHORTCUTS AndAlso _
       dialogResult < 0 Then _
        tiko_KeyboardShortcutsDialogCancel(tiko_ActiveDialog)
    If tiko_ActiveDialogKind = TIKO_DIALOG_COMPILER_OPTIONS AndAlso _
       dialogResult > 0 AndAlso _
       tiko_CompilerOptionsCommit(tiko_ActiveDialog) = 0 Then Return
    If tiko_ActiveDialogKind = TIKO_DIALOG_EXPLORER_CATEGORIES AndAlso _
       dialogResult > 0 AndAlso _
       tiko_ExplorerCategoriesDialogCommit(tiko_ActiveDialog) = 0 Then Return

    dialogName = tiko_ActiveDialog->name
    gui_RemoveWidget(dialogName)
    tiko_ActiveDialog = 0
    tiko_DialogClosedThisFrame = -1

    Select Case tiko_ActiveDialogKind
    Case TIKO_DIALOG_OPEN
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult > 0 Then tiko_OpenDocument(selectedFile)

    Case TIKO_DIALOG_INSERT_FILE
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult > 0 AndAlso selectedFile <> "" Then _
            tiko_InsertFile(selectedFile)

    Case TIKO_DIALOG_OPEN_TEMPLATE
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult > 0 Then tiko_OpenTemplate(selectedFile)

    Case TIKO_DIALOG_RENAME
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult > 0 AndAlso selectedFile <> "" Then _
            tiko_RenameCurrentDocument(selectedFile)

    Case TIKO_DIALOG_SAVE
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        afterSaveAction = tiko_AfterSaveAction
        If dialogResult > 0 AndAlso selectedFile <> "" Then
            Dim As String errorText
            Dim As String fileText
            If tiko_IsPathOpen(selectedFile, tiko_ActiveDocument) <> 0 Then
                tiko_SetStatus("That file is already open in another document")
                saveAllStatus = "Save All stopped because the file is already open"
            Else
                tiko_CaptureActiveDocument
                fileText = tiko_FormatDocumentForSave( _
                    tiko_ActiveDocument, errorText _
                )
                If errorText <> "" Then
                    tiko_SetStatus(errorText)
                    saveAllStatus = errorText
                Elseif tiko_SaveFile( _
                    selectedFile, fileText, errorText _
                ) <> 0 Then
                    tiko_Documents(tiko_ActiveDocument).path = selectedFile
                    tiko_Documents(tiko_ActiveDocument).title = _
                        tiko_GetBaseName(selectedFile)
                    tiko_Documents(tiko_ActiveDocument).saved_text = _
                        tiko_Documents(tiko_ActiveDocument).text
                    tiko_Documents(tiko_ActiveDocument).saved_line_ending = _
                        tiko_Documents(tiko_ActiveDocument).line_ending
                    tiko_Documents(tiko_ActiveDocument).saved_file_encoding = _
                        tiko_Documents(tiko_ActiveDocument).file_encoding
                    tiko_Documents(tiko_ActiveDocument).dirty = 0
                    tiko_RecordRecentFile(selectedFile)
                    tiko_RefreshDocumentList
                    tiko_UpdateWindowTitle
                    tiko_SetStatus("Saved " & selectedFile)

                    If tiko_AfterSaveAction = TIKO_AFTER_SAVE_BUILD Then
                        tiko_BuildCurrentDocument(0)
                    Elseif tiko_AfterSaveAction = TIKO_AFTER_SAVE_RUN Then
                        tiko_BuildCurrentDocument(-1)
                    Elseif tiko_AfterSaveAction = TIKO_AFTER_SAVE_DEBUG Then
                        tiko_BuildCurrentDocument(0, -1)
                    Elseif tiko_AfterSaveAction = TIKO_AFTER_SAVE_SAVE_ALL Then
                        tiko_AfterSaveAction = TIKO_AFTER_SAVE_NONE
                        tiko_ContinueSaveAll(tiko_SaveAllNextDocument)
                        Return
                    End If
                Else
                    tiko_SetStatus(errorText)
                    saveAllStatus = errorText
                End If
            End If
        End If
        If afterSaveAction = TIKO_AFTER_SAVE_SAVE_ALL Then
            tiko_SaveAllPending = 0
            tiko_BuildAfterSaveAll = 0
            If tiko_SaveAllOriginalActive >= 0 AndAlso _
               tiko_SaveAllOriginalActive < tiko_DocumentCount AndAlso _
               tiko_ActiveDocument <> tiko_SaveAllOriginalActive Then _
                tiko_DisplayDocument(tiko_SaveAllOriginalActive)
            If saveAllStatus = "" Then saveAllStatus = "Save All canceled"
            tiko_SetStatus(saveAllStatus)
        End If
        tiko_AfterSaveAction = TIKO_AFTER_SAVE_NONE

    Case TIKO_DIALOG_PROJECT_OPEN
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult > 0 AndAlso selectedFile <> "" Then _
            tiko_LoadProject(selectedFile)

    Case TIKO_DIALOG_PROJECT_SAVE
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult > 0 AndAlso selectedFile <> "" Then _
            tiko_SaveProjectFile(selectedFile)

    Case TIKO_DIALOG_PROJECT_ADD_FILE
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult > 0 AndAlso selectedFile <> "" Then _
            tiko_AddProjectFile(selectedFile)

    Case TIKO_DIALOG_SESSION_OPEN
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult > 0 AndAlso selectedFile <> "" Then _
            tiko_LoadSession(selectedFile)

    Case TIKO_DIALOG_SESSION_SAVE
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult > 0 AndAlso selectedFile <> "" Then _
            tiko_SaveSessionFile(selectedFile)

    Case TIKO_DIALOG_PROJECT_OPTIONS
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE

    Case TIKO_DIALOG_COMMAND_LINE
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE

    Case TIKO_DIALOG_ENVIRONMENT_OPTIONS
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult = 2 Then tiko_OpenKeywordOptions(0)
        If dialogResult >= 10 AndAlso dialogResult <= 12 Then _
            tiko_OpenKeywordOptions(dialogResult - 10)
        If dialogResult = 3 Then tiko_OpenCompilerOptions()
        If dialogResult = 4 Then tiko_OpenThemeEditor()

    Case TIKO_DIALOG_THEME_EDITOR
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE

    Case TIKO_DIALOG_COMPILER_OPTIONS
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE

    Case TIKO_DIALOG_EXPLORER_CATEGORIES
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE

    Case TIKO_DIALOG_KEYWORD_LISTS
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE

    Case TIKO_DIALOG_USER_TOOLS
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult < 0 Then tiko_RestoreUserToolsDialog

    Case TIKO_DIALOG_BUILD_PROFILES
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult < 0 Then tiko_RestoreBuildProfilesDialog

    Case TIKO_DIALOG_FIND_IN_FILES
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult = TIKO_FIND_DIALOG_RESULT_FIND Then
            tiko_FindInFilesExecute(0)
        Elseif dialogResult = TIKO_FIND_DIALOG_RESULT_REPLACE Then
            tiko_FindInFilesConfirmReplaceAll
        End If

    Case TIKO_DIALOG_KEYBOARD_SHORTCUTS
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE

    Case TIKO_DIALOG_CONFIRM
        tiko_ActiveDialogKind = TIKO_DIALOG_NONE
        If dialogResult > 0 Then tiko_CloseAfterConfirmation
        If tiko_ConfirmAction = TIKO_CONFIRM_USER_TOOL AndAlso _
           dialogResult < 0 Then tiko_PendingUserTool = -1
        If tiko_ConfirmAction = TIKO_CONFIRM_REMOVE_PROJECT_DOCUMENT AndAlso _
           dialogResult < 0 Then tiko_PendingProjectRemoval = -1
        tiko_ConfirmAction = TIKO_CONFIRM_NONE
    End Select

    If tiko_ExplorerActionRestorePending <> 0 AndAlso _
       tiko_ActiveDialog = 0 Then tiko_EndExplorerDocumentAction

End Sub

' -------------------------------------------------------------------------
' Compiler and run commands
' -------------------------------------------------------------------------

Private Sub tiko_RequestBuild( _
    ByVal runAfterBuild As Integer, ByVal startDebugging As Integer _
)

    Dim As Integer projectMainFound
    Dim As Integer projectHasChanges

    If tiko_ActiveCommandTask <> 0 Then
        tiko_SetStatus("Wait for the active build or run to finish")
        Return
    End If
    If tiko_DebuggerActive <> 0 Then
        tiko_SetStatus("Stop the active debugger before starting another build")
        Return
    End If

    If tiko_ProjectActive <> 0 Then
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).file_type = 1 AndAlso _
               tiko_Documents(documentIndex).is_missing = 0 AndAlso _
               tiko_Documents(documentIndex).path <> "" Then
                projectMainFound = -1
                Exit For
            End If
        Next documentIndex
        If projectMainFound = 0 Then
            tiko_SetStatus("Set a valid main file before building the project")
            Return
        End If

        tiko_CaptureActiveDocument
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).dirty <> 0 Then
                projectHasChanges = -1
                Exit For
            End If
        Next documentIndex
        ' With autosave disabled, compile the project's saved files as they are.
        If projectHasChanges <> 0 AndAlso _
           tiko_CompileAutoSaveEnabled <> 0 Then
            If tiko_SaveAllPending <> 0 Then Return
            tiko_BuildAfterSaveAll = IIf( _
                runAfterBuild <> 0, _
                TIKO_AFTER_SAVE_ALL_RUN_PROJECT, _
                IIf( _
                    startDebugging <> 0, _
                    TIKO_AFTER_SAVE_ALL_DEBUG_PROJECT, _
                    TIKO_AFTER_SAVE_ALL_BUILD_PROJECT _
                ) _
            )
            tiko_SaveAllDocuments
            If tiko_SaveAllPending = 0 AndAlso _
               tiko_BuildAfterSaveAll <> 0 Then _
                tiko_BuildAfterSaveAll = 0
            Return
        End If

        tiko_BuildCurrentDocument(runAfterBuild, startDebugging)
        Return
    End If

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Exit Sub
    tiko_CaptureActiveDocument

    ' Quick Run uses a separate path and always compiles the current buffer.
    If tiko_CompileAutoSaveEnabled <> 0 Then
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).dirty = 0 Then Continue For
            If tiko_SaveAllPending <> 0 Then Return
            tiko_BuildAfterSaveAll = IIf( _
                runAfterBuild <> 0, _
                TIKO_AFTER_SAVE_ALL_RUN_CURRENT, _
                IIf( _
                    startDebugging <> 0, _
                    TIKO_AFTER_SAVE_ALL_DEBUG_CURRENT, _
                    TIKO_AFTER_SAVE_ALL_BUILD_CURRENT _
                ) _
            )
            tiko_SaveAllDocuments
            If tiko_SaveAllPending = 0 AndAlso _
               tiko_BuildAfterSaveAll <> 0 Then _
                tiko_BuildAfterSaveAll = 0
            Return
        Next documentIndex
    End If

    If tiko_Documents(tiko_ActiveDocument).path = "" Then
        If startDebugging <> 0 Then
            tiko_OpenSaveDialog(TIKO_AFTER_SAVE_DEBUG)
        Else
            tiko_OpenSaveDialog( _
                IIf(runAfterBuild <> 0, TIKO_AFTER_SAVE_RUN, TIKO_AFTER_SAVE_BUILD) _
            )
        End If
        Return
    End If
    tiko_BuildCurrentDocument(runAfterBuild, startDebugging)

End Sub


Private Function tiko_AndroidApkOptionsValid( _
    ByRef optionsText As Const String _
) As Integer

    Dim As Integer spanStart, spanLength
    Dim As String restrictedOptions(0 To 15) = { _
        "-target", "-arch", "-prefix", "-sysroot", "-gen", "-r", _
        "-pic", "-dylib", "-dll", "-lib", "-x", "-o", "-entry", _
        "-m", "-p", "-mt" _
    }

    For optionIndex As Integer = 0 To UBound(restrictedOptions)
        If tiko_BuildOptionSpan( _
            optionsText, restrictedOptions(optionIndex), spanStart, spanLength _
        ) <> 0 Then Return 0
    Next optionIndex

    Return -1

End Function


Function tiko_CanBuildAndroidApk() As Integer

#If Defined(__FB_ANDROID__)
    Return tiko_HasActiveDocument()
#Else
    Return 0
#EndIf

End Function


Sub tiko_RequestAndroidApk()

#If Defined(__FB_ANDROID__)
    Dim As Integer sourceDocument = tiko_ActiveDocument
    Dim As Integer profileIndex
    Dim As Integer targetSpanStart, targetSpanLength
    Dim As Integer guiMode, gfx3Mode
    Dim As String compilerOptionArguments
    Dim As String targetOptions
    Dim As String compilerPath
    Dim As String sourcePath
    Dim As String sourceName
    Dim As String safeName
    Dim As String exportDirectory
    Dim As String outputPath
    Dim As String buildDirectory
    Dim As String logPath
    Dim As String builderDirectory
    Dim As String scriptPath
    Dim As String workingDirectory
    Dim As String shellCommand
    Dim As String quotedCompiler
    Dim As String quotedScript
    Dim As String quotedSource
    Dim As String quotedBuildDirectory
    Dim As String quotedOutput
    Dim As String quotedLog
    Dim As String quotedWorkingDirectory
    Dim As TikoCommandTask Ptr task

    tiko_BuildRequestStarted = 0
    If tiko_CanBuildAndroidApk() = 0 Then
        tiko_SetStatus("Open a FreeBASIC source file before building an APK")
        Return
    End If
    If tiko_ProjectActive <> 0 Then
        tiko_SetStatus("Close the project before exporting a single-file APK")
        Return
    End If
    If tiko_ActiveCommandTask <> 0 Then
        tiko_SetStatus("Wait for the active build or run to finish")
        Return
    End If
    If tiko_DebuggerActive <> 0 Then
        tiko_SetStatus("Stop the debugger before building an APK")
        Return
    End If

    tiko_CaptureActiveDocument
    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount OrElse _
       tiko_Documents(tiko_ActiveDocument).file_type <> 3 Then
        tiko_SetStatus("Select a FreeBASIC source file before building an APK")
        Return
    End If
    If tiko_Documents(sourceDocument).path = "" Then
        tiko_SetStatus("Save the source file before building an APK")
        Return
    End If
    If tiko_Documents(sourceDocument).dirty <> 0 Then
        tiko_SaveCurrentDocument
        If tiko_Documents(sourceDocument).dirty <> 0 Then Return
    End If
    sourcePath = tiko_Documents(sourceDocument).path
    profileIndex = tiko_ActiveBuildProfileIndex()
    targetOptions = tiko_BuildEffectiveOptions(profileIndex)
    If tiko_AndroidApkOptionsValid(targetOptions) = 0 Then
        tiko_SetStatus( _
            "Remove target or output switches from this profile before APK export" _
        )
        Return
    End If

    If tiko_AppendCompilerSwitches( _
        compilerOptionArguments, _
        tiko_BuildProfiles(profileIndex).options, 0 _
    ) = 0 OrElse _
       tiko_AppendCompilerSwitches( _
            compilerOptionArguments, tiko_GlobalCompilerOptions, 0 _
       ) = 0 OrElse _
       tiko_AppendCompilerIncludePaths( _
            compilerOptionArguments, tiko_GlobalCompilerIncludePaths _
       ) = 0 Then
        tiko_SetStatus("The active compiler options are invalid for APK export")
        Return
    End If

    guiMode = tiko_BuildUsesGuiSubsystem(targetOptions)
    gfx3Mode = IIf( _
        tiko_BuildOptionSpan(targetOptions, "-gfx3", targetSpanStart, targetSpanLength) <> 0, _
        -1, 0 _
    )
    compilerPath = Trim(Environ("TIKO_FBC"))
    If compilerPath = "" OrElse tiko_CompilerPathIsValid(compilerPath) = 0 Then
        tiko_SetStatus("The Android self-host compiler is unavailable")
        Return
    End If

    builderDirectory = Trim(Environ("TIKO_ANDROID_APK_BUILDER_DIR"))
    exportDirectory = Trim(Environ("TIKO_ANDROID_EXPORT_DIR"))
    If builderDirectory = "" OrElse exportDirectory = "" Then
        tiko_SetStatus("This Android package does not include APK export support")
        Return
    End If
    scriptPath = builderDirectory & "/build-android-program.sh"
    If tiko_NativeFileExists(scriptPath) = 0 Then
        tiko_SetStatus("The Android APK build script is missing")
        Return
    End If

    sourceName = tiko_GetBaseName(sourcePath)
    If LCase(Right(sourceName, 4)) = ".bas" Then _
        sourceName = Left(sourceName, Len(sourceName) - 4)
    If sourceName = "" Then sourceName = "FreeBASIC-Program"
    For charPosition As Integer = 1 To Len(sourceName)
        Dim As Integer charCode = Asc(Mid(sourceName, charPosition, 1))
        If (charCode >= 48 AndAlso charCode <= 57) OrElse _
           (charCode >= 65 AndAlso charCode <= 90) OrElse _
           (charCode >= 97 AndAlso charCode <= 122) OrElse _
           charCode = 45 OrElse charCode = 95 Then
            safeName &= Chr(charCode)
        Else
            safeName &= "_"
        End If
        If Len(safeName) >= 64 Then Exit For
    Next charPosition
    If safeName = "" Then safeName = "FreeBASIC-Program"

    outputPath = exportDirectory & "/" & safeName & ".apk"
    If tiko_NativeFileExists(outputPath) <> 0 Then
        For attempt As Integer = 2 To 100
            outputPath = exportDirectory & "/" & safeName & "-" & _
                LTrim(Str(attempt)) & ".apk"
            If tiko_NativeFileExists(outputPath) = 0 Then Exit For
        Next attempt
        If tiko_NativeFileExists(outputPath) <> 0 Then
            tiko_SetStatus("Too many APKs have been exported with this name")
            Return
        End If
    End If

    buildDirectory = tiko_MakeTemporaryPath("apkbuild")
    logPath = tiko_MakeTemporaryPath("apklog")
    If buildDirectory = "" OrElse logPath = "" Then
        tiko_SetStatus("Could not allocate temporary APK build files")
        Return
    End If

    workingDirectory = tiko_ProjectDirectory(sourcePath)
    quotedCompiler = tiko_QuoteShellArgument(compilerPath)
    quotedScript = tiko_QuoteShellArgument(scriptPath)
    quotedSource = tiko_QuoteShellArgument(sourcePath)
    quotedBuildDirectory = tiko_QuoteShellArgument(buildDirectory)
    quotedOutput = tiko_QuoteShellArgument(outputPath)
    quotedLog = tiko_QuoteShellArgument(logPath)
    quotedWorkingDirectory = tiko_QuoteShellArgument(workingDirectory)
    If quotedCompiler = "" OrElse quotedScript = "" OrElse _
       quotedSource = "" OrElse quotedBuildDirectory = "" OrElse _
       quotedOutput = "" OrElse quotedLog = "" OrElse _
       quotedWorkingDirectory = "" Then
        tiko_SetStatus("An APK build path contains unsupported characters")
        Return
    End If

    shellCommand = "mkdir -p " & quotedBuildDirectory & " && cd " & _
        quotedWorkingDirectory & " && sh " & quotedScript & " " & _
        quotedSource & " " & quotedBuildDirectory & " " & _
        LTrim(Str(IIf(guiMode <> 0, 1, 0))) & " " & _
        LTrim(Str(gfx3Mode)) & " " & compilerOptionArguments & _
        " > " & quotedLog & " 2>&1"
    If Len(shellCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        tiko_SetStatus("APK build command exceeds the command limit")
        Return
    End If

    tiko_SetOutput("Building a universal APK from " & sourcePath & Chr(10) & shellCommand)
    tiko_SetStatus("Building Android APK")
    tiko_RunUserToolsForAction(TIKO_USER_TOOL_PRECOMPILE)

    task = New TikoCommandTask
    If task = 0 Then
        tiko_SetStatus("Could not allocate an Android APK build task")
        Return
    End If

    task->taskKind = TIKO_COMMAND_BUILD
    task->shellCommand = shellCommand
    task->logPath = logPath
    task->outputPath = outputPath
    task->sourceDocument = sourceDocument
    task->commandResult = 0
    task->finished = 0
    task->runAfterBuild = 0
    task->runAsGui = guiMode
    task->startDebugging = 0
    task->nativeAsync = 0
    task->nativeStartTime = 0
    task->androidApk = -1
    task->apkBuildDirectory = buildDirectory
    task->apkTemplateAsset = _
        "toolchain/apk-builder/freebasic-program-template.apk"

    tiko_ActiveCommandTask = task
    If tiko_CommandStateMutex <> 0 Then _
        tiko_CommandThread = ThreadCreate(@tiko_CommandWorker, task)
    If tiko_CommandThread <> 0 Then
        tiko_BuildRequestStarted = -1
        Return
    End If

    tiko_SetStatus("Background builds unavailable, building APK in foreground")
    task->commandResult = Shell(task->shellCommand)
    tiko_ActiveCommandTask = 0
    tiko_BuildRequestStarted = -1
    tiko_FinishBuildTask(task)
#Else
    tiko_SetStatus("Android APK export is available only in the Android app")
#EndIf

End Sub


Sub tiko_RequestQuickRun()

    Dim As Integer sourceDocument = tiko_ActiveDocument
    Dim As String errorText
    Dim As String temporaryExecutablePath
    Dim As String sourcePath
    Dim As String sourceText
    Dim As String temporarySourcePath

    If tiko_ActiveCommandTask <> 0 Then
        tiko_SetStatus("Wait for the active build or run to finish")
        Return
    End If
    If tiko_DebuggerActive <> 0 Then
        tiko_SetStatus("Stop the active debugger before starting another build")
        Return
    End If

    tiko_CaptureActiveDocument
    If tiko_ProjectActive <> 0 Then
        sourceDocument = -1
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).file_type = 1 AndAlso _
               tiko_Documents(documentIndex).is_missing = 0 AndAlso _
               tiko_Documents(documentIndex).path <> "" Then
                sourceDocument = documentIndex
                Exit For
            End If
        Next documentIndex
        If sourceDocument < 0 Then
            tiko_SetStatus("Set a valid main file before quick running the project")
            Return
        End If
    Elseif sourceDocument < 0 OrElse _
           sourceDocument >= tiko_DocumentCount Then
        tiko_SetStatus("Open a source file before using Quick Run")
        Return
    End If

    sourcePath = tiko_Documents(sourceDocument).path
    temporarySourcePath = tiko_MakeQuickRunSourcePath(sourcePath)
    If temporarySourcePath = "" Then
        tiko_SetStatus("Could not create a temporary Quick Run source path")
        Return
    End If

    sourceText = tiko_FormatDocumentForSave(sourceDocument, errorText)
    If errorText <> "" Then
        tiko_SetStatus(errorText)
        Return
    End If
    If tiko_SaveFile(temporarySourcePath, sourceText, errorText) = 0 Then
        tiko_SetStatus(errorText)
        Return
    End If

    tiko_SetStatus("Quick Run uses the current editor text without saving it")
    temporaryExecutablePath = tiko_OutputPathForSource(temporarySourcePath)
    tiko_RunOwnsCleanup = 0
    tiko_BuildCurrentDocument( _
        -1, 0, temporarySourcePath, sourceDocument _
    )
    If tiko_BuildRequestStarted = 0 Then
        If tiko_NativeFileExists(temporaryExecutablePath) <> 0 Then _
            Kill temporaryExecutablePath
        If tiko_NativeFileExists(temporarySourcePath) <> 0 Then _
            Kill temporarySourcePath
    End If

End Sub


Sub tiko_RequestDebugging()

    If tiko_DebuggerActive <> 0 Then
        tiko_DebuggerContinue
        Return
    End If
    tiko_RequestBuild(0, -1)

End Sub


#If Not Defined(__FB_AROS__) And Not Defined(__FB_AMIGA__) And _
    Not Defined(__FB_RISCOS__)
Private Sub tiko_CommandWorker(ByVal userData As Any Ptr)

    Dim As TikoCommandTask Ptr task = Cast(TikoCommandTask Ptr, userData)
    Dim As Integer commandResult

    If task = 0 OrElse tiko_CommandStateMutex = 0 Then Exit Sub

    commandResult = Shell(task->shellCommand)
    MutexLock(tiko_CommandStateMutex)
    task->commandResult = commandResult
    task->finished = -1
    MutexUnlock(tiko_CommandStateMutex)

End Sub
#EndIf

#If Defined(__FB_DOS__) Or Defined(__FB_AROS__) Or Defined(__FB_AMIGA__) Or Defined(__FB_RISCOS__)
Private Sub tiko_DeleteCommandScript(ByVal task As TikoCommandTask Ptr)

    If task = 0 Then Exit Sub
    If task->commandScriptPath <> "" AndAlso _
       tiko_NativeFileExists(task->commandScriptPath) <> 0 Then _
        Kill task->commandScriptPath
    task->commandScriptPath = ""
    If task->commandResponsePath <> "" AndAlso _
       tiko_NativeFileExists(task->commandResponsePath) <> 0 Then _
        Kill task->commandResponsePath
    task->commandResponsePath = ""

End Sub


Private Function tiko_ReadNativeCommandResult( _
    ByVal statusPath As String, ByRef commandResult As Integer _
) As Integer

    Dim As Integer fileNumber
    Dim As Integer parsedResult
    Dim As Integer digitValue
    Dim As String resultText

    If statusPath = "" Then Return 0
    fileNumber = FreeFile
    If Open(statusPath For Input As #fileNumber) <> 0 Then Return 0
    Line Input #fileNumber, resultText
    Close #fileNumber

    resultText = Trim(resultText)
    If Len(resultText) = 0 OrElse Len(resultText) > 3 Then Return 0
    For charPosition As Integer = 1 To Len(resultText)
        digitValue = Asc(Mid(resultText, charPosition, 1)) - Asc("0")
        If digitValue < 0 OrElse digitValue > 9 Then Return 0
        parsedResult = parsedResult * 10 + digitValue
    Next charPosition
    If parsedResult > 255 Then Return 0

    commandResult = parsedResult
    Return -1

End Function
#EndIf


Private Sub tiko_FinishBuildTask(ByVal task As TikoCommandTask Ptr)

    Dim As Integer ignoredLineEnding
    Dim As Integer ignoredFileEncoding
    Dim As Integer apkExportResult
    Dim As String errorText
    Dim As String statusText
    Dim As String truncationText = _
        Chr(10) & "... compiler output truncated ..."
    Dim As String armLibrary
    Dim As String arm64Library
    Dim As String x86Library

    If task = 0 Then Exit Sub

    tiko_ReadFile( _
        task->logPath, errorText, statusText, ignoredFileEncoding, _
        ignoredLineEnding _
    )
    If Len(errorText) > TIKO_MAX_OUTPUT_BYTES Then _
        errorText = Left( _
            errorText, TIKO_MAX_OUTPUT_BYTES - Len(truncationText) _
        ) & truncationText
    If task->commandResult = 0 AndAlso task->androidApk <> 0 Then
#If Defined(__FB_ANDROID__)
        armLibrary = task->apkBuildDirectory & _
            "/armeabi-v7a/libfreebasicapp.so"
        arm64Library = task->apkBuildDirectory & _
            "/arm64-v8a/libfreebasicapp.so"
        x86Library = task->apkBuildDirectory & _
            "/x86_64/libfreebasicapp.so"
        If tiko_NativeFileExists(armLibrary) = 0 OrElse _
           tiko_NativeFileExists(arm64Library) = 0 OrElse _
           tiko_NativeFileExists(x86Library) = 0 Then
            task->commandResult = 1
            errorText &= Chr(10) & _
                "The compiler did not create all three Android program libraries"
        Else
            apkExportResult = fb_android_export_program_apk( _
                StrPtr(task->apkTemplateAsset), _
                StrPtr(task->outputPath), _
                StrPtr(armLibrary), _
                StrPtr(arm64Library), _
                StrPtr(x86Library) _
            )
            If apkExportResult <> 0 OrElse _
               tiko_NativeFileExists(task->outputPath) = 0 Then
                task->commandResult = 1
                errorText &= Chr(10) & _
                    "Android could not package or sign the APK"
            End If
        End If
#Else
        task->commandResult = 1
        errorText &= Chr(10) & "Android APK export is unavailable on this platform"
#EndIf
    ElseIf task->commandResult = 0 AndAlso _
           tiko_NativeFileExists(task->outputPath) = 0 Then
        task->commandResult = 1
        If errorText = "" Then _
            errorText = "The compiler finished without creating its output file"
    End If
    If tiko_NativeFileExists(task->logPath) <> 0 Then Kill task->logPath

    tiko_RecordCompilerOutput( _
        errorText, task->shellCommand, task->commandResult, _
        task->sourceOverride, task->sourceDocument _
    )

    If task->commandResult = 0 Then
        tiko_RunUserToolsForAction(TIKO_USER_TOOL_POSTCOMPILE)
        If errorText = "" Then errorText = "Build succeeded."
        If tiko_CompilerErrorCount > 0 Then
            tiko_SetBuildResultStatus( _
                "Build completed with errors: " & task->outputPath, _
                TIKO_BUILD_RESULT_FAILURE _
            )
        Elseif tiko_CompilerWarningCount > 0 Then
            ' Tiko marks successful builds with compiler warnings as bad.
            tiko_SetBuildResultStatus( _
                "Build succeeded with warnings: " & task->outputPath, _
                TIKO_BUILD_RESULT_FAILURE _
            )
        Else
            If task->androidApk <> 0 Then
                tiko_SetBuildResultStatus( _
                    "APK saved to " & task->outputPath, _
                    TIKO_BUILD_RESULT_SUCCESS _
                )
            Else
                tiko_SetBuildResultStatus( _
                    "Build succeeded: " & task->outputPath, _
                    TIKO_BUILD_RESULT_SUCCESS _
                )
            End If
        End If
        If task->startDebugging <> 0 Then
            tiko_DebuggerStart(task->outputPath, task->programArguments)
        Elseif task->runAfterBuild <> 0 Then
            If task->sourceOverride <> "" Then
                tiko_RunOwnsCleanup = 0
                tiko_RunExecutable( _
                    task->outputPath, task->runArguments, errorText, _
                    task->outputPath, task->sourceOverride, task->runAsGui, _
                    task->runAfterBuild _
                )
            Else
                tiko_RunExecutable( _
                    task->outputPath, task->runArguments, errorText, _
                    "", "", task->runAsGui, task->runAfterBuild _
                )
            End If
        End If
    Else
        If errorText = "" Then _
            errorText = "Compiler command failed with exit code " & _
                task->commandResult
        tiko_SetBuildResultStatus( _
            "Build failed with exit code " & task->commandResult, _
            TIKO_BUILD_RESULT_FAILURE _
        )
    End If

    If task->sourceOverride <> "" AndAlso _
       tiko_RunOwnsCleanup = 0 Then
        If tiko_NativeFileExists(task->outputPath) <> 0 Then _
            Kill task->outputPath
        If tiko_NativeFileExists(task->sourceOverride) <> 0 Then _
            Kill task->sourceOverride
    End If

    Delete task

End Sub


Private Sub tiko_FinishRunTask(ByVal task As TikoCommandTask Ptr)

    Dim As Integer ignoredLineEnding
    Dim As Integer ignoredFileEncoding
    Dim As String errorText
    Dim As String outputText
    Dim As String truncationText = Chr(10) & "... output truncated ..."

    If task = 0 Then Exit Sub

    tiko_ReadFile( _
        task->logPath, outputText, errorText, ignoredFileEncoding, _
        ignoredLineEnding _
    )
    If Len(outputText) > TIKO_MAX_OUTPUT_BYTES Then _
        outputText = Left( _
            outputText, TIKO_MAX_OUTPUT_BYTES - Len(truncationText) _
        ) & truncationText
    If tiko_NativeFileExists(task->logPath) <> 0 Then Kill task->logPath
    If errorText <> "" Then outputText = errorText
    If outputText = "" Then _
        outputText = "Program finished with exit code " & task->commandResult
    If task->buildOutput <> "" Then _
        outputText = task->buildOutput & Chr(10) & outputText
    If Len(outputText) > TIKO_MAX_OUTPUT_BYTES Then _
        outputText = Left( _
            outputText, TIKO_MAX_OUTPUT_BYTES - Len(truncationText) _
        ) & truncationText

    tiko_SetOutput(outputText)
    tiko_SetStatus("Run finished with exit code " & task->commandResult)

    If task->cleanupExecutable <> "" AndAlso _
       tiko_NativeFileExists(task->cleanupExecutable) <> 0 Then _
        Kill task->cleanupExecutable
    If task->cleanupSource <> "" AndAlso _
       tiko_NativeFileExists(task->cleanupSource) <> 0 Then _
        Kill task->cleanupSource

    tiko_RunOwnsCleanup = 0
    Delete task

End Sub


Private Sub tiko_ProcessCommandCompletion()

    Dim As Integer isFinished
    Dim As Integer nativeResult
    Dim As Any Ptr threadHandle
    Dim As TikoCommandTask Ptr task = tiko_ActiveCommandTask
    Dim As Double nativeElapsed

    If task = 0 Then Exit Sub
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__) Or Defined(__FB_RISCOS__)
    If task->nativeAsync <> 0 Then
        If tiko_ReadNativeCommandResult( _
            task->nativeStatusPath, nativeResult _
        ) = 0 Then
            nativeElapsed = Timer - task->nativeStartTime
            If nativeElapsed < 0 Then nativeElapsed += 86400
            If nativeElapsed < TIKO_NATIVE_BUILD_TIMEOUT_SECONDS Then _
                Exit Sub

            ' Keep the command and log files if the child CLI never reports.
            task->nativeAsync = 0
            task->nativeStatusPath = ""
            tiko_ActiveCommandTask = 0
            tiko_SetOutput( _
                "Native build timed out. Inspect the command and log files in the temporary folder." _
            )
            tiko_SetBuildResultStatus( _
                "Native build did not report completion", _
                TIKO_BUILD_RESULT_FAILURE _
            )
            Delete task
        Else
            task->nativeAsync = 0
            task->commandResult = nativeResult
            If tiko_NativeFileExists(task->nativeStatusPath) <> 0 Then _
                Kill task->nativeStatusPath
            task->nativeStatusPath = ""
            If task->commandResult = 0 Then _
                tiko_DeleteCommandScript(task)
            tiko_ActiveCommandTask = 0
            Select Case task->taskKind
            Case TIKO_COMMAND_BUILD
                tiko_FinishBuildTask(task)
            Case TIKO_COMMAND_RUN
                tiko_FinishRunTask(task)
            Case Else
                Delete task
            End Select
        End If

        If tiko_CloseAfterProcess <> 0 AndAlso _
           tiko_ActiveCommandTask = 0 Then
            tiko_CloseAfterProcess = 0
            tiko_RequestExit
        End If
        Exit Sub
    End If
#EndIf
    If tiko_CommandThread = 0 OrElse tiko_CommandStateMutex = 0 Then _
        Exit Sub

    MutexLock(tiko_CommandStateMutex)
    isFinished = task->finished
    MutexUnlock(tiko_CommandStateMutex)
    If isFinished = 0 Then Exit Sub

    threadHandle = tiko_CommandThread
    tiko_CommandThread = 0
    ThreadWait(threadHandle)
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__) Or Defined(__FB_RISCOS__)
    tiko_DeleteCommandScript(task)
#EndIf
    tiko_ActiveCommandTask = 0
    Select Case task->taskKind
    Case TIKO_COMMAND_BUILD
        tiko_FinishBuildTask(task)
    Case TIKO_COMMAND_RUN
        tiko_FinishRunTask(task)
    Case Else
        Delete task
    End Select

    If tiko_CloseAfterProcess <> 0 AndAlso _
       tiko_ActiveCommandTask = 0 Then
        tiko_CloseAfterProcess = 0
        tiko_RequestExit
    End If

End Sub


Private Sub tiko_ShutdownCommandWorker()

    Dim As TikoCommandTask Ptr task = tiko_ActiveCommandTask

    If tiko_CommandThread <> 0 Then
        ThreadWait(tiko_CommandThread)
        tiko_CommandThread = 0
    End If
    tiko_ActiveCommandTask = 0

    If task <> 0 Then
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__) Or Defined(__FB_RISCOS__)
        If task->nativeAsync = 0 Then
        tiko_DeleteCommandScript(task)
#Else
        /'
            Run owns these files until the child CLI writes its completion
            status. Leave them available if the editor closes mid-build.
        '/
#EndIf
        If tiko_NativeFileExists(task->logPath) <> 0 Then _
            Kill task->logPath
        If task->taskKind = TIKO_COMMAND_RUN Then
            If task->cleanupExecutable <> "" AndAlso _
               tiko_NativeFileExists(task->cleanupExecutable) <> 0 Then _
                Kill task->cleanupExecutable
            If task->cleanupSource <> "" AndAlso _
               tiko_NativeFileExists(task->cleanupSource) <> 0 Then _
                Kill task->cleanupSource
        Elseif task->sourceOverride <> "" Then
            If tiko_NativeFileExists(task->outputPath) <> 0 Then _
                Kill task->outputPath
            If tiko_NativeFileExists(task->sourceOverride) <> 0 Then _
                Kill task->sourceOverride
        End If
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__) Or Defined(__FB_RISCOS__)
        End If
#EndIf
        Delete task
    End If

    If tiko_CommandStateMutex <> 0 Then
        MutexDestroy(tiko_CommandStateMutex)
        tiko_CommandStateMutex = 0
    End If

End Sub


#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
Private Function tiko_AmigaPathFromWorkingDirectory( _
    ByVal filename As String, ByVal workingDirectory As String _
) As String

    Dim As Integer relativePosition

    If filename = "" OrElse workingDirectory = "" Then Return filename
    If UCase(Left(filename, Len(workingDirectory))) <> _
       UCase(workingDirectory) Then Return filename

    relativePosition = Len(workingDirectory) + 1
    If Right(workingDirectory, 1) <> ":" AndAlso _
       (Mid(filename, relativePosition, 1) = "/" OrElse _
        Mid(filename, relativePosition, 1) = Chr(92)) Then _
        relativePosition += 1

    Return Mid(filename, relativePosition)

End Function
#EndIf


Private Sub tiko_BuildCurrentDocument( _
    ByVal runAfterBuild As Integer, ByVal startDebugging As Integer, _
    ByVal sourceOverride As String, ByVal sourceDocument As Integer _
)

    Dim As Integer buildProfileIndex
    Dim As Integer buildOutputKind
    Dim As Integer targetBits
    Dim As TikoCommandTask Ptr task
    Dim As String compilerPath
    Dim As String compilerOptionArguments
    Dim As String targetOptionText
    Dim As Integer windowsTarget, targetSpanStart, targetSpanLength
    Dim As String logPath
    Dim As String outputPath
    Dim As String programArguments
    Dim As String projectSourceArguments
    Dim As String quotedCompiler
    Dim As String quotedLog
    Dim As String quotedOutput
    Dim As String quotedSource
    Dim As String runArguments
    Dim As String shellCommand
    Dim As String commandScriptPath
    Dim As String commandScriptText
    Dim As String commandResponsePath
    Dim As String commandResponseText
    Dim As String dosCompilerCommand
    Dim As String quotedCommandScriptPath
    Dim As String commandScriptError
    Dim As String nativeStatusPath
    Dim As String quotedNativeStatusPath
    Dim As Integer nativeStatusResult
    Dim As String nativeConsoleWindow
    Dim As String quotedNativeConsoleWindow
    Dim As String nativeRunDirectory
    Dim As String quotedNativeRunDirectory
    Dim As String nativeSourcePath
    Dim As String nativeOutputPath
    Dim As String quotedNativeCleanupExecutable
    Dim As String quotedNativeCleanupSource
    Dim As Integer nativeLaunchResult
    Dim As Integer nativeRunAfterBuild = 0, nativeConsoleRun
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
    Dim As String nativeCompilerOutputRedirect
#EndIf
    Dim As String quotedWorkingDirectory
    Dim As String sourcePath
    Dim As String workingDirectory
#If Defined(__FB_WINCE__)
    Dim As String bridgeRoot
    Dim As String quotedBridgeRoot
#EndIf

    tiko_BuildRequestStarted = 0
    If tiko_ActiveCommandTask <> 0 Then
        tiko_SetStatus("Wait for the active build or run to finish")
        Return
    End If

    If sourceOverride <> "" Then
        sourcePath = sourceOverride
    Elseif tiko_ProjectActive <> 0 Then
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).file_type = 1 AndAlso _
               tiko_Documents(documentIndex).is_missing = 0 AndAlso _
               tiko_Documents(documentIndex).path <> "" Then
                sourcePath = tiko_Documents(documentIndex).path
                Exit For
            End If
        Next documentIndex
        If sourcePath = "" Then
            tiko_SetStatus("Set a valid main file before building the project")
            Return
        End If
    Else
        If tiko_ActiveDocument < 0 OrElse _
           tiko_ActiveDocument >= tiko_DocumentCount Then Exit Sub
        sourcePath = tiko_Documents(tiko_ActiveDocument).path
    End If
    If sourcePath = "" Then
        tiko_SetStatus("Save the source file before building")
        Return
    End If

    buildProfileIndex = tiko_ActiveBuildProfileIndex()
    If buildProfileIndex < 0 Then
        tiko_SetStatus("No valid FreeBASIC build profile is selected")
        Return
    End If
    buildOutputKind = tiko_BuildProfileOutputKind(buildProfileIndex)
#If Defined(__FB_ANDROID__)
    If startDebugging <> 0 Then
        tiko_SetStatus("The Android self-host build does not support debugging yet")
        Return
    End If
#EndIf
    If (runAfterBuild <> 0 OrElse startDebugging <> 0) AndAlso _
       buildOutputKind <> TIKO_BUILD_OUTPUT_EXECUTABLE Then
        tiko_SetStatus( _
            "The selected library profile cannot run or start the debugger" _
        )
        Return
    End If
    targetBits = tiko_BuildProfiles(buildProfileIndex).target_bits
    compilerPath = tiko_CompilerPathForTarget( _
        targetBits, tiko_BuildProfiles(buildProfileIndex).compiler_path _
    )
    If compilerPath = "" Then
        Select Case targetBits
        Case 32
            tiko_SetStatus( _
                "No 32-bit FreeBASIC compiler was found for this profile" _
            )
        Case 64
            tiko_SetStatus( _
                "No 64-bit FreeBASIC compiler was found for this profile" _
            )
        Case Else
            tiko_SetStatus("No FreeBASIC compiler was found for this profile")
        End Select
        Return
    End If
    If tiko_CompilerPathIsValid(compilerPath) = 0 Then
        tiko_SetStatus("The compiler path is invalid")
        Return
    End If
    targetOptionText = tiko_BuildEffectiveOptions(buildProfileIndex)
    windowsTarget = IIf(tiko_BuildOptionSpan(targetOptionText, "-target win32", targetSpanStart, targetSpanLength) <> 0 OrElse _
        tiko_BuildOptionSpan(targetOptionText, "-target win64", targetSpanStart, targetSpanLength) <> 0, -1, 0)
    If tiko_AppendCompilerSwitches( _
        compilerOptionArguments, tiko_BuildProfiles(buildProfileIndex).options, windowsTarget _
    ) = 0 Then
        tiko_SetStatus("The active build profile options are invalid")
        Return
    End If
    If tiko_AppendCompilerIncludePaths( _
        compilerOptionArguments, tiko_GlobalCompilerIncludePaths _
    ) = 0 Then
        tiko_SetStatus("The global compiler include paths are invalid")
        Return
    End If
    If tiko_AppendCompilerSwitches(compilerOptionArguments, tiko_GlobalCompilerOptions, windowsTarget) = 0 Then
        tiko_SetStatus("The global compiler options are invalid")
        Return
    End If
    If tiko_ProjectActive <> 0 Then
        If targetBits = 0 Then
#If Defined(__FB_64BIT__)
            targetBits = 64
#Else
            targetBits = 32
#EndIf
        End If
        If targetBits = 64 Then
            If tiko_AppendCompilerSwitches( _
                compilerOptionArguments, tiko_ProjectOther64, windowsTarget _
            ) = 0 Then
                tiko_SetStatus( _
                    "The project's 64-bit compiler options are invalid" _
                )
                Return
            End If
        Else
            If tiko_AppendCompilerSwitches( _
                compilerOptionArguments, tiko_ProjectOther32, windowsTarget _
            ) = 0 Then
                tiko_SetStatus( _
                    "The project's 32-bit compiler options are invalid" _
                )
                Return
            End If
        End If
        ' Compile project modules with the main source so every build is a
        ' complete native rebuild without target-specific object caching.
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            Dim As Integer includeProjectFile = IIf(tiko_Documents(documentIndex).file_type = 2, -1, 0)
#If Defined(__FB_WIN32__)
            ' Resource scripts are Windows compiler inputs. Keeping the files
            ' in the project on other targets supports shared workspaces.
            If tiko_Documents(documentIndex).file_type = 4 Then includeProjectFile = -1
#EndIf
            If includeProjectFile = 0 OrElse _
               tiko_Documents(documentIndex).is_missing <> 0 OrElse _
               tiko_Documents(documentIndex).path = "" Then Continue For
            Dim As String modulePath = _
                tiko_Documents(documentIndex).path
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
            modulePath = tiko_AmigaPathFromWorkingDirectory( _
                modulePath, tiko_ProjectDirectory(tiko_ProjectPath) _
            )
#EndIf
            Dim As String quotedModule = tiko_QuoteShellArgument(modulePath)
            If quotedModule = "" Then
                tiko_SetStatus("A project module path contains unsupported shell characters")
                Return
            End If
            projectSourceArguments &= " " & quotedModule
            If Len(projectSourceArguments) > TIKO_MAX_SHELL_COMMAND_BYTES Then
                tiko_SetStatus("Project module arguments exceed the command limit")
                Return
            End If
        Next documentIndex
    End If
#If Defined(__FB_AROS__)
    If tiko_BuildOptionSpan( _
        targetOptionText, "-target", targetSpanStart, targetSpanLength _
    ) = 0 Then
        ' The AROS package tests select this target explicitly as well.
        compilerOptionArguments &= " -target aros"
    End If
#EndIf
#If Defined(__FB_ANDROID__)
    If buildOutputKind = TIKO_BUILD_OUTPUT_EXECUTABLE Then
        Dim As String androidToolchain = Trim(Environ("TIKO_ANDROID_TOOLCHAIN_DIR"))
        Dim As String androidTarget = Trim(Environ("TIKO_ANDROID_FBC_TARGET"))
        Dim As String androidPrefix
        Dim As String androidSysroot
        Dim As String androidInclude
        Dim As String androidTargetInclude
        Dim As String quotedAndroidPrefix
        Dim As String quotedAndroidSysroot
        Dim As String quotedAndroidInclude
        Dim As String quotedAndroidTargetInclude

        If androidToolchain = "" OrElse androidTarget = "" Then
            tiko_SetStatus("The Android self-host toolchain is unavailable")
            Return
        End If

        Select Case androidTarget
        Case "android-arm"
            If targetBits <> 0 AndAlso targetBits <> 32 Then
                tiko_SetStatus("This Android package builds 32-bit ARM programs")
                Return
            End If
        Case "android-aarch64", "android-x86_64"
            If targetBits <> 0 AndAlso targetBits <> 64 Then
                tiko_SetStatus("This Android package builds 64-bit programs")
                Return
            End If
        Case Else
            tiko_SetStatus("The Android ABI is not supported by this package")
            Return
        End Select

        androidPrefix = androidToolchain & "/freebasic"
        androidSysroot = androidToolchain & "/sysroot"
        androidInclude = androidPrefix & "/inc"
        androidTargetInclude = _
            androidPrefix & "/include/freebasic-android"
        quotedAndroidPrefix = tiko_QuoteShellArgument(androidPrefix)
        quotedAndroidSysroot = tiko_QuoteShellArgument(androidSysroot)
        quotedAndroidInclude = tiko_QuoteShellArgument(androidInclude)
        quotedAndroidTargetInclude = _
            tiko_QuoteShellArgument(androidTargetInclude)
        If quotedAndroidPrefix = "" OrElse _
           quotedAndroidSysroot = "" OrElse _
           quotedAndroidInclude = "" OrElse _
           quotedAndroidTargetInclude = "" Then
            tiko_SetStatus("An Android toolchain path is invalid")
            Return
        End If

        compilerOptionArguments &= " -target " & androidTarget & _
            " -gen clang -dylib -pic -export" & _
            " -prefix " & quotedAndroidPrefix & _
            " -sysroot " & quotedAndroidSysroot & _
            " -i " & quotedAndroidInclude & _
            " -i " & quotedAndroidTargetInclude
    End If
#EndIf
    If runAfterBuild <> 0 OrElse startDebugging <> 0 Then
        If tiko_ProjectActive <> 0 Then
            programArguments = tiko_ProjectCommandLine
        Else
            programArguments = tiko_CommandLine
        End If
        If tiko_AppendShellArguments(runArguments, programArguments) = 0 Then
            tiko_SetStatus("The command line arguments are invalid")
            Return
        End If
    End If
    outputPath = tiko_OutputPathForSource(sourcePath)
#If Defined(__FB_WINCE__)
    ' The host compiler bridge can only read and write files on shared Storage Card.
    logPath = outputPath & ".tiko-build.log"
    If outputPath <> "" AndAlso tiko_NativeFileExists(logPath) <> 0 Then _
        Kill logPath
#ElseIf Defined(__FB_RISCOS__)
    logPath = tiko_MakeRiscosTemporaryPath()
#Else
    logPath = tiko_MakeTemporaryPath("log")
#EndIf
    If logPath = "" Then
        tiko_SetStatus("Could not create a temporary build log")
        Return
    End If

    If startDebugging <> 0 Then compilerOptionArguments &= " -g"

    quotedCompiler = tiko_QuoteShellArgument(compilerPath)
    quotedSource = tiko_QuoteShellArgument(sourcePath)
    quotedOutput = tiko_QuoteShellArgument(outputPath)
    quotedLog = tiko_QuoteShellArgument(logPath)
    If quotedCompiler = "" OrElse quotedSource = "" OrElse _
       quotedOutput = "" OrElse quotedLog = "" Then
        tiko_SetStatus("A source or output path contains unsupported shell characters")
        Return
    End If

    workingDirectory = CurDir
    ' A project's relative compiler arguments and resource paths are rooted
    ' beside its .tiko file. The shell worker changes its own directory;
    ' the GUI process retains CurDir for file dialogs and instance requests.
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
    If tiko_ProjectActive <> 0 Then
        workingDirectory = tiko_ProjectDirectory(tiko_ProjectPath)
    Else
        ' Compile a source by its basename from its AmigaDOS volume directory.
        workingDirectory = tiko_ProjectDirectory(sourcePath)
    End If
#ElseIf Defined(__FB_DOS__)
    If tiko_ProjectActive <> 0 Then
        workingDirectory = tiko_ProjectDirectory(tiko_ProjectPath)
    Else
        workingDirectory = tiko_ProjectDirectory(sourcePath)
    End If
#Else
    If tiko_ProjectActive <> 0 Then _
        workingDirectory = tiko_ProjectDirectory(tiko_ProjectPath)
#EndIf
    quotedWorkingDirectory = tiko_QuoteShellArgument(workingDirectory)
    If quotedWorkingDirectory = "" Then
        tiko_SetStatus("Could not preserve the build working directory")
        Return
    End If
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
    nativeSourcePath = tiko_AmigaPathFromWorkingDirectory( _
        sourcePath, workingDirectory _
    )
    nativeOutputPath = tiko_AmigaPathFromWorkingDirectory( _
        outputPath, workingDirectory _
    )
    quotedSource = tiko_QuoteShellArgument(nativeSourcePath)
    quotedOutput = tiko_QuoteShellArgument(nativeOutputPath)
    If quotedSource = "" OrElse quotedOutput = "" Then
        tiko_SetStatus("Could not make the source and output relative to the build folder")
        Return
    End If
#EndIf
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
    /'
        Run starts a native CLI so the compiler has DOS process state. The
        status file carries FBC's return code back to the editor's event loop.
    '/
    commandScriptPath = tiko_MakeTemporaryPath("build")
    nativeStatusPath = tiko_MakeTemporaryPath("status")
    If commandScriptPath = "" OrElse nativeStatusPath = "" Then
        tiko_SetStatus("Could not create temporary native build files")
        Return
    End If
    quotedCommandScriptPath = tiko_QuoteShellArgument(commandScriptPath)
    quotedNativeStatusPath = tiko_QuoteShellArgument(nativeStatusPath)
    If quotedCommandScriptPath = "" OrElse _
       quotedNativeStatusPath = "" Then
        tiko_SetStatus("A native build path is invalid")
        Return
    End If
    nativeRunAfterBuild = IIf( _
        runAfterBuild <> 0 AndAlso startDebugging = 0, -1, 0 _
    )
    nativeConsoleRun = IIf(nativeRunAfterBuild <> 0 AndAlso _
        tiko_BuildUsesGuiSubsystem(targetOptionText) = 0, -1, 0)

    ' AmigaOS 3.1 passes *> as an argument; use the supported single-stream
    ' redirection on both Amiga systems.
    nativeCompilerOutputRedirect = " > "
    commandScriptText = "FailAt " & _
        LTrim(Str(TIKO_AMIGADOS_FAIL_LEVEL)) & Chr(10) & _
        "Stack " & _
        LTrim(Str(TIKO_AMIGADOS_CLI_STACK_BYTES)) & Chr(10)
    commandScriptText &= "CD " & quotedWorkingDirectory & Chr(10)
    commandScriptText &= "Echo " & Chr(34) & "Building FreeBASIC program" & _
        Chr(34) & Chr(10) & quotedCompiler & compilerOptionArguments & " -x " & _
        quotedOutput & " " & quotedSource & projectSourceArguments & _
        nativeCompilerOutputRedirect & quotedLog & Chr(10) & _
        "Set TikoBuildRC $RC" & Chr(10) & _
        "Echo " & Chr(34) & "$TikoBuildRC" & Chr(34) & _
        " >" & quotedNativeStatusPath & Chr(10)
    If nativeConsoleRun <> 0 Then
        nativeRunDirectory = tiko_ProjectDirectory(outputPath)
        quotedNativeRunDirectory = _
            tiko_QuoteShellArgument(nativeRunDirectory)
        nativeConsoleWindow = _
            "CON:10/10/600/200/Tiko Console/CLOSE/AUTO/WAIT"
        quotedNativeConsoleWindow = _
            tiko_QuoteShellArgument(nativeConsoleWindow)
        If quotedNativeRunDirectory = "" OrElse _
           quotedNativeConsoleWindow = "" Then
            tiko_SetStatus("The native console settings are invalid")
            Return
        End If
        commandScriptText &= "If 0 EQ $TikoBuildRC VAL" & Chr(10) & _
            "Echo " & Chr(34) & "Build succeeded" & Chr(34) & Chr(10) & _
            "CD " & quotedNativeRunDirectory & Chr(10) & _
            quotedOutput & runArguments & Chr(10) & _
            "Set TikoProgramRC $RC" & Chr(10) & _
            "Echo " & Chr(34) & _
                "Program exited with status $TikoProgramRC" & _
            Chr(34) & Chr(10) & _
            "Else" & Chr(10) & _
            "Echo " & Chr(34) & _
                "Build failed with status $TikoBuildRC" & _
            Chr(34) & Chr(10) & _
            "EndIf" & Chr(10)
        If sourceOverride <> "" Then
            commandScriptText &= "Delete " & quotedOutput & _
                " QUIET" & Chr(10)
            commandScriptText &= "Delete " & quotedSource & _
                " QUIET" & Chr(10)
        End If
        ' Run detaches NewShell so completion comes from the status marker.
        shellCommand = "Run <NIL: >NIL: NewShell " & _
            quotedNativeConsoleWindow & " FROM " & quotedCommandScriptPath
    ElseIf nativeRunAfterBuild <> 0 Then
        nativeRunDirectory = tiko_ProjectDirectory(outputPath)
        quotedNativeRunDirectory = _
            tiko_QuoteShellArgument(nativeRunDirectory)
        If quotedNativeRunDirectory = "" Then
            tiko_SetStatus("The native run directory is invalid")
            Return
        End If
        commandScriptText &= "If 0 EQ $TikoBuildRC VAL" & Chr(10) & _
            "CD " & quotedNativeRunDirectory & Chr(10) & _
            quotedOutput & runArguments & Chr(10)
        If sourceOverride <> "" Then
            commandScriptText &= "Delete " & quotedOutput & _
                " QUIET" & Chr(10)
            commandScriptText &= "Delete " & quotedSource & _
                " QUIET" & Chr(10)
        End If
        commandScriptText &= "EndIf" & Chr(10)
        shellCommand = "Run <NIL: >NIL: C:Execute " & _
            quotedCommandScriptPath
    Else
        shellCommand = "Run <NIL: >NIL: C:Execute " & _
            quotedCommandScriptPath
    End If
    If Len(commandScriptText) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        tiko_SetStatus("Build script exceeds the native command limit")
        Return
    End If
    If tiko_SaveFile( _
        commandScriptPath, commandScriptText, commandScriptError _
    ) = 0 Then
        tiko_SetStatus("Could not write the native build script: " & commandScriptError)
        Return
    End If
    If Len(shellCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        If commandScriptPath <> "" AndAlso _
           tiko_NativeFileExists(commandScriptPath) <> 0 Then _
            Kill commandScriptPath
        tiko_SetStatus("Build command exceeds the native command limit")
        Return
    End If
#ElseIf Defined(__FB_RISCOS__)
    commandScriptPath = tiko_MakeRiscosTemporaryPath()
    nativeStatusPath = tiko_MakeRiscosTemporaryPath()
    If commandScriptPath = "" OrElse nativeStatusPath = "" Then
        tiko_SetStatus("Could not create temporary RISC OS build files")
        Return
    End If

    quotedCommandScriptPath = tiko_QuoteRiscosCommandArgument( _
        tiko_RiscosCommandPath(commandScriptPath) _
    )
    quotedNativeStatusPath = tiko_QuoteRiscosCommandArgument( _
        tiko_RiscosCommandPath(nativeStatusPath) _
    )
    quotedLog = tiko_QuoteRiscosCommandArgument( _
        tiko_RiscosCommandPath(logPath) _
    )
    quotedWorkingDirectory = tiko_QuoteRiscosCommandArgument( _
        tiko_RiscosCommandPath(workingDirectory) _
    )
    If InStr(compilerPath, "/") <> 0 OrElse _
       InStr(compilerPath, ":") <> 0 OrElse _
       InStr(compilerPath, " ") <> 0 Then
        quotedCompiler = tiko_QuoteRiscosCommandArgument( _
            tiko_RiscosCommandPath(compilerPath) _
        )
        If quotedCompiler <> "" Then quotedCompiler = "Run " & quotedCompiler
    Else
        quotedCompiler = compilerPath
    End If
    If quotedCommandScriptPath = "" OrElse _
       quotedNativeStatusPath = "" OrElse quotedLog = "" OrElse _
       quotedWorkingDirectory = "" OrElse quotedCompiler = "" Then
        tiko_SetStatus("A RISC OS build path contains unsupported characters")
        Return
    End If

    /'
        TaskWindow runs GCCSDK in its own slot. It only opens a window if
        the child writes to the desktop, so redirect compiler output and
        the completion status using OS_CLI's brace syntax.
    '/
    commandScriptText = _
        "Set Sys$RCLimit 2147483647" & Chr(10) & _
        "Dir " & quotedWorkingDirectory & Chr(10) & _
        quotedCompiler & compilerOptionArguments & " -x " & _
        quotedOutput & " " & quotedSource & projectSourceArguments & _
        " { > " & quotedLog & " }" & Chr(10) & _
        "Echo <Sys$ReturnCode> { > " & quotedNativeStatusPath & " }" & Chr(10)
    shellCommand = "*TaskWindow " & _
        tiko_QuoteRiscosCommandArgument("Obey " & _
            tiko_RiscosCommandPath(commandScriptPath)) & _
        " -wimpslot 32768K -quit"
    If Len(commandScriptText) > TIKO_MAX_SHELL_COMMAND_BYTES OrElse _
       Len(shellCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        tiko_SetStatus("RISC OS build script exceeds the command limit")
        Return
    End If
    If tiko_SaveFile( _
        commandScriptPath, commandScriptText, commandScriptError _
    ) = 0 Then
        tiko_SetStatus("Could not write the RISC OS build script: " & commandScriptError)
        Return
    End If
#ElseIf Defined(__FB_DOS__)
    commandResponsePath = tiko_MakeTemporaryPath("rsp")
    commandScriptPath = tiko_MakeTemporaryPath("bat")
    nativeStatusPath = tiko_MakeTemporaryPath("sta")
    If commandResponsePath = "" OrElse commandScriptPath = "" OrElse _
       nativeStatusPath = "" Then
        tiko_SetStatus("Could not create DOS build response files")
        Return
    End If

    quotedCommandScriptPath = _
        tiko_QuoteShellArgument(commandScriptPath)
    quotedNativeStatusPath = tiko_QuoteShellArgument(nativeStatusPath)
    If quotedCommandScriptPath = "" OrElse _
       quotedNativeStatusPath = "" OrElse _
       tiko_QuoteShellArgument(commandResponsePath) = "" OrElse _
       InStr(commandResponsePath, " ") <> 0 OrElse _
       InStr(commandScriptPath, " ") <> 0 OrElse _
       InStr(logPath, " ") <> 0 OrElse _
       InStr(compilerPath, " ") <> 0 OrElse _
       InStr(nativeStatusPath, " ") <> 0 Then
        tiko_SetStatus("DOS F5 requires short paths without spaces")
        Return
    End If

    commandResponseText = Trim(compilerOptionArguments) & _
        " -x " & quotedOutput & " " & quotedSource & _
        projectSourceArguments & Chr(13) & Chr(10)
    If Len(commandResponseText) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        tiko_SetStatus("DOS compiler response file exceeds the input limit")
        Return
    End If
    If tiko_SaveFile( _
        commandResponsePath, commandResponseText, commandScriptError _
    ) = 0 Then
        tiko_SetStatus("Could not write the DOS compiler response file: " & _
            commandScriptError)
        Return
    End If

    /'
        COMMAND.COM can redirect a program's standard output directly. The
        bundled DJGPP REDIR utility cannot be launched through Shell from a
        protected-mode FreeBASIC application, so keep this child command native.
    '/
    dosCompilerCommand = compilerPath & " @" & commandResponsePath & _
        " > " & logPath
    If Len(dosCompilerCommand) > TIKO_DOS_COMMAND_TAIL_LIMIT Then
        If tiko_NativeFileExists(commandResponsePath) <> 0 Then _
            Kill commandResponsePath
        tiko_SetStatus("DOS compiler command exceeds COMMAND.COM's command tail")
        Return
    End If

    commandScriptText = "@echo off" & Chr(13) & Chr(10)
    If Len(workingDirectory) >= 2 AndAlso _
       Mid(workingDirectory, 2, 1) = ":" Then
        commandScriptText &= Left(workingDirectory, 2) & _
            Chr(13) & Chr(10)
    End If
    commandScriptText &= "cd " & quotedWorkingDirectory & _
        Chr(13) & Chr(10) & _
        "if errorlevel 1 goto TIKOBUILDFAIL" & Chr(13) & Chr(10) & _
        dosCompilerCommand & Chr(13) & Chr(10) & _
        "if errorlevel 1 goto TIKOBUILDFAIL" & Chr(13) & Chr(10) & _
        "echo 0 > " & nativeStatusPath & Chr(13) & Chr(10) & _
        "goto TIKOBUILDDONE" & Chr(13) & Chr(10) & _
        ":TIKOBUILDFAIL" & Chr(13) & Chr(10) & _
        "echo 1 > " & nativeStatusPath & Chr(13) & Chr(10) & _
        ":TIKOBUILDDONE" & Chr(13) & Chr(10)
    If Len(commandScriptText) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        If tiko_NativeFileExists(commandResponsePath) <> 0 Then _
            Kill commandResponsePath
        tiko_SetStatus("DOS build script exceeds the input limit")
        Return
    End If
    If tiko_SaveFile( _
        commandScriptPath, commandScriptText, commandScriptError _
    ) = 0 Then
        If tiko_NativeFileExists(commandResponsePath) <> 0 Then _
            Kill commandResponsePath
        tiko_SetStatus("Could not write the DOS build script: " & _
            commandScriptError)
        Return
    End If
    ' CALL returns control to FreeBASIC after COMMAND.COM finishes the batch.
    shellCommand = "CALL " & commandScriptPath
    If Len(shellCommand) > TIKO_DOS_COMMAND_TAIL_LIMIT Then
        If tiko_NativeFileExists(commandScriptPath) <> 0 Then _
            Kill commandScriptPath
        If tiko_NativeFileExists(commandResponsePath) <> 0 Then _
            Kill commandResponsePath
        tiko_SetStatus("DOS batch path exceeds COMMAND.COM's command tail")
        Return
    End If
#ElseIf Defined(__FB_WINCE__)
    If LCase(Left(sourcePath, 14)) <> "\storage card\" OrElse _
       LCase(Left(outputPath, 14)) <> "\storage card\" OrElse _
       LCase(Left(logPath, 14)) <> "\storage card\" OrElse _
       LCase(Left(workingDirectory, 14)) <> "\storage card\" Then
        tiko_SetStatus( _
            "Windows CE host builds require source and output on Storage Card" _
        )
        Return
    End If
    If LCase(compilerPath) = LCase(tiko_WinCEHostBridgePath()) Then
        bridgeRoot = tiko_WinCEHostBridgeRoot()
        quotedBridgeRoot = tiko_QuoteShellArgument(bridgeRoot)
        If quotedBridgeRoot = "" Then
            tiko_SetStatus("Could not locate the Windows CE FBC bridge package")
            Return
        End If
        shellCommand = quotedCompiler & " --tiko-root " & quotedBridgeRoot
    Else
        shellCommand = quotedCompiler
    End If
    shellCommand &= " --tiko-log " & quotedLog & _
        " --tiko-cwd " & quotedWorkingDirectory & " -- " & _
        compilerOptionArguments & " -x " & quotedOutput & " " & _
        quotedSource & projectSourceArguments
    If Len(shellCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        tiko_SetStatus("Windows CE build command exceeds the command limit")
        Return
    End If
#Else
#If Defined(__FB_WIN32__)
    shellCommand = "cd /d " & quotedWorkingDirectory & " && "
#ElseIf Defined(__FB_ANDROID__)
    ' F5 output is read-only while it is loaded into the NativeActivity.
    shellCommand = "chmod u+w " & quotedOutput & " >/dev/null 2>&1; " & _
        "cd " & quotedWorkingDirectory & " && "
#Else
    shellCommand = "cd " & quotedWorkingDirectory & " && "
#EndIf
    shellCommand &= quotedCompiler & compilerOptionArguments & " -x " & _
        quotedOutput & " " & quotedSource & projectSourceArguments & _
        " > " & quotedLog & " 2>&1"
    If Len(shellCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        tiko_SetStatus("Build command exceeds the native command limit")
        Return
    End If
#EndIf
#If Defined(__FB_DOS__) Or Defined(__FB_AROS__) Or Defined(__FB_AMIGA__) Or Defined(__FB_RISCOS__)
    If commandScriptText <> "" Then
        tiko_SetOutput("Building " & sourcePath & Chr(10) & commandScriptText)
    Else
        tiko_SetOutput("Building " & sourcePath & Chr(10) & shellCommand)
    End If
#Else
    tiko_SetOutput("Building " & sourcePath & Chr(10) & shellCommand)
#EndIf
    tiko_SetStatus("Building with " & compilerPath)
    tiko_RunUserToolsForAction(TIKO_USER_TOOL_PRECOMPILE)

    task = New TikoCommandTask
    If task = 0 Then
        If commandScriptPath <> "" AndAlso _
           tiko_NativeFileExists(commandScriptPath) <> 0 Then _
            Kill commandScriptPath
        tiko_SetStatus("Could not allocate a native build task")
        Return
    End If
    task->taskKind = TIKO_COMMAND_BUILD
    task->shellCommand = shellCommand
    task->commandScriptPath = commandScriptPath
    task->commandResponsePath = commandResponsePath
    task->nativeStatusPath = nativeStatusPath
    task->logPath = logPath
    task->outputPath = outputPath
    task->sourceOverride = sourceOverride
    task->programArguments = programArguments
    task->runArguments = runArguments
    task->sourceDocument = sourceDocument
    task->commandResult = 0
    task->finished = 0
    task->runAfterBuild = IIf(nativeRunAfterBuild <> 0, 0, runAfterBuild)
    task->nativeAsync = 0
    task->nativeStartTime = 0
    task->androidApk = 0
    task->runAsGui = tiko_BuildUsesGuiSubsystem(targetOptionText)
    task->startDebugging = startDebugging
    tiko_ActiveCommandTask = task

#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
    task->nativeAsync = -1
    task->nativeStartTime = Timer
    If nativeRunAfterBuild <> 0 Then
        tiko_RunOwnsCleanup = IIf(sourceOverride <> "", -1, 0)
    End If
    task->commandResult = Shell(task->shellCommand)
    If task->commandResult <> 0 Then
        task->nativeAsync = 0
        tiko_ActiveCommandTask = 0
        tiko_DeleteCommandScript(task)
        If tiko_NativeFileExists(task->nativeStatusPath) <> 0 Then _
            Kill task->nativeStatusPath
        task->nativeStatusPath = ""
        tiko_RunOwnsCleanup = 0
        tiko_BuildRequestStarted = -1
        tiko_FinishBuildTask(task)
        Return
    End If
    If nativeRunAfterBuild <> 0 Then
        ' NewShell still reads FROM while the program runs. T: is temporary
        ' storage, so leave this short command file while the child runs.
        task->commandScriptPath = ""
    End If
    If nativeConsoleRun <> 0 Then
        tiko_SetStatus("Building and running in Tiko Console")
    ElseIf nativeRunAfterBuild <> 0 Then
        tiko_SetStatus("Building and running without a console")
    Else
        tiko_SetStatus("Building with " & compilerPath)
    End If
    tiko_BuildRequestStarted = -1
    Return
#ElseIf Defined(__FB_RISCOS__)
    task->nativeAsync = -1
    task->nativeStartTime = Timer
    If tiko_StartRiscosTask(task->shellCommand) = 0 Then
        task->nativeAsync = 0
        tiko_ActiveCommandTask = 0
        tiko_DeleteCommandScript(task)
        If tiko_NativeFileExists(task->nativeStatusPath) <> 0 Then _
            Kill task->nativeStatusPath
        task->nativeStatusPath = ""
        tiko_SetOutput("Could not start the RISC OS compiler task")
        tiko_SetBuildResultStatus( _
            "Could not start the RISC OS compiler task", _
            TIKO_BUILD_RESULT_FAILURE _
        )
        Delete task
        Return
    End If
    tiko_BuildRequestStarted = -1
    tiko_SetStatus("Building with " & compilerPath)
    Return
#ElseIf Defined(__FB_DOS__)
    task->nativeAsync = 0
    task->nativeStartTime = Timer
    task->commandResult = Shell(task->shellCommand)
    If tiko_ReadNativeCommandResult( _
        task->nativeStatusPath, nativeStatusResult _
    ) <> 0 Then
        task->commandResult = nativeStatusResult
    ElseIf task->commandResult = 0 Then
        task->commandResult = 1
    End If
    tiko_ActiveCommandTask = 0
    tiko_DeleteCommandScript(task)
    If task->nativeStatusPath <> "" AndAlso _
       tiko_NativeFileExists(task->nativeStatusPath) <> 0 Then _
        Kill task->nativeStatusPath
    task->nativeStatusPath = ""
    tiko_BuildRequestStarted = -1
    tiko_FinishBuildTask(task)
    Return
#Else
    If tiko_CommandStateMutex <> 0 Then _
        tiko_CommandThread = ThreadCreate(@tiko_CommandWorker, task)
    If tiko_CommandThread <> 0 Then
        tiko_BuildRequestStarted = -1
        Return
    End If

    ' Keep compilation usable on targets where the runtime cannot create a
    ' worker thread, while using the same completion path as threaded builds.
    tiko_SetStatus("Background builds unavailable, compiling in foreground")
    task->commandResult = Shell(task->shellCommand)
    tiko_ActiveCommandTask = 0
    tiko_BuildRequestStarted = -1
    tiko_FinishBuildTask(task)
#EndIf

End Sub


Function tiko_OutputPathForSource(ByVal sourcePath As String) As String

    Dim As Integer nativeBits = IIf(SizeOf(Any Ptr) = 8, 64, 32)
    Dim As Integer targetBits = nativeBits
    Dim As Integer profileIndex = tiko_ActiveBuildProfileIndex()
    Dim As Integer outputKind = tiko_BuildProfileOutputKind(profileIndex)
    Dim As Integer lastSeparator
    Dim As Integer lastDot
    Dim As String outputPath = sourcePath
    Dim As String targetSuffix = ""

    If profileIndex >= 0 AndAlso _
       tiko_BuildProfiles(profileIndex).target_bits <> 0 Then _
        targetBits = tiko_BuildProfiles(profileIndex).target_bits
    If targetBits <> nativeBits Then _
        targetSuffix = LTrim(Str(targetBits))

    lastSeparator = InStrRev(outputPath, "/")
    If InStrRev(outputPath, Chr(92)) > lastSeparator Then _
        lastSeparator = InStrRev(outputPath, Chr(92))
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
    If InStrRev(outputPath, ":") > lastSeparator Then _
        lastSeparator = InStrRev(outputPath, ":")
#EndIf
    lastDot = InStrRev(outputPath, ".")
    If lastDot > lastSeparator + 1 Then _
        outputPath = Left(outputPath, lastDot - 1)

    Select Case outputKind
    Case TIKO_BUILD_OUTPUT_STATIC_LIBRARY
        If lastSeparator > 0 Then
            outputPath = Left(outputPath, lastSeparator) & _
                "lib" & Mid(outputPath, lastSeparator + 1)
        Else
            outputPath = "lib" & outputPath
        End If
        outputPath &= "_tiko" & targetSuffix & ".a"
    Case TIKO_BUILD_OUTPUT_SHARED_LIBRARY
#If Defined(__FB_WIN32__)
        outputPath &= "_tiko" & targetSuffix & ".dll"
#Else
        If lastSeparator > 0 Then
            outputPath = Left(outputPath, lastSeparator) & _
                "lib" & Mid(outputPath, lastSeparator + 1)
        Else
            outputPath = "lib" & outputPath
        End If
#If Defined(__FB_DARWIN__)
        outputPath &= "_tiko" & targetSuffix & ".dylib"
#Else
        outputPath &= "_tiko" & targetSuffix & ".so"
#EndIf
#EndIf
    Case Else
#If Defined(__FB_ANDROID__)
        outputPath &= "_tiko" & targetSuffix & ".so"
#ElseIf Defined(__FB_DOS__)
        outputPath &= ".EXE"
#Else
#If Defined(__FB_WIN32__)
        outputPath &= "_tiko" & targetSuffix & ".exe"
#Else
        outputPath &= "_tiko" & targetSuffix
#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__) Or Defined(__FB_RISCOS__)
        ' Native volume paths are already rooted and must not gain a ./ prefix.
        If InStr(outputPath, "/") = 0 AndAlso InStr(outputPath, ":") = 0 Then _
            outputPath = "./" & outputPath
#Else
        If InStr(outputPath, "/") = 0 Then outputPath = "./" & outputPath
#EndIf
#EndIf
#EndIf
    End Select

    Return outputPath

End Function


Private Function tiko_RunAbsolutePath(ByVal filename As String) As String

    Dim As String currentDirectory = CurDir

    If filename = "" Then Return ""
#If Defined(__FB_WIN32__)
#If Defined(__FB_WINCE__)
    ' CE Storage Card paths start with one backslash rather than a drive name.
    If Left(filename, 1) = Chr(92) Then Return filename
#EndIf
    If Left(filename, 1) = "/" OrElse _
       Left(filename, 2) = Chr(92) & Chr(92) Then Return filename
    If Len(filename) >= 3 AndAlso Mid(filename, 2, 1) = ":" AndAlso _
       (Mid(filename, 3, 1) = "/" OrElse _
        Mid(filename, 3, 1) = Chr(92)) Then Return filename
    If Len(filename) >= 2 AndAlso Mid(filename, 2, 1) = ":" Then _
        Return ""
    Return currentDirectory & Chr(92) & filename
#ElseIf Defined(__FB_WINCE__)
    ' CE's Storage Card paths are rooted with a single leading backslash.
    If Left(filename, 1) = Chr(92) OrElse Left(filename, 1) = "/" Then _
        Return filename
    Return currentDirectory & Chr(92) & filename
#ElseIf Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
    ' A volume-qualified AmigaDOS path is absolute without a leading slash.
    If Left(filename, 1) = "/" OrElse InStr(filename, ":") <> 0 Then _
        Return filename
    If Right(currentDirectory, 1) = ":" Then _
        Return currentDirectory & filename
    Return currentDirectory & "/" & filename
#Else
    If Left(filename, 1) = "/" Then Return filename
    Return currentDirectory & "/" & filename
#EndIf

End Function


#If Defined(__FB_DARWIN__)
#include once "tiko_native_terminal_darwin.bi"
#ElseIf Defined(__FB_HAIKU__)
#include once "tiko_native_terminal_haiku.bi"
#ElseIf Not Defined(__FB_WIN32__)
Private Function tiko_RunTerminalPrefix() As String

    If Environ("DISPLAY") = "" AndAlso _
       Environ("WAYLAND_DISPLAY") = "" Then Return ""

    If Shell("command -v x-terminal-emulator >/dev/null 2>&1") = 0 Then _
        Return "x-terminal-emulator -e"
    If Shell("command -v gnome-terminal >/dev/null 2>&1") = 0 Then _
        Return "gnome-terminal --"
    If Shell("command -v konsole >/dev/null 2>&1") = 0 Then _
        Return "konsole -e"
    If Shell("command -v mate-terminal >/dev/null 2>&1") = 0 Then _
        Return "mate-terminal --"
    If Shell("command -v lxterminal >/dev/null 2>&1") = 0 Then _
        Return "lxterminal -e"
    If Shell("command -v xterm >/dev/null 2>&1") = 0 Then _
        Return "xterm -e"
    Return ""

End Function
#EndIf

#If Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
Private Function tiko_QuoteAmigaConsoleArgument( _
    ByVal argumentText As String _
) As String

    If argumentText = "" OrElse _
       InStr(argumentText, Chr(10)) <> 0 OrElse _
       InStr(argumentText, Chr(13)) <> 0 OrElse _
       InStr(argumentText, Chr(34)) <> 0 Then Return ""

    Return Chr(34) & argumentText & Chr(34)

End Function

Private Function tiko_LaunchExecutableInAmigaConsole( _
    ByVal executablePath As String, ByVal runArguments As String, _
    ByVal cleanupExecutable As String, ByVal cleanupSource As String _
) As Integer

    Dim As String errorText
    Dim As String runDirectory
    Dim As String quotedDirectory
    Dim As String quotedExecutable
    Dim As String quotedCleanupExecutable
    Dim As String quotedCleanupSource
    Dim As String scriptPath
    Dim As String scriptText
    Dim As String consoleWindow
    Dim As String quotedScript
    Dim As String quotedWindow
    Dim As String shellCommand

    executablePath = tiko_RunAbsolutePath(executablePath)
    If executablePath = "" Then Return 0
    runDirectory = tiko_ProjectDirectory(executablePath)
    quotedDirectory = tiko_QuoteAmigaConsoleArgument(runDirectory)
    quotedExecutable = tiko_QuoteAmigaConsoleArgument(executablePath)
    If quotedDirectory = "" OrElse quotedExecutable = "" Then Return 0

    If cleanupExecutable <> "" Then
        cleanupExecutable = tiko_RunAbsolutePath(cleanupExecutable)
        quotedCleanupExecutable = _
            tiko_QuoteAmigaConsoleArgument(cleanupExecutable)
        If cleanupExecutable = "" OrElse _
           quotedCleanupExecutable = "" Then Return 0
    End If
    If cleanupSource <> "" Then
        cleanupSource = tiko_RunAbsolutePath(cleanupSource)
        quotedCleanupSource = tiko_QuoteAmigaConsoleArgument(cleanupSource)
        If cleanupSource = "" OrElse quotedCleanupSource = "" Then Return 0
    End If

    /'
        NewShell runs this command file in a CON: window, then leaves an
        interactive prompt open so the program's output remains visible.
    '/
    scriptText = "FailAt " & _
        LTrim(Str(TIKO_AMIGADOS_FAIL_LEVEL)) & Chr(10) & _
        "Stack " & _
        LTrim(Str(TIKO_AMIGADOS_CLI_STACK_BYTES)) & Chr(10) & _
        "CD " & quotedDirectory & Chr(10) & _
        quotedExecutable & runArguments & Chr(10) & _
        "Echo " & tiko_QuoteAmigaConsoleArgument( _
            "Program exited with status $RC" _
        ) & Chr(10)
    If cleanupExecutable <> "" Then _
        scriptText &= "Delete " & quotedCleanupExecutable & " QUIET" & Chr(10)
    If cleanupSource <> "" Then _
        scriptText &= "Delete " & quotedCleanupSource & " QUIET" & Chr(10)

    scriptPath = tiko_MakeTemporaryPath("script")
    If scriptPath = "" Then Return 0
    If tiko_SaveFile(scriptPath, scriptText, errorText) = 0 Then Return 0

    /'
        The 600x200 console leaves room for Intuition borders on the 640x480
        baseline screen while keeping a readable output area.
    '/
    consoleWindow = "CON:10/10/600/200/Tiko Console/CLOSE/AUTO/WAIT"
    quotedWindow = tiko_QuoteShellArgument(consoleWindow)
    quotedScript = tiko_QuoteShellArgument(scriptPath)
    If quotedWindow = "" OrElse quotedScript = "" Then
        If tiko_NativeFileExists(scriptPath) <> 0 Then Kill scriptPath
        Return 0
    End If
    shellCommand = "C:NewShell " & quotedWindow & " FROM " & quotedScript
    If Len(shellCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        If tiko_NativeFileExists(scriptPath) <> 0 Then Kill scriptPath
        Return 0
    End If
    If Shell(shellCommand) <> 0 Then
        If tiko_NativeFileExists(scriptPath) <> 0 Then Kill scriptPath
        Return 0
    End If
    If tiko_NativeFileExists(scriptPath) <> 0 Then Kill scriptPath

    Return -1

End Function
#EndIf

#If Defined(__FB_RISCOS__)
Type TikoRiscosSWIRegisters
    As Integer r(0 To 9)
End Type

Declare Function tiko_RiscosKernelSWI CDecl Alias "_kernel_swi" ( _
    ByVal swiNumber As Integer, _
    ByVal inputRegisters As TikoRiscosSWIRegisters Ptr, _
    ByVal outputRegisters As TikoRiscosSWIRegisters Ptr _
) As Any Ptr

Declare Sub tiko_RiscosStopTicker CDecl Alias "__pthread_stop_ticker" ()
Declare Sub tiko_RiscosStartTicker CDecl Alias "__pthread_start_ticker" ()

Declare Function tiko_Riscosify CDecl Alias "__riscosify_std" ( _
    ByVal path As ZString Ptr, ByVal createDirectory As Long, _
    ByVal nativePath As ZString Ptr, ByVal capacity As UInteger, _
    ByVal fileType As Any Ptr _
) As ZString Ptr

Private Function tiko_QuoteRiscosCommandArgument( _
    ByVal argumentText As String _
) As String

    If argumentText = "" OrElse _
       InStr(argumentText, Chr(34)) <> 0 OrElse _
       InStr(argumentText, Chr(10)) <> 0 OrElse _
       InStr(argumentText, Chr(13)) <> 0 Then Return ""

    Return Chr(34) & argumentText & Chr(34)

End Function

Private Function tiko_RiscosCommandPath(ByVal filename As String) As String

    Dim As ZString * 4096 nativePath

    ' Use the same translation as OPEN, including UnixLib suffix folders.
    If tiko_Riscosify(StrPtr(filename), 0, @nativePath, _
        SizeOf(nativePath), 0) = 0 Then Return ""
    Return nativePath

End Function

Private Function tiko_StartRiscosTask(ByVal taskCommand As String) As Integer

    Dim As TikoRiscosSWIRegisters inputRegisters
    Dim As TikoRiscosSWIRegisters outputRegisters
    Dim As Any Ptr swiError

    If taskCommand = "" OrElse _
       Len(taskCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then Return 0

    For registerIndex As Integer = 0 To 9
        inputRegisters.r(registerIndex) = 0
        outputRegisters.r(registerIndex) = 0
    Next registerIndex
    inputRegisters.r(0) = Cast(Integer, StrPtr(taskCommand))
    /'
        Wimp_StartTask can map the child over the parent's application slot
        before the next Wimp poll. UnixLib requires the caller to suspend its
        pthread ticker across this SWI, including calls that return an error.
    '/
    tiko_RiscosStopTicker()
    swiError = tiko_RiscosKernelSWI(&h000400DE, _
        @inputRegisters, @outputRegisters)
    tiko_RiscosStartTicker()
    If swiError <> 0 Then Return 0

    Return -1

End Function

Private Function tiko_LaunchExecutableOnRiscos( _
    ByVal executablePath As String, ByVal runArguments As String, _
    ByVal cleanupExecutable As String, ByVal cleanupSource As String, _
    ByVal showConsole As Integer _
) As Integer

    Dim As String errorText
    Dim As String runDirectory
    Dim As String quotedDirectory
    Dim As String quotedExecutable
    Dim As String quotedCleanupExecutable
    Dim As String quotedCleanupSource
    Dim As String quotedScript
    Dim As String scriptPath
    Dim As String nativeScriptPath
    Dim As String scriptText
    Dim As String taskCommand

    executablePath = tiko_RunAbsolutePath(executablePath)
    If executablePath = "" Then Return 0
    runDirectory = tiko_ProjectDirectory(executablePath)
    quotedDirectory = tiko_QuoteRiscosCommandArgument( _
        tiko_RiscosCommandPath(runDirectory) _
    )
    quotedExecutable = tiko_QuoteRiscosCommandArgument( _
        tiko_RiscosCommandPath(executablePath) _
    )
    If quotedDirectory = "" OrElse quotedExecutable = "" Then Return 0

    If cleanupExecutable <> "" Then
        cleanupExecutable = tiko_RunAbsolutePath(cleanupExecutable)
        quotedCleanupExecutable = tiko_QuoteRiscosCommandArgument( _
            tiko_RiscosCommandPath(cleanupExecutable) _
        )
        If cleanupExecutable = "" OrElse _
           quotedCleanupExecutable = "" Then Return 0
    End If
    If cleanupSource <> "" Then
        cleanupSource = tiko_RunAbsolutePath(cleanupSource)
        quotedCleanupSource = tiko_QuoteRiscosCommandArgument( _
            tiko_RiscosCommandPath(cleanupSource) _
        )
        If cleanupSource = "" OrElse _
           quotedCleanupSource = "" Then Return 0
    End If

    scriptPath = tiko_MakeRiscosTemporaryPath()
    If scriptPath = "" Then Return 0
    nativeScriptPath = tiko_RiscosCommandPath(scriptPath)
    quotedScript = tiko_QuoteRiscosCommandArgument(nativeScriptPath)
    If quotedScript = "" Then Return 0

    scriptText = "Set Sys$RCLimit 2147483647" & Chr(10)
    If showConsole = 0 Then scriptText &= "WimpSlot -min 16M" & Chr(10)
    scriptText &= "Dir " & quotedDirectory & Chr(10) & _
        "Run " & quotedExecutable & runArguments & Chr(10)
    If showConsole <> 0 Then _
        scriptText &= "Echo Program exited with status <Sys$ReturnCode>" & Chr(10)
    If quotedCleanupExecutable <> "" Then _
        scriptText &= "Delete " & quotedCleanupExecutable & Chr(10)
    If quotedCleanupSource <> "" Then _
        scriptText &= "Delete " & quotedCleanupSource & Chr(10)
    scriptText &= "Delete " & quotedScript & Chr(10)

    If tiko_SaveFile(scriptPath, scriptText, errorText) = 0 Then Return 0

    If showConsole <> 0 Then
        taskCommand = "*TaskWindow " & _
            tiko_QuoteRiscosCommandArgument("Obey " & nativeScriptPath) & _
            " -wimpslot 8192K -name " & Chr(34) & "Tiko F5" & Chr(34) & _
            " -ctrl -display"
    Else
        ' The Wimp command parser expects a bare Obey filename. UnixLib
        ' already encodes name spaces as RISC OS hard spaces.
        taskCommand = "*Obey " & nativeScriptPath
    End If
    If tiko_StartRiscosTask(taskCommand) = 0 Then
        If tiko_NativeFileExists(scriptPath) <> 0 Then Kill scriptPath
        Return 0
    End If

    Return -1

End Function
#EndIf

#If Defined(__FB_WINCE__)
Private Function tiko_LaunchExecutableInWinCEConsole( _
    ByVal executablePath As String, ByVal runArguments As String, _
    ByVal cleanupExecutable As String, ByVal cleanupSource As String _
) As Integer

    Dim As Integer launchResult
    Dim As String errorText
    Dim As String commandPath = _
        Chr(92) & "Windows" & Chr(92) & "cmd.exe"
    Dim As String runDirectory
    Dim As String quotedExecutable
    Dim As String quotedCleanupExecutable
    Dim As String quotedCleanupSource
    Dim As String quotedScript
    Dim As String parameterText
    Dim As String scriptPath
    Dim As String scriptText
    Dim As WString * 260 wideCommandPath
    Dim As WString * 30001 wideParameters
    Dim As WString * 4096 wideDirectory
    Dim As SHELLEXECUTEINFOW shellInfo

    executablePath = tiko_RunAbsolutePath(executablePath)
    If executablePath = "" OrElse _
       tiko_NativeFileExists(commandPath) = 0 Then Return 0

    runDirectory = tiko_ProjectDirectory(executablePath)
    quotedExecutable = tiko_QuoteShellArgument(executablePath)
    If runDirectory = "" OrElse quotedExecutable = "" Then Return 0

    If cleanupExecutable <> "" Then
        cleanupExecutable = tiko_RunAbsolutePath(cleanupExecutable)
        quotedCleanupExecutable = tiko_QuoteShellArgument(cleanupExecutable)
        If cleanupExecutable = "" OrElse _
           quotedCleanupExecutable = "" Then Return 0
    End If
    If cleanupSource <> "" Then
        cleanupSource = tiko_RunAbsolutePath(cleanupSource)
        quotedCleanupSource = tiko_QuoteShellArgument(cleanupSource)
        If cleanupSource = "" OrElse _
           quotedCleanupSource = "" Then Return 0
    End If

    scriptPath = tiko_MakeTemporaryPath("bat")
    quotedScript = tiko_QuoteShellArgument(scriptPath)
    If scriptPath = "" OrElse quotedScript = "" Then Return 0

    scriptText = "@echo off" & Chr(13) & Chr(10) & _
        quotedExecutable & runArguments & Chr(13) & Chr(10) & _
        "echo." & Chr(13) & Chr(10) & _
        "echo Program exited with status %errorlevel%" & _
            Chr(13) & Chr(10)
    If quotedCleanupExecutable <> "" Then _
        scriptText &= "del " & quotedCleanupExecutable & Chr(13) & Chr(10)
    If quotedCleanupSource <> "" Then _
        scriptText &= "del " & quotedCleanupSource & Chr(13) & Chr(10)
    scriptText &= "del " & quotedScript & Chr(13) & Chr(10)
    If tiko_SaveFile(scriptPath, scriptText, errorText) = 0 Then Return 0

    parameterText = "/k " & quotedScript
    If Len(parameterText) > TIKO_MAX_SHELL_COMMAND_BYTES Then Return 0

    wideCommandPath = commandPath
    wideParameters = parameterText
    wideDirectory = runDirectory
    With shellInfo
        .cbSize = Len(SHELLEXECUTEINFOW)
        .fMask = 0
        .hwnd = 0
        .lpVerb = 0
        .lpFile = @wideCommandPath
        .lpParameters = @wideParameters
        .lpDirectory = @wideDirectory
        .nShow = SW_SHOWNORMAL
        .hInstApp = 0
    End With

    launchResult = ShellExecuteEx(@shellInfo)
    If launchResult = 0 Then
        If tiko_NativeFileExists(scriptPath) <> 0 Then Kill scriptPath
        Return 0
    End If
    Return -1

End Function

Private Function tiko_LaunchExecutableDirectWinCE( _
    ByVal executablePath As String, ByVal runArguments As String _
) As Integer

    Dim As Integer launchResult
    Dim As String runDirectory
    Dim As WString * 4096 wideExecutablePath
    Dim As WString * 30001 wideParameters
    Dim As WString * 4096 wideDirectory
    Dim As SHELLEXECUTEINFOW shellInfo

    executablePath = tiko_RunAbsolutePath(executablePath)
    If executablePath = "" Then Return 0
    runDirectory = tiko_ProjectDirectory(executablePath)
    If runDirectory = "" Then Return 0

    wideExecutablePath = executablePath
    wideParameters = runArguments
    wideDirectory = runDirectory
    With shellInfo
        .cbSize = Len(SHELLEXECUTEINFOW)
        .fMask = 0
        .hwnd = 0
        .lpVerb = 0
        .lpFile = @wideExecutablePath
        .lpParameters = @wideParameters
        .lpDirectory = @wideDirectory
        .nShow = SW_SHOWNORMAL
        .hInstApp = 0
    End With

    launchResult = ShellExecuteEx(@shellInfo)
    If launchResult = 0 Then Return 0
    Return -1

End Function
#EndIf

Private Function tiko_LaunchExecutableInTerminal( _
    ByVal executablePath As String, ByVal runArguments As String, _
    ByVal cleanupExecutable As String, ByVal cleanupSource As String _
) As Integer

    Dim As Integer commandResult
    Dim As Integer fileNumber
    Dim As String batchPath
    Dim As String quotedBatch
    Dim As String quotedDirectory
    Dim As String quotedExecutable
    Dim As String quotedCleanupExecutable
    Dim As String quotedCleanupSource
    Dim As String runDirectory
    Dim As String shellCommand

    executablePath = tiko_RunAbsolutePath(executablePath)
    If executablePath = "" Then Return 0
    runDirectory = tiko_ProjectDirectory(executablePath)
    quotedDirectory = tiko_QuoteShellArgument(runDirectory)
    quotedExecutable = tiko_QuoteShellArgument(executablePath)
    If quotedDirectory = "" OrElse quotedExecutable = "" Then Return 0

    If cleanupExecutable <> "" Then
        cleanupExecutable = tiko_RunAbsolutePath(cleanupExecutable)
        quotedCleanupExecutable = _
            tiko_QuoteShellArgument(cleanupExecutable)
        If cleanupExecutable = "" OrElse _
           quotedCleanupExecutable = "" Then Return 0
    End If
    If cleanupSource <> "" Then
        cleanupSource = tiko_RunAbsolutePath(cleanupSource)
        quotedCleanupSource = tiko_QuoteShellArgument(cleanupSource)
        If cleanupSource = "" OrElse quotedCleanupSource = "" Then Return 0
    End If

    /'
        Each terminal receives a shell wrapper that owns the Quick Run files.
        Keep them available until the user dismisses the program output.
    '/
#If Defined(__FB_WINCE__)
    Return tiko_LaunchExecutableInWinCEConsole( _
        executablePath, runArguments, cleanupExecutable, cleanupSource _
    )
#ElseIf Defined(__FB_WIN32__)
    batchPath = tiko_MakeTemporaryPath("bat")
    If batchPath = "" Then Return 0
    quotedBatch = tiko_QuoteShellArgument(batchPath)
    If quotedBatch = "" Then Return 0

    fileNumber = FreeFile
    If Open(batchPath For Output As #fileNumber) <> 0 Then Return 0
    Print #fileNumber, "@echo off"
    Print #fileNumber, "cd /d " & quotedDirectory
    Print #fileNumber, "if errorlevel 1 goto run_finished"
    Print #fileNumber, quotedExecutable & runArguments
    Print #fileNumber, ":run_finished"
    Print #fileNumber, "echo."
    Print #fileNumber, "pause"
    If quotedCleanupExecutable <> "" Then _
        Print #fileNumber, "del /f /q " & _
            quotedCleanupExecutable & " >nul 2>nul"
    If quotedCleanupSource <> "" Then _
        Print #fileNumber, "del /f /q " & quotedCleanupSource & _
            " >nul 2>nul"
    Print #fileNumber, "del /f /q ""%~f0"" >nul 2>nul"
    Close #fileNumber

    shellCommand = "start """" " & quotedBatch
    If Len(shellCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        Kill batchPath
        Return 0
    End If
    commandResult = Shell(shellCommand)
    If commandResult <> 0 Then
        If tiko_NativeFileExists(batchPath) <> 0 Then Kill batchPath
        Return 0
    End If
#ElseIf Defined(__FB_DARWIN__)
    Return tiko_LaunchInTerminalDarwin( _
        quotedDirectory, quotedExecutable & runArguments, _
        quotedCleanupExecutable, quotedCleanupSource _
    )
#ElseIf Defined(__FB_HAIKU__)
    Return tiko_LaunchExecutableInHaikuTerminal( _
        executablePath, runArguments, cleanupExecutable, cleanupSource _
    )
#ElseIf Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
    Return tiko_LaunchExecutableInAmigaConsole( _
        executablePath, runArguments, cleanupExecutable, cleanupSource _
    )
#ElseIf Defined(__FB_RISCOS__)
    Return tiko_LaunchExecutableOnRiscos( _
        executablePath, runArguments, cleanupExecutable, cleanupSource, -1 _
    )
#Else
    Dim As String terminalPrefix = tiko_RunTerminalPrefix()
    Dim As String quotedScript
    Dim As String terminalScript = _
        "cd " & quotedDirectory & " || exit; " & _
        quotedExecutable & runArguments & "; run_status=$?; " & _
        "printf '\nProgram exited with status %s\n' " & _
        Chr(34) & "$run_status" & Chr(34) & "; " & _
        "printf 'Press Enter to close this terminal...'; " & _
        "IFS= read -r close_line"

    If terminalPrefix = "" Then Return 0
    If quotedCleanupExecutable <> "" Then _
        terminalScript &= "; rm -f -- " & quotedCleanupExecutable
    If quotedCleanupSource <> "" Then _
        terminalScript &= "; rm -f -- " & quotedCleanupSource
    quotedScript = tiko_QuoteShellArgument(terminalScript)
    If quotedScript = "" Then Return 0
    shellCommand = terminalPrefix & " sh -c " & quotedScript & _
        " >/dev/null 2>&1 </dev/null &"
    If Len(shellCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then Return 0
    commandResult = Shell(shellCommand)
    If commandResult <> 0 Then Return 0
#EndIf

    Return -1

End Function


Sub tiko_RunExecutable( _
    ByVal executablePath As String, ByVal runArguments As String, _
    ByVal buildOutput As String, _
    ByVal cleanupExecutable As String, ByVal cleanupSource As String, _
    ByVal runAsGui As Integer, ByVal forceTerminal As Integer _
)

    Dim As TikoCommandTask Ptr task
    Dim As String logPath
    Dim As String quotedExecutable
    Dim As String quotedLog
    Dim As String quotedRunDirectory
    Dim As String runDirectory
    Dim As String originalDirectory
    Dim As String shellCommand
    Dim As String outputText

    If tiko_ActiveCommandTask <> 0 Then
        tiko_SetStatus("Wait for the current build or program to finish")
        Return
    End If

    If executablePath = "" OrElse _
       tiko_NativeFileExists(executablePath) = 0 Then
        tiko_SetStatus("Build the current source before running its executable")
        Return
    End If

    tiko_RunOwnsCleanup = 0
#If Defined(__FB_ANDROID__)
    Dim As String absoluteProgramPath = tiko_RunAbsolutePath(executablePath)
    Dim As Integer androidRunResult
    If absoluteProgramPath = "" Then
        tiko_SetStatus("Could not resolve the Android program path")
        Return
    End If
    androidRunResult = fb_android_run_shared_program( _
        StrPtr(absoluteProgramPath), IIf(runAsGui = 0, -1, 0) _
    )
    outputText = buildOutput
    If outputText <> "" Then outputText &= Chr(10)
    If androidRunResult = 0 Then
        outputText &= "Program finished: " & executablePath
        tiko_SetStatus("Program finished")
    Else
        outputText &= "Program ended with status " & _
            LTrim(Str(androidRunResult)) & ": " & executablePath
        tiko_SetStatus("Program ended with status " & _
            LTrim(Str(androidRunResult)))
    End If
    If cleanupExecutable <> "" AndAlso _
       tiko_NativeFileExists(cleanupExecutable) <> 0 Then Kill cleanupExecutable
    If cleanupSource <> "" AndAlso _
       tiko_NativeFileExists(cleanupSource) <> 0 Then Kill cleanupSource
    tiko_SetOutput(outputText)
    Return
#EndIf
#If Defined(__FB_DOS__)
    Dim As String dosBatchPath
    Dim As String dosSuccessPath
    Dim As String dosFailurePath
    Dim As String dosBatchText
    Dim As String dosRunLine
    Dim As String dosRunDirectory
    Dim As String dosRestartPath
    Dim As String dosTemporaryDirectory
    Dim As String quotedDosBatchPath
    Dim As String quotedDosSuccessPath
    Dim As String quotedDosFailurePath
    Dim As String quotedDosRestartPath
    Dim As String quotedCleanupPath
    Dim As String dosRunError

    If Environ("TIKO_DOS_LAUNCHER") <> "1" Then
        tiko_SetStatus("Launch Tiko with TIKO.BAT to run DOS programs")
        Return
    End If
    If cleanupSource <> "" Then
        tiko_SetStatus("Quick Run is unavailable during the DOS program handoff")
        Return
    End If

    tiko_CaptureActiveDocument
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).dirty <> 0 Then
            tiko_SetStatus("Save all open documents before running a DOS program")
            Return
        End If
    Next documentIndex

    originalDirectory = CurDir
    If Mid(executablePath, 2, 1) <> ":" Then
        executablePath = originalDirectory & Chr(92) & executablePath
    End If
    For charPosition As Integer = 1 To Len(executablePath)
        If Mid(executablePath, charPosition, 1) = "/" Then _
            Mid(executablePath, charPosition, 1) = Chr(92)
    Next charPosition
    runDirectory = tiko_ProjectDirectory(executablePath)
    For charPosition As Integer = 1 To Len(runDirectory)
        If Mid(runDirectory, charPosition, 1) = "/" Then _
            Mid(runDirectory, charPosition, 1) = Chr(92)
    Next charPosition

    If tiko_ProjectActive <> 0 Then
        dosRestartPath = tiko_ProjectPath
    ElseIf tiko_ActiveDocument >= 0 AndAlso _
           tiko_ActiveDocument < tiko_DocumentCount Then
        dosRestartPath = tiko_Documents(tiko_ActiveDocument).path
    End If
    For charPosition As Integer = 1 To Len(dosRestartPath)
        If Mid(dosRestartPath, charPosition, 1) = "/" Then _
            Mid(dosRestartPath, charPosition, 1) = Chr(92)
    Next charPosition

    quotedExecutable = tiko_QuoteShellArgument(executablePath)
    quotedRunDirectory = tiko_QuoteShellArgument(runDirectory)
    quotedDosRestartPath = ""
    If dosRestartPath <> "" Then _
        quotedDosRestartPath = tiko_QuoteShellArgument(dosRestartPath)
    If quotedExecutable = "" OrElse quotedRunDirectory = "" OrElse _
       (dosRestartPath <> "" AndAlso quotedDosRestartPath = "") Then
        tiko_SetStatus("A DOS program path contains unsupported characters")
        Return
    End If

    dosTemporaryDirectory = tiko_GetTemporaryDirectory()
    dosBatchPath = dosTemporaryDirectory & "TIKORUN.BAT"
    dosSuccessPath = dosTemporaryDirectory & "TIKORUN.OK"
    dosFailurePath = dosTemporaryDirectory & "TIKORUN.ERR"
    quotedDosBatchPath = tiko_QuoteShellArgument(dosBatchPath)
    quotedDosSuccessPath = tiko_QuoteShellArgument(dosSuccessPath)
    quotedDosFailurePath = tiko_QuoteShellArgument(dosFailurePath)
    If quotedDosBatchPath = "" OrElse quotedDosSuccessPath = "" OrElse _
       quotedDosFailurePath = "" OrElse InStr(dosBatchPath, " ") <> 0 OrElse _
       InStr(dosSuccessPath, " ") <> 0 OrElse _
       InStr(dosFailurePath, " ") <> 0 Then
        tiko_SetStatus("DOS F5 requires the short temporary path from TIKO.BAT")
        Return
    End If

    dosRunDirectory = runDirectory
    If InStr(runDirectory, " ") <> 0 Then _
        dosRunDirectory = quotedRunDirectory
    If InStr(executablePath, " ") = 0 Then
        dosRunLine = executablePath & runArguments
    Else
        dosRunLine = quotedExecutable & runArguments
    End If
    If Len(dosRunLine) > TIKO_DOS_COMMAND_TAIL_LIMIT Then
        tiko_SetStatus("DOS program arguments exceed COMMAND.COM's command tail")
        Return
    End If

    If tiko_NativeFileExists(dosBatchPath) <> 0 Then Kill dosBatchPath
    If tiko_NativeFileExists(dosSuccessPath) <> 0 Then Kill dosSuccessPath
    If tiko_NativeFileExists(dosFailurePath) <> 0 Then Kill dosFailurePath

    dosBatchText = "@echo off" & Chr(13) & Chr(10) & _
        "set TIKOSTARTUP=" & dosRestartPath & Chr(13) & Chr(10)
    If Len(runDirectory) >= 2 AndAlso Mid(runDirectory, 2, 1) = ":" Then
        dosBatchText &= Left(runDirectory, 2) & Chr(13) & Chr(10)
    End If
    dosBatchText &= "cd " & dosRunDirectory & Chr(13) & Chr(10) & _
        "if errorlevel 1 goto TIKORUNFAIL" & Chr(13) & Chr(10) & _
        dosRunLine & Chr(13) & Chr(10) & _
        "if errorlevel 1 goto TIKORUNFAIL" & Chr(13) & Chr(10) & _
        "echo 0 > " & dosSuccessPath & Chr(13) & Chr(10) & _
        "goto TIKORUNDONE" & Chr(13) & Chr(10) & _
        ":TIKORUNFAIL" & Chr(13) & Chr(10) & _
        "echo 1 > " & dosFailurePath & Chr(13) & Chr(10) & _
        ":TIKORUNDONE" & Chr(13) & Chr(10)
    If runAsGui = 0 Then _
        dosBatchText &= "pause" & Chr(13) & Chr(10)

    If cleanupExecutable <> "" Then
        For charPosition As Integer = 1 To Len(cleanupExecutable)
            If Mid(cleanupExecutable, charPosition, 1) = "/" Then _
                Mid(cleanupExecutable, charPosition, 1) = Chr(92)
        Next charPosition
        quotedCleanupPath = tiko_QuoteShellArgument(cleanupExecutable)
        If quotedCleanupPath = "" Then
            tiko_SetStatus("The temporary DOS program path is invalid")
            Return
        End If
        dosBatchText &= "if exist " & quotedCleanupPath & _
            " del " & quotedCleanupPath & Chr(13) & Chr(10)
    End If
    If cleanupSource <> "" Then
        For charPosition As Integer = 1 To Len(cleanupSource)
            If Mid(cleanupSource, charPosition, 1) = "/" Then _
                Mid(cleanupSource, charPosition, 1) = Chr(92)
        Next charPosition
        quotedCleanupPath = tiko_QuoteShellArgument(cleanupSource)
        If quotedCleanupPath = "" Then
            tiko_SetStatus("The temporary DOS source path is invalid")
            Return
        End If
        dosBatchText &= "if exist " & quotedCleanupPath & _
            " del " & quotedCleanupPath & Chr(13) & Chr(10)
    End If

    If Len(dosBatchText) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        tiko_SetStatus("DOS run script exceeds the input limit")
        Return
    End If
    If tiko_SaveWorkspaceBeforeExit() = 0 Then Return
    If tiko_SaveFile(dosBatchPath, dosBatchText, dosRunError) = 0 Then
        tiko_SetStatus("Could not write the DOS run handoff: " & dosRunError)
        Return
    End If

    tiko_RunOwnsCleanup = IIf(cleanupExecutable <> "", -1, 0)
    tiko_SetStatus("Closing Tiko to run " & executablePath)
    tiko_ExitRequested = -1
    Return
#EndIf
#If Defined(__FB_RISCOS__)
    Dim As Integer showConsole = _
        IIf(runAsGui = 0, -1, 0)
    If tiko_LaunchExecutableOnRiscos( _
        executablePath, runArguments, cleanupExecutable, cleanupSource, _
        showConsole _
    ) <> 0 Then
        tiko_RunOwnsCleanup = -1
        outputText = buildOutput
        If outputText <> "" Then outputText &= Chr(10)
        If showConsole <> 0 Then
            outputText &= "Launched in RISC OS TaskWindow: " & executablePath
            tiko_SetStatus("Running in RISC OS TaskWindow")
        Else
            outputText &= "Launched: " & executablePath
            tiko_SetStatus("Running: " & executablePath)
        End If
        tiko_SetOutput(outputText)
        Return
    End If
    If showConsole <> 0 Then
        tiko_SetStatus("Could not open a RISC OS TaskWindow")
    Else
        tiko_SetStatus("Could not launch the RISC OS program")
    End If
    Return
#EndIf
#If Defined(__FB_WINCE__)
    If runAsGui <> 0 Then
        If tiko_LaunchExecutableDirectWinCE( _
            executablePath, runArguments _
        ) <> 0 Then
            tiko_RunOwnsCleanup = -1
            outputText = buildOutput
            If outputText <> "" Then outputText &= Chr(10)
            outputText &= "Launched: " & executablePath
            tiko_SetOutput(outputText)
            tiko_SetStatus("Running: " & executablePath)
            Return
        End If
        tiko_SetStatus("Could not launch the Windows CE program")
        Return
    End If
#EndIf
    If (tiko_RunViaTerminalEnabled <> 0 OrElse forceTerminal <> 0) AndAlso _
       runAsGui = 0 Then
        If tiko_LaunchExecutableInTerminal( _
            executablePath, runArguments, cleanupExecutable, cleanupSource _
        ) <> 0 Then
            tiko_RunOwnsCleanup = -1
            outputText = buildOutput
            If outputText <> "" Then outputText &= Chr(10)
            outputText &= "Launched in terminal: " & executablePath
            tiko_SetOutput(outputText)
            tiko_SetStatus("Running in terminal: " & executablePath)
            Return
        End If
#If Defined(__FB_DARWIN__)
        tiko_SetStatus("Could not open Terminal for the compiled program")
        Return
#ElseIf Defined(__FB_HAIKU__)
        tiko_SetStatus("Could not open Haiku Terminal for the compiled program")
        Return
#ElseIf Defined(__FB_WINCE__)
        tiko_SetStatus( _
            "This Windows CE image needs the Console Window component" _
        )
        Return
#EndIf
    End If

    logPath = tiko_MakeTemporaryPath("runlog")
    If logPath = "" Then
        tiko_SetStatus("Could not create a temporary run log")
        Return
    End If
    originalDirectory = CurDir
#If Defined(__FB_WIN32__)
    If Mid(executablePath, 2, 1) <> ":" AndAlso _
       Left(executablePath, 2) <> Chr(92) & Chr(92) Then
        executablePath = originalDirectory & Chr(92) & executablePath
    End If
#ElseIf Defined(__FB_AROS__) Or Defined(__FB_AMIGA__)
    If Left(executablePath, 1) <> "/" AndAlso _
       InStr(executablePath, ":") = 0 Then
        If Right(originalDirectory, 1) = ":" Then
            executablePath = originalDirectory & executablePath
        Else
            executablePath = originalDirectory & "/" & executablePath
        End If
    End If
#Else
    If Left(executablePath, 1) <> "/" Then _
        executablePath = originalDirectory & "/" & executablePath
#EndIf
    quotedExecutable = tiko_QuoteShellArgument(executablePath)
    quotedLog = tiko_QuoteShellArgument(logPath)
    runDirectory = tiko_ProjectDirectory(executablePath)
    quotedRunDirectory = tiko_QuoteShellArgument(runDirectory)
    If quotedExecutable = "" OrElse quotedLog = "" OrElse _
       quotedRunDirectory = "" Then
        If tiko_NativeFileExists(logPath) <> 0 Then Kill logPath
        tiko_SetStatus("The executable or log path contains unsupported shell characters")
        Return
    End If

#If Defined(__FB_WIN32__)
    shellCommand = "cd /d " & quotedRunDirectory & " && "
#Else
    shellCommand = "cd " & quotedRunDirectory & " && "
#EndIf
    shellCommand &= quotedExecutable & runArguments & _
        " > " & quotedLog & " 2>&1"
    If Len(shellCommand) > TIKO_MAX_SHELL_COMMAND_BYTES Then
        If tiko_NativeFileExists(logPath) <> 0 Then Kill logPath
        tiko_SetStatus("Run command exceeds the native command limit")
        Return
    End If

    task = New TikoCommandTask
    If task = 0 Then
        If tiko_NativeFileExists(logPath) <> 0 Then Kill logPath
        tiko_SetStatus("Could not allocate a native run task")
        Return
    End If
    task->taskKind = TIKO_COMMAND_RUN
    task->shellCommand = shellCommand
    task->logPath = logPath
    task->outputPath = executablePath
    task->runArguments = runArguments
    task->buildOutput = buildOutput
    task->cleanupExecutable = cleanupExecutable
    task->cleanupSource = cleanupSource
    task->commandResult = 0
    task->finished = 0
    task->androidApk = 0
    tiko_ActiveCommandTask = task

#If Not Defined(__FB_AROS__) And Not Defined(__FB_AMIGA__) And _
    Not Defined(__FB_RISCOS__)
    If tiko_CommandStateMutex <> 0 Then _
        tiko_CommandThread = ThreadCreate(@tiko_CommandWorker, task)
    If tiko_CommandThread <> 0 Then
        tiko_RunOwnsCleanup = -1
        tiko_SetStatus("Running " & executablePath)
        Return
    End If
#EndIf

    ' Preserve run support on targets that cannot create a runtime worker.
    tiko_SetStatus("Background runs unavailable, running in foreground")
    task->commandResult = Shell(task->shellCommand)
    tiko_ActiveCommandTask = 0
    tiko_FinishRunTask(task)

End Sub


Sub tiko_RunCurrentExecutable()

    Dim As Integer buildProfileIndex = tiko_ActiveBuildProfileIndex()
    Dim As String arguments
    Dim As String executablePath
    Dim As String sourcePath
    Dim As String argumentText

    If buildProfileIndex < 0 OrElse _
       tiko_BuildProfileOutputKind(buildProfileIndex) <> _
           TIKO_BUILD_OUTPUT_EXECUTABLE Then
        tiko_SetStatus("Run Executable requires an executable build profile")
        Return
    End If
    If tiko_ProjectActive <> 0 Then
        For documentIndex As Integer = 0 To tiko_DocumentCount - 1
            If tiko_Documents(documentIndex).file_type = 1 AndAlso _
               tiko_Documents(documentIndex).is_missing = 0 AndAlso _
               tiko_Documents(documentIndex).path <> "" Then
                sourcePath = tiko_Documents(documentIndex).path
                Exit For
            End If
        Next documentIndex
        argumentText = tiko_ProjectCommandLine
    Else
        If tiko_ActiveDocument < 0 OrElse _
           tiko_ActiveDocument >= tiko_DocumentCount Then Return
        sourcePath = tiko_Documents(tiko_ActiveDocument).path
        argumentText = tiko_CommandLine
    End If
    If sourcePath = "" Then
        tiko_SetStatus("Set a valid main file before running the project")
        Return
    End If
    executablePath = tiko_OutputPathForSource(sourcePath)
    If tiko_AppendShellArguments(arguments, argumentText) = 0 Then
        tiko_SetStatus("The command line arguments are invalid")
        Return
    End If
    Dim As Integer runAsGui = tiko_BuildUsesGuiSubsystem( _
        tiko_BuildEffectiveOptions(buildProfileIndex) _
    )
    tiko_RunExecutable( _
        executablePath, arguments, "", "", "", runAsGui, _
        IIf(runAsGui = 0, -1, 0) _
    )

End Sub

' -------------------------------------------------------------------------
' Search, document selection, and close handling
' -------------------------------------------------------------------------

Private Sub tiko_FindNext()

    Dim As Integer foundPosition
    Dim As Integer startPosition
    Dim As Integer searchPosition
    Dim As Integer firstAllowedPosition
    Dim As Integer lastAllowedPosition
    Dim As Integer wrapLastPosition
    Dim As Integer selectionScopeActive
    Dim As String searchText
    Dim As String comparisonText
    Dim As String comparisonNeedle
    Dim As TextBoxData Ptr editorData

    foundPosition = 0
    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 OrElse _
       tiko_FindBox = 0 OrElse tiko_FindBox->data = 0 Then Exit Sub

    searchText = Cast(TextBoxData Ptr, tiko_FindBox->data)->text
    If searchText = "" Then
        tiko_SetStatus("Type text in Find before searching")
        Return
    End If

    editorData = Cast(TextBoxData Ptr, tiko_Editor->data)
    comparisonText = editorData->text
    comparisonNeedle = searchText
    If tiko_FindMatchCase = 0 Then
        comparisonText = UCase(comparisonText)
        comparisonNeedle = UCase(comparisonNeedle)
    End If
    selectionScopeActive = tiko_FindSelectionIsValid()
    firstAllowedPosition = 1
    lastAllowedPosition = Len(editorData->text) - Len(searchText) + 1
    If selectionScopeActive <> 0 Then
        firstAllowedPosition = tiko_FindSelectionStart + 1
        lastAllowedPosition = tiko_FindSelectionEnd - Len(searchText) + 1
    End If
    startPosition = editorData->cursor_pos + 1
    If searchText <> tiko_LastFindText Then _
        startPosition = firstAllowedPosition
    If startPosition < firstAllowedPosition Then _
        startPosition = firstAllowedPosition

    searchPosition = startPosition
    If lastAllowedPosition >= firstAllowedPosition Then
        While searchPosition <= lastAllowedPosition
            foundPosition = Instr( _
                searchPosition, comparisonText, comparisonNeedle _
            )
            If foundPosition = 0 OrElse _
               foundPosition > lastAllowedPosition Then Exit While
            If tiko_FindWholeWord = 0 OrElse _
               tiko_FindWholeWordAt( _
                   editorData->text, foundPosition, Len(searchText) _
               ) <> 0 Then Exit While
            searchPosition = foundPosition + Len(searchText)
            foundPosition = 0
        Wend
    End If

    If foundPosition = 0 AndAlso _
       startPosition > firstAllowedPosition AndAlso _
       lastAllowedPosition >= firstAllowedPosition Then
        wrapLastPosition = startPosition - 1
        If wrapLastPosition > lastAllowedPosition Then _
            wrapLastPosition = lastAllowedPosition
        searchPosition = firstAllowedPosition
        While searchPosition <= wrapLastPosition
            foundPosition = Instr( _
                searchPosition, comparisonText, comparisonNeedle _
            )
            If foundPosition = 0 OrElse _
               foundPosition > wrapLastPosition Then Exit While
            If tiko_FindWholeWord = 0 OrElse _
               tiko_FindWholeWordAt( _
                   editorData->text, foundPosition, Len(searchText) _
               ) <> 0 Then Exit While
            searchPosition = foundPosition + Len(searchText)
            foundPosition = 0
        Wend
    End If

    tiko_LastFindText = searchText
    If foundPosition = 0 Then
        tiko_SetStatus("Not found: " & searchText)
        Return
    End If

    textbox_ClearVirtualSpace(tiko_Editor)
    editorData->sel_start = foundPosition - 1
    editorData->sel_end = foundPosition - 1 + Len(searchText)
    editorData->selection_anchor = editorData->sel_start
    editorData->cursor_pos = editorData->sel_end
    editorData->viewport_dirty = -1
    If tiko_PositionMiddle <> 0 Then _
        textbox_CenterPosition(tiko_Editor, editorData->sel_start)
    editorData->active = -1
    gui_SetFocus(tiko_Editor)
    tiko_SetStatus("Found: " & searchText)

End Sub


Private Sub tiko_FindPrevious()

    Dim As Integer foundPosition
    Dim As Integer startPosition
    Dim As Integer firstAllowedPosition
    Dim As Integer lastAllowedPosition
    Dim As Integer selectionScopeActive
    Dim As String searchText
    Dim As String comparisonText
    Dim As String comparisonNeedle
    Dim As TextBoxData Ptr editorData

    foundPosition = 0
    If tiko_Editor = 0 OrElse tiko_Editor->data = 0 OrElse _
       tiko_FindBox = 0 OrElse tiko_FindBox->data = 0 Then Exit Sub
    searchText = Cast(TextBoxData Ptr, tiko_FindBox->data)->text
    If searchText = "" Then
        tiko_SetStatus("Type text in Find before searching")
        Return
    End If

    editorData = Cast(TextBoxData Ptr, tiko_Editor->data)
    comparisonText = editorData->text
    comparisonNeedle = searchText
    If tiko_FindMatchCase = 0 Then
        comparisonText = UCase(comparisonText)
        comparisonNeedle = UCase(comparisonNeedle)
    End If
    selectionScopeActive = tiko_FindSelectionIsValid()
    firstAllowedPosition = 1
    lastAllowedPosition = Len(editorData->text) - Len(searchText) + 1
    If selectionScopeActive <> 0 Then
        firstAllowedPosition = tiko_FindSelectionStart + 1
        lastAllowedPosition = tiko_FindSelectionEnd - Len(searchText) + 1
    End If
    startPosition = editorData->sel_start
    If editorData->sel_start = editorData->sel_end Then _
        startPosition = editorData->cursor_pos
    If searchText <> tiko_LastFindText Then _
        startPosition = lastAllowedPosition
    If startPosition < firstAllowedPosition Then _
        startPosition = firstAllowedPosition
    If startPosition > lastAllowedPosition Then _
        startPosition = lastAllowedPosition

    If lastAllowedPosition >= firstAllowedPosition Then
        For scanPosition As Integer = startPosition _
            To firstAllowedPosition Step -1
            If Mid(comparisonText, scanPosition, Len(searchText)) <> _
               comparisonNeedle Then Continue For
            If tiko_FindWholeWord <> 0 AndAlso _
               tiko_FindWholeWordAt( _
                   editorData->text, scanPosition, Len(searchText) _
               ) = 0 Then Continue For
            foundPosition = scanPosition
            Exit For
        Next scanPosition
    End If
    If foundPosition = 0 AndAlso _
       startPosition < lastAllowedPosition AndAlso _
       lastAllowedPosition >= firstAllowedPosition Then
        For scanPosition As Integer = lastAllowedPosition _
            To startPosition + 1 Step -1
            If Mid(comparisonText, scanPosition, Len(searchText)) <> _
               comparisonNeedle Then Continue For
            If tiko_FindWholeWord <> 0 AndAlso _
               tiko_FindWholeWordAt( _
                   editorData->text, scanPosition, Len(searchText) _
               ) = 0 Then Continue For
            foundPosition = scanPosition
            Exit For
        Next scanPosition
    End If

    tiko_LastFindText = searchText
    If foundPosition = 0 Then
        tiko_SetStatus("Not found: " & searchText)
        Return
    End If

    textbox_ClearVirtualSpace(tiko_Editor)
    editorData->sel_start = foundPosition - 1
    editorData->sel_end = foundPosition - 1 + Len(searchText)
    editorData->selection_anchor = editorData->sel_start
    editorData->cursor_pos = editorData->sel_start
    editorData->viewport_dirty = -1
    If tiko_PositionMiddle <> 0 Then _
        textbox_CenterPosition(tiko_Editor, editorData->sel_start)
    editorData->active = -1
    gui_SetFocus(tiko_Editor)
    tiko_SetStatus("Found: " & searchText)

End Sub


Private Sub tiko_ProcessDocumentSelection()

    Dim As Integer selectedIndex

    If tiko_FindSelectionActive <> 0 Then tiko_FindSelectionIsValid
    If tiko_FileList = 0 Then Exit Sub
    selectedIndex = listbox_GetSelectedIndex(tiko_FileList)
    If selectedIndex < 0 OrElse selectedIndex >= tiko_DocumentCount Then Exit Sub
    If selectedIndex = tiko_ActiveDocument Then Exit Sub

    tiko_ActivateDocument(selectedIndex)

End Sub


Private Sub tiko_RequestCloseDocument()

    Dim As Integer dialogHeight = 150
    Dim As Integer dialogWidth = 420
    Dim As Integer screenHeight
    Dim As Integer screenWidth

    If tiko_ActiveDocument < 0 OrElse _
       tiko_ActiveDocument >= tiko_DocumentCount Then Return
    tiko_CaptureActiveDocument

    If tiko_Documents(tiko_ActiveDocument).dirty = 0 Then
        tiko_RemoveDocument(tiko_ActiveDocument)
        Return
    End If

    If tiko_ActiveDialog <> 0 Then Return
    backend_GetSize screenWidth, screenHeight
    tiko_ConfirmAction = TIKO_CONFIRM_CLOSE_DOCUMENT
    tiko_PendingDocument = tiko_ActiveDocument
    tiko_ActiveDialog = confirmdialog_Create( _
        "tiko_close_confirm", tiko_TranslateUI("Unsaved source"), _
        tiko_TranslateUI("Discard changes to") & " " & _
            tiko_Documents(tiko_ActiveDocument).title & "?", _
        (screenWidth - dialogWidth) \ 2, _
        (screenHeight - dialogHeight) \ 2, tiko_TranslateUI("Discard") _
    )
    If tiko_ActiveDialog <> 0 Then
        tiko_ActiveDialogKind = TIKO_DIALOG_CONFIRM
        gui_AddWidget(tiko_ActiveDialog)
    End If

End Sub


Private Sub tiko_RequestExit()

    Dim As Integer dialogHeight = 150
    Dim As Integer dialogWidth = 420
    Dim As Integer screenHeight
    Dim As Integer screenWidth

    If tiko_ActiveCommandTask <> 0 Then
        tiko_CloseAfterProcess = -1
        If tiko_ActiveCommandTask->taskKind = TIKO_COMMAND_BUILD Then
            tiko_SetStatus("Tiko will close after the build finishes")
        Else
            tiko_SetStatus("Tiko will close after the program finishes")
        End If
        Return
    End If

    tiko_CaptureActiveDocument
    For documentIndex As Integer = 0 To tiko_DocumentCount - 1
        If tiko_Documents(documentIndex).dirty <> 0 Then
            If tiko_ActiveDialog <> 0 Then Return
            backend_GetSize screenWidth, screenHeight
            tiko_ConfirmAction = TIKO_CONFIRM_EXIT
            tiko_ActiveDialog = confirmdialog_Create( _
                "tiko_exit_confirm", tiko_TranslateUI("Unsaved source"), _
                tiko_TranslateUI( _
                    "Discard all unsaved document changes and exit?" _
                ), _
                (screenWidth - dialogWidth) \ 2, _
                (screenHeight - dialogHeight) \ 2, tiko_TranslateUI("Exit") _
            )
            If tiko_ActiveDialog <> 0 Then
                tiko_ActiveDialogKind = TIKO_DIALOG_CONFIRM
                gui_AddWidget(tiko_ActiveDialog)
            End If
            Return
        End If
    Next documentIndex

    If tiko_AskBeforeExitEnabled <> 0 Then
        If tiko_ActiveDialog <> 0 Then Return
        backend_GetSize screenWidth, screenHeight
        tiko_ConfirmAction = TIKO_CONFIRM_EXIT
        tiko_ActiveDialog = confirmdialog_Create( _
            "tiko_exit_confirm", tiko_TranslateUI("Confirm Exit"), _
            tiko_TranslateUI("Are you sure you want to exit?"), _
            (screenWidth - dialogWidth) \ 2, _
            (screenHeight - dialogHeight) \ 2, tiko_TranslateUI("Exit") _
        )
        If tiko_ActiveDialog <> 0 Then
            tiko_ActiveDialogKind = TIKO_DIALOG_CONFIRM
            gui_AddWidget(tiko_ActiveDialog)
        Else
            tiko_SetStatus("Could not open the exit confirmation")
        End If
        Return
    End If

    If tiko_SaveWorkspaceBeforeExit() = 0 Then Return

    tiko_ExitRequested = -1

End Sub


Private Sub tiko_CloseAfterConfirmation()

    Select Case tiko_ConfirmAction
    Case TIKO_CONFIRM_CLOSE_DOCUMENT
        tiko_RemoveDocument(tiko_PendingDocument)
    Case TIKO_CONFIRM_CLOSE_ALL
        tiko_CloseAllTabs
    Case TIKO_CONFIRM_CLOSE_TABS
        tiko_CloseTabsNow(tiko_PendingCloseTabScope)
    Case TIKO_CONFIRM_REMOVE_PROJECT_DOCUMENT
        tiko_RemoveProjectDocumentNow(tiko_PendingProjectRemoval)
        tiko_PendingProjectRemoval = -1
    Case TIKO_CONFIRM_CLOSE_SESSION
        tiko_CompleteCloseSession
    Case TIKO_CONFIRM_DELETE_BREAKPOINTS
        tiko_DeleteAllBreakpoints
    Case TIKO_CONFIRM_CLEAR_BOOKMARKS
        tiko_DeleteAllBookmarks
    Case TIKO_CONFIRM_REPLACE_ALL_FILES
        tiko_FindInFilesExecute(-1)
    Case TIKO_CONFIRM_USER_TOOL
        If tiko_PendingUserTool >= 0 Then _
            tiko_RunUserToolNow(tiko_PendingUserTool)
        tiko_PendingUserTool = -1
    Case TIKO_CONFIRM_EXIT
        If tiko_SaveWorkspaceBeforeExit() = 0 Then Return
        tiko_ExitRequested = -1
    End Select

End Sub

' -------------------------------------------------------------------------
' Keyboard commands
' -------------------------------------------------------------------------

#include once "tiko_native_ui.bi"

Private Function tiko_KeyJustPressed(ByVal keyCode As Integer) As Integer

    Dim As Integer isDown

    If keyCode < 0 OrElse keyCode > 511 Then Return 0
    If tiko_KeyTriggered(keyCode) <> 0 Then Return -1
    If input_KeyPressEvent(keyCode) <> 0 Then
        tiko_KeyHeld(keyCode) = -1
        tiko_KeyTriggered(keyCode) = -1
        Return -1
    End If
    isDown = input_KeyPressed(keyCode)
    If isDown <> 0 AndAlso tiko_KeyHeld(keyCode) = 0 Then
        tiko_KeyHeld(keyCode) = -1
        tiko_KeyTriggered(keyCode) = -1
        Return -1
    End If
    If isDown = 0 Then tiko_KeyHeld(keyCode) = 0
    Return 0

End Function


Private Sub tiko_ProcessHotkeys()

    Dim As Integer controlDown = input_KeyPressed(FB.SC_CONTROL)
    Dim As Integer altDown = input_KeyPressed(FB.SC_ALT)
    Dim As Integer shiftDown = _
        IIf( _
            input_KeyPressed(FB.SC_LSHIFT) <> 0 OrElse _
            input_KeyPressed(FB.SC_RSHIFT) <> 0, _
            -1, 0 _
        )
    Dim As Integer keyF = tiko_KeyJustPressed(FB.SC_F)
    Dim As Integer keyE = tiko_KeyJustPressed(FB.SC_E)
    Dim As Integer keyS = tiko_KeyJustPressed(FB.SC_S)
    Dim As Integer keyV = tiko_KeyJustPressed(FB.SC_V)
    Dim As Integer keyP = tiko_KeyJustPressed(FB.SC_P)
    Dim As Integer keyC = tiko_KeyJustPressed(FB.SC_C)
    Dim As Integer keyD = tiko_KeyJustPressed(FB.SC_D)
    Dim As Integer keyH = tiko_KeyJustPressed(FB.SC_H)
    Dim As Integer keyF4 = tiko_KeyJustPressed(FB.SC_F4)
    Dim As Integer keyEnter = tiko_KeyJustPressed(FB.SC_ENTER)
    Dim As Integer keyEscape = tiko_KeyJustPressed(FB.SC_ESCAPE)
    Dim As Integer keyLeft = tiko_KeyJustPressed(FB.SC_LEFT)
    Dim As Integer keyRight = tiko_KeyJustPressed(FB.SC_RIGHT)
    Dim As Integer keyUp = tiko_KeyJustPressed(FB.SC_UP)
    Dim As Integer keyDown = tiko_KeyJustPressed(FB.SC_DOWN)
    Dim As Integer requestedMenu = -1

#If Defined(__FB_DOS__)
    ' DOS keyboard events arrive in a separate buffered event queue. Handle F5
    ' before menu navigation can consume its press edge.
    If tiko_KeyJustPressed(FB.SC_F5) <> 0 Then
        tiko_RequestBuild(-1)
        Return
    End If
#EndIf

    If menu_TakeKeyboardHandled(tiko_PopupMenu) <> 0 Then Return

    If keyEnter <> 0 AndAlso controlDown = 0 AndAlso _
       gui_IsModalOpen() = 0 AndAlso _
       tiko_Editor <> 0 AndAlso _
       tiko_Editor->data <> 0 AndAlso _
       Cast(TextBoxData Ptr, tiko_Editor->data)->active <> 0 AndAlso _
       tiko_CompletionEnterAccepted = 0 Then
        tiko_AutoCompleteBlockAfterReturn
    End If

    If keyEscape <> 0 AndAlso _
       ((tiko_CompletionPopup <> 0 AndAlso _
         tiko_CompletionPopup->visible <> 0) OrElse _
        (tiko_CallTipPopup <> 0 AndAlso tiko_CallTipPopup->visible <> 0)) Then
        tiko_CompletionClose
        tiko_CallTipClose
        If tiko_Editor <> 0 AndAlso tiko_Editor->data <> 0 Then
            Dim As TextBoxData Ptr textData = _
                Cast(TextBoxData Ptr, tiko_Editor->data)
            tiko_CompletionLastChange = textData->change_serial
            tiko_CompletionLastCursor = textData->cursor_pos
            gui_SetFocus(tiko_Editor)
        End If
        Return
    End If

    If altDown <> 0 AndAlso controlDown = 0 Then
        If keyF <> 0 Then requestedMenu = 0
        If keyE <> 0 Then requestedMenu = 1
        If keyS <> 0 Then requestedMenu = 2
        If keyV <> 0 Then requestedMenu = 3
        If keyP <> 0 Then requestedMenu = 4
        If keyC <> 0 Then requestedMenu = 5
        If keyD <> 0 Then requestedMenu = 6
        If keyH <> 0 Then requestedMenu = 7
        If requestedMenu >= 0 Then
            tiko_ShowMenu(requestedMenu, tiko_MenuLeft(requestedMenu))
            If tiko_PopupMenu <> 0 AndAlso tiko_PopupMenu->data <> 0 Then _
                Cast(MenuData Ptr, tiko_PopupMenu->data)->selected = _
                    tiko_FirstMenuItem()
            gui_SetFocus(tiko_PopupMenu)
            Return
        End If
    End If

    If tiko_ActiveMenuIndex >= 0 AndAlso gui_IsModalOpen() = 0 Then
        If tiko_PopupMenu = 0 OrElse tiko_PopupMenu->visible = 0 Then
            tiko_CloseMenu
        ElseIf altDown <> 0 AndAlso controlDown = 0 AndAlso keyF4 <> 0 Then
            tiko_CloseMenu
            tiko_ProcessShortcutInput
        ElseIf controlDown <> 0 OrElse altDown <> 0 Then
            If tiko_ProcessShortcutInput() <> 0 Then tiko_CloseMenu
        End If
        ' omaGUI owns navigation and activation throughout the popup tree.
        Return
    End If

    If tiko_UserToolHotkeyHandled <> 0 Then
        tiko_PendingShortcutAction = TIKO_ACTION_NONE
        Return
    End If
    If tiko_PendingShortcutAction <> TIKO_ACTION_NONE Then
        tiko_ProcessShortcutInput
        Return
    End If

    If tiko_ActiveDialogKind = TIKO_DIALOG_KEYBOARD_SHORTCUTS Then
        tiko_ProcessShortcutInput
        Return
    End If
    If tiko_ProcessShortcutInput() <> 0 Then Return

    If keyEnter <> 0 AndAlso tiko_ShowFindBar <> 0 Then
        Dim As Integer findHasFocus
        Dim As Integer replaceHasFocus
        If tiko_FindBox <> 0 AndAlso tiko_FindBox->data <> 0 Then _
            findHasFocus = Cast(TextBoxData Ptr, tiko_FindBox->data)->active
        If tiko_ReplaceBox <> 0 AndAlso tiko_ReplaceBox->data <> 0 AndAlso _
           Cast(TextBoxData Ptr, tiko_ReplaceBox->data)->active <> 0 Then _
            replaceHasFocus = -1
        If findHasFocus <> 0 OrElse replaceHasFocus <> 0 Then
            Select Case tiko_FindMode
            Case TIKO_FIND_MODE_FIND
                If shiftDown <> 0 Then
                    tiko_FindPrevious
                Else
                    tiko_FindNext
                End If
            Case TIKO_FIND_MODE_REPLACE
                If controlDown <> 0 AndAlso altDown <> 0 Then
                    tiko_ReplaceAll
                Elseif replaceHasFocus <> 0 Then
                    tiko_ReplaceCurrent(IIf(shiftDown <> 0, -1, 1))
                Elseif shiftDown <> 0 Then
                    tiko_FindPrevious
                Else
                    tiko_FindNext
                End If
            Case TIKO_FIND_MODE_GOTO
                tiko_GotoLine
            Case TIKO_FIND_MODE_FILES
                tiko_FindInFiles
            End Select
            Return
        End If
    End If

    ' Do not reinterpret a modal's Escape key as the application's Exit key.
    If keyEscape <> 0 AndAlso tiko_DialogClosedThisFrame = 0 AndAlso _
       gui_IsModalOpen() = 0 Then
        If tiko_ShowFindBar <> 0 Then
            tiko_HideFindBar
        Elseif tiko_ActiveMenuIndex >= 0 Then
            tiko_CloseMenu
        Elseif tiko_HelpWindow <> 0 AndAlso _
               tiko_HelpWindow->visible <> 0 Then
            tiko_CloseHelpWindow
        Else
            tiko_RequestExit
        End If
    End If

End Sub

' -------------------------------------------------------------------------
' Main interface and frame loop
' -------------------------------------------------------------------------

Private Sub tiko_InitInterface()

    tiko_ActiveDocument = -1
    gui_Init

    tiko_ShowSidePanel = -1
    tiko_ShowOutput = 0
    tiko_ShowFindBar = 0
    tiko_SidePanelPage = 0
    tiko_ActiveMenuIndex = -1
    tiko_StatusText = tiko_TranslateUI("Ready")
    tiko_StatusNotFound = 0

    tiko_MenuBar = tiko_CreateVisualWidget( _
        "tiko_menu_bar", 0, 0, TIKO_INITIAL_WIDTH, _
        tiko_MenuBarHeight(), _
        TIKO_VISUAL_MENU_BAR _
    )
    gui_AddWidget(tiko_MenuBar)

    tiko_Panel = tiko_CreateVisualWidget( _
        "tiko_main_panel", 0, tiko_MenuBarHeight(), TIKO_SIDEBAR_WIDTH, _
        TIKO_INITIAL_HEIGHT - tiko_MenuBarHeight() - TIKO_STATUS_HEIGHT, _
        TIKO_VISUAL_PANEL _
    )
    gui_AddWidget(tiko_Panel)

    tiko_TabStrip = tiko_CreateVisualWidget( _
        "tiko_document_tabs", TIKO_SIDEBAR_WIDTH, _
        tiko_MenuBarHeight(), _
        TIKO_INITIAL_WIDTH - TIKO_SIDEBAR_WIDTH, TIKO_TAB_HEIGHT, _
        TIKO_VISUAL_TAB_STRIP _
    )
    gui_AddWidget(tiko_TabStrip)

    tiko_FileList = listbox_Create("tiko_file_list", 10, 68, 210, 708)
    tiko_FileList->visible = 0
    gui_AddWidget(tiko_FileList)

    tiko_EditorPrimary = textbox_Create( _
        "tiko_source_editor", "", TIKO_SIDEBAR_WIDTH, _
        tiko_MenuBarHeight() + TIKO_TAB_HEIGHT, _
        TIKO_INITIAL_WIDTH - TIKO_SIDEBAR_WIDTH, 600, -1, 0, _
        TEXTBOX_SCROLLBAR_AUTO _
    )
    tiko_Editor = tiko_EditorPrimary
    tiko_LastEditorFocus = tiko_EditorPrimary
    textbox_SetIndentBehavior( _
        tiko_Editor, tiko_IndentWidth, tiko_AutoIndentEnabled, _
        IIf(tiko_TabIndentSpacesEnabled = 0, -1, 0) _
    )
    textbox_SetLineNumberGutter( _
        tiko_Editor, 48, tiko_ColorLineNumber, _
        tiko_ColorLineNumberBackground _
    )
    textbox_SetCaretColor(tiko_Editor, tiko_ColorCaret)
    textbox_SetGutterMarkerStyleHandler( _
        tiko_Editor, @tiko_GutterMarkerStyle _
    )
    textbox_SetGutterClickHandler( _
        tiko_Editor, @tiko_GutterClickHandler _
    )
    textbox_SetLineVisibilityHandler( _
        tiko_Editor, @tiko_LineVisibility _
    )
    textbox_SetTextStyleHandler(tiko_Editor, @tiko_TextCharacterStyle)
    textbox_SetRenderStateHandler(tiko_Editor, @tiko_PrepareTextRenderState)
    textbox_SetTextIndicatorHandler(tiko_Editor, @tiko_TextIndicator)
    tiko_ApplyEditorDisplayHandler(tiko_Editor)
    textbox_SetTypedTextHandler(tiko_Editor, @tiko_AfterTypedEditorText)
    textbox_SetNavigationHandler( _
        tiko_Editor, @tiko_CompletionNavigationHandler _
    )
    textbox_SetControlShortcutHandler( _
        tiko_Editor, @tiko_HandleEditorControlShortcut _
    )
    textbox_SetKeyEventHandler( _
        tiko_Editor, @tiko_HandleEditorKeyEvent _
    )
    textbox_SetContextMenuHandler( _
        tiko_Editor, @tiko_ShowEditorContextMenu _
    )
    textbox_SetMaxTextBytes(tiko_Editor, TIKO_MAX_SOURCE_BYTES)
    gui_AddWidget(tiko_Editor)

    tiko_EditorSecondary = textbox_Create( _
        "tiko_source_editor_split", "", TIKO_SIDEBAR_WIDTH, _
        tiko_MenuBarHeight() + TIKO_TAB_HEIGHT, _
        TIKO_INITIAL_WIDTH - TIKO_SIDEBAR_WIDTH, 600, -1, 0, _
        TEXTBOX_SCROLLBAR_AUTO _
    )
    textbox_SetIndentBehavior( _
        tiko_EditorSecondary, tiko_IndentWidth, tiko_AutoIndentEnabled, _
        IIf(tiko_TabIndentSpacesEnabled = 0, -1, 0) _
    )
    textbox_SetLineNumberGutter( _
        tiko_EditorSecondary, 48, tiko_ColorLineNumber, _
        tiko_ColorLineNumberBackground _
    )
    textbox_SetCaretColor(tiko_EditorSecondary, tiko_ColorCaret)
    textbox_SetGutterMarkerStyleHandler( _
        tiko_EditorSecondary, @tiko_GutterMarkerStyle _
    )
    textbox_SetGutterClickHandler( _
        tiko_EditorSecondary, @tiko_GutterClickHandler _
    )
    textbox_SetLineVisibilityHandler( _
        tiko_EditorSecondary, @tiko_LineVisibility _
    )
    textbox_SetTextStyleHandler( _
        tiko_EditorSecondary, @tiko_TextCharacterStyle _
    )
    textbox_SetRenderStateHandler(tiko_EditorSecondary, @tiko_PrepareTextRenderState)
    textbox_SetTextIndicatorHandler( _
        tiko_EditorSecondary, @tiko_TextIndicator _
    )
    tiko_ApplyEditorDisplayHandler(tiko_EditorSecondary)
    textbox_SetTypedTextHandler( _
        tiko_EditorSecondary, @tiko_AfterTypedEditorText _
    )
    textbox_SetNavigationHandler( _
        tiko_EditorSecondary, @tiko_CompletionNavigationHandler _
    )
    textbox_SetControlShortcutHandler( _
        tiko_EditorSecondary, @tiko_HandleEditorControlShortcut _
    )
    textbox_SetKeyEventHandler( _
        tiko_EditorSecondary, @tiko_HandleEditorKeyEvent _
    )
    textbox_SetContextMenuHandler( _
        tiko_EditorSecondary, @tiko_ShowEditorContextMenu _
    )
    textbox_SetMaxTextBytes(tiko_EditorSecondary, TIKO_MAX_SOURCE_BYTES)
    tiko_EditorSecondary->visible = 0
    gui_AddWidget(tiko_EditorSecondary)

    tiko_Output = textbox_Create( _
        "tiko_build_output", "", TIKO_SIDEBAR_WIDTH, 640, _
        TIKO_INITIAL_WIDTH - TIKO_SIDEBAR_WIDTH, 132, -1, -1, _
        TEXTBOX_SCROLLBAR_AUTO _
    )
    textbox_SetReadOnly(tiko_Output, -1)
    textbox_SetMaxTextBytes(tiko_Output, TIKO_MAX_OUTPUT_BYTES)
    textbox_SetLineNumberGutter(tiko_Output, 0, 0, 0)
    tiko_Output->visible = 0
    gui_AddWidget(tiko_Output)

    tiko_OutputHeading = tiko_CreateVisualWidget( _
        "tiko_output_heading", TIKO_SIDEBAR_WIDTH, 640, _
        TIKO_INITIAL_WIDTH - TIKO_SIDEBAR_WIDTH, _
        TIKO_OUTPUT_HEADER_HEIGHT, TIKO_VISUAL_OUTPUT_TABS _
    )
    If tiko_OutputHeading = 0 Then End 1
    tiko_OutputHeading->visible = 0
    gui_AddWidget(tiko_OutputHeading)

    tiko_FindBar = tiko_CreateVisualWidget( _
        "tiko_find_bar", TIKO_SIDEBAR_WIDTH, 112, _
        TIKO_INITIAL_WIDTH - TIKO_SIDEBAR_WIDTH, TIKO_FIND_BAR_HEIGHT, _
        TIKO_VISUAL_FIND_BAR _
    )
    If tiko_FindBar = 0 Then End 1
    tiko_FindBar->visible = 0
    gui_AddWidget(tiko_FindBar)

    tiko_FindLabel = label_Create( _
        "tiko_find_label", tiko_TranslateUI("Find"), _
        TIKO_SIDEBAR_WIDTH + 12, 118, _
        tiko_ColorFindText _
    )
    tiko_FindLabel->visible = 0
    gui_AddWidget(tiko_FindLabel)
    tiko_FindBox = textbox_Create( _
        "tiko_find_box", "", TIKO_SIDEBAR_WIDTH + 72, 114, 230, 28, 0, 0, _
        TEXTBOX_SCROLLBAR_NONE _
    )
    textbox_SetMaxTextBytes(tiko_FindBox, 1024)
    textbox_SetCueBanner( _
        tiko_FindBox, tiko_TranslateUI("Find"), tiko_ColorFindCueBanner _
    )
    tiko_FindBox->visible = 0
    gui_AddWidget(tiko_FindBox)

    tiko_FindNextButton = button_Create( _
        "tiko_find_next", tiko_TranslateUI("Find Next"), _
        TIKO_INITIAL_WIDTH - 132, 113, 72, 30, _
        @tiko_FindBarAction _
    )
    tiko_FindNextButton->visible = 0
    gui_AddWidget(tiko_FindNextButton)

    tiko_FindMatchCaseButton = button_Create( _
        "tiko_find_match_case", "Aa", TIKO_INITIAL_WIDTH - 354, 113, _
        32, 30, @tiko_ToggleFindMatchCaseAction _
    )
    button_SetFlatStyle( _
        tiko_FindMatchCaseButton, tiko_ColorFindTextboxBackground, _
        tiko_ColorFindText, tiko_ColorFindIconHotBackground, _
        tiko_ColorFindHotText, tiko_ColorFindIconSelectedBackground, _
        tiko_ColorFindText _
    )
    button_SetSelected(tiko_FindMatchCaseButton, tiko_FindMatchCase)
    tiko_FindMatchCaseButton->visible = 0
    gui_AddWidget(tiko_FindMatchCaseButton)

    tiko_FindWholeWordButton = button_Create( _
        "tiko_find_whole_word", "W", TIKO_INITIAL_WIDTH - 318, 113, _
        32, 30, @tiko_ToggleFindWholeWordAction _
    )
    button_SetFlatStyle( _
        tiko_FindWholeWordButton, tiko_ColorFindTextboxBackground, _
        tiko_ColorFindText, tiko_ColorFindIconHotBackground, _
        tiko_ColorFindHotText, tiko_ColorFindIconSelectedBackground, _
        tiko_ColorFindText _
    )
    button_SetSelected(tiko_FindWholeWordButton, tiko_FindWholeWord)
    tiko_FindWholeWordButton->visible = 0
    gui_AddWidget(tiko_FindWholeWordButton)

    tiko_FindSelectionButton = button_Create( _
        "tiko_find_selection", "Sel", TIKO_INITIAL_WIDTH - 282, 113, _
        32, 30, @tiko_ToggleFindSelectionAction _
    )
    button_SetFlatStyle( _
        tiko_FindSelectionButton, tiko_ColorFindTextboxBackground, _
        tiko_ColorFindText, tiko_ColorFindIconHotBackground, _
        tiko_ColorFindHotText, tiko_ColorFindIconSelectedBackground, _
        tiko_ColorFindText _
    )
    button_SetSelected( _
        tiko_FindSelectionButton, tiko_FindSelectionActive _
    )
    tiko_FindSelectionButton->visible = 0
    gui_AddWidget(tiko_FindSelectionButton)

    tiko_FindPreviousButton = button_Create( _
        "tiko_find_previous", tiko_TranslateUI("Previous"), _
        TIKO_INITIAL_WIDTH - 210, _
        113, 72, 30, @tiko_FindPreviousAction _
    )
    tiko_FindPreviousButton->visible = 0
    gui_AddWidget(tiko_FindPreviousButton)

    tiko_ReplaceBox = textbox_Create( _
        "tiko_replace_box", "", TIKO_SIDEBAR_WIDTH + 72, 146, 230, 28, _
        0, 0, TEXTBOX_SCROLLBAR_NONE _
    )
    textbox_SetMaxTextBytes(tiko_ReplaceBox, 1024)
    textbox_SetCueBanner( _
        tiko_ReplaceBox, tiko_TranslateUI("Replace with"), _
        tiko_ColorFindCueBanner _
    )
    tiko_ReplaceBox->visible = 0
    gui_AddWidget(tiko_ReplaceBox)

    tiko_FindPreserveCaseButton = button_Create( _
        "tiko_find_preserve_case", "AB", TIKO_INITIAL_WIDTH - 282, 146, _
        32, 30, @tiko_ToggleFindPreserveCaseAction _
    )
    button_SetFlatStyle( _
        tiko_FindPreserveCaseButton, tiko_ColorFindTextboxBackground, _
        tiko_ColorFindText, tiko_ColorFindIconHotBackground, _
        tiko_ColorFindHotText, tiko_ColorFindIconSelectedBackground, _
        tiko_ColorFindText _
    )
    button_SetSelected( _
        tiko_FindPreserveCaseButton, tiko_FindPreserveCase _
    )
    tiko_FindPreserveCaseButton->visible = 0
    gui_AddWidget(tiko_FindPreserveCaseButton)

    tiko_ReplaceButton = button_Create( _
        "tiko_replace", tiko_TranslateUI("Replace"), _
        TIKO_INITIAL_WIDTH - 210, 146, 72, 30, _
        @tiko_ReplaceAction _
    )
    tiko_ReplaceButton->visible = 0
    gui_AddWidget(tiko_ReplaceButton)

    tiko_ReplaceAllButton = button_Create( _
        "tiko_replace_all", tiko_TranslateUI("Replace All"), _
        TIKO_INITIAL_WIDTH - 132, _
        146, 90, 30, @tiko_ReplaceAllAction _
    )
    tiko_ReplaceAllButton->visible = 0
    gui_AddWidget(tiko_ReplaceAllButton)

    tiko_FindCloseButton = button_Create( _
        "tiko_find_close", "x", TIKO_INITIAL_WIDTH - 36, 113, 28, 30, _
        @tiko_HideFindAction _
    )
    tiko_FindCloseButton->visible = 0
    gui_AddWidget(tiko_FindCloseButton)

    tiko_StatusBar = tiko_CreateVisualWidget( _
        "tiko_status_bar", 0, 776, TIKO_INITIAL_WIDTH, TIKO_STATUS_HEIGHT, _
        TIKO_VISUAL_STATUS_BAR _
    )
    tiko_Status = tiko_StatusBar
    gui_AddWidget(tiko_StatusBar)

    tiko_PopupMenu = menu_Create( _
        "tiko_popup_menu", 0, tiko_MenuBarHeight() _
    )
    tiko_PopupMenu->pointer_global = 0
    menu_SetItemHeight(tiko_PopupMenu, tiko_MenuItemHeight())
    menu_SetSelectionHandler(tiko_PopupMenu, @tiko_OnMenuSelection, 0)
    gui_AddWidget(tiko_PopupMenu)

    tiko_ClearDocumentView
    tiko_ResizeWidgets
    tiko_SetStatus("Ready")
    tiko_InitRetainedRendering

End Sub

' -------------------------------------------------------------------------
' Main interface and frame loop
' -------------------------------------------------------------------------

#include once "tiko_native_render.bi"

Private Sub tiko_RenderFrame()

    ' Unobserved side-panel pages may rebuild application indexes while
    ' drawing. Keep their old behavior; Explorer has a complete visual key.
    If tiko_Panel <> 0 Then
        If tiko_SidePanelPage = 0 Then
            tiko_Panel->render_observation = @tiko_ChromeRenderObservation
        Else
            tiko_Panel->render_observation = 0
        End If
    End If
    Static As String previousPalette, previousLayout
    Dim As Integer paletteChanged = IIf(tiko_RenderPaletteMatches(previousPalette) = 0, -1, 0)
    Dim As Integer layoutChanged = IIf(tiko_RenderLayoutMatches(previousLayout) = 0, -1, 0)
    If paletteChanged <> 0 OrElse layoutChanged <> 0 Then gui_InvalidateAll
    If paletteChanged <> 0 Then previousPalette = tiko_RenderPaletteObservation()
    If layoutChanged <> 0 Then previousLayout = tiko_RenderLayoutObservation()
    ScreenLock
#If Defined(__FB_DARWIN__) And Defined(__FB_GFXLIB3__)
    ' SCREENLOCK pins the current canvas size and may have applied a resize
    ' received during input processing. Lay out the widgets at that size.
    tiko_ResizeWidgets -1
#Else
    If backend_UseRetainedPage() <> 0 Then gui_InvalidateAll
#EndIf
    Dim As Integer regionCount = gui_PrepareRetainedFrame()
    For regionIndex As Integer = 0 To regionCount - 1
        Dim As Integer regionX, regionY, regionWidth, regionHeight
        gui_GetDamageRect regionIndex, regionX, regionY, regionWidth, regionHeight
        backend_SetClip regionX, regionY, regionWidth, regionHeight
        backend_Rect regionX, regionY, regionWidth, regionHeight, tiko_ColorWindow, -1
        gui_RenderDesktop
        If tiko_EditorPrimary <> 0 AndAlso _
           tiko_SplitDividerX >= 0 AndAlso tiko_SplitDividerY >= 0 Then
            Select Case tiko_EditorSplitMode
            Case TIKO_SPLIT_LEFT_RIGHT
                backend_Rect( _
                    tiko_SplitDividerX, tiko_SplitDividerY, _
                    TIKO_SPLIT_DIVIDER_SIZE, tiko_EditorPrimary->h, _
                    tiko_ColorLine, -1 _
                )
            Case TIKO_SPLIT_TOP_BOTTOM
                backend_Rect( _
                    tiko_SplitDividerX, tiko_SplitDividerY, _
                    tiko_EditorPrimary->w, TIKO_SPLIT_DIVIDER_SIZE, _
                    tiko_ColorLine, -1 _
                )
            End Select
        End If
        gui_RenderWindows
        backend_ResetClip
    Next regionIndex
#If Defined(__FB_DARWIN__) And Defined(__FB_GFXLIB3__)
    ' The Vulkan renderer can drain commands while the editor still holds
    ' SCREENLOCK. Retain the last complete frame on the visible page and
    ' publish the offscreen page only when every damaged region is ready.
    If regionCount > 0 Then
        backend_Gfx3FlushPendingPoints
        ScreenCopy backend_GetWorkPage(), BACKEND_GFX_VISIBLE_PAGE
    End If
#EndIf
    ' Drawing primitives already mark their touched scanlines dirty. The
    ' default SCREENUNLOCK marks the entire screen, including idle frames.
    ' A reversed range releases the lock without adding artificial damage.
    ScreenUnlock 1, 0

End Sub

#ifndef TIKO_NO_MAIN
#If Defined(__FB_DARWIN__) And Not Defined(__FB_IOS__) And Defined(__FB_GFXLIB3__)
#include once "tiko_native_window_darwin.bi"
#EndIf

' Tests include the application modules while providing their own event loop.
Dim As Integer startupWidth = TIKO_INITIAL_WIDTH
Dim As Integer startupHeight = TIKO_INITIAL_HEIGHT
Dim As Integer startupColorDepth = BACKEND_COLOR_DEPTH_TRUE_COLOR
#If Defined(__FB_DOS__)
' 16-bit VESA modes keep these two startup choices within 1 MiB of VRAM.
Select Case Trim(Environ("TIKO_DOS_MODE"))
Case "640"
    startupWidth = 640
    startupHeight = 480
    startupColorDepth = BACKEND_COLOR_DEPTH_HIGH_COLOR
Case "800"
    startupWidth = 800
    startupHeight = 600
    startupColorDepth = BACKEND_COLOR_DEPTH_HIGH_COLOR
End Select
#EndIf
#If Defined(__FB_DARWIN__)
#If Defined(__FB_GFXLIB3__)
' Finder can move a downloaded app before launch. Use the library next to
' the running executable so Vulkan works after a move or a mount.
Dim As String bundledVulkan = ExePath() & "/../Frameworks/libMoltenVK.dylib"
If system_PathExists(bundledVulkan) <> 0 Then
    If Environ("FBGFX_VULKAN_LIBRARY") = "" Then _
        SetEnviron "FBGFX_VULKAN_LIBRARY=" & bundledVulkan
    If Environ("FBGFX") = "" Then SetEnviron "FBGFX=vulkan"
End If
#EndIf
' ScreenInfo reports the full display. Leave space for the native menu,
' title bar and Dock so AppKit does not constrain the initial content view.
Const desktopMarginWidth As Integer = 32
Const desktopMarginHeight As Integer = 152
Dim As Integer desktopWidth, desktopHeight
If backend_GetDesktopSize(desktopWidth, desktopHeight) <> 0 Then
    If startupWidth > desktopWidth - desktopMarginWidth Then _
        startupWidth = desktopWidth - desktopMarginWidth
    If startupHeight > desktopHeight - desktopMarginHeight Then _
        startupHeight = desktopHeight - desktopMarginHeight
    If startupWidth < TIKO_MINIMUM_WIDTH Then startupWidth = TIKO_MINIMUM_WIDTH
    If startupHeight < TIKO_MINIMUM_HEIGHT Then startupHeight = TIKO_MINIMUM_HEIGHT
End If
#EndIf
#If Defined(__FB_AROS__)
' AROS uses fixed-size Intuition windows. Leave room for the window frame so
' the client area and modal dialogs stay inside the public display.
' Intuition draws window borders outside WA_InnerWidth/Height, so reserve 16
' horizontal pixels and 32 vertical pixels for those decorations.
Const desktopMarginWidth As Integer = 16
Const desktopMarginHeight As Integer = 32
Dim As Integer desktopWidth, desktopHeight
If backend_GetDesktopSize(desktopWidth, desktopHeight) <> 0 Then
    If desktopWidth > TIKO_MINIMUM_WIDTH Then
        If startupWidth > desktopWidth - desktopMarginWidth Then _
            startupWidth = desktopWidth - desktopMarginWidth
    ElseIf startupWidth > desktopWidth Then
        startupWidth = desktopWidth
    End If
    If desktopHeight > TIKO_MINIMUM_HEIGHT Then
        If startupHeight > desktopHeight - desktopMarginHeight Then _
            startupHeight = desktopHeight - desktopMarginHeight
    ElseIf startupHeight > desktopHeight Then
        startupHeight = desktopHeight
    End If
    If startupWidth < TIKO_MINIMUM_WIDTH Then _
        startupWidth = TIKO_MINIMUM_WIDTH
    If startupHeight < TIKO_MINIMUM_HEIGHT Then _
        startupHeight = TIKO_MINIMUM_HEIGHT
End If
#EndIf
backend_Init _
    startupWidth, startupHeight, 0, _
    BACKEND_WINDOW_RESIZABLE, startupColorDepth
#If Defined(__FB_DARWIN__) And Not Defined(__FB_IOS__) And Defined(__FB_GFXLIB3__)

tiko_SetMacWindowMinimum TIKO_MINIMUM_WIDTH, TIKO_MINIMUM_HEIGHT
#EndIf
tiko_InitIconGlyphs
backend_SetCustomFont(@tiko_IconGlyphs(32))

WindowTitle "Tiko Editor"
tiko_LoadNativeSettings
tiko_LocalizationInit
gui_SetTextTransformHandler(@tiko_TranslateUI)
tiko_InitInterface
If tiko_InstanceStart() <> 0 Then
    tiko_DebuggerShutdown
    tiko_InstanceShutdown
    gui_ResetForTest
    backend_Exit
    End 0
End If
tiko_CommandStateMutex = MutexCreate()
tiko_UpdateInitialize()
tiko_LoadConfiguredTheme
tiko_ApplyEditorPreferences
tiko_ProcessStartupArguments
#If Defined(__FB_DOS__)
Dim As String dosPreviousRunStatus = Trim(Environ("TIKO_DOS_RUN_STATUS"))
Select Case dosPreviousRunStatus
Case "0"
    tiko_SetStatus("Program finished with exit code 0")
Case "1"
    tiko_SetStatus("Program finished with exit code 1")
Case "255"
    tiko_SetStatus("DOS could not confirm the program result")
End Select
If dosPreviousRunStatus <> "" Then _
    SetEnviron "TIKO_DOS_RUN_STATUS="
#EndIf
tiko_StartupToolsPending = -1
If tiko_CheckUpdatesEnabled <> 0 Then tiko_CheckForUpdates(0)

Do
    tiko_ResizeWidgets
    tiko_CompletionEnterAccepted = 0
    ' Reset after each event frame; tiko_ProcessDialog sets this when it closes.
    tiko_DialogClosedThisFrame = 0
    gui_UpdateAll
    tiko_ProcessCommandCompletion
    tiko_ProcessUpdateCompletion
    tiko_InstancePollPending
    tiko_HelpUpdate
    tiko_ProcessOutputResultClick
    tiko_SyncSplitEditors
    tiko_UpdateActiveEditor
    If backend_WindowCloseRequested() <> 0 Then tiko_RequestExit
    tiko_DismissMenuOnOutsideClick
    tiko_CaptureActiveDocument
    tiko_ProcessCompletionPointer
    tiko_UpdateAutocomplete
    tiko_UpdateCallTip
    tiko_ProcessDocumentSelection
    tiko_ProcessDialog
    tiko_ProcessUserToolHotkeys
    For keyIndex As Integer = 0 To 511
        tiko_KeyTriggered(keyIndex) = 0
    Next keyIndex
    tiko_ProcessHotkeys
    tiko_DebuggerUpdate
    tiko_UpdateWindowTitle
    tiko_RenderFrame
    If tiko_StartupToolsPending <> 0 Then
        tiko_StartupToolsPending = 0
        tiko_RunUserToolsForAction(TIKO_USER_TOOL_STARTUP)
    End If

    If tiko_ExitRequested <> 0 Then Exit Do
    backend_Idle 10
Loop

tiko_ShutdownUpdateWorker
tiko_ShutdownCommandWorker
tiko_DebuggerShutdown
tiko_InstanceShutdown
gui_ResetForTest
backend_Exit

#endif
/' end of tiko.bas '/
