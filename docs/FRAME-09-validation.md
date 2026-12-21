# FRAME-09 — Quality and release validation

Candidate state: automated checks and local Debug/Release builds passed on 2026-12-21. Owner manual acceptance has not been performed yet; an existing Frame instance was running during this session, so GUI checks were not executed to avoid interfering with it.

## Automated checks

All commands run from the repository root; all printed `... passed`:

```sh
mkdir -p build
swiftc -swift-version 6 -strict-concurrency=complete Frame/Core/Geometry/RegionGeometry.swift tests/RegionGeometryChecks.swift -o build/region-geometry-checks && ./build/region-geometry-checks
swiftc -swift-version 6 -strict-concurrency=complete Frame/Core/Export/ScreenshotFileWriter.swift tests/ScreenshotFileWriterChecks.swift -o build/screenshot-file-writer-checks && ./build/screenshot-file-writer-checks
swiftc -swift-version 6 -strict-concurrency=complete Frame/Features/Editor/Model/EditorDocument.swift tests/EditorDocumentChecks.swift -o build/editor-document-checks && ./build/editor-document-checks
swiftc -swift-version 6 -strict-concurrency=complete Frame/Core/Settings/FrameSettings.swift tests/SettingsChecks.swift -o build/settings-checks && ./build/settings-checks
swiftc -swift-version 6 -strict-concurrency=complete Frame/Core/Export/ScreenshotClipboard.swift tests/ClipboardChecks.swift -o build/clipboard-checks && ./build/clipboard-checks
```

Coverage against SPEC §26: filename generation and collision safety, coordinate conversion, Retina-scale region pixels, selection in all directions, crop clipping and output bounds, repeated crop, annotation rendering, eraser isolation from base pixels, Undo/Redo, independent editor sessions, transparency preservation during rendering and PNG export, settings defaults/persistence/migration and shortcut serialization.

Builds:

```sh
xcodebuild -project Frame.xcodeproj -scheme Frame -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath build build
xcodebuild -project Frame.xcodeproj -scheme Frame -configuration Release -destination 'platform=macOS,arch=arm64' -derivedDataPath build build
codesign --verify --strict build/Build/Products/Release/Frame.app
```

Both configurations succeeded. The Release product is at `build/Build/Products/Release/Frame.app` (local signing only; distribution signing/notarization remains deferred). Verified bundle ID `dev.dembr.frame`, version `0.1.0`, `LSUIElement` true. The only build warning is the AppIntents metadata processor noting that the app does not depend on AppIntents.

## Manual acceptance checklist

Before testing, quit any older running Frame instance via Quit Frame, then launch the same built app path throughout permission tests (local signatures can require re-approving Screen Recording after rebuilds).

### Capture basics
1. Launch: menu bar icon appears, no Dock icon, no startup window; Settings opens, closes without quitting the app, reopens the same window; Quit Frame terminates.
2. Screen Recording permission: first capture prompts or explains; denial keeps the app running with a helpful alert and Open System Settings; allowing works.
3. Capture Screen / Area / Window from menu and from global shortcuts inside another app. Area shows crosshair, no dimming, live pixel dimensions, four drag directions, mouse-up completes, Esc and empty click cancel. Window captures the frontmost normal external window with title bar, rounded corners, alpha/shadow and no desktop or overlapping windows.
4. Check capture on ordinary desktops, another Space, and a full-screen app; confirm cursor is absent, Frame windows are excluded, no continuous capture stream is running, and simultaneous capture requests do not overlap.
5. If Cmd+Shift+3 conflicts with macOS Screenshots, Shortcut Conflict… appears; changing the system shortcut manually and Retry works; Frame never changes system shortcuts.
6. Multi-display cases (including different scales and negative coordinates) behave per the stage notes.

### Editor
7. Capture twice without closing the first editor: two independent windows appear; closing one leaves the other working; memory is released after closing all.
8. Zoom: fit by default, wheel and pinch zoom, drag-to-pan when no tool is active, double-click toggles Fit/100% physical pixels, Fit button resets; dimensions and output resolution do not change.
9. Crop: drag to select, move inside selection, resize with all eight handles, pixel label matches output, clamped to image; Enter applies, Esc cancels; repeated crop and undo work; Copy/Save controls are unavailable while Crop mode is active; annotations shift correctly and are not resampled.
10. Pen: smooth lines at multiple zooms, swatch and custom color picker, width slider in source pixels, defaults red/4 px; change color and width, relaunch and confirm they persist.
11. Eraser: footprint circle follows the cursor at any zoom; erases only drawn strokes, never screenshot pixels; default 20 px and adjustable.
12. Undo and Redo (Cmd+Z / Shift+Cmd+Z) work for strokes, erases and crops; buttons disable at history ends; a new operation clears Redo.

### Copy and Save
13. Automatic copy toggle: with it on the capture is in the clipboard immediately; with it off the clipboard is untouched and no false copy-error message appears. Open Editor After Capture off leaves only the capture/copy behavior and opens no window.
14. Copy button/Cmd+C copies edited result and closes; failure leaves the editor open with an error.
15. Save/Cmd+S writes `Screenshot_dd_MM_yyyy_HH_mm.png` (with `_2`, `_3` collision suffixes) to Pictures/Screenshots or the chosen folder, copies the same image, closes, and shows the toast only when Show Save Notification is on. Unavailable directory, missing permissions and write errors keep the editor open with a clear message. Save a window capture with transparency and verify the PNG retains alpha.
16. Verify Copy and Save produce visually identical results.

### Settings and background behavior
17. Launch at Login: toggling registers/unregisters via System Settings → General → Login Items; state survives relaunch. With local development signing, a system registration error must be shown clearly without silently changing the toggle.
18. Hide Menu Bar Icon removes only the status item; shortcuts and open editors keep working; reopening Frame.app shows Settings; Show Menu Bar Icon restores it without duplicating shortcuts.
19. Shortcuts: click a row and press a new combination, Esc cancels, reset restores defaults; rejecting duplicates, keys without ⌘/⌥/⌃, and system conflicts leaves the previous shortcut registered; `⇧⌘1/2/3` labels and menu items match current bindings; relaunch preserves bindings.
20. Appearance System/Light/Dark applies immediately in Settings and editors and persists across launch. All other preferences survive restart.

### Release checks
21. Retina clarity, light/dark themes, 10–20 simultaneous editors, multi-Space/fullscreen behavior, and idle CPU/RAM on Release after warm-up meet SPEC §23 targets without ongoing background capture.
22. Copy `build/Build/Products/Release/Frame.app` into Applications (or another stable location) and run the checklist there. Distribution signing and notarization are deferred to release packaging.

Record actual results and any hardware-dependent gaps before marking FRAME-09 accepted.
