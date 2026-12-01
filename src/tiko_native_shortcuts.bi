/'
    Project: Tiko Editor Native Keyboard Shortcuts
    ----------------------------------------------

    File: tiko_native_shortcuts.bi

    Purpose:

        Port Tiko's application command shortcuts and shortcut editor to
        native omaGUI widgets.

    Responsibilities:

        - define the native command shortcut table and legacy defaults
        - match FreeBASIC key events to editable command bindings
        - save shortcut overrides in Tiko's native settings file
        - provide a modal dialog for changing, restoring, and disabling keys

    This file intentionally does NOT contain:

        - text box typing, clipboard, or selection shortcut handling
        - platform-specific keyboard polling
        - compiler or debugger command implementations
'/ 

#pragma once

Const TIKO_NATIVE_SHORTCUT_CAPACITY As Integer = 128

Type TikoNativeShortcut
    As Integer action_id
    As String category
    As String description
    As String default_chord
    As String user_chord
    As Integer default_disabled
End Type

Type TikoKeyboardShortcutsDialogData
    As Widget Ptr windowWidget
    As Widget Ptr listWidget
    As Widget Ptr statusLabel
    As Integer result
    As Integer capture_index
    As TikoNativeShortcut savedShortcuts(0 To TIKO_NATIVE_SHORTCUT_CAPACITY - 1)
End Type

Dim Shared As TikoNativeShortcut tiko_NativeShortcuts( _
    0 To TIKO_NATIVE_SHORTCUT_CAPACITY - 1 _
)
Dim Shared As Integer tiko_NativeShortcutCount


Private Sub tiko_AddNativeShortcut( _
    ByVal actionId As Integer, ByVal category As String, _
    ByVal description As String, ByVal defaultChord As String _
)

    If tiko_NativeShortcutCount < 0 OrElse _
       tiko_NativeShortcutCount >= TIKO_NATIVE_SHORTCUT_CAPACITY Then Exit Sub

    With tiko_NativeShortcuts(tiko_NativeShortcutCount)
        .action_id = actionId
        .category = category
        .description = description
        .default_chord = defaultChord
        .user_chord = ""
        .default_disabled = 0
    End With
    tiko_NativeShortcutCount += 1

End Sub


Sub tiko_ResetNativeShortcuts()

    tiko_NativeShortcutCount = 0

    ' Keep the default list in the same order as the Windows shortcut dialog.
    ' FILE
    tiko_AddNativeShortcut(TIKO_ACTION_NEW, "File", "New file", "Ctrl+N")
    tiko_AddNativeShortcut(TIKO_ACTION_OPEN, "File", "Open file(s)", "Ctrl+O")
    tiko_AddNativeShortcut(TIKO_ACTION_OPEN_TEMPLATE, "File", "Open file(s) as template", "")
    tiko_AddNativeShortcut(TIKO_ACTION_CLOSE, "File", "Close file", "Ctrl+W")
    tiko_AddNativeShortcut(TIKO_ACTION_CLOSE_ALL, "File", "Close all files", "Ctrl+Shift+W")
    tiko_AddNativeShortcut(TIKO_ACTION_SAVE, "File", "Save file", "Ctrl+S")
    tiko_AddNativeShortcut(TIKO_ACTION_SAVE_AS, "File", "Save file as a different name", "")
    tiko_AddNativeShortcut(TIKO_ACTION_SAVE_ALL, "File", "Save all files", "Ctrl+Shift+S")
    tiko_AddNativeShortcut(TIKO_ACTION_SESSION_LOAD, "File", "Load session", "")
    tiko_AddNativeShortcut(TIKO_ACTION_SESSION_SAVE, "File", "Save session", "")
    ' Individual user tools keep their accelerators in their own settings.
    tiko_AddNativeShortcut(TIKO_ACTION_KEYBOARD_SHORTCUTS, "File", "Keyboard shortcuts", "Ctrl+K")
    tiko_AddNativeShortcut(TIKO_ACTION_ENVIRONMENT_OPTIONS, "File", "Environment options", "Shift+F7")
    tiko_AddNativeShortcut(TIKO_ACTION_BUILD_PROFILE_CONFIGURE, "File", "Build configurations", "F7")
    tiko_AddNativeShortcut(TIKO_ACTION_EXIT, "File", "Exit application", "Alt+F4")

    ' EDIT
    tiko_AddNativeShortcut(TIKO_ACTION_UNDO, "Edit", "Undo", "Ctrl+Z")
    tiko_AddNativeShortcut(TIKO_ACTION_REDO, "Edit", "Redo", "Ctrl+Shift+Z")
    tiko_AddNativeShortcut(TIKO_ACTION_CUT, "Edit", "Cut selection", "Ctrl+X")
    tiko_AddNativeShortcut(TIKO_ACTION_COPY, "Edit", "Copy selection", "Ctrl+C")
    tiko_AddNativeShortcut(TIKO_ACTION_PASTE, "Edit", "Paste", "Ctrl+V")
    tiko_AddNativeShortcut(TIKO_ACTION_DELETE_LINE, "Edit", "Delete current line", "Ctrl+Y")
    tiko_AddNativeShortcut(TIKO_ACTION_FIND, "Edit", "Find", "Ctrl+F")
    tiko_AddNativeShortcut(TIKO_ACTION_FIND_IN_FILES, "Edit", "Find in files", "Ctrl+Shift+F")
    tiko_AddNativeShortcut(TIKO_ACTION_REPLACE, "Edit", "Replace", "Ctrl+H")
    tiko_AddNativeShortcut(TIKO_ACTION_DUPLICATE_LINE, "Edit", "Duplicate line", "Ctrl+D")
    tiko_AddNativeShortcut(TIKO_ACTION_MOVE_LINE_UP, "Edit", "Move line up", "Alt+Up")
    tiko_AddNativeShortcut(TIKO_ACTION_MOVE_LINE_DOWN, "Edit", "Move line down", "Alt+Down")
    tiko_AddNativeShortcut(TIKO_ACTION_COMMENT_BLOCK, "Edit", "Comment block", "Ctrl+Slash")
    tiko_AddNativeShortcut(TIKO_ACTION_UNCOMMENT_BLOCK, "Edit", "Uncomment block", "Ctrl+Shift+Slash")
    tiko_AddNativeShortcut(TIKO_ACTION_SELECT_LINE, "Edit", "Select line", "Ctrl+L")
    tiko_AddNativeShortcut(TIKO_ACTION_SELECT_ALL, "Edit", "Select all", "Ctrl+A")
    tiko_AddNativeShortcut(TIKO_ACTION_FIND_NEXT, "Edit", "Find next", "F3")
    tiko_AddNativeShortcut(TIKO_ACTION_FIND_PREVIOUS, "Edit", "Find previous", "Shift+F3")
    tiko_AddNativeShortcut(TIKO_ACTION_INDENT_BLOCK, "Edit", "Indent block", "Tab")
    tiko_AddNativeShortcut(TIKO_ACTION_UNINDENT_BLOCK, "Edit", "Unindent block", "Shift+Tab")
    tiko_AddNativeShortcut(TIKO_ACTION_INSERT_FILE, "Edit", "Insert file", "Ctrl+I")
    tiko_AddNativeShortcut(TIKO_ACTION_TO_UPPERCASE, "Edit", "Change selection to uppercase", "Ctrl+Alt+U")
    tiko_AddNativeShortcut(TIKO_ACTION_TO_LOWERCASE, "Edit", "Change selection to lowercase", "Ctrl+Alt+L")
    tiko_AddNativeShortcut(TIKO_ACTION_TO_MIXEDCASE, "Edit", "Change selection to mixed case", "Ctrl+Alt+X")
    tiko_AddNativeShortcut(TIKO_ACTION_NEWLINE_BELOW, "Edit", "Insert a line below current line", "Ctrl+Enter")
    tiko_AddNativeShortcut(TIKO_ACTION_FOCUS_EDITOR, "Edit", "Focus the editing window", "Ctrl+Tilde")

    ' SEARCH
    tiko_AddNativeShortcut(TIKO_ACTION_GOTO_DEFINITION, "Search", "Go to sub/function definition", "F12")
    tiko_AddNativeShortcut(TIKO_ACTION_LAST_POSITION, "Search", "Go to previous file position", "Shift+F12")
    tiko_AddNativeShortcut(TIKO_ACTION_NEXT_FUNCTION, "Search", "Go to next sub/function", "Ctrl+PgDn")
    tiko_AddNativeShortcut(TIKO_ACTION_PREVIOUS_FUNCTION, "Search", "Go to previous sub/function", "Ctrl+PgUp")
    tiko_AddNativeShortcut(TIKO_ACTION_GOTO_HEADER, "Search", "Go to header file", "Ctrl+Shift+H")
    tiko_AddNativeShortcut(TIKO_ACTION_GOTO_SOURCE, "Search", "Go to code file", "Ctrl+Shift+C")
    tiko_AddNativeShortcut(TIKO_ACTION_GOTO_MAIN, "Search", "Go to main file", "Ctrl+Shift+M")
    tiko_AddNativeShortcut(TIKO_ACTION_GOTO_RESOURCE, "Search", "Go to resource file", "Ctrl+Shift+R")
    tiko_AddNativeShortcut(TIKO_ACTION_BOOKMARK_TOGGLE, "Search", "Toggle bookmark", "Ctrl+F2")
    tiko_AddNativeShortcut(TIKO_ACTION_BOOKMARK_NEXT, "Search", "Go to next bookmark", "F2")
    tiko_AddNativeShortcut(TIKO_ACTION_BOOKMARK_PREVIOUS, "Search", "Go to previous bookmark", "Shift+F2")
    tiko_AddNativeShortcut(TIKO_ACTION_BOOKMARK_CLEAR, "Search", "Clear bookmarks", "Ctrl+Shift+F2")
    tiko_AddNativeShortcut(TIKO_ACTION_GOTO_LINE, "Search", "Go to line", "Ctrl+G")
    tiko_AddNativeShortcut(TIKO_ACTION_NEXT_DOCUMENT, "Search", "Go to next open editor tab", "Ctrl+Tab")
    tiko_AddNativeShortcut(TIKO_ACTION_PREVIOUS_DOCUMENT, "Search", "Go to previous open editor tab", "Ctrl+Shift+Tab")
    tiko_AddNativeShortcut( _
        TIKO_ACTION_NEXT_COMPILER_DIAGNOSTIC, "Search", _
        "Go to next compiler message", "" _
    )
    tiko_AddNativeShortcut( _
        TIKO_ACTION_PREVIOUS_COMPILER_DIAGNOSTIC, "Search", _
        "Go to previous compiler message", "" _
    )

    ' VIEW
    tiko_AddNativeShortcut(TIKO_ACTION_TOGGLE_PANEL, "View", "View side panel", "Ctrl+B")
    tiko_AddNativeShortcut(TIKO_ACTION_EXPLORER, "View", "View Explorer window", "Ctrl+F4")
    tiko_AddNativeShortcut(TIKO_ACTION_TOGGLE_OUTPUT, "View", "View Output window", "Ctrl+F9")
    tiko_AddNativeShortcut(TIKO_ACTION_FUNCTIONS, "View", "View function list", "F4")
    tiko_AddNativeShortcut(TIKO_ACTION_BOOKMARKS, "View", "View bookmarks list", "Shift+F4")
    tiko_AddNativeShortcut(TIKO_ACTION_ZOOM_IN, "View", "Zoom in", "Ctrl+Plus")
    tiko_AddNativeShortcut(TIKO_ACTION_ZOOM_OUT, "View", "Zoom out", "Ctrl+Minus")
    tiko_AddNativeShortcut(TIKO_ACTION_ZOOM_RESET, "View", "Reset zoom", "Ctrl+0")
    tiko_AddNativeShortcut(TIKO_ACTION_SPLIT_LEFT_RIGHT, "View", "Toggle left/right split editor", "Ctrl+Backslash")
    tiko_AddNativeShortcut(TIKO_ACTION_SPLIT_TOP_BOTTOM, "View", "Toggle top/bottom split editor", "Ctrl+Shift+Backslash")
    tiko_AddNativeShortcut(TIKO_ACTION_FOLD_TOGGLE, "View", "Toggle current fold point", "F8")
    tiko_AddNativeShortcut(TIKO_ACTION_FOLD_BELOW, "View", "Fold current line and below", "Ctrl+F8")
    tiko_AddNativeShortcut(TIKO_ACTION_FOLD_ALL, "View", "Fold all lines", "Shift+F8")
    tiko_AddNativeShortcut(TIKO_ACTION_UNFOLD_ALL, "View", "Unfold all lines", "Ctrl+Shift+F8")
    tiko_AddNativeShortcut(TIKO_ACTION_VIEW_NOTES, "View", "View notes", "")
    tiko_AddNativeShortcut(TIKO_ACTION_VIEW_TODO, "View", "View TODO list", "")
    tiko_AddNativeShortcut( _
        TIKO_ACTION_EXPLORER_EXPAND_ALL, "View", _
        "Expand all nodes in the Explorer window", "" _
    )
    tiko_AddNativeShortcut( _
        TIKO_ACTION_EXPLORER_COLLAPSE_ALL, "View", _
        "Collapse all nodes in the Explorer window", "" _
    )
    tiko_AddNativeShortcut( _
        TIKO_ACTION_FUNCTIONS_EXPAND_ALL, "View", _
        "Expand all nodes in the function List window", "" _
    )
    tiko_AddNativeShortcut( _
        TIKO_ACTION_FUNCTIONS_COLLAPSE_ALL, "View", _
        "Collapse all nodes in the function List window", "" _
    )
    tiko_AddNativeShortcut( _
        TIKO_ACTION_BOOKMARKS_EXPAND_ALL, "View", _
        "Expand all nodes in the Bookmarks window", "" _
    )
    tiko_AddNativeShortcut( _
        TIKO_ACTION_BOOKMARKS_COLLAPSE_ALL, "View", _
        "Collapse all nodes in the Bookmarks window", "" _
    )
    tiko_AddNativeShortcut( _
        TIKO_ACTION_CLOSE_PANEL, "View", "Close left side panel", "" _
    )

    tiko_AddNativeShortcut(TIKO_ACTION_PROJECT_NEW, "Project", "New project", "")
    tiko_AddNativeShortcut(TIKO_ACTION_PROJECT_SAVE, "Project", "Save project", "")
    tiko_AddNativeShortcut(TIKO_ACTION_PROJECT_SAVE_AS, "Project", "Save project as a different name", "")
    tiko_AddNativeShortcut(TIKO_ACTION_PROJECT_OPEN, "Project", "Open project", "")
    tiko_AddNativeShortcut(TIKO_ACTION_PROJECT_ADD_FILE, "Project", "Add files to project", "Ctrl+F11")
    tiko_AddNativeShortcut(TIKO_ACTION_PROJECT_CLOSE, "Project", "Close project", "")
    tiko_AddNativeShortcut(TIKO_ACTION_PROJECT_OPTIONS, "Project", "Project options", "")
    tiko_AddNativeShortcut(TIKO_ACTION_BUILD_RUN, "Compile", "Build and execute", "F5")
    tiko_AddNativeShortcut(TIKO_ACTION_BUILD, "Compile", "Compile project or current file", "Ctrl+F5")
    tiko_AddNativeShortcut(TIKO_ACTION_REBUILD_ALL, "Compile", "Rebuild all", "Ctrl+Alt+F5")
    tiko_AddNativeShortcut(TIKO_ACTION_QUICK_RUN, "Compile", "Quick run current file", "Ctrl+Shift+F5")
    tiko_AddNativeShortcut(TIKO_ACTION_RUN_EXECUTABLE, "Compile", "Run executable", "Shift+F5")
    tiko_AddNativeShortcut(TIKO_ACTION_COMMAND_LINE, "Compile", "Command line", "")

    tiko_AddNativeShortcut(TIKO_ACTION_DEBUG_START, "Debug", "Start debugging", "F6")
    tiko_AddNativeShortcut(TIKO_ACTION_DEBUG_STOP, "Debug", "Stop debugging", "Shift+F6")
    tiko_AddNativeShortcut(TIKO_ACTION_DEBUG_STEP_INTO, "Debug", "Step into", "F11")
    tiko_AddNativeShortcut(TIKO_ACTION_DEBUG_STEP_OVER, "Debug", "Step over", "F10")
    tiko_AddNativeShortcut(TIKO_ACTION_DEBUG_STEP_OUT, "Debug", "Step out", "Shift+F11")
    tiko_AddNativeShortcut(TIKO_ACTION_DEBUG_RUN_TO_CURSOR, "Debug", "Run to cursor", "Ctrl+F10")
    tiko_AddNativeShortcut(TIKO_ACTION_TOGGLE_BREAKPOINT, "Debug", "Toggle breakpoint", "F9")
    tiko_AddNativeShortcut(TIKO_ACTION_DELETE_BREAKPOINTS, "Debug", "Delete all breakpoints", "Ctrl+Shift+F9")
    tiko_AddNativeShortcut(TIKO_ACTION_FREEBASIC_HELP, "Help", "FreeBASIC help", "F1")

End Sub


Private Function tiko_ShortcutKeyCode(ByVal keyName As String) As Integer

    Select Case UCase(Trim(keyName))
    Case "1": Return FB.SC_1
    Case "2": Return FB.SC_2
    Case "3": Return FB.SC_3
    Case "4": Return FB.SC_4
    Case "5": Return FB.SC_5
    Case "6": Return FB.SC_6
    Case "7": Return FB.SC_7
    Case "8": Return FB.SC_8
    Case "9": Return FB.SC_9
    Case "0": Return FB.SC_0
    Case "A": Return FB.SC_A
    Case "B": Return FB.SC_B
    Case "C": Return FB.SC_C
    Case "D": Return FB.SC_D
    Case "E": Return FB.SC_E
    Case "F": Return FB.SC_F
    Case "G": Return FB.SC_G
    Case "H": Return FB.SC_H
    Case "I": Return FB.SC_I
    Case "J": Return FB.SC_J
    Case "K": Return FB.SC_K
    Case "L": Return FB.SC_L
    Case "M": Return FB.SC_M
    Case "N": Return FB.SC_N
    Case "O": Return FB.SC_O
    Case "P": Return FB.SC_P
    Case "Q": Return FB.SC_Q
    Case "R": Return FB.SC_R
    Case "S": Return FB.SC_S
    Case "T": Return FB.SC_T
    Case "U": Return FB.SC_U
    Case "V": Return FB.SC_V
    Case "W": Return FB.SC_W
    Case "X": Return FB.SC_X
    Case "Y": Return FB.SC_Y
    Case "Z": Return FB.SC_Z
    Case "NUMPAD0": Return FB.SC_0
    Case "NUMPAD1": Return FB.SC_1
    Case "NUMPAD2": Return FB.SC_2
    Case "NUMPAD3": Return FB.SC_3
    Case "NUMPAD4": Return FB.SC_4
    Case "NUMPAD5": Return FB.SC_5
    Case "NUMPAD6": Return FB.SC_6
    Case "NUMPAD7": Return FB.SC_7
    Case "NUMPAD8": Return FB.SC_8
    Case "NUMPAD9": Return FB.SC_9
    Case "F1": Return FB.SC_F1
    Case "F2": Return FB.SC_F2
    Case "F3": Return FB.SC_F3
    Case "F4": Return FB.SC_F4
    Case "F5": Return FB.SC_F5
    Case "F6": Return FB.SC_F6
    Case "F7": Return FB.SC_F7
    Case "F8": Return FB.SC_F8
    Case "F9": Return FB.SC_F9
    Case "F10": Return FB.SC_F10
    Case "F11": Return FB.SC_F11
    Case "F12": Return FB.SC_F12
    Case "PLUS": Return FB.SC_PLUS
    Case "NUMPADPLUS", "NUMPAD+": Return FB.SC_PLUS
    Case "EQUALS": Return FB.SC_EQUALS
    Case "MINUS": Return FB.SC_MINUS
    Case "NUMPADMINUS", "NUMPAD-": Return FB.SC_MINUS
    Case "BACKSLASH": Return FB.SC_BACKSLASH
    Case "SLASH": Return FB.SC_SLASH
    Case "TILDE", "BACKTICK": Return FB.SC_TILDE
    Case "COMMA": Return FB.SC_COMMA
    Case "PERIOD": Return FB.SC_PERIOD
    Case "NUMPADPERIOD", "NUMPAD.": Return FB.SC_PERIOD
    Case "NUMPADSTAR", "NUMPADMULTIPLY", "NUMPAD*": Return FB.SC_MULTIPLY
    Case "NUMPADSLASH", "NUMPAD/": Return FB.SC_SLASH
    Case "SEMICOLON": Return FB.SC_SEMICOLON
    Case "QUOTE": Return FB.SC_QUOTE
    Case "LEFTBRACKET": Return FB.SC_LEFTBRACKET
    Case "RIGHTBRACKET": Return FB.SC_RIGHTBRACKET
    Case "BACKSPACE": Return FB.SC_BACKSPACE
    Case "TAB": Return FB.SC_TAB
    Case "SPACE", "SPACEBAR": Return FB.SC_SPACE
    Case "ENTER", "RETURN": Return FB.SC_ENTER
    Case "UP": Return FB.SC_UP
    Case "DOWN": Return FB.SC_DOWN
    Case "LEFT": Return FB.SC_LEFT
    Case "RIGHT": Return FB.SC_RIGHT
    Case "PGUP", "PAGEUP": Return FB.SC_PAGEUP
    Case "PGDN", "PAGEDN", "PAGEDOWN": Return FB.SC_PAGEDOWN
    Case "ESC", "ESCAPE": Return FB.SC_ESCAPE
    Case "HOME": Return FB.SC_HOME
    Case "END": Return FB.SC_END
    Case "INSERT", "INS": Return FB.SC_INSERT
    Case "DELETE", "DEL": Return FB.SC_DELETE
    Case "CAPSLOCK": Return FB.SC_CAPSLOCK
    Case "NUMLOCK": Return FB.SC_NUMLOCK
    Case "SPACE": Return FB.SC_SPACE
    End Select

    Return -1

End Function


Private Function tiko_ParseShortcutChord( _
    ByVal chordText As String, ByRef keyCode As Integer, _
    ByRef modifierFlags As Integer _
) As Integer

    Dim As Integer plusPosition
    Dim As String remaining = UCase(Trim(chordText))
    Dim As String modifierName

    keyCode = -1
    modifierFlags = INPUT_MODIFIER_NONE
    If remaining = "" OrElse Len(remaining) > 48 Then Return 0
    If remaining = "NUMPAD+" Then
        remaining = "NUMPADPLUS"
    Elseif Right(remaining, 8) = "+NUMPAD+" Then
        remaining = Left(remaining, Len(remaining) - 7) & "NUMPADPLUS"
    End If

    Do
        plusPosition = Instr(remaining, "+")
        If plusPosition = 0 Then Exit Do
        modifierName = Trim(Left(remaining, plusPosition - 1))
        Select Case modifierName
        Case "CTRL", "CONTROL"
            If (modifierFlags And INPUT_MODIFIER_CONTROL) <> 0 Then Return 0
            modifierFlags Or= INPUT_MODIFIER_CONTROL
        Case "SHIFT"
            If (modifierFlags And INPUT_MODIFIER_SHIFT) <> 0 Then Return 0
            modifierFlags Or= INPUT_MODIFIER_SHIFT
        Case "ALT"
            If (modifierFlags And INPUT_MODIFIER_ALT) <> 0 Then Return 0
            modifierFlags Or= INPUT_MODIFIER_ALT
        Case Else
            Return 0
        End Select
        remaining = Mid(remaining, plusPosition + 1)
    Loop

    If remaining = "" Then Return 0
    keyCode = tiko_ShortcutKeyCode(remaining)
    If keyCode < 0 Then Return 0
    Return -1

End Function


Function tiko_ShortcutChordValid(ByVal chordText As String) As Integer

    Dim As Integer keyCode
    Dim As Integer modifierFlags

    Return tiko_ParseShortcutChord(chordText, keyCode, modifierFlags)

End Function


Private Function tiko_ShortcutEffectiveChord( _
    ByRef shortcut As TikoNativeShortcut _
) As String

    If shortcut.user_chord <> "" Then Return shortcut.user_chord
    If shortcut.default_disabled <> 0 Then Return ""
    Return shortcut.default_chord

End Function


Private Function tiko_ShortcutDisplayChord(ByVal chordText As String) As String

    Dim As Integer lastPlusPosition

    For charPosition As Integer = 1 To Len(chordText)
        If Mid(chordText, charPosition, 1) = "+" Then _
            lastPlusPosition = charPosition
    Next charPosition

    /'
        Keep key names stable for the shortcut parser, but show punctuation
        the same way Tiko's Windows shortcut list displays it.
    '/
    Select Case UCase(Mid(chordText, lastPlusPosition + 1))
    Case "SLASH"
        Return Left(chordText, lastPlusPosition) & "/"
    Case "BACKSLASH"
        Return Left(chordText, lastPlusPosition) & Chr(92)
    End Select

    Return chordText

End Function


Private Function tiko_ShortcutChordsEqual( _
    ByVal firstChord As String, ByVal secondChord As String _
) As Integer

    Dim As Integer firstKey
    Dim As Integer firstModifiers
    Dim As Integer secondKey
    Dim As Integer secondModifiers

    If tiko_ParseShortcutChord(firstChord, firstKey, firstModifiers) = 0 OrElse _
       tiko_ParseShortcutChord(secondChord, secondKey, secondModifiers) = 0 Then _
        Return 0
    Return IIf(firstKey = secondKey AndAlso _
        firstModifiers = secondModifiers, -1, 0)

End Function


Private Function tiko_ShortcutKeyMatches( _
    ByVal bindingKey As Integer, ByVal bindingModifiers As Integer, _
    ByVal eventKey As Integer, ByVal eventModifiers As Integer _
) As Integer

    If bindingKey = eventKey AndAlso _
       bindingModifiers = eventModifiers Then Return -1

    ' gfxlib reports the shifted equals key separately from the keypad plus
    ' key. Treat it as the same physical shortcut used by the Windows editor.
    If bindingKey = FB.SC_PLUS AndAlso eventKey = FB.SC_EQUALS AndAlso _
       eventModifiers = (bindingModifiers Or INPUT_MODIFIER_SHIFT) Then _
        Return -1

    Return 0

End Function


Function tiko_BuildProfileActionForKey( _
    ByVal keyCode As Integer, ByVal modifierFlags As Integer _
) As Integer

    For profileIndex As Integer = 0 To tiko_BuildProfileCount - 1
        Dim As Integer bindingKey
        Dim As Integer bindingModifiers
        Dim As String chordText = tiko_BuildProfiles(profileIndex).shortcut
        If chordText = "" OrElse tiko_ParseShortcutChord( _
            chordText, bindingKey, bindingModifiers _
        ) = 0 Then Continue For
        If tiko_ShortcutKeyMatches( _
            bindingKey, bindingModifiers, keyCode, modifierFlags _
        ) <> 0 Then _
            Return TIKO_ACTION_BUILD_PROFILE_BASE + profileIndex
    Next profileIndex

    Return TIKO_ACTION_NONE

End Function


Private Function tiko_ShortcutModifierState() As Integer

    Dim As Integer modifierFlags
    If input_KeyPressed(FB.SC_CONTROL) <> 0 Then _
        modifierFlags Or= INPUT_MODIFIER_CONTROL
    If input_KeyPressed(FB.SC_ALT) <> 0 Then _
        modifierFlags Or= INPUT_MODIFIER_ALT
    If input_KeyPressed(FB.SC_LSHIFT) <> 0 OrElse _
       input_KeyPressed(FB.SC_RSHIFT) <> 0 Then _
        modifierFlags Or= INPUT_MODIFIER_SHIFT
    Return modifierFlags

End Function


Private Function tiko_ShortcutModifiersForKey( _
    ByVal keyCode As Integer, ByVal heldModifiers As Integer _
) As Integer
    ' A complete chord can be released between frames. Use the modifiers
    ' stored with its press, retaining held-state fallback for legacy input.
    For eventIndex As Integer = 0 To input_KeyEventCount() - 1
        Dim As Integer eventKey, eventModifiers
        If input_KeyEvent(eventIndex, eventKey, eventModifiers) <> 0 AndAlso _
           eventKey = keyCode Then Return eventModifiers
    Next eventIndex
    Return heldModifiers
End Function


Private Function tiko_ShortcutKeyName(ByVal keyCode As Integer) As String

    Select Case keyCode
    Case FB.SC_1: Return "1"
    Case FB.SC_2: Return "2"
    Case FB.SC_3: Return "3"
    Case FB.SC_4: Return "4"
    Case FB.SC_5: Return "5"
    Case FB.SC_6: Return "6"
    Case FB.SC_7: Return "7"
    Case FB.SC_8: Return "8"
    Case FB.SC_9: Return "9"
    Case FB.SC_0: Return "0"
    Case FB.SC_EQUALS: Return "Equals"
    Case FB.SC_A: Return "A"
    Case FB.SC_B: Return "B"
    Case FB.SC_C: Return "C"
    Case FB.SC_D: Return "D"
    Case FB.SC_E: Return "E"
    Case FB.SC_F: Return "F"
    Case FB.SC_G: Return "G"
    Case FB.SC_H: Return "H"
    Case FB.SC_I: Return "I"
    Case FB.SC_J: Return "J"
    Case FB.SC_K: Return "K"
    Case FB.SC_L: Return "L"
    Case FB.SC_M: Return "M"
    Case FB.SC_N: Return "N"
    Case FB.SC_O: Return "O"
    Case FB.SC_P: Return "P"
    Case FB.SC_Q: Return "Q"
    Case FB.SC_R: Return "R"
    Case FB.SC_S: Return "S"
    Case FB.SC_T: Return "T"
    Case FB.SC_U: Return "U"
    Case FB.SC_V: Return "V"
    Case FB.SC_W: Return "W"
    Case FB.SC_X: Return "X"
    Case FB.SC_Y: Return "Y"
    Case FB.SC_Z: Return "Z"
    Case FB.SC_F1: Return "F1"
    Case FB.SC_F2: Return "F2"
    Case FB.SC_F3: Return "F3"
    Case FB.SC_F4: Return "F4"
    Case FB.SC_F5: Return "F5"
    Case FB.SC_F6: Return "F6"
    Case FB.SC_F7: Return "F7"
    Case FB.SC_F8: Return "F8"
    Case FB.SC_F9: Return "F9"
    Case FB.SC_F10: Return "F10"
    Case FB.SC_F11: Return "F11"
    Case FB.SC_F12: Return "F12"
    Case FB.SC_PLUS: Return "Plus"
    Case FB.SC_MINUS: Return "Minus"
    Case FB.SC_BACKSLASH: Return "Backslash"
    Case FB.SC_SLASH: Return "Slash"
    Case FB.SC_TILDE: Return "Tilde"
    Case FB.SC_COMMA: Return "Comma"
    Case FB.SC_PERIOD: Return "Period"
    Case FB.SC_SEMICOLON: Return "Semicolon"
    Case FB.SC_QUOTE: Return "Quote"
    Case FB.SC_LEFTBRACKET: Return "LeftBracket"
    Case FB.SC_RIGHTBRACKET: Return "RightBracket"
    Case FB.SC_BACKSPACE: Return "Backspace"
    Case FB.SC_TAB: Return "Tab"
    Case FB.SC_ENTER: Return "Enter"
    Case FB.SC_UP: Return "Up"
    Case FB.SC_DOWN: Return "Down"
    Case FB.SC_LEFT: Return "Left"
    Case FB.SC_RIGHT: Return "Right"
    Case FB.SC_PAGEUP: Return "PgUp"
    Case FB.SC_PAGEDOWN: Return "PgDn"
    Case FB.SC_HOME: Return "Home"
    Case FB.SC_END: Return "End"
    Case FB.SC_INSERT: Return "Insert"
    Case FB.SC_DELETE: Return "Delete"
    Case FB.SC_CAPSLOCK: Return "CapsLock"
    Case FB.SC_NUMLOCK: Return "NumLock"
    Case FB.SC_SPACE: Return "Space"
    End Select

    Return ""

End Function


Private Function tiko_FormatShortcutChord( _
    ByVal keyCode As Integer, ByVal modifierFlags As Integer _
) As String

    Dim As String shortcutText
    If (modifierFlags And INPUT_MODIFIER_CONTROL) <> 0 Then _
        shortcutText &= "Ctrl+"
    If (modifierFlags And INPUT_MODIFIER_SHIFT) <> 0 Then _
        shortcutText &= "Shift+"
    If (modifierFlags And INPUT_MODIFIER_ALT) <> 0 Then _
        shortcutText &= "Alt+"
    Return shortcutText & tiko_ShortcutKeyName(keyCode)

End Function


Private Function tiko_FindShortcutIndex(ByVal actionId As Integer) As Integer

    For shortcutIndex As Integer = 0 To tiko_NativeShortcutCount - 1
        If tiko_NativeShortcuts(shortcutIndex).action_id = actionId Then _
            Return shortcutIndex
    Next shortcutIndex
    Return -1

End Function


Private Function tiko_ShortcutActionForKey( _
    ByVal keyCode As Integer, ByVal modifierFlags As Integer _
) As Integer

    For shortcutIndex As Integer = 0 To tiko_NativeShortcutCount - 1
        Dim As String shortcutText = tiko_ShortcutEffectiveChord( _
            tiko_NativeShortcuts(shortcutIndex) _
        )
        Dim As Integer bindingKey
        Dim As Integer bindingModifiers
        If shortcutText = "" OrElse tiko_ParseShortcutChord( _
            shortcutText, bindingKey, bindingModifiers _
        ) = 0 Then Continue For
        If tiko_ShortcutKeyMatches( _
            bindingKey, bindingModifiers, keyCode, modifierFlags _
        ) <> 0 Then _
            Return tiko_NativeShortcuts(shortcutIndex).action_id
    Next shortcutIndex
    Return TIKO_ACTION_NONE

End Function


Function tiko_HandleEditorKeyEvent( _
    ByVal w As Widget Ptr, ByVal keyCode As Integer, _
    ByVal modifierFlags As Integer _
) As Integer

    Dim As Integer actionId
    Dim As Integer userToolIndex

    If tiko_IsEditorWidget(w) = 0 Then Return 0
    If keyCode = FB.SC_CONTROL OrElse keyCode = FB.SC_ALT OrElse _
       keyCode = FB.SC_LSHIFT OrElse keyCode = FB.SC_RSHIFT Then Return 0

    ' The menu bar consumes Alt+mnemonic before application accelerators.
    If (modifierFlags And INPUT_MODIFIER_ALT) <> 0 AndAlso _
       (modifierFlags And INPUT_MODIFIER_CONTROL) = 0 Then
        Select Case keyCode
        Case FB.SC_F, FB.SC_E, FB.SC_S, FB.SC_V, _
             FB.SC_P, FB.SC_C, FB.SC_D, FB.SC_H
            Return 0
        End Select
    End If

    actionId = tiko_ShortcutActionForKey(keyCode, modifierFlags)
    If actionId <> TIKO_ACTION_NONE Then
        tiko_Editor = w
        tiko_LastEditorFocus = w
        tiko_PendingShortcutAction = actionId
        Return -1
    End If

    userToolIndex = tiko_UserToolIndexForKey(keyCode, modifierFlags)
    If userToolIndex >= 0 Then
        tiko_Editor = w
        tiko_LastEditorFocus = w
        tiko_PendingUserToolHotkey = userToolIndex
        Return -1
    End If

    actionId = tiko_BuildProfileActionForKey(keyCode, modifierFlags)
    If actionId <> TIKO_ACTION_NONE Then
        tiko_Editor = w
        tiko_LastEditorFocus = w
        tiko_PendingShortcutAction = actionId
        Return -1
    End If

    Return 0

End Function


Function tiko_HandleEditorNavigationShortcut( _
    ByVal w As Widget Ptr, ByVal keyCode As Integer _
) As Integer

    Dim As Integer actionId

    If tiko_IsEditorWidget(w) = 0 Then Return 0
    If keyCode <> FB.SC_ENTER AndAlso keyCode <> FB.SC_TAB Then Return 0
    actionId = tiko_ShortcutActionForKey( _
        keyCode, tiko_ShortcutModifierState() _
    )
    If actionId = TIKO_ACTION_NONE Then Return 0

    tiko_Editor = w
    tiko_LastEditorFocus = w
    tiko_PendingShortcutAction = actionId
    Return -1

End Function


Function tiko_HandleEditorControlShortcut( _
    ByVal w As Widget Ptr, ByVal keyCode As Integer _
) As Integer

    Dim As Integer actionId
    Dim As Integer currentModifiers = tiko_ShortcutModifierState()

    If tiko_IsEditorWidget(w) = 0 Then Return 0
    actionId = tiko_ShortcutActionForKey(keyCode, currentModifiers)
    If actionId <> TIKO_ACTION_NONE Then
        tiko_Editor = w
        tiko_LastEditorFocus = w
        tiko_PendingShortcutAction = actionId
        Return -1
    End If

    ' The text box owns basic editing keys. Suppress its old default when the
    ' user has moved or disabled Tiko's matching application command.
    For shortcutIndex As Integer = 0 To tiko_NativeShortcutCount - 1
        Dim As Integer defaultKey
        Dim As Integer defaultModifiers
        If tiko_ParseShortcutChord( _
            tiko_NativeShortcuts(shortcutIndex).default_chord, _
            defaultKey, defaultModifiers _
        ) = 0 Then Continue For
        If tiko_ShortcutKeyMatches( _
            defaultKey, defaultModifiers, keyCode, currentModifiers _
        ) = 0 Then Continue For
        Dim As String effectiveChord = tiko_ShortcutEffectiveChord( _
            tiko_NativeShortcuts(shortcutIndex) _
        )
        If effectiveChord = "" OrElse _
           tiko_ShortcutChordsEqual( _
               effectiveChord, tiko_NativeShortcuts(shortcutIndex).default_chord _
           ) = 0 Then Return -1
    Next shortcutIndex

    Return 0

End Function


Function tiko_AppendNativeShortcutSettings( _
    ByRef settingsText As String _
) As Integer

    If tiko_NativeShortcutCount = 0 Then tiko_ResetNativeShortcuts
    For shortcutIndex As Integer = 0 To tiko_NativeShortcutCount - 1
        With tiko_NativeShortcuts(shortcutIndex)
            If .user_chord = "" AndAlso .default_disabled = 0 Then Continue For
            If InStr(.user_chord, Chr(10)) <> 0 OrElse _
               InStr(.user_chord, Chr(13)) <> 0 OrElse _
               InStr(.user_chord, "|") <> 0 Then Return 0
            settingsText &= "Shortcut" & LTrim(Str(.action_id)) & "=" & _
                IIf(.default_disabled <> 0, "1", "0") & "|" & _
                .user_chord & Chr(10)
        End With
    Next shortcutIndex
    Return -1

End Function


Function tiko_ParseNativeShortcutSetting( _
    ByRef keyText As Const String, ByRef valueText As Const String _
) As Integer

    Dim As Integer separatorPosition
    Dim As Integer actionId
    Dim As Integer shortcutIndex
    Dim As Integer disabledDefault
    Dim As Integer parsedKey
    Dim As Integer parsedModifiers

    If Left(keyText, 8) <> "Shortcut" Then Return 0
    If Len(keyText) <= 8 OrElse Len(keyText) > 16 Then Return -1
    For characterPosition As Integer = 9 To Len(keyText)
        If Mid(keyText, characterPosition, 1) < "0" OrElse _
           Mid(keyText, characterPosition, 1) > "9" Then Return -1
    Next characterPosition
    actionId = Val(Mid(keyText, 9))
    shortcutIndex = tiko_FindShortcutIndex(actionId)
    If shortcutIndex < 0 Then Return -1

    separatorPosition = InStr(valueText, "|")
    If separatorPosition = 0 Then Return -1
    If Left(valueText, separatorPosition - 1) <> "0" AndAlso _
       Left(valueText, separatorPosition - 1) <> "1" Then Return -1
    disabledDefault = Val(Left(valueText, separatorPosition - 1))
    If disabledDefault <> 0 AndAlso disabledDefault <> 1 Then Return -1

    Dim As String shortcutText = Mid(valueText, separatorPosition + 1)
    If Len(shortcutText) > 48 Then Return -1
    If shortcutText <> "" AndAlso _
       tiko_ParseShortcutChord( _
           shortcutText, parsedKey, parsedModifiers _
       ) = 0 Then _
        Return -1

    tiko_NativeShortcuts(shortcutIndex).default_disabled = disabledDefault
    tiko_NativeShortcuts(shortcutIndex).user_chord = shortcutText
    Return -1

End Function


Private Function tiko_ShortcutDialogRoot(ByVal w As Widget Ptr) As Widget Ptr

    Dim As Widget Ptr current = w
    While current <> 0
        If current->parent = 0 Then Return current
        current = current->parent
    Wend
    Return 0

End Function


Private Sub tiko_ShortcutDialogDestroy(ByVal w As Widget Ptr)

    If w <> 0 AndAlso w->data <> 0 Then _
        Delete Cast(TikoKeyboardShortcutsDialogData Ptr, w->data)

End Sub


Private Sub tiko_ShortcutDialogSetStatus( _
    ByVal dialogData As TikoKeyboardShortcutsDialogData Ptr, _
    ByVal message As String _
)

    If dialogData = 0 OrElse dialogData->statusLabel = 0 OrElse _
       dialogData->statusLabel->data = 0 Then Exit Sub
    Cast(LabelData Ptr, dialogData->statusLabel->data)->text = message

End Sub


Private Sub tiko_ShortcutDialogRefresh( _
    ByVal dialogData As TikoKeyboardShortcutsDialogData Ptr, _
    ByVal selectedIndex As Integer _
)

    Dim As ListBoxData Ptr listData
    If dialogData = 0 OrElse dialogData->listWidget = 0 Then Exit Sub
    listbox_Clear(dialogData->listWidget)
    For shortcutIndex As Integer = 0 To tiko_NativeShortcutCount - 1
        Dim As String defaultChord = tiko_ShortcutDisplayChord( _
            tiko_NativeShortcuts(shortcutIndex).default_chord _
        )
        Dim As String userKey = tiko_NativeShortcuts(shortcutIndex).user_chord
        userKey = tiko_ShortcutDisplayChord(userKey)
        If tiko_NativeShortcuts(shortcutIndex).default_disabled <> 0 AndAlso userKey = "" Then userKey = "Disabled"
        listbox_AddItem(dialogData->listWidget, _
            tiko_NativeShortcuts(shortcutIndex).category & Chr(9) & _
            tiko_NativeShortcuts(shortcutIndex).description & Chr(9) & _
            defaultChord & Chr(9) & userKey)
    Next shortcutIndex
    listData = Cast(ListBoxData Ptr, dialogData->listWidget->data)
    If listData <> 0 AndAlso selectedIndex >= 0 AndAlso _
       selectedIndex < tiko_NativeShortcutCount Then _
        listData->selected_index = selectedIndex
End Sub


Private Sub tiko_ShortcutDialogUpdateConflict( _
    ByVal dialogData As TikoKeyboardShortcutsDialogData Ptr _
)

    Dim As Integer selectedIndex
    Dim As String shortcutText

    If dialogData = 0 Then Exit Sub
    If dialogData->capture_index >= 0 Then Exit Sub
    selectedIndex = listbox_GetSelectedIndex(dialogData->listWidget)
    If selectedIndex < 0 OrElse selectedIndex >= tiko_NativeShortcutCount Then
        tiko_ShortcutDialogSetStatus(dialogData, _
            "Select a command, then set, restore, or disable its shortcut.")
        Exit Sub
    End If

    shortcutText = tiko_ShortcutEffectiveChord( _
        tiko_NativeShortcuts(selectedIndex) _
    )
    If shortcutText = "" Then
        tiko_ShortcutDialogSetStatus(dialogData, "This command has no active shortcut.")
        Exit Sub
    End If
    For otherIndex As Integer = 0 To tiko_NativeShortcutCount - 1
        If otherIndex = selectedIndex Then Continue For
        Dim As String otherChord = tiko_ShortcutEffectiveChord( _
            tiko_NativeShortcuts(otherIndex) _
        )
        If otherChord <> "" AndAlso _
           tiko_ShortcutChordsEqual(shortcutText, otherChord) <> 0 Then
            tiko_ShortcutDialogSetStatus(dialogData, _
                "Conflict: " & tiko_NativeShortcuts(otherIndex).description & _
                " also uses " & tiko_ShortcutDisplayChord(shortcutText) & ".")
            Exit Sub
        End If
    Next otherIndex
    tiko_ShortcutDialogSetStatus(dialogData, "No shortcut conflict.")

End Sub


Private Sub tiko_ShortcutDialogCancel(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_ShortcutDialogRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then
        With *Cast(TikoKeyboardShortcutsDialogData Ptr, root->data)
            .result = -1
            .capture_index = -1
        End With
    End If

End Sub


Private Sub tiko_ShortcutDialogSave(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_ShortcutDialogRoot(w)
    If root <> 0 AndAlso root->data <> 0 Then
        With *Cast(TikoKeyboardShortcutsDialogData Ptr, root->data)
            .result = 1
            .capture_index = -1
        End With
    End If

End Sub


Private Sub tiko_ShortcutDialogModify(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_ShortcutDialogRoot(w)
    Dim As TikoKeyboardShortcutsDialogData Ptr dialogData
    Dim As Integer selectedIndex

    If root = 0 OrElse root->data = 0 Then Exit Sub
    dialogData = Cast(TikoKeyboardShortcutsDialogData Ptr, root->data)
    selectedIndex = listbox_GetSelectedIndex(dialogData->listWidget)
    If selectedIndex < 0 OrElse selectedIndex >= tiko_NativeShortcutCount Then _
        Exit Sub
    dialogData->capture_index = selectedIndex
    tiko_ShortcutDialogSetStatus(dialogData, _
        "Press the new key combination. Escape cancels key capture.")
    gui_SetFocus(0)

End Sub


Private Sub tiko_ShortcutDialogClear(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_ShortcutDialogRoot(w)
    Dim As TikoKeyboardShortcutsDialogData Ptr dialogData
    Dim As Integer selectedIndex

    If root = 0 OrElse root->data = 0 Then Exit Sub
    dialogData = Cast(TikoKeyboardShortcutsDialogData Ptr, root->data)
    selectedIndex = listbox_GetSelectedIndex(dialogData->listWidget)
    If selectedIndex < 0 OrElse selectedIndex >= tiko_NativeShortcutCount Then _
        Exit Sub
    dialogData->capture_index = -1
    tiko_NativeShortcuts(selectedIndex).user_chord = ""
    tiko_NativeShortcuts(selectedIndex).default_disabled = 0
    tiko_ShortcutDialogRefresh(dialogData, selectedIndex)
    tiko_ShortcutDialogUpdateConflict(dialogData)

End Sub


Private Sub tiko_ShortcutDialogDisable(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_ShortcutDialogRoot(w)
    Dim As TikoKeyboardShortcutsDialogData Ptr dialogData
    Dim As Integer selectedIndex

    If root = 0 OrElse root->data = 0 Then Exit Sub
    dialogData = Cast(TikoKeyboardShortcutsDialogData Ptr, root->data)
    selectedIndex = listbox_GetSelectedIndex(dialogData->listWidget)
    If selectedIndex < 0 OrElse selectedIndex >= tiko_NativeShortcutCount Then _
        Exit Sub
    dialogData->capture_index = -1
    tiko_NativeShortcuts(selectedIndex).user_chord = ""
    tiko_NativeShortcuts(selectedIndex).default_disabled = -1
    tiko_ShortcutDialogRefresh(dialogData, selectedIndex)
    tiko_ShortcutDialogUpdateConflict(dialogData)

End Sub


Private Sub tiko_ShortcutDialogReset(ByVal w As Widget Ptr)

    Dim As Widget Ptr root = tiko_ShortcutDialogRoot(w)
    Dim As TikoKeyboardShortcutsDialogData Ptr dialogData
    If root = 0 OrElse root->data = 0 Then Exit Sub
    dialogData = Cast(TikoKeyboardShortcutsDialogData Ptr, root->data)
    tiko_ResetNativeShortcuts
    dialogData->capture_index = -1
    tiko_ShortcutDialogRefresh(dialogData, 0)
    tiko_ShortcutDialogSetStatus(dialogData, _
        "All application shortcuts restored to their defaults.")

End Sub


Private Function tiko_ShortcutDialogCreate() As Widget Ptr

    Dim As Integer dialogHeight = 464
    Dim As Integer dialogWidth = 640
    Dim As Integer screenHeight
    Dim As Integer screenWidth
    Dim As Widget Ptr childWidget
    Dim As Widget Ptr root = New Widget
    Dim As TikoKeyboardShortcutsDialogData Ptr dialogData = _
        New TikoKeyboardShortcutsDialogData

    If root = 0 OrElse dialogData = 0 Then
        If root <> 0 Then Delete root
        If dialogData <> 0 Then Delete dialogData
        Return 0
    End If
    If tiko_NativeShortcutCount = 0 Then tiko_ResetNativeShortcuts

    backend_GetSize screenWidth, screenHeight
    If dialogWidth > screenWidth - 16 Then dialogWidth = screenWidth - 16
    If dialogHeight > screenHeight - 16 Then dialogHeight = screenHeight - 16
    If dialogWidth < 440 Then dialogWidth = 440
    If dialogHeight < 300 Then dialogHeight = 300

    root->name = "tiko_keyboard_shortcuts_root"
    root->x = (screenWidth - dialogWidth) \ 2
    root->y = (screenHeight - dialogHeight) \ 2
    root->w = dialogWidth
    root->h = dialogHeight
    root->visible = -1
    root->enabled = -1
    root->data = dialogData
    root->destroy = @tiko_ShortcutDialogDestroy
    dialogData->result = 0
    dialogData->capture_index = -1
    For shortcutIndex As Integer = 0 To TIKO_NATIVE_SHORTCUT_CAPACITY - 1
        dialogData->savedShortcuts(shortcutIndex) = _
            tiko_NativeShortcuts(shortcutIndex)
    Next shortcutIndex

    gui_AddWidget(root)
    dialogData->windowWidget = tiko_CreateDialogWindow( _
        "tiko_keyboard_shortcuts_window", _
        tiko_TranslateUI("Keyboard Shortcuts"), _
        0, 0, dialogWidth, dialogHeight _
    )
    If dialogData->windowWidget = 0 Then Goto create_failed
    subwindow_SetCloseHandler( _
        dialogData->windowWidget, @tiko_ShortcutDialogCancel _
    )
    gui_AddGeneratedWidget(dialogData->windowWidget)
    gui_SetParent(dialogData->windowWidget, root)

    dialogData->listWidget = listbox_Create( _
        "tiko_keyboard_shortcuts_list", 14, 32, dialogWidth - 28, _
        dialogHeight - 114 _
    )
    If dialogData->listWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(dialogData->listWidget)
    gui_SetParent(dialogData->listWidget, dialogData->windowWidget)
    listbox_SetColumn(dialogData->listWidget, 0, "Category", 72)
    listbox_SetColumn(dialogData->listWidget, 1, "Description", dialogWidth - 360)
    listbox_SetColumn(dialogData->listWidget, 2, "Default Keys", 120)
    listbox_SetColumn(dialogData->listWidget, 3, "User Keys", 124)

    dialogData->statusLabel = label_Create( _
        "tiko_keyboard_shortcuts_status", "", 16, dialogHeight - 74, _
        RGB(0, 0, 0) _
    )
    If dialogData->statusLabel = 0 Then Goto create_failed
    gui_AddGeneratedWidget(dialogData->statusLabel)
    gui_SetParent(dialogData->statusLabel, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_keyboard_shortcuts_modify", tiko_TranslateUI("Modify..."), _
        16, dialogHeight - 42, 94, 28, @tiko_ShortcutDialogModify _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_keyboard_shortcuts_clear", tiko_TranslateUI("Clear"), _
        118, dialogHeight - 42, 74, 28, @tiko_ShortcutDialogClear _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_keyboard_shortcuts_disable", _
        tiko_TranslateUI("Disable Default"), _
        200, dialogHeight - 42, 122, 28, @tiko_ShortcutDialogDisable _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_keyboard_shortcuts_reset", tiko_TranslateUI("Reset All"), _
        330, dialogHeight - 42, 88, 28, @tiko_ShortcutDialogReset _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_keyboard_shortcuts_save", tiko_TranslateUI("Close"), _
        dialogWidth - 188, dialogHeight - 42, 78, 28, _
        @tiko_ShortcutDialogSave _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    childWidget = button_Create( _
        "tiko_keyboard_shortcuts_cancel", tiko_TranslateUI("Cancel"), _
        dialogWidth - 100, dialogHeight - 42, 84, 28, _
        @tiko_ShortcutDialogCancel _
    )
    If childWidget = 0 Then Goto create_failed
    gui_AddGeneratedWidget(childWidget)
    gui_SetParent(childWidget, dialogData->windowWidget)

    button_SetDefault(gui_FindWidget("tiko_keyboard_shortcuts_save"), -1)
    tiko_ShortcutDialogRefresh(dialogData, 0)
    gui_SetFocus(dialogData->listWidget)
    gui_SetCancelAction(gui_FindWidget("tiko_keyboard_shortcuts_cancel"), -1)
    gui_SetModalRoot(root)
    gui_BringToFront(root)
    Return root

create_failed:
    gui_RemoveWidget(root->name)
    Return 0

End Function


Sub tiko_OpenKeyboardShortcuts()

    If tiko_ActiveDialog <> 0 Then Return
    tiko_ActiveDialog = tiko_ShortcutDialogCreate()
    If tiko_ActiveDialog = 0 Then
        tiko_SetStatus("Could not open Keyboard Shortcuts")
        Return
    End If
    tiko_ActiveDialogKind = TIKO_DIALOG_KEYBOARD_SHORTCUTS

End Sub


Function tiko_KeyboardShortcutsDialogGetResult( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return -1
    Return Cast(TikoKeyboardShortcutsDialogData Ptr, dialogRoot->data)->result

End Function


Function tiko_KeyboardShortcutsDialogCommit( _
    ByVal dialogRoot As Widget Ptr _
) As Integer

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Return 0
    tiko_SaveNativeSettings
    Return -1

End Function


Sub tiko_KeyboardShortcutsDialogCancel(ByVal dialogRoot As Widget Ptr)

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Exit Sub
    With *Cast(TikoKeyboardShortcutsDialogData Ptr, dialogRoot->data)
        For shortcutIndex As Integer = 0 To TIKO_NATIVE_SHORTCUT_CAPACITY - 1
            tiko_NativeShortcuts(shortcutIndex) = _
                .savedShortcuts(shortcutIndex)
        Next shortcutIndex
        .capture_index = -1
    End With

End Sub


Sub tiko_KeyboardShortcutsDialogUpdate(ByVal dialogRoot As Widget Ptr)

    Dim As TikoKeyboardShortcutsDialogData Ptr dialogData
    Dim As Integer selectedIndex

    If dialogRoot = 0 OrElse dialogRoot->data = 0 Then Exit Sub
    dialogData = Cast(TikoKeyboardShortcutsDialogData Ptr, dialogRoot->data)
    If dialogData->capture_index >= 0 Then
        selectedIndex = listbox_GetSelectedIndex(dialogData->listWidget)
        If selectedIndex >= 0 AndAlso _
           selectedIndex < tiko_NativeShortcutCount Then
            dialogData->capture_index = selectedIndex
        End If
    End If
    tiko_ShortcutDialogUpdateConflict(dialogData)

End Sub


Private Function tiko_ProcessShortcutCapture() As Integer

    Dim As TikoKeyboardShortcutsDialogData Ptr dialogData

    If tiko_ActiveDialog = 0 OrElse tiko_ActiveDialog->data = 0 Then Return 0
    dialogData = Cast(TikoKeyboardShortcutsDialogData Ptr, tiko_ActiveDialog->data)
    If dialogData->capture_index < 0 OrElse _
       dialogData->capture_index >= tiko_NativeShortcutCount Then
        If input_KeyPressEvent(FB.SC_ESCAPE) <> 0 Then
            dialogData->result = -1
            Return -1
        End If
        Return 0
    End If

    For keyCode As Integer = 0 To 511
        If tiko_KeyJustPressed(keyCode) = 0 Then Continue For
        If keyCode = FB.SC_CONTROL OrElse keyCode = FB.SC_ALT OrElse _
           keyCode = FB.SC_LSHIFT OrElse keyCode = FB.SC_RSHIFT Then _
            Continue For
        If keyCode = FB.SC_ESCAPE Then
            dialogData->capture_index = -1
            tiko_ShortcutDialogSetStatus(dialogData, "Shortcut capture canceled.")
            gui_SetFocus(dialogData->listWidget)
            Return -1
        End If

        Dim As String keyName = tiko_ShortcutKeyName(keyCode)
        If keyName = "" Then
            tiko_ShortcutDialogSetStatus(dialogData, _
                "That key is not supported by the native shortcut editor.")
            Return -1
        End If
        Dim As Integer modifierFlags = tiko_ShortcutModifierState()
        If (modifierFlags And INPUT_MODIFIER_ALT) <> 0 AndAlso _
           (keyCode = FB.SC_F OrElse keyCode = FB.SC_E OrElse _
            keyCode = FB.SC_S OrElse keyCode = FB.SC_V OrElse _
            keyCode = FB.SC_P OrElse keyCode = FB.SC_C OrElse _
            keyCode = FB.SC_D OrElse keyCode = FB.SC_H) Then
            tiko_ShortcutDialogSetStatus(dialogData, _
                "Alt plus a menu letter is reserved for the menu bar.")
            Return -1
        End If
        tiko_NativeShortcuts(dialogData->capture_index).user_chord = _
            tiko_FormatShortcutChord(keyCode, modifierFlags)
        tiko_NativeShortcuts(dialogData->capture_index).default_disabled = 0
        dialogData->capture_index = -1
        tiko_ShortcutDialogRefresh( _
            dialogData, listbox_GetSelectedIndex(dialogData->listWidget) _
        )
        tiko_ShortcutDialogUpdateConflict(dialogData)
        gui_SetFocus(dialogData->listWidget)
        Return -1
    Next keyCode

    Return 0

End Function


Function tiko_ProcessShortcutInput() As Integer

    Dim As Integer currentModifiers
    Dim As Integer heldModifiers

    If tiko_ActiveDialogKind = TIKO_DIALOG_KEYBOARD_SHORTCUTS Then
        Return tiko_ProcessShortcutCapture()
    End If
    If tiko_PendingShortcutAction <> TIKO_ACTION_NONE Then
        Dim As Integer pendingAction = tiko_PendingShortcutAction
        tiko_PendingShortcutAction = TIKO_ACTION_NONE
        tiko_ExecuteMenuAction(pendingAction, "")
        Return -1
    End If
    If gui_IsModalOpen() <> 0 Then Return 0

    heldModifiers = tiko_ShortcutModifierState()
    For keyCode As Integer = 0 To 511
        If keyCode = FB.SC_CONTROL OrElse keyCode = FB.SC_ALT OrElse _
           keyCode = FB.SC_LSHIFT OrElse keyCode = FB.SC_RSHIFT Then _
            Continue For
        If tiko_KeyJustPressed(keyCode) = 0 Then Continue For
        currentModifiers = tiko_ShortcutModifiersForKey(keyCode, heldModifiers)

        For shortcutIndex As Integer = 0 To tiko_NativeShortcutCount - 1
            Dim As String shortcutText = tiko_ShortcutEffectiveChord( _
                tiko_NativeShortcuts(shortcutIndex) _
            )
            Dim As Integer bindingKey
            Dim As Integer bindingModifiers
            If shortcutText = "" OrElse tiko_ParseShortcutChord( _
                shortcutText, bindingKey, bindingModifiers _
            ) = 0 Then Continue For
            If tiko_ShortcutKeyMatches( _
                bindingKey, bindingModifiers, keyCode, currentModifiers _
            ) <> 0 Then
                tiko_ExecuteMenuAction( _
                    tiko_NativeShortcuts(shortcutIndex).action_id, "" _
                )
                Return -1
            End If
        Next shortcutIndex

        Dim As Integer buildProfileAction = _
            tiko_BuildProfileActionForKey(keyCode, currentModifiers)
        If buildProfileAction <> TIKO_ACTION_NONE Then
            tiko_ExecuteMenuAction(buildProfileAction, "")
            Return -1
        End If
    Next keyCode

    Return 0

End Function

/' end of tiko_native_shortcuts.bi '/
