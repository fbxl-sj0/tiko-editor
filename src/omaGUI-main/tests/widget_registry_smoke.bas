/'
    Project: omaGUI qualification. File: widget_registry_smoke.bas.
    Purpose: Preserve callback lifetimes and check static idle update costs.
    Responsibilities: Check callback lifetimes, safe subtree queries, inherited
    mouse-cursor styles, native-pointer mode, cached pointer-motion details,
        bounded idle registry lookups, plus explicit layout skipping for idle,
        pointer-motion, and keyboard/text frames when geometry is unchanged.
    This file intentionally does NOT contain:
        operate system input, draw a user window or save documents.
    The fixture and all registry callbacks belong to the same GUI thread.

    Targets: FreeBASIC fb dialect with the native omaGUI backend.
    Module API boundary: Standalone development checks for the behavior described above.
'/
#lang "fb"
#define OMAGUI_IMPLEMENTATION
#define OMAGUI_PORTABLE_ONLY
#define OMAGUI_PROFILE_REGISTRY
#include once "omaGUI.bi"
' -------------------------------------------------------------------------
' Test fixtures and callbacks
' -------------------------------------------------------------------------

Private Dim Shared As Integer checks, failures, replacementUpdates, siblingUpdates
Private Dim Shared As Integer idleUpdateCalls
Private Dim Shared As Integer pointerMotionUpdateCalls
Private Dim Shared As Integer pointerGeometryChanges
Private Dim Shared As Widget Ptr sibling
Private Dim Shared As String diagnostics
Private Sub require(ByVal condition As Integer, ByRef description As Const String)
    checks += 1
    If condition <> 0 Then Exit Sub
    failures += 1
    diagnostics &= "FAIL: " & description & Chr(10)
End Sub
Private Sub updateReplacement(ByVal w As Widget Ptr)
    replacementUpdates += 1
End Sub
Private Sub updateSibling(ByVal w As Widget Ptr)
    siblingUpdates += 1
End Sub
Private Sub countIdleUpdate(ByVal w As Widget Ptr)
    idleUpdateCalls += 1
End Sub
Private Sub countPointerMotionUpdate(ByVal w As Widget Ptr)
    pointerMotionUpdateCalls += 1
End Sub
Private Sub movePointerTargetOnce(ByVal w As Widget Ptr)
    If pointerGeometryChanges <> 0 Then Exit Sub
    pointerGeometryChanges = -1
    w->x += 1
End Sub
Private Function createNode(ByRef nodeName As Const String) As Widget Ptr
    Dim As Widget Ptr result = gui_CreateWidgetBase()
    If result = 0 Then End 90
    result->name = nodeName
    result->w = 10
    result->h = 10
    Return result
End Function
Private Sub replaceSelf(ByVal w As Widget Ptr)
    gui_RemoveWidgetPtr w
    Dim As Widget Ptr replacement = createNode("replacement")
    replacement->update = @updateReplacement
    gui_AddWidget replacement
End Sub
Private Sub removeSibling(ByVal w As Widget Ptr)
    If sibling = 0 Then Exit Sub
    gui_RemoveWidgetPtr sibling
    sibling = 0
End Sub
Private Sub appendSibling(ByVal w As Widget Ptr)
    w->update = 0
    Dim As Widget Ptr added = createNode("added")
    added->update = @updateReplacement
    gui_AddWidget added
End Sub

ScreenControl FB.SET_DRIVER_NAME, "null"
backend_Init 400, 240, BACKEND_DISPLAY_ENABLED
' -------------------------------------------------------------------------
' Registry lifetime and subtree dispatch
' -------------------------------------------------------------------------
gui_Init
input_ResetForTest
Dim As Widget Ptr current = createNode("self")
current->update = @replaceSelf
gui_AddWidget current
gui_UpdateAll
require replacementUpdates = 1, "replacement updates once after the restart"
require gui_FindWidget("self") = 0, "self is removed"
require gui_FindWidget("replacement") <> 0, "replacement remains registered"
gui_ResetForTest
current = createNode("first")
current->update = @removeSibling
gui_AddWidget current
sibling = createNode("sibling")
sibling->update = @updateSibling
gui_AddWidget sibling
gui_UpdateAll
require siblingUpdates = 0, "deleted sibling receives no update"
require gui_FindWidget("sibling") = 0, "deleted sibling is absent"
gui_ResetForTest
Dim As Widget Ptr tree_root = createNode("tree_root")
Dim As Widget Ptr tree_child = createNode("tree_child")
Dim As Widget Ptr tree_nested_child = createNode("tree_nested_child")
Dim As Widget Ptr tree_sibling = createNode("tree_sibling")
gui_SetParent tree_child, tree_root
gui_SetParent tree_nested_child, tree_child
gui_AddWidget tree_root
gui_AddWidget tree_child
gui_AddWidget tree_nested_child
gui_AddWidget tree_sibling
require gui_IsWidgetWithinTree(tree_root, tree_root) <> 0, _
    "a registered root belongs to its own tree"
require gui_IsWidgetWithinTree(tree_nested_child, tree_root) <> 0, _
    "nested registered widgets belong to their root tree"
require gui_IsWidgetWithinTree(tree_sibling, tree_root) = 0, _
    "a sibling is outside another root tree"
require gui_CountWidgetsInTree(tree_root) = 3, _
    "tree count includes every registered descendant"
require gui_CountWidgetsInTree(tree_sibling) = 1, _
    "leaf tree count includes its root"
gui_RemoveWidgetPtr tree_root
require gui_CountWidgetsInTree(tree_root) = 0, _
    "a removed root has no registered tree members"
require gui_IsWidgetRegistered(tree_child) = 0, _
    "tree removal unregisters descendants before their pointers are reused"
gui_ResetForTest
input_ResetForTest
idleUpdateCalls = 0
current = createNode("idle_update")
current->update = @countIdleUpdate
gui_AddWidget current
gui_UpdateAll(0)
require idleUpdateCalls = 1, _
    "the initial static-screen frame still updates widgets"
gui_UpdateAll(0)
require idleUpdateCalls = 1, _
    "an unchanged static-screen frame skips widget callbacks"
input_MockMouse 20, 20, 0
gui_UpdateAll(0)
require idleUpdateCalls = 2, _
    "pointer movement still reaches widget callbacks"
input_MockMouse 20, 20, 1
gui_UpdateAll(0)
require idleUpdateCalls = 3, _
    "a pointer press still reaches widget callbacks"
gui_UpdateAll(0)
require idleUpdateCalls = 4, _
    "a held pointer keeps repeat callbacks active"
input_MockMouse 20, 20, 0
gui_UpdateAll(0)
require idleUpdateCalls = 5, _
    "a pointer release still reaches widget callbacks"
input_MockKey FB.SC_A, -1
gui_UpdateAll(0)
require idleUpdateCalls = 6, _
    "a key press still reaches widget callbacks"
gui_UpdateAll(0)
require idleUpdateCalls = 7, _
    "a held key keeps repeat callbacks active"
input_MockKey FB.SC_A, 0
gui_UpdateAll(0)
require idleUpdateCalls = 8, _
    "a key release still reaches widget callbacks"
input_MockTouchCount 1
input_MockTouch 0, 20, 20, 1
gui_UpdateAll(0)
require idleUpdateCalls = 9, _
    "a new touch contact still reaches widget callbacks"
gui_UpdateAll(0)
require idleUpdateCalls = 10, _
    "a held touch contact keeps widget callbacks active"
input_MockTouchCount 0
gui_UpdateAll(0)
require idleUpdateCalls = 11, _
    "a touch release still reaches widget callbacks"
gui_UpdateAll()
require idleUpdateCalls = 12, _
    "default updates preserve callbacks on an idle frame"
input_ResetForTest
gui_ResetForTest
replacementUpdates = 0
current = createNode("append")
current->update = @appendSibling
gui_AddWidget current
gui_UpdateAll
require replacementUpdates = 0, "new sibling waits for its first layout"
require gui_FindWidget("added") <> 0, "appended sibling is registered"
gui_UpdateAll
require replacementUpdates = 1, "new sibling updates on the following frame"
gui_ResetForTest
' -------------------------------------------------------------------------
' Pointer hit testing and inherited cursor state
' -------------------------------------------------------------------------
Dim As Widget Ptr cursor_root = createNode("cursor_root")
Dim As Widget Ptr cursor_child = createNode("cursor_child")
Dim As Widget Ptr cursor_sibling = createNode("cursor_sibling")
cursor_root->x = 50: cursor_root->y = 50
cursor_root->w = 40: cursor_root->h = 40
cursor_child->x = 5: cursor_child->y = 5
cursor_sibling->x = 25: cursor_sibling->y = 25
gui_SetParent cursor_child, cursor_root
gui_SetParent cursor_sibling, cursor_root
gui_AddWidget cursor_root
gui_AddWidget cursor_child
gui_AddWidget cursor_sibling
require gui_SetWidgetMouseCursorStyle( _
    cursor_root, GUI_MOUSE_CURSOR_HOURGLASS) <> 0, _
    "registered roots accept a VBDOS cursor style"
cursor_child->update = @updateSibling
Dim As String pointer_details_name
Dim As Integer pointer_details_cursor
gui_ProfileLayoutResolves = 0
gui_GetPointerDetailsAt _
    56, 56, pointer_details_name, pointer_details_cursor, 0
require(pointer_details_name = "cursor_child" AndAlso _
        pointer_details_cursor = GUI_MOUSE_CURSOR_HOURGLASS, _
    "combined pointer lookup returns the topmost target and inherited cursor")
require(gui_ProfileLayoutResolves = 1, _
    "combined pointer lookup resolves layout once")
gui_ProfileLayoutResolves = 0
gui_GetPointerDetailsAt _
    56, 56, pointer_details_name, pointer_details_cursor, -1
require(gui_ProfileLayoutResolves = 0, _
    "combined pointer lookup can reuse caller-resolved layout")
require gui_MouseCursorStyleCount = 1, _
    "non-default cursor count tracks widgets that need shape lookup"
require gui_GetMouseCursorStyleAt(56, 56) = GUI_MOUSE_CURSOR_HOURGLASS, _
    "children inherit a cursor style from their parent"
require gui_SetSoftwareMouseCursorEnabled(0) <> 0, _
    "applications can select the native host pointer"
require gui_GetMouseCursorStyleAt(56, 56) = GUI_MOUSE_CURSOR_DEFAULT, _
    "native-pointer mode avoids resolving software cursor styles"
gui_GetPointerDetailsAt _
    56, 56, pointer_details_name, pointer_details_cursor, -1
require pointer_details_name = "cursor_child" AndAlso _
    pointer_details_cursor = GUI_MOUSE_CURSOR_DEFAULT, _
    "native-pointer mode preserves the topmost pointer target"
input_ResetForTest
input_MockMouse 56, 56, 0
gui_UpdateAll 0, -1
gui_ProfilePointerTargetSearches = 0
input_MockMouse 57, 56, 0
gui_UpdateAll 0, -1
require gui_GetLastUpdatePointerDetails( _
    pointer_details_name, pointer_details_cursor _
) <> 0 AndAlso pointer_details_name = "cursor_child" AndAlso _
    pointer_details_cursor = GUI_MOUSE_CURSOR_DEFAULT, _
    "cached native-pointer details preserve hover without style lookup"
require gui_ProfilePointerTargetSearches = 1, _
    "native-pointer motion still resolves its interactive target once"
require gui_SetSoftwareMouseCursorEnabled(-1) <> 0 AndAlso _
    gui_GetMouseCursorStyleAt(56, 56) = GUI_MOUSE_CURSOR_HOURGLASS, _
    "custom cursor behavior resumes when re-enabled"
require gui_SetWidgetMouseCursorStyle( _
    cursor_child, GUI_MOUSE_CURSOR_CROSS) <> 0 AndAlso _
    gui_GetMouseCursorStyleAt(56, 56) = GUI_MOUSE_CURSOR_CROSS AndAlso _
    gui_MouseCursorStyleCount = 2, _
    "a child cursor style overrides its parent"
require gui_SetWidgetMouseCursorStyle( _
    cursor_child, GUI_MOUSE_CURSOR_DEFAULT) <> 0 AndAlso _
    gui_GetMouseCursorStyleAt(56, 56) = GUI_MOUSE_CURSOR_DEFAULT AndAlso _
    gui_MouseCursorStyleCount = 1, _
    "explicit default style stops inheritance"
require gui_SetWidgetMouseCursorStyle( _
    cursor_child, GUI_MOUSE_CURSOR_INHERIT) <> 0 AndAlso _
    gui_GetMouseCursorStyleAt(56, 56) = GUI_MOUSE_CURSOR_HOURGLASS, _
    "inherit style can be restored without rebuilding the widget"
require gui_SetWidgetMouseCursorStyle( _
    cursor_sibling, GUI_MOUSE_CURSOR_SIZE_NS) <> 0 AndAlso _
    gui_GetMouseCursorStyleAt(76, 76) = GUI_MOUSE_CURSOR_SIZE_NS AndAlso _
    gui_MouseCursorStyleCount = 2, _
    "topmost controls can expose resize cursor styles"
require gui_SetMouseCursorOverride(GUI_MOUSE_CURSOR_ARROW_QUESTION) <> 0 AndAlso _
    gui_GetMouseCursorStyleAt(56, 56) = GUI_MOUSE_CURSOR_ARROW_QUESTION AndAlso _
    gui_GetMouseCursorStyleAt(76, 76) = GUI_MOUSE_CURSOR_ARROW_QUESTION, _
    "application override precedes both inherited and explicit widget styles"
require cursor_sibling->mouse_cursor_style = GUI_MOUSE_CURSOR_SIZE_NS AndAlso _
    gui_MouseCursorStyleCount = 2, "override preserves stored styles and positive-style count"
require gui_SetMouseCursorOverride(-2) = 0 AndAlso _
    gui_SetMouseCursorOverride(16) = 0 AndAlso _
    gui_GetMouseCursorOverride() = GUI_MOUSE_CURSOR_ARROW_QUESTION, _
    "invalid override preserves the previous request"
gui_GetPointerDetailsAt 56, 56, pointer_details_name, pointer_details_cursor, -1
require pointer_details_name = "cursor_child" AndAlso _
    pointer_details_cursor = GUI_MOUSE_CURSOR_ARROW_QUESTION, "combined details use application override"
input_MockMouse 56, 56, 0
gui_UpdateAll 0, -1
input_MockMouse 57, 56, 0
gui_UpdateAll 0, -1
require gui_GetLastUpdatePointerDetails(pointer_details_name, pointer_details_cursor) <> 0 AndAlso _
    pointer_details_cursor = GUI_MOUSE_CURSOR_ARROW_QUESTION, "cached details use application override"
require gui_SetMouseCursorOverride(GUI_MOUSE_CURSOR_HOURGLASS) <> 0 AndAlso _
    gui_GetLastUpdatePointerDetails(pointer_details_name, pointer_details_cursor) = 0, _
    "override changes invalidate the pointer snapshot"
require gui_SetSoftwareMouseCursorEnabled(0) <> 0 AndAlso _
    gui_GetMouseCursorStyleAt(56, 56) = GUI_MOUSE_CURSOR_DEFAULT, _
    "host-pointer mode retains priority over software override"
require gui_SetSoftwareMouseCursorEnabled(-1) <> 0 AndAlso _
    gui_GetMouseCursorStyleAt(56, 56) = GUI_MOUSE_CURSOR_HOURGLASS, _
    "re-enabling software drawing retains the override"
require gui_SetMouseCursorOverride(GUI_MOUSE_CURSOR_DEFAULT) <> 0 AndAlso _
    gui_GetMouseCursorStyleAt(56, 56) = GUI_MOUSE_CURSOR_DEFAULT, "explicit default override suppresses widget cursors"
require gui_GetMouseCursorStyleAt(-1, -1) = GUI_MOUSE_CURSOR_DEFAULT, "outside pointer coordinates retain default"
require gui_SetMouseCursorOverride(GUI_MOUSE_CURSOR_INHERIT) <> 0 AndAlso _
    gui_GetMouseCursorStyleAt(56, 56) = GUI_MOUSE_CURSOR_HOURGLASS AndAlso _
    gui_GetMouseCursorStyleAt(76, 76) = GUI_MOUSE_CURSOR_SIZE_NS, _
    "clearing the override restores individual styles"
cursor_sibling->enabled = 0
gui_RefreshLayout
require gui_GetMouseCursorStyleAt(76, 76) = GUI_MOUSE_CURSOR_SIZE_NS, _
    "disabled visible controls retain their configured cursor"
require gui_SetWidgetMouseCursorStyle(cursor_root, 16) = 0, _
    "cursor style values above the VBDOS range are rejected"
Dim As Widget Ptr unregistered_cursor = createNode("unregistered_cursor")
require gui_SetWidgetMouseCursorStyle( _
    unregistered_cursor, GUI_MOUSE_CURSOR_ARROW) = 0, _
    "cursor styles cannot be assigned through an unregistered pointer"
Delete unregistered_cursor
backend_Clear(RGB(35, 45, 55))
For cursor_style As Integer = GUI_MOUSE_CURSOR_ARROW To GUI_MOUSE_CURSOR_SIZE_ALL_ALT
    gui_DrawMouseCursor 10, 10, cursor_style
Next cursor_style
input_MockMouse 56, 56, 0
gui_UpdateAll
gui_RenderAll

input_ResetForTest
gui_CancelInput 0
input_MockMouse 56, 56, 0
gui_UpdateAll 0, -1
gui_ProfilePointerTargetSearches = 0
gui_ProfileLayoutResolves = 0
gui_ProfilePointerDetailsCacheFrames = 0
gui_ProfilePointerDetailsInvalidations = 0
input_MockMouse 57, 56, 0
gui_UpdateAll 0, -1
Dim As String cached_pointer_name
Dim As Integer cached_pointer_cursor
Dim As Integer cached_pointer_valid
require gui_ProfilePointerTargetSearches = 1, _
    "pure pointer motion resolves pointer and cursor targets in one search"
cached_pointer_valid = gui_GetLastUpdatePointerDetails( _
    cached_pointer_name, cached_pointer_cursor _
)
require cached_pointer_valid <> 0 AndAlso _
    cached_pointer_name = "cursor_child" AndAlso _
    cached_pointer_cursor = GUI_MOUSE_CURSOR_HOURGLASS, _
    "cached pointer details match the combined lookup"
require gui_ProfilePointerTargetSearches = 1, _
    "cached pointer detail reads do not repeat the hit test"
gui_GetPointerDetailsAt _
    57, 56, pointer_details_name, pointer_details_cursor, -1
require cached_pointer_name = pointer_details_name AndAlso _
    cached_pointer_cursor = pointer_details_cursor, _
    "cached details preserve pointer name and inherited cursor"

input_ResetForTest
gui_CancelInput 0
input_MockMouse 57, 56, 0
gui_UpdateAll 0, -1
pointerGeometryChanges = 0
cursor_child->update = @movePointerTargetOnce
input_MockMouse 58, 56, 0
gui_UpdateAll 0, -1
require gui_GetLastUpdatePointerDetails( _
    cached_pointer_name, cached_pointer_cursor _
) = 0, "geometry changes invalidate cached pointer details"

gui_ResetForTest
current = createNode("pointer_replace")
current->x = 55: current->y = 55
gui_AddWidget current
input_ResetForTest
input_MockMouse 56, 56, 0
gui_UpdateAll 0, -1
current->update = @replaceSelf
input_MockMouse 57, 56, 0
gui_UpdateAll 0, -1
require gui_GetLastUpdatePointerDetails( _
    cached_pointer_name, cached_pointer_cursor _
) = 0, "registry changes invalidate cached pointer details"
gui_ResetForTest

' -------------------------------------------------------------------------
' Idle update and layout-skip profiling
' -------------------------------------------------------------------------
gui_ResetForTest
require gui_MouseCursorStyleCount = 0, _
    "removing a tree clears its active cursor-style count"
For index As Integer = 1 To 256
    current = createNode("idle_" & Str(index))
    current->visible = 0
    gui_AddWidget current
Next index
current = createNode("pointer_motion_target")
current->x = 50
current->y = 50
current->w = 24
current->h = 24
current->update = @countPointerMotionUpdate
gui_AddWidget current
gui_ProfileRegistryLookups = 0
gui_ProfileLayoutResolves = 0
Dim As Double started = Timer
For frame As Integer = 1 To 100
    gui_UpdateAll
Next frame
Dim As Double elapsed = Timer - started
If elapsed < -43200 Then elapsed += 86400
Dim As ULongInt lookups = gui_ProfileRegistryLookups
Dim As ULongInt defaultLayoutResolves = gui_ProfileLayoutResolves
require(defaultLayoutResolves = 100, _
    "default updates continue resolving layout on every frame")

gui_ProfileLayoutResolves = 0
Dim As Double skippedLayoutStarted = Timer
For frame As Integer = 1 To 100
    gui_UpdateAll 0, -1
Next frame
Dim As Double skippedLayoutElapsed = Timer - skippedLayoutStarted
If skippedLayoutElapsed < -43200 Then skippedLayoutElapsed += 86400
Dim As ULongInt idleLayoutResolves = gui_ProfileLayoutResolves
require(idleLayoutResolves = 0, _
    "static idle updates skip the unchanged layout walk")

' A viewport change must still resolve geometry even when the caller enables
' idle skipping. Restore a stale viewport size to exercise this path while
' the application and GUI manager share one native viewport sample.
gui_ProfileViewportSamples = 0
gui_SetViewportSize 401, 241
gui_PrepareUpdateFrame
gui_ProfileLayoutResolves = 0
gui_UpdateAll 0, -1, -1
Dim As ULongInt resizeLayoutResolves = gui_ProfileLayoutResolves
Dim As ULongInt resizeViewportSamples = gui_ProfileViewportSamples
require(resizeLayoutResolves = 1, _
    "a viewport change still resolves layout on an otherwise idle frame")
require(resizeViewportSamples = 1, _
    "prepared resize frames sample the backend viewport only once")

' An unchanged prepared viewport retains the static idle-layout shortcut.
gui_ProfileViewportSamples = 0
gui_PrepareUpdateFrame
gui_ProfileLayoutResolves = 0
gui_UpdateAll 0, -1, -1
Dim As ULongInt idlePreparedViewportSamples = gui_ProfileViewportSamples
require(idlePreparedViewportSamples = 1, _
    "prepared idle frames reuse one backend viewport sample")
require(gui_ProfileLayoutResolves = 0, _
    "prepared unchanged idle frames still skip layout resolution")

' Existing callers retain the default live viewport sample.
gui_ProfileViewportSamples = 0
gui_UpdateAll 0, -1
Dim As ULongInt defaultViewportSamples = gui_ProfileViewportSamples
require(defaultViewportSamples = 1, _
    "ordinary updates continue sampling the live backend viewport")

' A static caller may skip the initial layout walk on pure pointer motion.
' The viewport change must still resolve, pointer hit testing and widget updates
' must still run, and button transitions must keep the ordinary layout path.
gui_SetViewportSize 401, 241
input_MockMouse 58, 56, 0
gui_PrepareUpdateFrame
gui_ProfileLayoutResolves = 0
gui_UpdateAll 0, -1, -1, -1
require(gui_ProfileLayoutResolves = 1, _
    "pointer-motion layout skipping still resolves a changed viewport")

gui_ProfileLayoutResolves = 0
input_MockMouse 59, 56, 0
gui_PrepareUpdateFrame
pointerMotionUpdateCalls = 0
gui_UpdateAll 0, -1, -1, -1
Dim As ULongInt skippedPointerMotionLayoutResolves = gui_ProfileLayoutResolves
require(skippedPointerMotionLayoutResolves = 0, _
    "opted-in pointer motion skips the unchanged initial layout walk")
require(pointerMotionUpdateCalls > 0, _
    "opted-in pointer motion still dispatches widget updates")
require(gui_GetLastUpdatePointerDetails( _
    cached_pointer_name, cached_pointer_cursor _
) <> 0 AndAlso cached_pointer_name = "pointer_motion_target", _
    "opted-in pointer motion still resolves the target from current geometry")

' Default callers retain the normal layout path.
gui_ProfileLayoutResolves = 0
input_MockMouse 60, 56, 0
gui_UpdateAll 0, -1
Dim As ULongInt pointerLayoutResolves = gui_ProfileLayoutResolves
require(pointerLayoutResolves = 1, _
    "default pointer updates still resolve layout")

' A held-button motion can use the opt-in layout snapshot. Press and release
' transitions remain on the normal path, and widget callbacks still run.
gui_ProfileLayoutResolves = 0
input_MockMouse 60, 56, 1
gui_UpdateAll 0, -1, -1, -1
require(gui_ProfileLayoutResolves >= 1, _
    "button transitions retain the initial layout resolve")
gui_ProfileLayoutResolves = 0
pointerMotionUpdateCalls = 0
input_MockMouse 61, 56, 1
gui_UpdateAll 0, -1, -1, -1
require(gui_ProfileLayoutResolves = 0, _
    "held-button pointer motion skips unchanged layout")
require(pointerMotionUpdateCalls > 0, _
    "held-button pointer motion still updates the captured widget")
gui_ProfileLayoutResolves = 0
input_MockMouse 61, 56, 0
gui_UpdateAll 0, -1, -1, -1
require(gui_ProfileLayoutResolves >= 1, _
    "button release retains the initial layout resolve")

' Callback geometry changes still trigger the ordinary post-update resolve.
gui_ProfileLayoutResolves = 0
pointerGeometryChanges = 0
current->update = @movePointerTargetOnce
input_MockMouse 62, 56, 0
gui_UpdateAll 0, -1, -1, -1
require(pointerGeometryChanges <> 0 AndAlso gui_ProfileLayoutResolves = 1, _
    "a pointer callback that changes geometry triggers a layout resolve")

' An opted-in static editor may skip layout for keyboard input when its
' application has already confirmed that the viewport and editor context match.
input_ResetForTest
input_MockKey FB.SC_A, -1
gui_ProfileLayoutResolves = 0
gui_UpdateAll 0, -1
require(gui_ProfileLayoutResolves >= 1, _
    "the ordinary keyboard update still resolves layout")

input_ResetForTest
' Establish a sample before asserting an unchanged-frame optimization.
input_Update
input_MockKey FB.SC_A, -1
gui_ProfileLayoutResolves = 0
gui_UpdateAllWithKeyboardLayoutSkip 0, -1, -1, -1, -1
require(gui_ProfileLayoutResolves = 0, _
    "the opted-in keyboard update skips unchanged layout")
input_ResetForTest

' -------------------------------------------------------------------------
' Result checks and teardown
' -------------------------------------------------------------------------
#Ifdef REGISTRY_REFERENCE
require lookups >= 25600, "original idle path scans every widget"
#Else
require lookups = 0, "unchanged idle registry needs no lifetime scan"
#EndIf
gui_ResetForTest
require gui_GetMouseCursorOverride() = GUI_MOUSE_CURSOR_INHERIT, "reset clears application override"
require gui_SetMouseCursorOverride(GUI_MOUSE_CURSOR_HOURGLASS) <> 0 AndAlso _
    gui_GetMouseCursorStyleAt(20, 20) = GUI_MOUSE_CURSOR_HOURGLASS, _
    "override also applies to empty application desktop"
gui_ResetForTest
backend_Exit
Print diagnostics;
Print "REGISTRY_EPOCH_CHECKS;"; checks; ";"; failures
Print "REGISTRY_EPOCH_LOOKUPS;"; lookups
Print "REGISTRY_EPOCH_SECONDS;"; elapsed
Print "REGISTRY_LAYOUT_DEFAULT_PASSES;"; defaultLayoutResolves
Print "REGISTRY_LAYOUT_IDLE_PASSES;"; idleLayoutResolves
Print "REGISTRY_LAYOUT_IDLE_SECONDS;"; skippedLayoutElapsed
Print "REGISTRY_LAYOUT_RESIZE_PASSES;"; resizeLayoutResolves
Print "REGISTRY_LAYOUT_POINTER_PASSES;"; pointerLayoutResolves
Print "REGISTRY_VIEWPORT_RESIZE_SAMPLES;"; resizeViewportSamples
Print "REGISTRY_VIEWPORT_IDLE_SAMPLES;"; idlePreparedViewportSamples
Print "REGISTRY_VIEWPORT_DEFAULT_SAMPLES;"; defaultViewportSamples
If failures <> 0 Then End 1
Print "REGISTRY_EPOCH_PASS"
End 0
' end of widget_registry_smoke.bas
