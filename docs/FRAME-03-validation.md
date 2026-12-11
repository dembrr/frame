# FRAME-03 — capture modes and global shortcuts

Candidate, not accepted. No Xcode build has been executed in the remote authoring environment.

- Public HIToolbox global hotkey registration (no new dependency, no keyboard monitoring permission). Fixed defaults only; change/reset and persistent preferences remain FRAME-08.
- Registration failure is exposed via Shortcut Conflict… in the menu. macOS can reserve Cmd+Shift+3 for its own screenshot. Check System Settings > Keyboard > Keyboard Shortcuts > Screenshots; change/disable the system binding manually if needed, then retry or relaunch. Successful registration alone is not proof of hotkey delivery.
- Screen capture preserves FRAME-02 implementation.
- Area: transparent AppKit panels across screens, first mouse-down chooses screen; selection clipped to that screen. Near-transparent hit-test fill (0.001 alpha), no intended dimming. Pixel rectangle uses display backing scale, floor/ceil and clipping. Full display captured with own windows excluded, then cropped without resampling. If the capture dimensions disagree with the selection display scale, fail rather than silently return incorrect pixels.
- Window: snapshot frontmost application and front-to-back normal visible windows before any Frame activation; match exact window ID and PID in ScreenCaptureKit. No Accessibility request. Some applications' focused window cannot be resolved by Quartz ordering alone; reject unavailable targets and test multi-window cases. Native macOS 26 screenshot configuration requests preserved shadows and unclipped window framing. Actual alpha/shadow/size must be verified.
- Preview remains single reusable feasibility panel until FRAME-04. Clipboard/export remains FRAME-05.
- No disk writes, audio capture, persistent screen stream or new permissions.

## Test commands

```sh
mkdir -p build
swiftc Frame/Core/Geometry/RegionGeometry.swift tests/RegionGeometryChecks.swift -o build/region-geometry-checks
./build/region-geometry-checks
```

## Manual acceptance

1. Debug and Release build; all three actions from menu and actual global shortcuts in another app.
2. Cmd+Shift+3 conflict: check native screenshot does not fire; menu exposes registration failure; changing system shortcut is manual only.
3. Area: transparent screen, crosshair, four drag directions, exact displayed/output dimensions, mouse-up capture, Esc and empty click cancel. Drag across display boundaries clips to start display. Test non-primary/negative-coordinate displays if available.
4. Window: focus a Finder/browser window, capture via shortcut, repeat with two windows of same app; verify correct foreground window, title, corners, alpha/shadow and no desktop/occluding windows. No valid external window should produce a helpful error.
5. Test all modes in ordinary and fullscreen Spaces, exclusion of Frame windows, no cursor in result, repeated captures and no simultaneous operations. Screen permission denied/revoked should not crash.
6. Record actual results, remaining hardware-dependent cases and any limitations before acceptance.
