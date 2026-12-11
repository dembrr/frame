# Frame

A minimal native macOS screenshot utility.

**Simplicity. Speed. Native experience.**

## Requirements

- macOS 26 or later
- Xcode with macOS 26 SDK and Swift 6 support
- Apple Silicon is the primary development target.

## Build

Open `Frame.xcodeproj` in Xcode and select the shared Frame scheme, or run:

```sh
xcodebuild -project Frame.xcodeproj -scheme Frame -configuration Debug -destination 'platform=macOS,arch=arm64' -derivedDataPath build build
open build/Build/Products/Debug/Frame.app
```

Release: replace Debug with Release in both commands.

Frame starts in the menu bar without a Dock icon. Select Settings… to open the settings window, and Quit Frame to terminate.

## Status

FRAME-01 accepted on 2026-12-11. Debug and Release builds succeeded on the owner's MacBook Air M4 (Xcode 27.2, Swift 6.4.2, Swift 6 language mode). The owner confirmed all ten manual Foundation checks. FRAME-02 accepted on 2026-12-11. Display capture, image clarity, exclusion of Frame windows and ordinary/fullscreen Spaces behavior passed the owner's checks. See [validation record](docs/FRAME-02-validation.md).

FRAME-03 candidate: Capture Screen, Capture Area and Capture Window are available from the menu bar and use the default global shortcuts. See [validation instructions](docs/FRAME-03-validation.md).

The authoritative product requirements are SPEC.md. See ROADMAP.md for stage gates.

No external runtime dependencies or network services. Screen recording permission is requested when Capture Screen is selected.
