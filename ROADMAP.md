# Frame roadmap

Implementation and owner acceptance are separate gates. SPEC.md section 25 is authoritative.

| Stage | Status |
| --- | --- |
| FRAME-01 — Foundation | Accepted (2026-12-11) |
| FRAME-02 — Capture and Spaces Feasibility | Accepted (2026-12-11) |
| FRAME-03 — Global Shortcuts and Capture Modes | Core modes accepted by owner; remaining regression checks |
| FRAME-04 — Editor Foundation | Implemented candidate; owner verification pending |
| FRAME-05 — Clipboard and Export | Clipboard accepted; PNG export candidate pending macOS verification |
| FRAME-06 — Crop Tool | Implemented candidate; owner verification pending |
| FRAME-07 — Pen, Eraser and History | Implemented candidate; owner verification pending |
| FRAME-08 — Settings and Background Experience | Implemented candidate; owner verification pending |
| FRAME-09 — Quality and Release | Candidate implemented; owner acceptance pending |

## Acceptance gates

### FRAME-01 — Foundation
- Project builds and app launches.
- Menu bar icon appears; Dock icon does not.
- Settings opens; app quits correctly.
- Closing Settings leaves the app running; repeated opens reuse the same window.
- Original SPEC.md is present (commit 81f03d8).

Acceptance record (2026-12-11): Debug and Release builds succeeded on the owner's Apple Silicon Mac. Owner confirmed menu bar icon, no Dock icon, no startup window, Settings opening and version 0.1.0, window reuse, continued background operation after Settings closes, reopening Settings, Quit Frame, and no permission prompts. Implementation commit: 84bf9d3. Source review confirmed Swift 6, macOS 26 deployment target, bundle ID and stage scope. Local ad-hoc signing is for development only; distribution signing is deferred to release. No automated unit tests were needed for this UI-only stage.

### FRAME-02 — Capture and Spaces Feasibility
See [FRAME-02 validation](docs/FRAME-02-validation.md) for implementation and owner test results.
- Screenshot is displayed in the editor.
- No continuous capture stream.
- No unwanted Spaces switch on normal desktops.
- Fullscreen behavior is tested and documented.
- Technical limitations are discovered before full UI development.

### FRAME-03 — Global Shortcuts and Capture Modes
See [validation instructions](docs/FRAME-03-validation.md).

Owner confirmed Debug build with local Apple Development signing, region geometry checks, all three capture modes and the removal of the region-selection visual transition. Follow-up: crosshair was intermittently absent when entering area mode; cursor lifecycle correction pending owner verification. Remaining cases (including multi-display, detailed window alpha/shadow, and separate Release build) were not individually reported. The owner explicitly requested the clipboard slice of FRAME-05 before FRAME-04; independent editor sessions and full editor design remain pending.
- All three capture modes work.
- Area selection does not dim the screen.
- Selection border and size indicator do not appear in the screenshot.
- Mouse release completes area capture.
- Window capture preserves system-supported decoration and transparency.
- Escape cancels capture.

### FRAME-04 — Editor Foundation
Candidate implemented (2026-12-21); owner verification pending. Each capture now creates an independent editor panel with its own document, tool and history state; closing a window removes and releases that session. The editor window background uses an opaque 8 pt PNG-style transparency checkerboard adapted to light and dark appearance, with soft gray filled toolbar and crop controls and muted accent highlighting for active tools and primary actions (owner-requested). Image viewport adds wheel and pinch zoom around the image centre, drag-to-pan when no tool is active, 100% physical-pixel toggle by double-click, Fit reset, and Cmd+W/Esc close handling. Debug build succeeded. Interactive zoom, pan, multi-window and resource-release checks remain for the owner.
- Each screenshot opens independently without closing previous windows.
- Zoom preserves original resolution.
- Closing one window does not affect others.
- Closed-window resources are released.

### FRAME-05 — Clipboard and Export
Early clipboard slice: automatic PNG/TIFF pasteboard copy on successful capture, Copy button and Cmd+C copy the current original CGImage and close on success only. No editing yet; configurable auto-copy remains pending. Owner confirmed the clipboard slice works (2026-12-11); individual edge cases not separately reported.

PNG export candidate: Save and Cmd+S write original-resolution PNG, copy the same image to the clipboard and close the editor after success. Editor and Settings share the saved directory preference; default Pictures/Screenshots is created as needed. A nonactivating toast is enabled by default and can be disabled in Settings. File errors leave the editor open; an unsuccessful clipboard copy after a completed write can be retried without duplicating the file in the same folder. Filename, collision, concurrent-write and missing-directory checks passed under Swift 6 on Linux; AppKit/SwiftUI build and macOS behavior still require owner verification.

```sh
mkdir -p build
swiftc -swift-version 6 -strict-concurrency=complete Frame/Core/Export/ScreenshotFileWriter.swift tests/ScreenshotFileWriterChecks.swift -o build/screenshot-file-writer-checks
./build/screenshot-file-writer-checks
```

- Screenshot is immediately available in clipboard.
- Copy copies and closes; Save writes PNG, updates clipboard and closes.
- Existing files are never overwritten.
- Errors do not close the editor.

### FRAME-06 — Crop Tool
Candidate implemented (2026-12-21); owner verification pending. Crop selection shows dimmed surroundings, white border, eight resize handles (corners and edges), a pixel-size label matching the integral output, and supports dragging inside the selection to move it. All edits are clamped to image bounds and mapped through the current zoom/pan. Enter applies; Esc cancels. Copy and Save controls (and their shortcuts) are absent while Crop mode is active, so an unfinished selection cannot be exported implicitly. Crop applies non-destructively in original image coordinates, shifts existing annotations, updates document dimensions, keeps the editor open and is recorded in Undo history. `tests/EditorDocumentChecks.swift` covers clipping, integral output sizes, repeated crop, shifted annotations and undo. Build and checks passed; interactive handle and export checks remain for the owner.

```sh
swiftc -swift-version 6 -strict-concurrency=complete Frame/Features/Editor/Model/EditorDocument.swift tests/EditorDocumentChecks.swift -o build/editor-document-checks
./build/editor-document-checks
```

- Crop works at any zoom with exact output dimensions.
- Repeated crop and undo work.
- PNG and clipboard contain cropped image.

### FRAME-07 — Pen, Eraser and History
Candidate implemented (2026-12-21); owner verification pending. Pen uses the documented defaults (red, 4 px) and Eraser defaults to 20 px; both widths and the pen color hex persist in UserDefaults and update live for subsequent strokes. Eraser draws a footprint circle under the cursor, including while the mouse button is held during a stroke, and only clears the annotation layer, never base pixels. History now supports Cmd+Z undo and Shift+Cmd+Z redo with disabled buttons at history ends; a new operation clears redo. Copy and Save both call the same `EditorDocument.renderedImage()`. `tests/EditorDocumentChecks.swift` now also covers redo, redo clearing on a new operation and eraser isolation. Interactive smoothness, zoom drawing accuracy and visual parity checks remain for the owner.
- Drawing is smooth and precise.
- Eraser affects annotations only.
- Undo and redo work.
- Crop does not distort strokes.
- Copy and Save render visually identical output.

### FRAME-08 — Settings and Background Experience
Candidate implemented (2026-12-21); owner verification pending. Settings now has General (Launch at Login via `SMAppService.mainApp`, Show Menu Bar Icon, Automatically Copy Screenshot, Open Editor After Capture), Saving (Save Location, PNG format row, Show Save Notification), Shortcuts (record with click + key combination, Esc cancels, reset per action; duplicate and registration failures leave the previous shortcut active and show an inline message), Appearance (System/Light/Dark applied immediately app-wide) and About. Preferences use one typed `FrameSettings` store with registered defaults and a versioned `SettingsSchema` migration hook; `tests/SettingsChecks.swift` covers defaults, persistence, shortcut round-trip, invalid-value repair and migration. Automatic clipboard copy and editor opening now honor their toggles in `CaptureCoordinator`. Debug build and settings checks passed. Launch-at-login registration, shortcut recording with real key presses, appearance switching and relaunch persistence require owner verification on macOS.
- Preferences survive restart.
- Hiding the menu bar icon does not disable shortcuts.
- Reopening Frame.app opens Settings.
- Login launch uses the system API.
- No duplicate app instances.

### FRAME-09 — Quality and Release
Candidate implemented (2026-12-21); owner acceptance pending. Debug and Release builds succeeded, `codesign --verify` passed for the local Release product, and all five automated check suites passed (region geometry, file writer, editor document, settings, clipboard PNG alpha). Release bundle verified as `dev.dembr.frame`, version `0.1.0`, `LSUIElement` true. Automated coverage was extended for independent editor sessions, transparent-pixel preservation and settings migration/shortcut serialization. See [FRAME-09 validation](docs/FRAME-09-validation.md) for check commands, the full manual checklist and known limitations. GUI, Launch at Login, shortcut-recording and performance checks remain for the owner; an existing Frame instance was left untouched during this session.
- All required features work.
- No known critical defects.
- Stable daily use without unnecessary background load.
- Standalone Release Frame.app is produced.
